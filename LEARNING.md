# Learning index

`TODO(you)` = write it yourself. `LEARN` = generated, but know it well enough
to explain. Find them all with:

```bash
grep -rn --exclude-dir=.venv -E "TODO\(you\)|LEARN \[" .
```

## Open TODO(you)

| Tag | Where | What |
|---|---|---|
| TF | `terraform/bootstrap/versions.tf` | Which provider releases to allow (phase 07) |
| TF | `terraform/bootstrap/backend.tf` | Where this stack's state lives (phase 07) |
| TF | `terraform/bootstrap/main.tf` | Which bucket versioning applies to; how long to keep old state: 2 blanks (phase 07) |
| TF | `docs/adr/0002-terraform-state-in-s3.md` | Decision and one alternative: 2 blanks (phase 07) |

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

## Done

| Tag | What | Journal |
|---|---|---|
| PY SEC | Tests for check_private (phase 01) | 2026-11-26 |
| CI | Harness CI job, `uv sync --locked` (phase 02) | 2026-11-26 |
| CI SEC | Ruleset for main, leak PR blocked (phase 03) | 2026-11-26 |
| ARCH K8S | ADR-0001, Kubernetes on a single node (phase 04) | 2026-11-27 |
| SEC | Cold copy of bind-mounted data, verified with diff (phase 05) | 2026-12-23 |
| SEC | Bind mount map and restore runbook (phase 06, restore not run yet) | 2026-12-23 |
