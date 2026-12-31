# 18: Import two LXCs, read the drift

- Plan phase: 2 (Terraform + k3s + Flux)
- Tags: TF SEC

## Goal

Bring two existing legacy LXC containers under read-only Terraform visibility
using declarative `import` blocks, read and reconcile the initial `terraform
plan` diff until `plan` reports zero changes, and verify how Terraform detects
drift without ever touching or risking the running containers.

## Context

- `terraform/proxmox/` already manages VM 120 (`k3s`, `prevent_destroy = true`)
  and the Debian cloud image, using S3 remote state (`terraform/proxmox.tfstate`)
  and the `bpg/proxmox` provider (`~> 0.127.0`).
- The Proxmox token `terraform@pve!provider` lives in the macOS keychain
  (`homelab-pve-token`). Today it has `PVEVMAdmin` only on `/pool/terraform`,
  so it cannot see or touch any of the 11 legacy LXC containers.
- Pick two simple legacy containers **without bind mounts** (check `pct list`
  and `pct config <id>` on the Proxmox host) so you aren't fighting bind-mount
  syntax during your first import.
- Real container IDs, hostnames, and LAN IPs never go in git — they live only
  in the gitignored `terraform/proxmox/terraform.tfvars`.

## For the tutor

Start with a short overview before the Warm-up and blanks: explain declarative
`import` blocks with `for_each` (Terraform 1.7+) vs the old imperative
`terraform import` CLI command, how Terraform's 3-way diff works (HCL config
vs S3 state vs live Proxmox API), what `~` (in-place update) vs `-/+` (forced
replacement) means in a plan, and why combining `prevent_destroy = true` with
a read-only `PVEAuditor` ACL gives defense in depth.

There are 3 blanks across 2 files (`grant-import-acl.sh` and `imports.tf`).
Never edit the blanks yourself, and never run commands on the Proxmox host or
`terraform apply`. Guide the user through one blank at a time, then walk
through the Runbook.

- If `terraform plan` fails with HTTP 403 on `/vms/<id>`, verify `grant-import-acl.sh`
  ran with the right container IDs and role (`pveum acl list`).
- If `terraform plan` shows unexpected drift on an attribute the user didn't
  set (such as `tags`, `description`, `features`, `firewall`, `dns`, or `swap`),
  help the user read the diff against `pct config <id>` and add the matching
  field in `terraform.tfvars` rather than expanding `ignore_changes` blindly.
  (If an existing container has `startup` order/delay set, note it and explain
  why reading the diff caught it.)
- Note a `bpg/proxmox` `0.127.0` import quirk: the provider's importer sets `id`
  and `node_name` but does not backfill `vm_id`, so the initial import plan may
  show a state-only `+ vm_id = <id>` (`2 to import, 0 to add, 2 to change, 0 to
  destroy`). That sends no `PUT /config` call to Proxmox; only the state gets
  `vm_id`, and the next `plan` prints `No changes`. Any *other* diff must be
  fixed in `terraform.tfvars` before applying.

## Files

- `terraform/proxmox/grant-import-acl.sh`: 1 blank — least-privilege Proxmox
  role for `terraform@pve` on `/vms/<id>` (`[SEC]`).
- `terraform/proxmox/imports.tf`: 2 blanks — `bpg/proxmox` container import ID
  in the declarative `import` block (`[TF]`) and narrow `lifecycle.ignore_changes`
  list (`[TF]`).
- `terraform/proxmox/variables.tf`, `terraform/proxmox/terraform.example.tfvars`,
  `terraform/proxmox/tests/import.tftest.hcl`: written for you.

## Concepts

- **Declarative `import` blocks (`for_each`):** Unlike the legacy `terraform
  import` CLI command (which mutates state immediately with no preview),
  `import` blocks live in `.tf` files, get reviewed in PRs, and show up during
  `terraform plan` (`2 to import, 0 to add, 0 to change, 0 to destroy`) before
  state is touched.
- **Provider import IDs:** Proxmox clusters can have multiple nodes, so
  `bpg/proxmox` identifies an LXC container as `<node_name>/<vm_id>` (for
  example `pve/201`), not by bare VMID.
- **Drift & 3-way comparison:** On every `plan`, Terraform refreshes state from
  the live Proxmox API and compares live reality against your `.tf`/`.tfvars`
  config. `~` means an in-place API update; `-/+` means destroy-and-recreate
  (forced replacement, such as changing `unprivileged` or `vm_id`).
- **Narrow `ignore_changes`:** Proxmox does not keep `operating_system.template_file_id`
  after a container is created. Ignoring nothing produces false `-/+` plans;
  ignoring `all` blinds Terraform to real drift. Ignoring only unmodeled
  create-time attributes keeps CPU, RAM, disk, network, features, and boot
  flags actively checked.
- **Defense in depth (`PVEAuditor` + `prevent_destroy`):** `prevent_destroy =
  true` makes Terraform refuse destructive plans locally, while binding
  `PVEAuditor` (`VM.Audit`, read-only) on `/vms/<id>` instead of adding legacy
  containers to `/pool/terraform` makes the Proxmox API itself reject any
  accidental write or delete with HTTP 403.
- **`override_resource` in `terraform test`:** Terraform refuses `import`
  blocks against a bare `mock_provider`; `override_resource` in
  `tests/import.tftest.hcl` supplies mock target state so offline tests still
  validate the resource config.

## Warm-up (from phases 08 and 13–14)

- If VM 120's disk is lost, what comes back from Terraform + Ansible + Flux,
  and what is lost once apps store data in it?
