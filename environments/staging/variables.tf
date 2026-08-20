variable "project_id" {
  description = "GCP project ID where infrastructure will be deployed"
  type        = string
}

variable "region" {
  description = "Default GCP region"
  type        = string
  default     = "us-central1"
}

variable "zone" {
  description = "Default GCP zone"
  type        = string
  default     = "us-central1-a"
}

variable "environment" {
  description = "Deployment environment"
  type        = string
  default     = "dev"
}

variable "instance_type" {
  description = "Machine type for the backend VM instance"
  type        = string
  default     = "e2-micro"
}

variable "backend_container_image" {
  description = "Docker image for the checkout API backend"
  type        = string
}

variable "backend_port" {
  description = "Host port exposed by the backend container, and what the LB talks to"
  type        = number
  default     = 8080
}

variable "db_name" {
  description = "Postgres database name for checkout-api"
  type        = string
  default     = "freshcart"
}

variable "db_user" {
  description = "Postgres user for checkout-api"
  type        = string
  default     = "freshcart"
}

variable "db_password" {
  description = "Postgres password for checkout-api. No default - set in terraform.tfvars, which is gitignored."
  type        = string
  sensitive   = true
}
