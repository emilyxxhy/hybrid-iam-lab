output "vm_id" {
  description = "Proxmox ID of the VM"
  value       = proxmox_virtual_environment_vm.app.vm_id
}

output "ip_address" {
  description = "Address to put in the Ansible inventory"
  value       = split("/", var.ip_address)[0]
}
