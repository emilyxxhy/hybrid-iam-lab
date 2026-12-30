# App server on Proxmox

Terraform creates the VM. Ansible sets up what is inside it.

| Folder | Does |
|---|---|
| `terraform/` | Clones the Debian template into a new VM on the private network |
| `ansible/` | Updates, firewall, SSH lockdown, Docker |
| `tests/` | Checks from the jump VM that only SSH gets in |

Already in place, not managed here: the Proxmox server, the Debian template, the
private network, and the jump VM (firewall and gateway). Your `~/.ssh/config`
needs an entry called `jump`, because the server only accepts SSH from there.

Terraform's state file lives only in `terraform/` on this machine and git ignores
it. Without it, Terraform forgets it owns the VM, so copy it out before you
delete this folder.

## Create the VM

```sh
cd proxmox/terraform
cp -n terraform.tfvars.example terraform.tfvars   # -n keeps an existing file. Then fill in your values
export PROXMOX_VE_API_TOKEN=$(security find-generic-password -w -s proxmox-terraform)
terraform init
terraform plan -out=app.tfplan
terraform apply app.tfplan
```

## Set it up

```sh
cd ../ansible
cp -n inventory.example.ini inventory.ini         # then fill in your address
ansible-playbook -i inventory.ini site.yml
```

Run it twice. The second run should say `changed=0`. Then test the firewall:

```sh
SSH_KEY=~/.ssh/your_key ../tests/ports.sh 192.0.2.21
```

## After a rebuild

A new VM at the same address has a new SSH host key, and SSH refuses it. That is
SSH protecting you, so remove only the old key, and only when you know you rebuilt
the VM:

```sh
ssh-keygen -R 192.0.2.21
```

## What the Proxmox token can do

It is not an administrator. It can create and manage VMs in one pool, clone the
template, use space on one storage and use one network bridge. It can't see VMs
outside its pool, and it can't move them in.

| Path | Role |
|---|---|
| `/pool/terraform` | Custom: `VM.Allocate`, `VM.Audit`, `VM.PowerMgmt`, `VM.GuestAgent.Audit`, `VM.Config.*`, `Pool.Audit` |
| `/vms/9000` (template) | `PVETemplateUser` |
| `/storage/local-lvm` | `PVEDatastoreUser` |
| `/sdn/zones/localnetwork/vmbr1` | `PVESDNUser` |

The permission is on the pool and not on the VM, because Proxmox deletes a VM's
permissions together with the VM. Terraform couldn't create it again after that.

`startup` order is left out of `main.tf` on purpose: Proxmox requires the
server-wide `Sys.Modify` permission to set it.

`insecure = true` skips the certificate check, because Proxmox uses a
self-signed certificate. Use it only over a network you trust.
