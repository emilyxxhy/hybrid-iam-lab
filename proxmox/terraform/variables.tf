variable "proxmox_endpoint" {
  description = "Proxmox web address, for example https://192.0.2.10:8006/"
  type        = string
}

variable "node_name" {
  description = "Name of the Proxmox server"
  type        = string
  default     = "proxmox"
}

variable "template_id" {
  description = "VM ID of the Debian template to clone"
  type        = number
  default     = 9000
}

variable "vm_id" {
  description = "ID of the new VM"
  type        = number
  default     = 121

  validation {
    condition     = !contains([110, 120, 9000], var.vm_id)
    error_message = "110, 120 and 9000 are jump, app and the template. Pick a new ID."
  }
}

variable "vm_name" {
  description = "Name and hostname of the new VM"
  type        = string
  default     = "app-test"
}

variable "ip_address" {
  description = "Address with prefix, for example 192.0.2.21/24"
  type        = string

  validation {
    condition     = can(cidrhost(var.ip_address, 0))
    error_message = "Write the address with its prefix, like 192.0.2.21/24."
  }
}

variable "gateway" {
  description = "Address of the jump VM on the private network"
  type        = string
}

variable "dns_servers" {
  description = "DNS servers for the VM"
  type        = list(string)
  default     = ["1.1.1.1"]
}

variable "admin_user" {
  description = "Login user created on first boot"
  type        = string
  default     = "emily"
}

variable "ssh_public_keys" {
  description = "Public keys allowed to log in"
  type        = list(string)

  validation {
    condition     = length(var.ssh_public_keys) > 0
    error_message = "Add at least one key, or nobody can log in."
  }
}
