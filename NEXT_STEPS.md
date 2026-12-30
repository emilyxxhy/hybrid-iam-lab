# Next steps

Living checklist for the lab. Updated at the end of every working session.
Full plan and reasoning: the Hybrid IAM playbook (kept outside this repo).

_Last updated: 2026-12-29_

## Where things stand

- **Phase 0 done.** DC01 runs Windows Server 2022 on HackUCF OpenStack (`openstack/`), reachable over NetBird by RDP and SSH. `lab.local` was restored with `bootstrap/rebuild.ps1` (52 users, 34 groups, 8 shares, 4 GPOs, password and audit policy). Windows LAPS works, and `G-IT` can read passwords on `OU=Workstations`.
- The old OptiPlex DC01 is retired from the lab. Make sure it no longer runs `lab.local`.
- **Entra ID is connected.** Entra Connect Sync runs against a tenant provided by a mentor, with password hash sync. A separate personal tenant also exists and has no sync.

- **Rebuild in progress (2026-12-21).** The DC01 admin password was lost, so `lab-dc02` replaces it and sync moves to the personal tenant. Everything below that is ticked for DC01, sync and SSO must be verified again on the new setup.
  - [x] native sync admin created in the personal tenant
  - [x] `terraform apply`: created `lab-dc02`, shut off `lab-dc01` (kept as a fallback)
  - [x] promoted `lab.local`, ran `bootstrap/rebuild.ps1`; users, groups, memberships, shares, GPOs checked against the export
  - [x] UPN suffix added, 42 employees moved to it
  - [x] Windows Update + reboot (3 updates, no reboot pending); AD services, SYSVOL and NETLOGON OK
  - [x] `dcdiag /q` clean (2026-12-28)
  - [x] Windows LAPS: schema extended, computer self-write and `G-IT` read set on `OU=Workstations`, `LAPS Policy` linked. Not tested yet: 0 computers in the OU
  - [x] Entra Connect (Employees + Groups OUs only), first synced sign-in as `anguyen` (2026-12-28): 42 users + 25 groups exported, 0 pending
    - [x] installer 2.6.92.0 copied to DC02 (Microsoft signature valid, SHA-256 matches)
    - [x] wizard over RDP; installed in staging mode first, export list reviewed (no privileged accounts), then staging turned off
  - [x] Tier 0 Isolation GPO linked to `OU=Workstations` (2026-12-28). Not tested: 0 computers in the OU
  - [x] lockout: 10 bad passwords, 10 minutes (2026-12-28). Tradeoff: someone can lock a user out on purpose, but it clears itself
  - [x] recreate the WordPress enterprise app, test SSO (2026-12-28): assignment required, `anguyen` signed in, unsigned forged SAML response rejected (`No Signature found`)
  - [x] on the new tenant: unassigned user refused with AADSTS50105 (2026-12-28, screenshot taken)
  - [ ] on the new tenant: disabled-user demo (on video)
  - [x] 300 synthetic employees added with `bootstrap/add-synthetic-users.ps1` (2026-12-28): created in AD, 8 departments, synced to Entra. 342 employees in total
  - [x] 20 synthetic interns (2026-12-28): `G-Interns` for everyone; read-only department share for Engineering, Sales, Marketing and Data Science; no share for IT, Security, Finance and HR. AD accounts expire after 2027-05-07
  - [ ] later: scheduled script that disables expired accounts. AD expiry doesn't sync to Entra, so an expired intern could still sign in to cloud apps
  - [x] Entra app roles set the WordPress role (2026-12-28): `G-Marketing` → Editor (39), `G-Interns` → Subscriber (20). Hook tests pass
  - [ ] real sign-ins: one Marketing employee lands as Editor, one intern as Subscriber
  - Known gap: Entra ID Free can't assign groups to apps, so re-run `entra/assign-app-roles.py` after group changes. The WordPress role updates at the next login, not right away
  - **Parked 2026-12-28** (my call, Phase 1 starts first): emergency WordPress admin login check, disabled-user demo, 3-minute video, README screenshots. Phase 0 isn't done until these exist.

