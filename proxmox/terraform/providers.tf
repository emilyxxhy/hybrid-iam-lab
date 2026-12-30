terraform {
  required_version = ">= 1.9"

  required_providers {
    proxmox = {
      source  = "bpg/proxmox"
      version = "~> 0.127.0"
    }
  }
}

# The token is read from the PROXMOX_VE_API_TOKEN environment variable,
# so it never appears in this code, in tfvars or in the state file.
provider "proxmox" {
  endpoint = var.proxmox_endpoint
  insecure = true # Proxmox uses a self-signed certificate
}
