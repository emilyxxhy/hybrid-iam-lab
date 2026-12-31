resource "proxmox_virtual_environment_vm" "app" {
  name        = var.vm_name
  description = "Managed by Terraform. Set up by Ansible."
  node_name   = var.node_name
  vm_id       = var.vm_id
  on_boot     = true

  # The Terraform login gets its permission from this pool. A permission on the
  # VM itself would be deleted together with the VM.
  pool_id = "terraform"

  # This VM is disposable: power it off on destroy instead of waiting
  stop_on_destroy = true

  clone {
    vm_id = var.template_id
    full  = true # its own copy of the disk, not linked to the template
  }

  # Lets Proxmox shut the VM down cleanly. Ansible installs the agent later,
  # so Terraform must not wait for it here.
  agent {
    enabled = true

    wait_for_ip {
      disabled = true
    }
  }

  cpu {
    cores = 4
    type  = "x86-64-v2-AES"
  }

  memory {
    dedicated = 8192
  }

  scsi_hardware = "virtio-scsi-single"

  disk {
    interface    = "scsi0"
    datastore_id = "local-lvm"
    size         = 40
    discard      = "on"
    iothread     = true
  }

  # Private network only. The way out is through jump's firewall.
  network_device {
    bridge = "vmbr1"
  }

  operating_system {
    type = "l26"
  }

  # First-boot settings (cloud-init)
  initialization {
    datastore_id = "local-lvm"
    upgrade      = false # Ansible does the updates

    dns {
      servers = var.dns_servers
    }

    ip_config {
      ipv4 {
        address = var.ip_address
        gateway = var.gateway
      }
    }

    user_account {
      username = "emily" # the only user SSH allows, see site.yml
      keys     = var.ssh_public_keys
    }
  }
}
