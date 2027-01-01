# Learning index

`TODO(you)` = write it yourself. `LEARN` = generated, but know it well enough
to explain. Find them all with:

```bash
grep -rn --exclude-dir=.venv -E "TODO\(you\)|LEARN \[" .
```

## Open TODO(you)

| Tag | Where | What |
|---|---|---|
| — | — | None open (next phase prepares after PR #18 merges) |

## LEARN

| Tag | Where | What |
|---|---|---|
| SEC | `.github/workflows/ci.yml` | Least-privilege `permissions`, SHA-pinned actions |
| CI | `.github/workflows/ci.yml` | Parallel jobs, per-step working-directory |
| SEC | `.github/rulesets/main.jq` | Empty bypass list, required checks |
| SEC | `scripts/check_private.py` | Secret scanning vs a personal denylist |
| CI | `.pre-commit-config.yaml` | Same checks locally and in CI |
| SEC | `scripts/copy-verify.sh` | Prove the drive is mounted; rsync's exit code isn't proof |
| SEC | `scripts/bind-mounts.sh` | Bind mounts vs volumes, and which one vzdump skips |
| TF | `terraform/bootstrap/versions.tf` | The dependency lock file |
| TF | `terraform/bootstrap/backend.tf` | Bootstrap order, partial configuration, state lock |
| TF SEC | `terraform/bootstrap/main.tf` | `prevent_destroy`, plain-text secrets in state |
| TF | `terraform/bootstrap/tests/state_bucket.tftest.hcl` | Testing with a mocked provider |
| SEC | `terraform/proxmox/create-token.sh` | Proxmox ACLs, why the token can't delete images |
| TF | `terraform/proxmox/main.tf` | Pinned images, thin disks, cloud-init, `prevent_destroy` |
| SEC | `terraform/proxmox/versions.tf` | Token in an environment variable, `insecure` TLS |
| SEC | `terraform/proxmox/grant-import-acl.sh` | Per-container `PVEAuditor` ACL vs `/pool/terraform` `PVEVMAdmin` |
| SEC | `terraform/proxmox/setup-virtiofs.sh` | Root-owned directory mappings (`Mapping.Modify` off Terraform), mountpoint pre-check, `PVEMappingUser` |
| TF SEC | `terraform/proxmox/imports.tf` | Declarative `import` with `for_each`, `prevent_destroy`, narrow `ignore_changes` |
| TF | `terraform/proxmox/tests/import.tftest.hcl` | Offline mocked `terraform test` for `for_each` LXC imports |
| K8S SEC | `ansible/k3s.yml` | Idempotent tasks, pinned install script, secrets encryption, admin kubeconfig |
| SEC | `ansible/virtiofs.yml` | Idempotent `/etc/fstab` `blockinfile`, `systemd` reload, `findmnt --mountpoint`, `ro` remount guard |
| GITOPS SEC | `clusters/homelab/` | Flux Kustomization ordering (`dependsOn`, `wait`), SOPS decryption, `postBuild.substituteFrom` |
| K8S | `infrastructure/controllers/` | Flux `HelmRepository` + `HelmRelease` for MetalLB, cert-manager, Traefik |
| K8S SEC | `infrastructure/configs/` | MetalLB `IPAddressPool`/`L2Advertisement`, cert-manager `ClusterIssuer`, Traefik `Gateway`, `local-path-retain` StorageClass |
| K8S | `apps/whoami/httproute.yaml` | Cross-namespace `HTTPRoute` attaching to a shared `Gateway` |
| K8S | `apps/ntfy/` | Hand-written ConfigMap, PVC, Deployment probes/resources, Service, HTTPRoute |
| PY | `digest/src/digest/` | `FeedItem` dataclass, `feedparser` RSS/Atom normalization + encoding/base URI, `httpx.Client` timeouts/redirects, SQLite `PRIMARY KEY` schema |
| PY | `digest/tests/` | Fixture RSS/Atom feeds, `httpx.MockTransport` without network, `tmp_path` SQLite tests |

## Done

| Tag | What | Journal |
|---|---|---|
| PY SEC | Tests for check_private (phase 01) | 2026-11-26 |
| CI | Harness CI job, `uv sync --locked` (phase 02) | 2026-11-26 |
| CI SEC | Ruleset for main, leak PR blocked (phase 03) | 2026-11-26 |
| ARCH K8S | ADR-0001, Kubernetes on a single node (phase 04) | 2026-11-27 |
| SEC | Cold copy of bind-mounted data, verified with diff (phase 05) | 2026-12-23 |
| SEC | Bind mount map and restore runbook (phase 06, restore not run yet) | 2026-12-23 |
| TF | S3 state bucket, state lock, drift, ADR-0002 (phase 07) | 2026-12-25 |
| TF K8S SEC | k3s VM from code, Proxmox token, Ansible k3s, VM replace (phase 08) | 2026-12-26 |
| GITOPS K8S SEC | Flux, SOPS/age, MetalLB, Traefik Gateway, cert-manager, ADRs 0003–0006 (phase 11–12) | 2026-12-29 |
| K8S | ntfy by hand (Retain PVC, Recreate, probes, strict HTTPS, phone push) (phase 13) | 2026-12-29 |
| PY | Digest: fetch feeds, URL canonicalization, SQLite dedupe (phase 14) | 2026-12-30 |
| TF SEC | Import two legacy LXCs read-only (`PVEAuditor`, `import` blocks, drift check) (phase 18) | 2026-12-31 |
| TF SEC | virtiofs host mounts read-only, directory mappings, ADR-0007 (phase 19) | 2027-01-01 |
