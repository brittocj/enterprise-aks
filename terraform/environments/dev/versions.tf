terraform {
  required_version = ">= 1.5"

  required_providers {
    azurerm = {
      source  = "hashicorp/azurerm"
      version = "~> 4.80"
    }

    local = {
      source  = "hashicorp/local"
      version = "~> 2.9"
    }

    time = {
      source  = "hashicorp/time"
      version = "~> 0.14"
    }
  }
}