- **Phase 1: Proxmox + Ansible (2026-12-29).** Runs on my own server, separate from the identity lab.
  - [x] jump VM with a default-deny firewall, and a private network behind it (made by hand)
  - [x] `proxmox/ansible/site.yml`: updates, firewall, SSH lockdown, Docker; second run `changed=0` on a hand-made VM
  - [x] `proxmox/terraform`: limited token, test VM created with `terraform apply`
  - [x] run the playbook on the Terraform VM, second run `changed=0`
  - [x] repeatable firewall test (`proxmox/tests/ports.sh`) and CI checks
  - [x] moved the Terraform permission from the VM to a pool, so it survives a destroy. The timed rebuild is the real proof
  - [ ] timed rebuild: destroy the test VM, then create and set it up again from code
  - [ ] make the Mac trust Proxmox's certificate, then remove `insecure = true`
  - [ ] put the jump VM, private network and template in code too
  - [ ] small k3s install with Ansible

## Up next (in order)

1. [x] **D0: secret scanning** _(done 2026-12-12)_**.** Run `gitleaks` as a pre-commit hook and in CI. The repo is public, so a leaked secret is permanent.
   - [x] learned the mechanism (keyword → regex → entropy → exit code); tested in a scratch repo
   - [x] decided: hook scans staged changes only (fast); CI scans full history (covers `--no-verify` and fresh clones)
   - [x] pre-commit hook (`.pre-commit-config.yaml`) and GitHub Action (`.github/workflows/gitleaks.yml`), both v8.30.1; first CI run green. Run `pre-commit install` in every fresh clone
2. [ ] **D1: one owner per object.** AD (later Ansible) owns workforce users; Terraform owns only cloud-native objects (Conditional Access policies, app registrations).
   - [x] delete the early `terraform/` draft, which created users in Entra and was never applied
   - [ ] write down the ownership rules
3. [x] **Create a personal Entra tenant** _(done 2026-10-28)_
4. [ ] **DC01 prep for sync:**
   - [ ] add the UPN suffix `<name>.onmicrosoft.com` to the forest
   - [x] set the lockout threshold and record the tradeoff
   - [ ] re-run `dcdiag /q`; the post-update reboot noise should be gone
5. [ ] **Phase 1:** Entra Connect Sync with password hash sync → first synced user signs in. Emergency-access accounts are still to be designed.
   - [x] Entra Connect Sync installed 2026-10-29, filtered to the Employees and Groups OUs; 42 employees given the tenant UPN suffix
   - [x] verify sync run (2026-11-12): AAD import/sync/export all `success`; lab.local Export = `completed-export-errors` (3 failures, see gotchas)
   - [ ] confirm Seamless SSO is off in the portal
   - [x] **test sign-in as a synced user** (2026-11-12): password reset in AD, synced, accepted by Microsoft sign-in, MFA registered. Sync works end to end.
   - [ ] decide: stop syncing protected accounts (Microsoft guidance) vs grant the ConsistencyGuid write via AdminSDHolder
   - [ ] enable AD Recycle Bin (wizard warning)
   - [ ] delete the orphaned app registration from the failed run
6. [x] **Phase 2a: SAML SSO to WordPress** (2026-11-16)
   - [ ] learn the flow: IdP (Entra) / SP (WordPress), SAMLRequest → signed assertion → ACS; watch it with SAML-tracer
   - [x] build WordPress from scratch on a new OpenStack VM in `openstack/` (Linux + nginx/Apache + PHP + MariaDB by hand first; automate later with Ansible)
   - [x] HTTPS on the site (SAML ACS should not be plain HTTP)
   - [x] Entra: custom Enterprise App (non-gallery), exchange Entity ID / ACS URL / signing cert with a WP SAML plugin
   - [x] built 2026-11-18: `lab-wp01` (`openstack/wp.tf`), LEMP by hand, self-signed HTTPS, WP SAML Auth, assignment required
   - [x] **fix "Signature validation failed"**: replace SHA-1 fingerprint with Entra's full Base64 cert (x509 Certificate Path)
   - [x] test SP-initiated sign-in with an assigned user (2026-12-04)
   - [x] unassigned synced user denied with AADSTS50105 (2026-12-15, screenshot taken)
   - [ ] disabled in AD → delta sync → SSO refused; note that an open WordPress session survives (sign in before disabling, and keep that window open)
   - [ ] README: sync scope and user count match reality, "Mistakes I made" table, screenshots, link to the 3-minute video
   - [ ] confirm the emergency WordPress admin login works without SSO
   - [ ] later: manage the enterprise app with Terraform (azuread provider)
