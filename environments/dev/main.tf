module "network" {
  source = "../../modules/network"

  vpc_name = "freshcart-${var.environment}-vpc"
  region   = var.region

  subnets = [
    {
      name = "freshcart-${var.environment}-priv-sub1"
      cidr = "10.0.1.0/24"
    },
    {
      name = "freshcart-${var.environment}-priv-sub2"
      cidr = "10.0.2.0/24"
    }
  ]
}

# Firewall rule: Allow GCP Load Balancer nd Health Check Probes
resource "google_compute_firewall" "allow_lb_healthcheck" {
  name    = "${var.environment}-allow-lb-healthcheck"
  network = module.network.vpc_id

  allow {
    protocol = "tcp"
    ports    = [var.backend_port]
  }

  # GCP Global HTTP(S) Load Balancer heaalth check source IP ranges
  source_ranges = ["130.211.0.0/22", "35.191.0.0/16"]
  target_tags   = ["backend-api"]
}

# Firewall rule: Allow SSH via Identity-Aware Proxy (IAP)
resource "google_compute_firewall" "allow_iap_ssh" {
  name    = "${var.environment}-allow-iap-ssh"
  network = module.network.vpc_id

  allow {
    protocol = "tcp"
    ports    = ["22"]
  }

  # GCP IAP IP ranges
  source_ranges = ["35.235.240.0/20"]
  target_tags   = ["backend-api"]
}

# Backend Private Compute Instance
resource "google_compute_instance" "backend" {
  name         = "${var.environment}-checkout-api"
  machine_type = var.instance_type
  zone         = var.zone
  tags         = ["backend-api"]

  boot_disk {
    initialize_params {
      image = "debian-cloud/debian-12"
    }
  }

  network_interface {
    subnetwork = module.network.subnet_ids["freshcart-${var.environment}-priv-sub1"]
    # No access_config block here! That ensures No public IP is assigned 
  }

  # Enable Service Account & Access Scopes for Artfact Registry Access
  service_account {
    scopes = ["https://www.googleapis.com/auth/cloud-platform"]
  }

  metadata_startup_script = <<-EOF
        #!/bin/bash
        set -euxo pipefall

        exec > /var/log/startup-script.log | logger -t startup-script -s 2>/dev/console) 2>&1
        
        echo "Starting container deployment..."
        
        apt-get update
        apt-get install -y docker.io

        systemctl start docker
        systemctl enable --now docker

        echo "Pulling application image..."
        docker pull ${var.backend_container_image}

        echo "Starting application container..."
        docker rm -f checkout-api 2>/dev/null || true

        # Pull and run the container 
        docker run -d \
            --name checkout-api \
            --restart=always \
            -p ${var.backend_port}:80 \
            ${var.backend_container_image}

        echo "Container deployment complete..."

        docker ps
    EOF

  labels = {
    environment = var.environment
    managed_by  = "terraform"
  }
}

# Unmanaged Instance Group (UMIG) for Load Balancer Attachment
resource "google_compute_instance_group" "backend_umig" {
  name        = "${var.environment}-backend-umig"
  description = "Unmanaged instance group for backend API"
  zone        = var.zone

  instances = [
    google_compute_instance.backend.self_link
  ]

  named_port {
    name = "http"
    port = var.backend_port
  }
}

# Reserved Global Static IP Address
resource "google_compute_global_address" "lb_ip" {
  name = "${var.environment}-lb-ip"
}

# Global HTTP Health Check
resource "google_compute_health_check" "backend_health_check" {
  name               = "${var.environment}-backend-health-check"
  check_interval_sec = 5
  timeout_sec        = 5

  http_health_check {
    port         = var.backend_port
    request_path = "/"
  }
}

# Backend service
resource "google_compute_backend_service" "default" {
  name                  = "${var.environment}-backend-service"
  protocol              = "HTTP"
  port_name             = "http"
  load_balancing_scheme = "EXTERNAL_MANAGED"
  timeout_sec           = 10
  health_checks         = [google_compute_health_check.backend_health_check.id]

  backend {
    group           = google_compute_instance_group.backend_umig.id
    balancing_mode  = "UTILIZATION"
    capacity_scaler = 1.0
  }
}

# URL Map (Routing rules)
resource "google_compute_url_map" "default" {
  name            = "${var.environment}-url-map"
  default_service = google_compute_backend_service.default.id
}

# Target HTTP Proxy
resource "google_compute_target_http_proxy" "default" {
  name    = "${var.environment}-http-proxy"
  url_map = google_compute_url_map.default.id
}

# Global forwarding rule (Public Endpoint)
resource "google_compute_global_forwarding_rule" "default" {
  name                  = "${var.environment}-forwarding-rule"
  ip_protocol           = "TCP"
  load_balancing_scheme = "EXTERNAL_MANAGED"
  port_range            = "80"
  target                = google_compute_target_http_proxy.default.id
  ip_address            = google_compute_global_address.lb_ip.id
}

# Cloud Router for NAT
resource "google_compute_router" "router" {
  name    = "${var.environment}-router"
  region  = var.region
  network = module.network.vpc_id
}

# Cloud NAT: Allows private VM to download packages/images without a public IP
resource "google_compute_router_nat" "nat" {
  name                               = "${var.environment}-nat"
  router                             = google_compute_router.router.name
  region                             = var.region
  nat_ip_allocate_option             = "AUTO_ONLY"
  source_subnetwork_ip_ranges_to_nat = "ALL_SUBNETWORKS_ALL_IP_RANGES"
}