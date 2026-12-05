# Terraform and AWS provider versions, and the provider Nuon runs this module with in the customer's account.
# Terraform 1.11 or later: the database module passes the password to AWS through write-only arguments, so it
# never enters the Terraform state.

terraform {
  required_version = ">= 1.11.0"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = ">= 6.0.0, < 7.0.0"
    }
  }
}

provider "aws" {
  region = var.region

  # Every resource carries the Nuon install it belongs to, so the customer can find all of it in their account,
  # and the install's AWS roles may change only what carries this tag or this install's name.
  default_tags {
    tags = {
      "install.nuon.co/id" = var.install_id
      "app"                = "umami"
    }
  }
}
