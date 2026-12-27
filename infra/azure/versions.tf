terraform {
  required_version = ">= 1.5.0"

  required_providers {
    azurerm = {
      source  = "hashicorp/azurerm"
      version = "~> 4.14"
    }
  }

  # storage_account_name and key are passed with -backend-config (see deploy workflow)
  backend "azurerm" {
    resource_group_name = "tfstate-rg"
    container_name      = "tfstate"
    use_azuread_auth    = true
  }
}

# Subscription and OIDC login come from the ARM_* environment variables
provider "azurerm" {
  features {}
}