- In Kubernetes, which setting reserves capacity for the scheduler vs triggers
  an OOMKill (`resources.requests` or `resources.limits`)? And in `digest/`,
  why do we dedupe on canonical URL instead of `<guid>`?

## Runbook

Data safety rules that apply:

- **Read every `plan` carefully before typing `yes`.** The import `apply` must
  show **zero real config changes and zero destroys** (`2 to import, 0 to add,
  0 to change, 0 to destroy` — or at most a state-only `+ vm_id = <id>` on each
  container due to `bpg/proxmox` `0.127.0` not backfilling `vm_id` on import).
  If `plan` proposes changing any real container setting, replacing a container
  (`-/+`), or touching VM 120, **stop** and fix `terraform.tfvars` first.
- Never add legacy containers to `/pool/terraform`, and never remove
  `prevent_destroy = true`.

1. Fill the 3 blanks in `terraform/proxmox/grant-import-acl.sh` and
   `terraform/proxmox/imports.tf` until the offline Check below passes.
2. Inspect your existing containers on the Proxmox host and pick two simple
   ones **without bind mounts** (`mp0`, `mp1`, ...):

   ```sh
   ssh <proxmox-host> 'pct list'
   ssh <proxmox-host> 'pct config <ct-id-1>'
   ssh <proxmox-host> 'pct config <ct-id-2>'
   ```

3. Grant read-only import permissions on only those two containers (replace
   `<ct-id-1>` and `<ct-id-2>` with your chosen IDs):

   ```sh
   ssh <proxmox-host> 'bash -s -- <ct-id-1> <ct-id-2>' \
     <terraform/proxmox/grant-import-acl.sh
   ssh <proxmox-host> 'pveum acl list | grep terraform@pve'
   ```

   Confirm `/vms/<ct-id-1>` and `/vms/<ct-id-2>` show your chosen read-only
   role and neither container is in `/pool/terraform`.
4. Add a `legacy_containers = { ... }` map to your gitignored
   `terraform/proxmox/terraform.tfvars` (use `terraform.example.tfvars` as the
   template and copy the real values from `pct config <id>`). Do **not** commit
   `terraform.tfvars`.
5. Preview the import and reconcile any drift:

   ```sh
   aws login
   export PROXMOX_VE_API_TOKEN="$(security find-generic-password \
     -s homelab-pve-token -w)"
   cd terraform/proxmox
   terraform init -backend-config=../backend.local.hcl
   terraform plan
   ```

   Read every line of the plan! Any `~` or `-/+` diff means your
   `terraform.tfvars` disagrees with the live container (for example `swap_mb`,
   `unprivileged`, `start_on_boot`, `features`, `description`, `tags`, or
   `firewall`). Update `terraform.tfvars` until `terraform plan` reports zero
   real attribute changes and zero destroys:

   ```text
   Plan: 2 to import, 0 to add, 0 to change, 0 to destroy.
   ```

   (`bpg/proxmox` `0.127.0` does not populate `vm_id` during import, so the
   initial plan may show `2 to change` where the **only** line under each
   container is `+ vm_id = <id>`. That writes `vm_id` to state without sending
   a `PUT /config` call to Proxmox; any other diff must be reconciled first.)

6. Import both containers into S3 state:

   ```sh
   terraform apply
   terraform state list
   ```

   Verify both `proxmox_virtual_environment_container.legacy["..."]` entries
   appear in `terraform state list`. Zero write API calls were sent to Proxmox.
7. Run a clean post-import check and a deliberate drift check:

   ```sh
   terraform plan   # must say: No changes. Your infrastructure matches the configuration.
   ```

   Now deliberately bump `memory_mb` on one container in `terraform.tfvars`
   (do **not** apply!) and run `terraform plan` again to see Terraform flag the
   in-place `~` drift (and note what would happen if you ran `apply` with
   `PVEAuditor`). Revert `memory_mb` in `terraform.tfvars` and run
   `terraform plan` one last time to confirm **`No changes`**.
8. Confirm `terraform.tfvars` is not in `git status`, commit on branch
   `import-lxcs`, open a PR so the tutor can write its description, and hand off
   to `/next-phase` for code review before merging into `main`.

## Check

```sh
# from the repo root; needs no server
bash -n terraform/proxmox/grant-import-acl.sh
cd terraform/proxmox
terraform validate && terraform fmt -check -recursive .. && terraform test
cd ../..
# no output:
grep -rnF --include='*.tf' --include='*.sh' \
  -e '= ...' -e '=...' terraform/proxmox
```

## Questions to answer

- Why did we grant `PVEAuditor` on `/vms/<id>` instead of moving the two legacy
  containers into `/pool/terraform` (which already has `PVEVMAdmin`)? What
  happens if someone still runs `terraform apply` on a drifted config?
- What is the difference between `~` and `-/+` in a `terraform plan` diff?
  Name one attribute on `proxmox_virtual_environment_container` that causes
  each.
- Why do we put `operating_system` in `ignore_changes`, and what goes wrong if
  you set `ignore_changes = all` instead?
- Once the `import` blocks have been applied and both containers are in S3
  state, what happens on the next `terraform plan` if you leave the `import`
  blocks in `imports.tf` vs remove them?

## Done when

All 3 blanks are filled, the offline Check passes, both containers appear in
`terraform state list`, you observed a deliberate drift diff in `plan` and
reverted it so `terraform plan` prints `No changes`, the questions above are
answered, and the PR on branch `import-lxcs` is opened with its description
written (ready for `/next-phase` review and merge into `main`).
