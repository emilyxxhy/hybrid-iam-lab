# Hybrid Identity Lab

A small simulated company with 372 made-up users. It answers two questions:

1. **If a server breaks, can I rebuild it from code?** Terraform, Ansible, Proxmox
2. **When someone changes jobs or leaves, does their access follow?** Active Directory, Entra ID, SAML

## Architecture

### Servers from code

```mermaid
flowchart LR
    subgraph laptop["Laptop"]
        TF["Terraform"]
        AN["Ansible"]
    end
    subgraph proxmox["Proxmox"]
        API["Proxmox API"]
        JUMP["Jump VM<br/>firewall, gateway"]
        subgraph private["Private network"]
            APP["App VM<br/>Debian, Docker"]
        end
    end
    NET["Internet"]

    TF -->|"limited token"| API
    API -->|"clones template"| APP
    AN ==>|"SSH tunnel"| JUMP
    JUMP ==>|"SSH tunnel"| APP
    APP -.->|"outbound"| JUMP
    JUMP -.->|"allow-list only"| NET
```

**The tunnel:** the app VM is on a private network with no direct way in. Ansible reaches it over SSH through the jump VM. Containers publish to localhost only, so I open a web page on the app VM through the same kind of tunnel (`ssh -L`) and never expose it to the network.

### Identity

```mermaid
flowchart LR
    AD["Active Directory"] -->|"sync: accounts,<br/>password hashes"| ENTRA["Entra ID"]
    PY["assign-app-roles.py"] -->|"Graph API:<br/>app roles"| ENTRA
    USER["Browser"] -->|"1. open app"| WP["WordPress"]
    USER -->|"2. sign in"| ENTRA
    ENTRA -->|"3. signed SAML response with role"| USER
    USER -->|"4. SAML response"| WP
```

WordPress and Entra ID never talk to each other directly. The browser carries every message, so the app can stay private and still use cloud sign-in.

## How I built it

**Servers**

1. **Network:** a Proxmox bridge with no uplink, and a jump VM as its only gateway. Its firewall denies by default.
2. **Terraform:** clones a Debian cloud-init template into a new VM. Its API token can manage only its own pool of VMs.
3. **Ansible:** patches the VM, loads a default-deny firewall, locks down SSH and installs Docker.
4. **Test:** a script opens test services on the VM and checks from the jump VM that the firewall blocks them.

**Identity**

1. **Directory:** a PowerShell script rebuilds the domain from an export: OUs, groups, shares, GPOs and LAPS.
2. **Sync:** Entra Connect sends only two OUs. I reviewed the export list in staging mode before anything left the network.
3. **SSO:** WordPress trusts Entra ID through SAML, and only assigned users get in.
4. **Roles:** a Python script maps AD groups to app roles, and a WordPress plugin applies the role at every login. It never grants administrator.

## Decisions

| Decision | Why | Cost |
| --- | --- | --- |
| Permission on a Proxmox pool, not on the VM | Proxmox deletes a VM's permissions with the VM, so Terraform couldn't create it again | The token can create other VMs in that pool |
| Load firewall rules on every Ansible run | The service reports "running" even if someone changed the live rules | The run says `changed=0` even when it repaired something |
| Firewall on the VM as well as on the jump VM | The jump VM can't see traffic between VMs on the same network | Two rule sets to maintain |
| Remove old app roles before adding new ones | If the script stops halfway, people have too little access, not too much | A short gap for someone changing roles |
| Pin Entra ID's full signing certificate | Checking only its fingerprint failed every sign-in | Must be replaced when the certificate rotates |

## Tested

| Test | Result |
| --- | --- |
| Run Ansible twice on the VM Terraform created | First run 2 min 52 s, second run `changed=0` |
| Delete the live firewall rules | The port test failed. The next Ansible run restored them, and it passed |
| Reach Proxmox or the jump VM from inside a container | Blocked |
| Read another VM with the Terraform token | `403` |
| Send WordPress an unsigned, forged SAML response | Rejected |
| Sign in as a synced user who isn't assigned to the app | Refused, and no WordPress account was created |

CI runs a secret scan, Terraform validate, an Ansible syntax check and shellcheck.

## What broke

| Problem | Cause | Fix |
| --- | --- | --- |
| Admin accounts were synced to the cloud | I synced the whole domain | Sync two OUs, and review in staging mode first |
| `terraform apply` hung for 5 minutes | It waited for a guest agent that wasn't in the template | Ansible installs the agent, and Terraform doesn't wait |
| A failed Ansible run could leave old rules active | Reloads were skipped after a failure, and the next run saw no change | `force_handlers`, and loading the firewall on every run |
| Running the user script again gave back lost access | It re-added everyone to their original groups | Groups are set only when an account is created |

## Not done yet

- Timed rebuild of the app VM from nothing
- Disabled-user test: measure how long access lasts after an account is disabled
- Jump VM, network and template in code
- Tests for LAPS and the admin sign-in policy, which need a workstation
- k3s

## Repository

| Folder | Contents |
| --- | --- |
| [`proxmox/`](proxmox/) | Terraform, Ansible, the firewall test, and how to run them |
| [`bootstrap/`](bootstrap/) | PowerShell for the domain and the made-up users (dry run by default) |
| [`entra/`](entra/) | Python that assigns app roles |
| [`wordpress/`](wordpress/) | Role plugin and its test |
| [`openstack/`](openstack/) | Terraform for the identity servers |
