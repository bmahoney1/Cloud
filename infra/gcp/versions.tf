terraform {
  required_version = ">= 1.5.0"

  required_providers {
    google = {
      source  = "hashicorp/google"
      version = "~> 6.14"
    }
  }

  # bucket and prefix are passed with -backend-config (see deploy workflow)
  backend "gcs" {}
}

provider "google" {
  project = var.project_id
  region  = var.region
}
