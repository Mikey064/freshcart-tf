output "instance_id" {
  description = "ID of the backend Compute Engine instance"
  value       = google_compute_instance.backend.id
}

output "instance_self_link" {
  description = "Self-link of the backend Compute Engine instance"
  value       = google_compute_instance.backend.self_link
}

output "instance_group_id" {
  description = "ID of the unmanaged instance group, for attaching to a backend service"
  value       = google_compute_instance_group.backend_umig.id
}