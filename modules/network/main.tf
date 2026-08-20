# VPC Network
resource "google_compute_network" "this" {
  name                    = var.vpc_name
  auto_create_subnetworks = false
}

# Subnets
resource "google_compute_subnetwork" "this" {
  for_each = {
    for subnet in var.subnets : subnet.name => subnet
  }

  name          = each.value.name
  ip_cidr_range = each.value.cidr
  region        = var.region
  network       = google_compute_network.this.id
}

# Cloud Router: required control-plane resource for Cloud NAT
resource "google_compute_router" "router" {
  name    = "${var.vpc_name}-router"
  region  = var.region
  network = google_compute_network.this.id
}

# Cloud NAT: lets instances with no public IP reach the internet
# (package installs, pulling container images) without exposing them.
resource "google_compute_router_nat" "nat" {
  name                               = "${var.vpc_name}-nat"
  router                             = google_compute_router.router.name
  region                             = var.region
  nat_ip_allocate_option             = "AUTO_ONLY"
  source_subnetwork_ip_ranges_to_nat = "ALL_SUBNETWORKS_ALL_IP_RANGES"
}