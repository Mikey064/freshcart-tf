module "network" {
  source = "../../modules/network"

  vpc_name = "freshcart-${var.environment}-vpc"
  region   = var.region

  subnets = [
    {
      name = "freshcart-${var.environment}-priv-sub1"
      cidr = "10.0.1.0/24"
    },
    {
      name = "freshcart-${var.environment}-priv-sub2"
      cidr = "10.0.2.0/24"
    }
  ]
}

module "backend" {
  source = "../../modules/backend"

  environment             = var.environment
  region                  = var.region
  zone                    = var.zone
  instance_type           = var.instance_type
  network_id              = module.network.vpc_id
  subnetwork_id           = module.network.subnet_ids["freshcart-${var.environment}-priv-sub1"]
  backend_container_image = var.backend_container_image
  backend_port            = var.backend_port
  db_name                 = var.db_name
  db_user                 = var.db_user
  db_password             = var.db_password
}

module "lb" {
  source = "../../modules/lb"

  environment            = var.environment
  backend_port           = var.backend_port
  backend_instance_group = module.backend.instance_group_id
}


