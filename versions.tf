terraform {
  required_version = ">= 1.10"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 6.0"
    }
  }

  # Terraform's record of what it has built.
  backend "s3" {
    bucket       = "travel-checklist-tfstate-339712880429"
    key          = "test/terraform.tfstate"
    region       = "eu-central-1"
    encrypt      = true
    use_lockfile = true
  }
}

provider "aws" {
  region              = "eu-central-1"
  allowed_account_ids = ["339712880429"]

  default_tags {
    tags = {
      Project     = "travel-checklist"
      Environment = "test"
      ManagedBy   = "terraform"
    }
  }
}
