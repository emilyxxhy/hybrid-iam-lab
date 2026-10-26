# hybrid-iam-lab

Hybrid identity lab: on-prem AD (`lab.local`, DC01 on HackUCF OpenStack) → Microsoft Entra ID, built the DevOps way (Terraform, Ansible, CI). The owner is heading toward DevOps + identity, with Entra first.

## "lab" keyword

When the user's message is (or starts with) **`lab`**:
1. Read `NEXT_STEPS.md` and the project memory, then say in 2–3 lines where we left off and what the next unchecked step is.
2. Work on that step (or whatever they ask).
3. **Before finishing the turn**, save progress:
   - update `NEXT_STEPS.md`: tick finished items, add new findings or gotchas, bump `_Last updated_`
   - update the project memory file for lab state with anything that isn't derivable from the repo (decisions made, blockers, what the user is waiting on)
   - mention that progress was saved; commit only if the user asks

## Environment notes

- DC01 `198.18.6.113` is reachable only over NetBird. Claude has no SSH key on it, so ask the user to run commands and paste the output.
- The repo is **public**. Never commit secrets, tfvars, state, or `clouds.yaml`.
- Terraform roots: `openstack/` (applied) and `terraform/` (Entra, never applied; must be cut down to cloud-native objects before sync, see NEXT_STEPS D1).
- `terraform apply` is blocked for Claude in auto mode; the user runs it.
- Explain every decision with the strongest counterargument. The user wants to own their choices.
