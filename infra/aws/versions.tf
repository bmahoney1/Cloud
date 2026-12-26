terraform {
  required_version = ">= 1.5.0"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 5.82"
    }
    tls = {
      source  = "hashicorp/tls"
      version = "~> 4.0"
    }
  }

  backend "s3" {
    bucket         = "REPLACE_TFSTATE_BUCKET"
    key            = "lab/aws/REPLACE_ENV.tfstate"
    region         = "us-east-1"
    dynamodb_table = "REPLACE_TFSTATE_LOCK"
    encrypt        = true
  }
}

provider "aws" {
  default_tags {
    tags = {
      managed_by = "terraform"
      lab        = "multi-cloud"
    }
  }
}