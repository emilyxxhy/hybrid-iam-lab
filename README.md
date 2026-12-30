# Hybrid Identity Lab

**A small simulated company. Its newest server is built, locked down and tested from code, and one account controls who gets into what.**

It answers two questions:

1. **If a server breaks, can it be rebuilt from code instead of from memory?**
2. **When someone joins, changes jobs or leaves, does their access follow, without editing every app by hand?**

| Part | What it does | Built with |
| --- | --- | --- |
| **1. Servers from code** | Creates a server, locks it down, sets it up and tests its firewall | Proxmox, Terraform, Ansible, nftables, Docker, GitHub Actions |
| **2. Identity** | One account for the office network and cloud apps, with access decided by job | Active Directory, Entra ID, SAML, WordPress, Python, PowerShell |

| Where to look | What it shows |
| --- | --- |
| [`proxmox/ansible/site.yml`](proxmox/ansible/site.yml) | Server setup that is safe to run again: the second run says `changed=0` |
| [`proxmox/tests/ports.sh`](proxmox/tests/ports.sh) | A firewall test that fails when the firewall is missing |
| [`proxmox/README.md`](proxmox/README.md) | A Terraform login that can manage only its own servers |
| [`entra/assign-app-roles.py`](entra/assign-app-roles.py) | Python that gives and removes app roles through the Microsoft Graph API |

The two parts run on separate networks, so I can break and rebuild servers without risking the identity lab.

## Part 1: Servers from code

```mermaid
flowchart LR
    TF["Terraform<br/>creates the VM"] --> APP
    AN["Ansible<br/>sets up the inside"] --> APP
    subgraph PVE["My Proxmox server"]
        JUMP["Jump VM<br/>firewall and only way in"] --- APP["App VM<br/>Debian, Docker"]
    end
    JUMP -->|"web, DNS and time only"| NET["Internet"]
```

1. **Terraform** copies a Debian template into a new VM and gives it its size, address and login keys.
2. **Ansible** connects through the jump VM and brings the server to the state written in one file: updated, firewalled, SSH locked down, Docker installed.
3. **Run it again** and nothing changes, because the server already matches the file. If someone changes one of those settings by hand, the next run puts it back.

Think of a recipe instead of a finished cake: if the cake is ruined, you can bake the same one again.

**How the server is protected**

| Layer | Rule |
| --- | --- |
| Network | The app VM has no direct link to the outside. Everything passes the jump VM, which blocks by default |
| Server firewall | Only SSH from the jump VM (and ping) gets in. Container ports are blocked too, even if a Compose file opens one |
| SSH | One user, key only, no root login |
| Docker | Published ports stay on the server itself, and programs in containers can't gain extra rights |
| Updates | Security updates install daily, with a night reboot only when one is needed |
| Terraform login | Can manage only the VMs in its own pool, not the whole server |

The code and commands are in [`proxmox/`](proxmox/).

## Part 2: Identity

Many companies keep staff accounts on their own servers but use apps that rely on cloud sign-in. Without a link between the two, people juggle extra passwords, and IT has to remember to remove a leaver's access in several places. Here, an account created on the private network is copied to Microsoft's cloud, where it opens a web app **without a separate password**.

![Architecture: accounts sync from Active Directory to Entra ID, and an employee uses one sign-in to open WordPress](diagrams/architecture.svg)

**In the background (A):** IT manages employees in Active Directory, the company's staff directory. Accounts are copied on a schedule to Entra ID, Microsoft's cloud sign-in service.

**When an employee opens the app (1 to 4):**

1. **App request.** The employee opens WordPress over the company VPN.
2. **SAML request.** WordPress sends the browser to Entra ID, where the employee signs in with their work account.
3. **SAML assertion.** Entra ID issues a digitally signed pass, but only if that person has been given access to the app.
4. **Assertion POST.** The browser hands the pass to WordPress, which checks the signature and lets them in. WordPress never sees their password.

Think of a hotel: the front desk checks your ID once and gives you a key card. The doors trust the card, so they never need to see your ID.

### What happens when someone opens the app

```mermaid
sequenceDiagram
    actor E as Employee's browser
    participant W as WordPress
    participant M as Entra ID
    E->>W: Open the app
    W-->>E: Go and sign in with Entra ID
    E->>M: Sign in with work account
    alt Has been given access
        M-->>E: Here is your signed pass
        E->>W: Show the pass
        W->>W: Check the signature
        W-->>E: Welcome in
    else Has not been given access
        M-->>E: Access denied
    end
```

