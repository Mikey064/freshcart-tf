variable "environment" {
  description = "Deployment environment name (e.g. dev, staging)"
  type        = string
}

variable "backend_port" {
  description = "Port on the backend instance group that the load balancer forwards to"
  type        = number
}

variable "backend_instance_group" {
  description = "ID of the unmanaged instance group to attach as the backend"
  type        = string
}

variable "health_check_path" {
  description = "HTTP path the load balancer's health check probes"
  type        = string
  default     = "/healthz"
}