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