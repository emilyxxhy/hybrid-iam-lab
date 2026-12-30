# App server on Proxmox

Terraform creates the VM. Ansible sets up what is inside it.

| Folder | Does |
|---|---|
| `terraform/` | Clones the Debian template into a new VM on the private network |
| `ansible/` | Updates, firewall, SSH lockdown, Docker |

Already in place, not managed here: the Proxmox server, the Debian template, the
private network, and the jump VM (firewall and gateway).

## Create the VM

```sh
cd proxmox/terraform
cp terraform.tfvars.example terraform.tfvars   # then fill in your values
export PROXMOX_VE_API_TOKEN=$(security find-generic-password -w -s proxmox-terraform)
terraform init
terraform plan -out=app.tfplan
terraform apply app.tfplan
```

## Set it up

From a machine that can reach the private network:

```sh
cd proxmox/ansible
cp inventory.example.ini inventory.ini         # then fill in your address
ansible-playbook -i inventory.ini site.yml
```

Run it twice. The second run should say `changed=0`.

## What the Proxmox token can do

It is not an administrator. It can manage one VM ID, clone the template, use
space on one storage and use one network bridge. It can't see the other VMs.

`startup` order is left out of `main.tf` on purpose: Proxmox requires the
server-wide `Sys.Modify` permission to set it.

`insecure = true` skips the certificate check, because Proxmox uses a
self-signed certificate. Use it only over a network you trust.
