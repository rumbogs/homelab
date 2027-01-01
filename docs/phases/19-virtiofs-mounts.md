# 19: virtiofs mounts, read-only + ADR-0007

- Plan phase: 2 (Terraform + k3s + Flux)
- Tags: TF SEC

## Goal

Expose the three host data folders (`hdd-data`, `usb-hdd`, `usb-music`) into
the k3s VM (`VM 120`) using Proxmox directory mappings and `virtiofs`, mount
them **read-only** inside the VM with an idempotent Ansible playbook, prove
the VM can read host files and cannot write to them, and record the decision
in ADR-0007.

## Context

- `VM 120` (`k3s`) runs Debian 13 (`generic` kernel, supports `virtiofs` out
  of the box) on Proxmox VE 9.2 (`node = pve`), managed by `terraform/proxmox/`
  with `prevent_destroy = true` and `bpg/proxmox` `~> 0.127.0`.
- `terraform@pve!provider` (in macOS keychain `homelab-pve-token`) has
  `PVEVMAdmin` on `/pool/terraform`, which already covers `VM.Config.Disk`,
  but it has **no** `/mapping/dir/*` permissions yet.
- The three host data mounts live under `/mnt/pve/{hdd-data,usb-hdd,usb-music}`
  on the Proxmox host. Legacy LXCs (including Immich, Nextcloud, Jellyfin,
  Navidrome) are still running and actively writing to them.
- `usb-music` (`sdb2`) was repaired and mounted previously, but its boot mount
  is untested — always verify all three host directories are mounted before
  creating directory mappings.
- Ansible runs from the Mac via `uvx --from ansible-core==2.22.1` using
  gitignored `ansible/inventory.local.yml`.

## For the tutor

Start with a short overview before the Warm-up and blanks: explain what
`virtiofs` + `virtiofsd` do (FUSE over virtio shared memory vs NFS/SMB vs raw
disk passthrough), how Proxmox splits directory mappings (host path defined by
root) from VM attachment (`Mapping.Use` on `/mapping/dir/<id>`), why
`virtiofsd` cache modes matter while legacy LXCs still write, and how guest
`ro` differs from LXC host-enforced `ro=1`.

There are 5 blanks across 4 files (`setup-virtiofs.sh`, `main.tf`,
`virtiofs.yml`, and `0007-virtiofs-host-mounts.md`). Never edit the blanks
yourself, never run commands on the Proxmox host or VM, and never run
`terraform apply` or `ansible-playbook`. Guide one blank at a time, then walk
through the Runbook.

- `virtiofsd` is a separate Debian/Proxmox package on PVE 9; step 2 checks
  and installs it on the host before `setup-virtiofs.sh` runs.