7. [ ] **Phase 2–3:** start the **P2 trial only now** (30-day clock) → Conditional Access (report-only first) → PIM.

## Later

- D6: Ansible for DC01 + `identity/users.yml` (joiners, movers and leavers as PRs).
- D2–D5: remote state, GitHub Actions, OIDC, self-hosted runner (repo is public, so never run fork PRs on it).
- Phase 7: daily ticket queue (where tickets live is still undecided).

## Known gotchas

- Entra Connect Sync is only offered in the Entra admin center now. The old public download link gives 2.4.129.0, which is out of support. Check the version before installing (2.6.84.0 was recalled).
- The `LAPS Policy` GPO stores its settings under `Software\Microsoft\Policies\LAPS`, not the usual Group Policy path. Windows LAPS reads both, so look in both when checking it.
- `dcdiag` looks back 24 hours, so warnings from before a reboot still fail `DFSREvent`. Check the event times before chasing it.
- DC01 has no key pair, so Horizon can't retrieve its admin password. It was typed at the console on first boot; keep it in a password manager.
- Export errors to lab.local (3) come from synced protected accounts (`adminCount=1`). AdminSDHolder strips inherited ACEs, so the connector account can't write `ms-DS-ConsistencyGuid`. Errors live under `(Get-ADSyncRunStepResult -RunHistoryId ...).SyncErrors`; use `Format-List *` before guessing property names.
- A Connect Health email saying "Synchronization has stopped for at least 24 hours" can be stale. Check `Get-ADSyncScheduler` and `Get-ADSyncRunProfileResult -NumberRequested 6` first; if runs are recent and `success`, restart `AzureADConnectHealthAgent` only (seen 2026-12-14).
- Test sign-ins: reset the password in **AD**, not Entra, and clear "change at next logon"; PHS pushes in ~2 min.

- Entra Connect wizard: sign in with a **member** account of the target tenant, never a guest/MSA. A guest gets AADSTS700016 at Configure ("could not configure application-based authentication"); the token goes to the wrong tenant.
- A failed Entra Connect install can't be resumed ("resuming a scenario which was not completed"). Uninstall with supporting components, rename `C:\ProgramData\AADConnect`, reboot, reinstall.
- Re-check the Domain/OU filter on every wizard rerun; it reverted to whole-domain once.

- `bootstrap/rebuild.ps1` re-imports every GPO on each run and would overwrite later GPO edits. Don't re-run it casually.
- Windows Update refuses SSH sessions. Use RDP or `Invoke-WUJob`.
- Domain functional level is 2016 (`WinThreshold`), the maximum for Server 2022.
- gitleaks misses weak human passwords (`password=hunter2` is low entropy, so it isn't flagged). The real protection is `.gitignore` plus never putting secrets in tracked files.
- gitleaks prints secrets in plain text; always use `--redact` in CI logs.
- VMs created by hand in Horizon get the `default` security group, which blocks RDP. Create VMs in `openstack/main.tf` and attach `lab-dc-sg` (or a new group made in Terraform).
- The HackUCF guide says to put `clouds.yaml` in the project folder. Don't do that here (public repo); keep it in `~/.config/openstack/`.
- A personal Microsoft account that creates a tenant can't register Entra security info. Do admin work with native `@<tenant>.onmicrosoft.com` accounts.
