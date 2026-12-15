# Next steps

Living checklist for the lab. Updated at the end of every working session.
Full plan and reasoning: the Hybrid IAM playbook (kept outside this repo).

_Last updated: 2026-12-14_

## Where things stand

- **Phase 0 done.** DC01 runs Windows Server 2022 on HackUCF OpenStack (`openstack/`), reachable over NetBird by RDP and SSH. `lab.local` was restored with `bootstrap/rebuild.ps1` (52 users, 34 groups, 8 shares, 4 GPOs, password and audit policy). Windows LAPS works, and `G-IT` can read passwords on `OU=Workstations`.
- The old OptiPlex DC01 is retired from the lab. Make sure it no longer runs `lab.local`.
- **Entra ID is connected.** Entra Connect Sync runs against a tenant provided by a mentor, with password hash sync. A separate personal tenant also exists and has no sync.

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
   - [ ] set the lockout threshold and record the tradeoff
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
   - [ ] capture proof that an unassigned user is denied (AADSTS50105)
   - [ ] later: manage the enterprise app with Terraform (azuread provider)
7. [ ] **Phase 2–3:** start the **P2 trial only now** (30-day clock) → Conditional Access (report-only first) → PIM.

## Later

- D6: Ansible for DC01 + `identity/users.yml` (joiners, movers and leavers as PRs).
- D2–D5: remote state, GitHub Actions, OIDC, self-hosted runner (repo is public, so never run fork PRs on it).
- Phase 7: daily ticket queue (where tickets live is still undecided).

## Known gotchas

- Export errors to lab.local (3) come from synced protected accounts (`adminCount=1`). AdminSDHolder strips inherited ACEs, so the connector account can't write `ms-DS-ConsistencyGuid`. Errors live under `(Get-ADSyncRunStepResult -RunHistoryId ...).SyncErrors`; use `Format-List *` before guessing property names.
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
