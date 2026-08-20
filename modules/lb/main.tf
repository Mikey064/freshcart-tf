# Reserved global static IP - the load balancer's public entry point.
resource "google_compute_global_address" "lb_ip" {
  name = "${var.environment}-lb-ip"
}

# Global HTTP health check against checkout-api's real health endpoint,
# which itself checks DB connectivity.
resource "google_compute_health_check" "backend_health_check" {
  name               = "${var.environment}-backend-health-check"
  check_interval_sec = 5
  timeout_sec        = 5

  http_health_check {
    port         = var.backend_port
    request_path = var.health_check_path
  }
}

# Backend service fronting the UMIG.
resource "google_compute_backend_service" "default" {
  name                  = "${var.environment}-backend-service"
  protocol              = "HTTP"
  port_name             = "http"
  load_balancing_scheme = "EXTERNAL_MANAGED"
  timeout_sec           = 10
  health_checks         = [google_compute_health_check.backend_health_check.id]

  backend {
    group           = var.backend_instance_group
    balancing_mode  = "UTILIZATION"
    capacity_scaler = 1.0
  }
}

# URL map (routing rules) - everything goes to the one backend service.
resource "google_compute_url_map" "default" {
  name            = "${var.environment}-url-map"
  default_service = google_compute_backend_service.default.id
}

# Target HTTP proxy.
resource "google_compute_target_http_proxy" "default" {
  name    = "${var.environment}-http-proxy"
  url_map = google_compute_url_map.default.id
}

# Global forwarding rule - the actual public endpoint on port 80.
resource "google_compute_global_forwarding_rule" "default" {
  name                  = "${var.environment}-forwarding-rule"
  ip_protocol           = "TCP"
  load_balancing_scheme = "EXTERNAL_MANAGED"
  port_range            = "80"
  target                = google_compute_target_http_proxy.default.id
  ip_address            = google_compute_global_address.lb_ip.id
}
