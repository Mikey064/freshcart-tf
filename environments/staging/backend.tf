terraform {
  backend "gcs" {
    bucket = "freshcart-tf-state-mikey-2026"
    prefix = "env/staging"
  }
}