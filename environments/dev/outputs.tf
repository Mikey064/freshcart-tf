output "load_balancer_public_ip" {
  description = "The public IP address of the External HTTP Load Balancer"
  value       = google_compute_global_address.lb_ip.address
}

output "backend_instance_id" {
  description = "The GCP Instance ID of the private backend VM"
  value       = google_compute_instance.backend.id
}