# Next steps

Living checklist for the lab. Updated at the end of every working session.
Full plan and reasoning: the Hybrid IAM playbook (kept outside this repo).

_Last updated: 2026-10-26_

## Where things stand

- **Phase 0 done.** DC01 runs Windows Server 2022 on HackUCF OpenStack (`openstack/`), reachable over NetBird by RDP and SSH. `lab.local` was restored with `bootstrap/rebuild.ps1` (52 users, 34 groups, 8 shares, 4 GPOs, password and audit policy). Windows LAPS works, and `G-IT` can read passwords on `OU=Workstations`.
- The old OptiPlex DC01 is retired from the lab. Make sure it no longer runs `lab.local`.
- There is no Entra tenant yet.

## Up next (in order)

1. [ ] **D0: secret scanning.** Run `gitleaks` as a pre-commit hook and in CI. The repo is public, so a leaked secret is permanent.
2. [ ] **D1: one owner per object.** Remove the `azuread_user` / `random_password` resources from `terraform/`. AD (later Ansible) owns workforce users; Terraform owns only cloud-native objects (break-glass, CA policies, app registrations). Write `docs/ownership.md`. This code was never applied, so nothing needs cleaning up in the cloud.
3. [ ] **Create the Entra tenant** with a *personal* Microsoft account, not UCF (UCF denied Entra access). Use Azure for Students or an Azure free account. This gives you `<name>.onmicrosoft.com` on Entra ID Free.
4. [ ] **DC01 prep for sync:**
   - [ ] add the UPN suffix `<name>.onmicrosoft.com` to the forest
   - [ ] set the lockout threshold (~10) and record the tradeoff in `DECISIONS.md`
   - [ ] re-run `dcdiag /q`; the post-update reboot noise should be gone
5. [ ] **Phase 1:** two cloud-only break-glass Global Admins, created by hand and stored offline → Entra Connect (or Cloud Sync) with PHS → first synced user signs in.
6. [ ] **Phase 2–3:** start the **P2 trial only now** (30-day clock) → Conditional Access (report-only first) → PIM.

## Later

- D6: Ansible for DC01 + `identity/users.yml` (joiners, movers and leavers as PRs).
- D2–D5: remote state, GitHub Actions, OIDC, self-hosted runner (repo is public, so never run fork PRs on it).
- Phase 7: daily ticket queue (where tickets live is still undecided).

## Known gotchas

- `bootstrap/rebuild.ps1` re-imports every GPO on each run and would overwrite later GPO edits. Don't re-run it casually.
- Windows Update refuses SSH sessions. Use RDP or `Invoke-WUJob`.
- Domain functional level is 2016 (`WinThreshold`), the maximum for Server 2022.
