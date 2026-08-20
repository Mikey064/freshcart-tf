output "vpc_id" {
    description = "ID of the VPC network"
    value = google_compute_network.this.id
}

output "vpc_name" {
    description = "Name of the VPC network"
    value = google_compute_network.this.name
}

output "subnet_ids" {
    description = "Map of subnet names to their subnet IDs"
    value = {
        for name, subnet in google_compute_subnetwork.this:
        name => subnet.id
    }
}

output "subnet_names" {
    description = "Map of subnet names."
    value = {
        for name, subnet in google_compute_subnetwork.this:
        name => subnet.name
    }
}