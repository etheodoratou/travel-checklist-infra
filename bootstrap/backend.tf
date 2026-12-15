# The bucket below is created by this folder. For a first run in a new account,
# remove this file, apply, then restore it and run: terraform init -migrate-state
terraform {
  backend "s3" {
    bucket       = "travel-checklist-tfstate-339712880429"
    key          = "bootstrap/terraform.tfstate"
    region       = "eu-central-1"
    encrypt      = true
    use_lockfile = true
  }
}
