output "load_balancer_public_ip" {
  description = "The public IP address of the External HTTP Load Balancer"
  value       = module.lb.lb_ip
}

output "backend_instance_id" {
  description = "The GCP Instance ID of the private backend VM"
  value       = module.backend.instance_id
}
