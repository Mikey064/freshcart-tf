variable "environment" {
  description = "Deployment environment name (e.g. dev, staging)"
  type        = string
}

variable "region" {
  description = "GCP region, used to build the Artifact Registry hostname for image pulls"
  type        = string
}

variable "zone" {
  description = "GCP zone the backend instance is created in"
  type        = string
}

variable "instance_type" {
  description = "Machine type for the backend VM instance"
  type        = string
}

variable "network_id" {
  description = "ID of the VPC network the firewall rules attach to"
  type        = string
}

variable "subnetwork_id" {
  description = "ID of the subnet the backend instance's NIC attaches to"
  type        = string
}

variable "network_tags" {
  description = "Network tags applied to the backend instance and matched by firewall rules"
  type        = list(string)
  default     = ["backend-api"]
}

variable "backend_container_image" {
  description = "Full image reference (e.g. Artifact Registry path) for the checkout-api container"
  type        = string
}

variable "backend_port" {
  description = "Host port the checkout-api container is published on; this is also what the LB health check and backend service talk to"
  type        = number
}

variable "container_internal_port" {
  description = "Port checkout-api listens on inside the container (fixed by its Dockerfile, not meant to be tuned per environment)"
  type        = number
  default     = 3000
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
  description = "Postgres password for checkout-api. No default on purpose - set it in terraform.tfvars, which is gitignored."
  type        = string
  sensitive   = true
}

variable "init_sql_url" {
  description = "Public raw URL to the checkout-api schema/seed SQL, fetched by the startup script and mounted into the Postgres container's docker-entrypoint-initdb.d"
  type        = string
  default     = "https://raw.githubusercontent.com/Mikey064/freshcart-docker-mikey/main/checkout-api/db/init.sql"
}
