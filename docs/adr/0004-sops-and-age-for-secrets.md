# 0004: SOPS and age for secrets

- Status: accepted
- Date: 2026-12-26

## Context

The repository is public, so plaintext secrets (tokens, passwords) and private
topology (LAN IP ranges, internal hostnames) cannot be committed. Flux still
needs those values inside the cluster to configure services.

Constraints: one maintainer, no extra stateful vault service to operate or back
up, native integration with Flux.

## Decision

Encrypt secret and private-variable manifests in git with SOPS using an `age`
keypair. Store the `age` private key only on the Mac (backed up offline) and in
a single `sops-age` Kubernetes Secret in `flux-system`.

## Alternatives considered

| Option | Why not |
|---|---|
| Sealed Secrets | Tied to a cluster-generated keypair; harder to edit secrets offline or migrate cleanly on rebuild |
| HashiCorp Vault / OpenBao | Another stateful service to unseal, back up, and monitor on a single node |
| External Secrets Operator + cloud secret manager | Adds ongoing cloud dependency and cost for a homelab |

## Consequences

- Encrypted `*.sops.yaml` files live safely in the public repo alongside the
  manifests that use them, with only `data`/`stringData` encrypted so diffs
  stay readable.
- Flux decrypts them in-cluster and injects private topology values into plain
  manifests via `postBuild.substituteFrom`.
- Losing the `age` private key makes encrypted files unrecoverable; the key
  must be backed up outside the cluster.