WordPress and Entra ID never contact each other directly during sign-in. The browser carries every message, which is why the app can stay on a private network and still use cloud sign-in.

## What is built

### Servers from code

| Capability | Why it matters | Status |
| --- | --- | --- |
| VM created with Terraform on my own Proxmox server | A server can be made the same way every time | ✅ Built |
| Server setup and lockdown with Ansible | One file describes how the server should be | ✅ Built, and run on the VM Terraform created |
| Default-deny firewalls on the jump VM and the app VM | A hacked app can't reach the rest of the network | ✅ Built. The jump VM's firewall isn't in code yet |
| Timed rebuild from nothing | Proves recovery works, and how long it takes | 🔜 Next |
| Jump VM, private network and template in code | Nothing left that only I remember how to build | 🔜 Planned |
| Small Kubernetes (k3s) install with Ansible | Runs apps the way larger teams do | 🔜 Planned |

### Identity

| Capability | Why it matters | Status |
| --- | --- | --- |
| Company directory with 372 made-up users, 39 groups and 8 file shares | One place to manage people and their access | ✅ Built |
| Separate admin tiers | Helps stop one stolen login from exposing everything | 🟡 Configured, not tested: no workstations in the lab yet |
| Managed local admin passwords (Windows LAPS) | Computers don't share one admin password | 🟡 Configured, not tested: no workstations in the lab yet |
| Account sync to the cloud | Employees keep one account and password | ✅ Built |
| Single sign-on to WordPress | No separate app password, and access is granted per person | ✅ Built |
| Cutting off a leaver by disabling one account | Blocks new sign-ins without editing each app. A WordPress session that is already open can last until it expires | 🔜 Next: demo and video |
| Different access by job (Marketing edits, interns read) | People get what their job needs and no more | 🟡 Built and tested with made-up claims; real sign-in test next |
| Secret scanning before each commit and after each push | Catches leaked passwords and keys | ✅ Built |
| Conditional Access | Sign-in rules based on risk, such as requiring a second step | 🔜 Planned |
| Privileged Identity Management | Admin rights only when needed, for a limited time | 🔜 Planned |
| Attack simulation and detection | Tests whether the defenses work | 🔜 Planned |

## What I tested

### Servers from code

Last checked on 2026-12-29, on the VM Terraform created, unless a row says otherwise.

| Test | Result |
| --- | --- |
| `terraform apply` with the limited login | VM created: 1 added, 0 changed, 0 destroyed |
| Run the playbook on the new VM | `failed=0` in 2 min 52 s |
| Run it a second time | `changed=0`: the server already matched the code |
| Reach test ports 8080 (container) and 8081 (server) from the jump VM | Blocked. [`ports.sh`](proxmox/tests/ports.sh) repeats this test |
| Delete the live firewall rules by hand | The test failed as it should. The next playbook run put the rules back, and it passed again |
| On a VM cloned by hand: from inside a container, reach the Proxmox server, its admin page and the jump VM | Blocked. Web access still works |
| On a VM cloned by hand: restart it | Firewall and Docker came back, and every test gave the same result |
| Use the Terraform login to read another VM's settings | Refused (`403`). It can manage only the VMs in its own pool |

### Identity

Last checked on 2026-12-28, after rebuilding the domain controller.

| Test | Result |
| --- | --- |
| Sync scope: only the Employees and Groups OUs leave the private network | First sync: 42 users and 25 groups, no privileged accounts. 300 more made-up employees added in AD later synced the same way |
| A synced user signs in to Microsoft with a password set only in AD | Signed in |
| The same user opens WordPress through SSO | Signed in, as a basic Subscriber |
| A forged SAML response with no signature is sent to WordPress | Rejected: `No Signature found` |
| A synced user who isn't assigned to the app tries to sign in | Refused with `AADSTS50105`, and no WordPress account was created |

## Mistakes I made

