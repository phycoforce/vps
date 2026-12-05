terraform {
  required_version = ">= 1.8"

  required_providers {
    hcloud = {
      source  = "hetznercloud/hcloud"
      version = "~> 1.66"
    }
  }
}

# Token comes from 1Password via terraform.tfvars.tpl (see variables.tf).
provider "hcloud" {
  token = var.hcloud_token
}