- Adding `virtiofs` blocks to running VM 120 requires a QEMU cold-cycle
  (`bpg/proxmox`'s `reboot_after_update` defaults to `true`, so `terraform
  apply` will reboot VM 120 automatically — k3s and ntfy recover within a
  minute; if `qm pending 120` still shows `new virtiofs*` entries, have
  the user run `qm reboot 120` on the Proxmox host).
- For `docs/adr/0007-virtiofs-host-mounts.md`, critique the user's two prose
  blanks for clarity and technical accuracy, never write them yourself.
  Remind the user to flip `- Status: proposed` to `accepted` when finished.

## Files

- `terraform/proxmox/setup-virtiofs.sh`: 1 blank — least-privilege built-in
  Proxmox role for `terraform@pve` on `/mapping/dir/<id>` (`[SEC]`).
- `terraform/proxmox/main.tf`: 1 blank — `virtiofs` `cache` policy while
  legacy LXCs still modify the same host directories (`[TF]`).
- `ansible/virtiofs.yml`: 1 blank — guest `/etc/fstab` mount options
  enforcing read-only + safe boot (`[SEC]`).
- `docs/adr/0007-virtiofs-host-mounts.md`: 2 blanks — Decision (`[ARCH]`)
  and guest-vs-host read-only trust boundary in Consequences (`[SEC]`).
- `terraform/proxmox/variables.tf`, `terraform/proxmox/tests/vm.tftest.hcl`:
  written for you.

## Concepts

- **virtiofs & `virtiofsd`:** Shares host directories into a KVM guest over a
  virtio PCI device backed by shared memory (`memory-backend-memfd`), without
  copying data into the VM disk or running a network file server. Each share
  runs its own `virtiofsd` process on the Proxmox host alongside QEMU.
- **Directory mappings + least privilege (`Mapping.Use` vs `Mapping.Modify`):**
  Proxmox separates *defining* which host path a mapping points to
  (`Mapping.Modify`, `/cluster/mapping/dir`) from *attaching* an existing
  mapping to a VM (`Mapping.Use` on `/mapping/dir/<id>`). Creating the 3
  mappings as root and granting `terraform@pve` only `PVEMappingUser` means a
  leaked Terraform token can never expose `/` or `/etc/pve/priv` to the VM.
- **`virtiofsd` cache policies:** `always` and `metadata` require exclusive VM
  access (no host processes writing to the folder). `auto` uses a ~1s
  metadata cache. `never` disables guest caching so every read goes directly
  to `virtiofsd` — required while legacy LXCs still write concurrently.
- **POSIX ACLs & UID pass-through:** `expose_acl = true` (which implies
  `expose_xattr = true`) passes host ACLs into the guest. Unlike unprivileged
  LXC containers (which shift UIDs by `100000` and map host-owned files to
  `nobody`), virtiofs shows raw host UIDs/GIDs directly inside the VM.
- **Guest `ro` vs host `ro=1` trust boundary:** Proxmox's `virtiofs` config
  has no host-side read-only switch. Mounting with `ro` in the VM's
  `/etc/fstab` (and `readOnly: true` in Kubernetes pods) stops accidental
  writes and unprivileged pods, though root inside the VM could remount `rw`.
- **`nofail` trade-off:** Lets the VM boot and run k3s even if a virtiofs
  share device is absent, though it does **not** detect a missing USB drive on
  the Proxmox host (`virtiofsd` still exports the empty `/mnt/pve/<tag>` stub
  dir and the guest mount succeeds) — which is why phase 25/28 alerts on the
  **host** `/mnt/pve/*` mountpoints directly.

## Warm-up (from phases 06 and 18)

- From phase 06: if a USB disk fails to mount on the host (`nofail`) and a
  process writes to its mountpoint folder, where do the bytes go? And why did
  an unprivileged LXC container see host-root-owned files as `nobody` before
  `setfacl`?
- From phase 18: what happens if someone runs `terraform apply` on a drifted
  imported LXC under `PVEAuditor`, why is `operating_system` in
  `ignore_changes`, and in `~ swap = 256 -> 512`, which side is live Proxmox
  vs `terraform.tfvars`?

## Runbook

Data safety rules that apply:

- **Copy, never move; new mounts start read-only** (rules 1–2). Every share
  in this phase is mounted `ro` inside VM 120; nothing writes to host data.
- **Never expose an unmounted directory:** verify all three `/mnt/pve/*`
  paths are real mountpoints on the Proxmox host before creating mappings.
- **Read every `terraform plan` for `destroy` before typing `yes`** (rule 4).
  `plan` must show **0 to add, 1 to change (VM 120 adding `virtiofs`), 0 to
  destroy** — never touching the imported legacy LXCs.

1. Fill all 5 blanks (3 code/config blanks + 2 ADR blanks; set ADR-0007
   `Status: accepted`) until the offline Check below passes.
2. On the Proxmox host, verify all three host disks are mounted and install
   `virtiofsd` if missing:

   ```sh
   ssh <proxmox-host> 'for d in hdd-data usb-hdd usb-music; do findmnt --mountpoint "/mnt/pve/$d" || echo "NOT MOUNTED: /mnt/pve/$d"; done'
   ssh <proxmox-host> 'dpkg-query -W -f "\${Status}\n" virtiofsd 2>/dev/null | grep -q "install ok installed" || (apt-get update && apt-get install -y virtiofsd)'
   ```

   If `usb-music` (or any of the three) is not mounted, stop and mount it on
   the host first — do not expose an unmounted folder on `pve-root`.
3. Create the three directory mappings and grant `terraform@pve` least-privilege
   access:

   ```sh
   ssh <proxmox-host> 'bash -s' <terraform/proxmox/setup-virtiofs.sh
   ssh <proxmox-host> 'pvesh get /cluster/mapping/dir && pveum acl list | grep /mapping/dir'
   ```

   Confirm `hdd-data`, `usb-hdd`, and `usb-music` all exist and `terraform@pve`
   has only your chosen read/use role on those three `/mapping/dir/<id>` paths.
4. Preview and apply the Terraform change to attach `virtiofs0..2` to VM 120:

   ```sh
   aws login
   export PROXMOX_VE_API_TOKEN="$(security find-generic-password \
     -s homelab-pve-token -w)"
   cd terraform/proxmox
   terraform init -backend-config=../backend.local.hcl
   terraform plan
   ```

   Read the plan carefully: **0 to add, 1 to change, 0 to destroy** (only
   `proxmox_virtual_environment_vm.k3s` adding the 3 `virtiofs` blocks). Then:

   ```sh
   terraform apply
   ```

   Note: `bpg/proxmox` reboots VM 120 to activate the new virtiofs PCI
   devices (k3s and ntfy recover automatically). Verify the devices are live
   (no pending changes) and k3s is back:

   ```sh
   ssh <proxmox-host> 'qm pending 120 | grep virtiofs'   # expect cur virtiofs0..2 (no new lines; if new appears, run: qm reboot 120)
   KUBECONFIG=~/.kube/homelab.yaml kubectl get nodes
   ```

5. Mount the three shares read-only inside VM 120 with Ansible, and prove
   idempotency:

   ```sh
   cd ../../ansible
   uvx --from ansible-core==2.22.1 ansible-playbook virtiofs.yml
   uvx --from ansible-core==2.22.1 ansible-playbook virtiofs.yml
   ```

   The second run must report `changed=0`.
6. Prove the VM can read host directories and **cannot** write to any of them:

   ```sh
   ssh debian@<vm-ip> 'findmnt -t virtiofs'
   ssh debian@<vm-ip> 'ls /mnt/host/hdd-data /mnt/host/usb-hdd /mnt/host/usb-music'
   ssh debian@<vm-ip> 'for d in hdd-data usb-hdd usb-music; do sudo touch "/mnt/host/$d/.ro-test" 2>&1 || true; done'
   ```

   Every `touch` must fail with `Read-only file system`, and `findmnt -t
   virtiofs` must show `ro` on all three mounts.
7. Run a final `terraform plan` in `terraform/proxmox` to confirm **`No
   changes`**, check `git status` (no private files), commit on branch
   `virtiofs-mounts`, open a PR so the tutor can write its description, and
   hand off to `/next-phase` for review and merge into `main`.

## Check

```sh
# from the repo root; needs no server
bash -n terraform/proxmox/setup-virtiofs.sh
cd terraform/proxmox
terraform validate && terraform fmt -check -recursive .. && terraform test
cd ../../ansible
uvx --from ansible-core==2.22.1 ansible-playbook \
  -i inventory.example.yml --syntax-check virtiofs.yml
cd ..
# no output:
grep -rnF --include='*.tf' --include='*.sh' --include='virtiofs.yml' \
  -e '= ...' -e '=...' -e ': ...' terraform/proxmox ansible
grep -nE '^[[:space:]]*\.\.\.[[:space:]]*$' docs/adr/0007-virtiofs-host-mounts.md
grep -q 'Status: accepted' docs/adr/0007-virtiofs-host-mounts.md
```

## Questions to answer

- Why did we create the directory mappings as root on Proxmox and grant
  `terraform@pve` `PVEMappingUser` (`Mapping.Use`) instead of managing
  `proxmox_hardware_mapping_dir` in Terraform with `Mapping.Modify`? What is
  the worst case if the Terraform token leaks under each design?
- Why did we pick `cache = "never"` instead of `"always"` or `"metadata"`
  right now, and when in the plan can we safely reconsider that choice?
- Compare read-only enforcement on an LXC bind mount (`ro=1`) vs a virtiofs
  share (`ro` in VM `/etc/fstab`). Which layer enforces each, and what stops
  an unprivileged Kubernetes pod vs root inside VM 120 from writing?
- How does virtiofs handle file UIDs/GIDs compared to an unprivileged LXC
  container, and why does that matter when Navidrome, Immich, and Nextcloud
  move into Kubernetes?

## Done when

All 5 blanks are filled, ADR-0007 is `accepted`, the offline Check passes,
`terraform plan` says `No changes`, the second `ansible-playbook virtiofs.yml`
run reports `changed=0`, the VM reads all three `/mnt/host/*` shares and
`sudo touch` fails with `Read-only file system` on all three, the questions
above are answered, and the PR on branch `virtiofs-mounts` is opened with its
description written.