| Mistake | What happened | What I do now |
| --- | --- | --- |
| Synced the whole domain, including admin accounts | Privileged accounts were copied to the cloud, which breaks least privilege | Sync only two OUs, and review the export list in staging mode before anything is sent |
| Lost the domain controller's admin password | Had to build a replacement server | Rebuilt the directory from a script. Admin passwords belong in a password manager |
| Checked SAML signatures with a certificate fingerprint | Every sign-in failed with `Signature validation failed` | Give WordPress Entra ID's full signing certificate |
| Ran the Entra Connect wizard with a guest account | Setup failed because the sign-in went to the wrong tenant | Use an admin account that belongs to the target tenant |
| Loaded new firewall and SSH rules only at the end of the playbook | If a later step failed, the old rules stayed active and the next run still said `changed=0` | Rules load even when a later step fails, and each run checks that the firewall is really there |
| Assumed the VM template had the Proxmox guest agent | The VM was ready, but `terraform apply` kept waiting about 5 minutes for the agent to answer | Ansible installs the agent, and Terraform no longer waits for it |

## Plain-English glossary

| Term | Meaning |
| --- | --- |
| **Active Directory (AD)** | The directory of users, groups and computers on a company's own network |
| **Microsoft Entra ID** | Microsoft's cloud service for accounts and sign-in |
| **Hybrid identity** | The same account working on the private network and in the cloud |
| **Single sign-on (SSO)** | Signing in once to reach several apps |
| **SAML** | The standard format for the "signed pass" in this project |
| **Terraform** | A tool that creates servers from code, so the setup is repeatable |
| **Ansible** | A tool that sets up what is inside a server from code |
| **Proxmox** | Software that runs several virtual computers on one physical machine |

---

## For engineers

**Background sync:** Entra Connect Sync reads `lab.local` and sends the in-scope accounts and password hashes to Entra ID over outbound HTTPS.

**Sign-in:**

1. The browser requests WordPress, which replies with a redirect to Entra ID.
2. The browser carries the `SAMLRequest` to Entra ID, where the user signs in.
3. Entra ID checks the app assignment and returns a signed `SAMLResponse` to the browser.
4. The browser posts it to the Assertion Consumer Service (ACS) URL. The WP SAML Auth plugin verifies the signature against Entra ID's certificate and starts a session.

| Layer | Implementation |
| --- | --- |
| Identity servers | A domain controller and a web server on OpenStack, with their security groups, defined in Terraform; access over NetBird. The retired domain controller is kept shut off as a fallback |
| Directory | `lab.local` on Windows Server 2022: tiered OUs, AGDLP groups, 4 GPOs, account lockout, audit policy, Windows LAPS |
| Sync | Entra Connect Sync with password hash sync, filtered to the Employees and Groups OUs. It shares the domain controller to save lab resources; production would use a dedicated server |
| Application | WordPress on Ubuntu 24.04 with nginx, PHP-FPM and MariaDB |
| SSO | SP-initiated SAML 2.0 through a custom Entra enterprise app with assignment required |
| Roles | Entra app roles sent in the SAML `role` claim. A must-use plugin applies them at each login and never grants administrator |
| App server | A Debian 13 VM on Proxmox VE 9, cloned from a cloud-init template with Terraform (`bpg/proxmox`) and configured with Ansible. It sits on a private network behind a default-deny nftables firewall. The Terraform token is limited to its own pool |
| Checks on every push | Terraform format and validate, Ansible syntax, shellcheck |
| Secret scanning | gitleaks: staged changes in a pre-commit hook, full history in GitHub Actions |

### Repository layout

```
.github/workflows/  Secret scan and code checks that run on every push and pull request
bootstrap/          PowerShell that rebuilds the AD domain from an export (export not included)
                    and adds 300 made-up employees and 20 interns from CSVs
                    (dry run by default)
diagrams/           Architecture diagram (SVG)
entra/              Script that gives people an app role based on their group
openstack/          Terraform for the servers and their firewall rules
proxmox/            Terraform and Ansible for the app server, with its own README
wordpress/          Plugin that sets the WordPress role from the Entra role, and its test
NEXT_STEPS.md       Working checklist, decisions and lessons learned
```

### Deploy the identity servers

This needs access to the HackUCF OpenStack project and an OpenStack `clouds.yaml`, kept outside the repo.

```sh
cd openstack
terraform init
terraform plan
terraform apply
```

Terraform creates the servers only. The directory is restored with `bootstrap/rebuild.ps1`; Entra Connect and WordPress were set up by hand.

### Deploy the app server

See [`proxmox/README.md`](proxmox/README.md).

## Author

Emily Huynh
