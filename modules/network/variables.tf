variable "vpc_name" {
    description = "Name of VPC network"
    type = string
}

variable "region" {
    description = "GCP region where the subnets will be created"
    type = string
}

variable "subnets" {
    description = "Subnets to create within the VPC"
    type = list(object({
        name = string
        cidr = string
    }))
}