# Firewall: allows GCP's Global HTTP(s) load balancer + health check probes to reach the
# backend on backend_port. Source ranges are GCP' documented health-check/proxy IP ranges,
# not 0.0.0.0/0.
resource "google_compute_firewall" "allow_lb_healthcheck" {
  name    = "${var.environment}-allow-lb-healthcheck"
  network = var.network_id

  allow {
    protocol = "tcp"
    ports    = [tostring(var.backend_port)]
  }

  source_ranges = ["130.211.0.0/22", "35.191.0.0/16"]
  target_tags   = var.network_tags
}

# Firewall: allow SSH only via Identity-Aware Proxy (IAP), not the open internet.
resource "google_compute_firewall" "allow_iap_ssh" {
  name    = "${var.environment}-allow-iap-ssh"
  network = var.network_id

  allow {
    protocol = "tcp"
    ports    = ["22"]
  }

  source_ranges = ["35.235.240.0/20"]
  target_tags   = var.network_tags
}

# Backend private Compute Engine instance running checkout-api + Postgres
# as two containers on a shared Docker network. No access_config block,
# so no public IP is assigned - the LB and Cloud NAT are its only paths
# in and out.
resource "google_compute_instance" "backend" {
  name         = "${var.environment}-checkout-api"
  machine_type = var.instance_type
  zone         = var.zone
  tags         = var.network_tags

  boot_disk {
    initialize_params {
      image = "debian-cloud/debian-12"
    }
  }

  network_interface {
    subnetwork = var.subnetwork_id
    # No access_config block here - that's what keeps this instance
    # without a public IP.
  }

  # cloud-platform scope lets the metadata server hand out a token this
  # script uses to authenticate `docker login` against Artifact Registry -
  # no service account key file involved.
  service_account {
    scopes = ["https://www.googleapis.com/auth/cloud-platform"]
  }

  metadata_startup_script = <<-EOT
    #!/bin/bash
    set -euxo pipefail

    exec > >(tee /var/log/startup-script.log | logger -t startup-script -s) 2>&1

    echo "Installing Docker and jq..."
    apt-get update
    apt-get install -y docker.io jq curl

    systemctl start docker
    systemctl enable docker

    echo "Authenticating Docker to Artifact Registry..."
    ACCESS_TOKEN=$(curl -s -H "Metadata-Flavor: Google" \
      "http://metadata.google.internal/computeMetadata/v1/instance/service-accounts/default/token" \
      | jq -r .access_token)
    echo "$ACCESS_TOKEN" | docker login -u oauth2accesstoken --password-stdin "https://${var.region}-docker.pkg.dev"

    echo "Creating application network..."
    docker network create freshcart-net || true

    echo "Fetching schema/seed SQL..."
    mkdir -p /opt/freshcart
    curl -fsSL "${var.init_sql_url}" -o /opt/freshcart/init.sql

    echo "Starting Postgres..."
    docker rm -f freshcart-postgres 2>/dev/null || true
    docker run -d \
      --name freshcart-postgres \
      --restart=always \
      --network freshcart-net \
      -e POSTGRES_USER=${var.db_user} \
      -e POSTGRES_PASSWORD=${var.db_password} \
      -e POSTGRES_DB=${var.db_name} \
      -v /opt/freshcart/init.sql:/docker-entrypoint-initdb.d/init.sql \
      postgres:16-alpine

    echo "Waiting for Postgres to accept connections..."
    for i in $(seq 1 30); do
      if docker exec freshcart-postgres pg_isready -U ${var.db_user} -d ${var.db_name} >/dev/null 2>&1; then
        echo "Postgres is ready."
        break
      fi
      sleep 2
    done

    echo "Pulling application image..."
    docker pull ${var.backend_container_image}

    echo "Starting checkout-api..."
    docker rm -f checkout-api 2>/dev/null || true
    docker run -d \
      --name checkout-api \
      --restart=always \
      --network freshcart-net \
      -p ${var.backend_port}:${var.container_internal_port} \
      -e DATABASE_URL="postgres://${var.db_user}:${var.db_password}@freshcart-postgres:5432/${var.db_name}" \
      ${var.backend_container_image}

    echo "Container deployment complete."
    docker ps
  EOT

  labels = {
    environment = var.environment
    managed_by  = "terraform"
  }
}

# Unmanaged Instance Group (UMIG) for Load Balancer attachment.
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
