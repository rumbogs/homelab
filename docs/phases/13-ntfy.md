# 13: ntfy by hand (no Helm)

- Plan phase: 2a (ntfy and the reading digest)
- Tags: K8S

## Goal

Deploy `ntfy` to the cluster using hand-written Kubernetes manifests (no Helm),
backed by a `Retain` PersistentVolumeClaim, exposed over strict HTTPS through
the Traefik Gateway, and verify both phone push delivery and pod self-healing.

## Context

- Flux, SOPS/age, MetalLB, cert-manager, and Traefik Gateway are running on
  VM 120 (`k3s`). `kubectl` reaches the cluster via `KUBECONFIG=~/.kube/homelab.yaml`.
- Two small cleanups are already included on this branch (`ntfy`):
  1. Removed the duplicate `clusters/homelab/gateway-api-crds.yaml` Flux
     Kustomization so k3s's bundled `gateway-api-crd` chart owns those CRDs
     exclusively (safe to remove because `prune: false` was set on it).
  2. Added `lifecycle { prevent_destroy = true }` to VM 120 in
     `terraform/proxmox/main.tf` because `ntfy` is the first stateful workload
     storing data on the VM disk.
- In phase 11, a single-label `INTERNAL_DOMAIN` caused strict `curl` (without
  `-k`) to reject `DNS:*.<tld>` per RFC 6125. Runbook step 1 switches
  `INTERNAL_DOMAIN` in `cluster-vars.sops.yaml` to a two-label internal domain
  (for example `home.internal`) so both `curl` and the mobile ntfy app trust
  HTTPS without skipping verification.
- `ntfy` stays LAN/WireGuard-only (not exposed to the public internet). Its
  `upstream-base-url: https://ntfy.sh` sends only an anonymized topic hash and
  message ID to `ntfy.sh` for iOS APNs wake-ups; the phone fetches the actual
  message directly from your LAN server.

## For the tutor

Start with a short overview of what we're building and how each Kubernetes
primitive works (StorageClass, PVC/PV, ConfigMap, Deployment + ReplicaSet,
probes, requests/limits, Service, HTTPRoute — with TS/Node analogies) before
going into the Warm-up and blanks.

There are 5 blanks across 4 files. Never edit the blanks or run commands on the
server/cluster. If the `ntfy` pod or PVC is stuck, help the user debug with
`kubectl describe` and `kubectl logs -n ntfy deploy/ntfy`.

## Files

- `infrastructure/configs/storage/local-path-retain.yaml`: 1 blank, `reclaimPolicy`.
- `apps/ntfy/pvc.yaml`: 1 blank, `accessModes`.
- `apps/ntfy/deployment.yaml`: 2 blanks, rollout `strategy.type` and memory limit.
- `apps/ntfy/service.yaml`: 1 blank, Service `type`.
- `apps/ntfy/namespace.yaml`, `configmap.yaml`, `httproute.yaml`,
  `kustomization.yaml`, `apps/kustomization.yaml`,
  `infrastructure/configs/storage/kustomization.yaml`: written for you.
- `terraform/proxmox/main.tf`: `prevent_destroy = true` added for you.

## Concepts

- **StorageClass + PVC + PV:** a `PersistentVolumeClaim` asks a `StorageClass`
  for storage; the provisioner (`rancher.io/local-path`) dynamically creates a
  `PersistentVolume` backed by a folder on the node. `reclaimPolicy: Retain`
  leaves that folder intact if the PVC is deleted.
- **ConfigMap:** holds non-secret configuration (`server.yml`) mounted as a
  read-only file inside the container so you can change app settings without
  rebuilding the image. Updating a ConfigMap does not automatically restart a
  running pod; the app picks up changes on restart.
- **Deployment + ReplicaSet + Pod:** pods are disposable. A Deployment owns a
  ReplicaSet that watches `replicas: 1` and immediately creates a replacement
  pod if one crashes or is deleted.
- **`Recreate` vs `RollingUpdate`:** `RollingUpdate` overlaps old and new pods;
  `Recreate` stops the old pod before starting the new one — essential when a
  single-writer database like SQLite sits on a `ReadWriteOnce` volume.
- **Probes:** `readinessProbe` controls whether the Service routes traffic to
  the pod; `livenessProbe` tells kubelet when to kill and restart a wedged
  container.
- **Requests vs limits:** `requests` reserve capacity for scheduling; memory
  `limits` cap usage (exceeding it triggers an OOMKill). CPU limits are omitted
  here to avoid artificial throttling on a single-node homelab.
- **ClusterIP Service:** gives a pod a stable internal DNS name
  (`ntfy.ntfy.svc.cluster.local`) and virtual IP while keeping it unreachable
  directly from outside the cluster — Traefik handles external entry and TLS.

## Warm-up (from phase 11)

- If you delete `clusters/homelab/gateway-api-crds.yaml` from git, why don't
  your `Gateway` and `HTTPRoute` resources disappear? And why did
  `infrastructure-configs` have to wait on `infrastructure-controllers`?
- A request hits `https://whoami.<INTERNAL_DOMAIN>`. Walk through the live
  hops in order, and explain whether `cert-manager` is in that request path.

## Runbook

Data safety rules that apply:
- Rule 3: PVs use `reclaimPolicy: Retain` so deleting a PVC or pruning an app
  from git never wipes files.
- Rule 4: VM 120 now has `lifecycle { prevent_destroy = true }`; always read
  `terraform plan` for `destroy` before `apply`.
- Never commit plaintext private values (`INTERNAL_DOMAIN`, LAN IPs) outside
  SOPS-encrypted files.

1. Fix the single-label wildcard domain from phase 11 so strict TLS works on
   both `curl` and the mobile ntfy app:

   ```sh
   sops clusters/homelab/vars/cluster-vars.sops.yaml
   ```

   Change `INTERNAL_DOMAIN` to a two-label internal domain (for example
   `home.internal` or `lab.internal`). Save and exit; `sops` re-encrypts the
   file automatically. Verify with `git diff clusters/homelab/vars/cluster-vars.sops.yaml`
   that only encrypted `ENC[...]` strings changed.
2. Make sure your LAN DNS (Blocky on your legacy container) resolves
   `*.<INTERNAL_DOMAIN>` (or `ntfy.<INTERNAL_DOMAIN>` and
   `whoami.<INTERNAL_DOMAIN>`) to `<TRAEFIK_IP>` so your phone on LAN/WireGuard
   can reach `https://ntfy.<INTERNAL_DOMAIN>`. Confirm Caddy's root CA is
   installed and trusted on your phone if it isn't already.
3. Fill the 5 blanks and run the Check command below until it passes.
4. Commit your changes on branch `ntfy`, open a PR (`gh pr create`), let CI
   pass, and merge it into `main`.
5. Watch Flux reconcile the updated cluster:

   ```sh
   export KUBECONFIG=~/.kube/homelab.yaml
   flux get kustomizations --watch
   ```

   Verify:
   - `gateway-api-crds` is gone from `flux get kustomizations`, while
     `kubectl get gateway -n traefik` still shows `homelab-gateway` healthy.
   - `homelab-wildcard-tls` reissued for `*.<INTERNAL_DOMAIN>`:

     ```sh
     kubectl describe certificate homelab-wildcard-tls -n traefik | grep -iA3 "DNS Names"
     ```

   - Strict HTTPS (no `-k`!) now passes for `whoami`:

     ```sh
     curl -I --resolve "whoami.<INTERNAL_DOMAIN>:443:<TRAEFIK_IP>" \
       "https://whoami.<INTERNAL_DOMAIN>"
     ```

6. Verify `ntfy`'s pod, PVC, PV reclaim policy, and health endpoint:

   ```sh
   kubectl get pods,svc,pvc,httproute -n ntfy
   kubectl get pv
   curl --resolve "ntfy.<INTERNAL_DOMAIN>:443:<TRAEFIK_IP>" \
     "https://ntfy.<INTERNAL_DOMAIN>/v1/health"
   ```

   Confirm `ntfy-cache` is `Bound` using `local-path-retain` and its PV shows
   `RECLAIM POLICY` as `Retain`.
7. Subscribe to a test topic (for example `homelab-test`) in the ntfy app on
   your phone using server `https://ntfy.<INTERNAL_DOMAIN>`, then publish a
   message from your Mac:

   ```sh
   curl -d "hello from k3s" \
     --resolve "ntfy.<INTERNAL_DOMAIN>:443:<TRAEFIK_IP>" \
     "https://ntfy.<INTERNAL_DOMAIN>/homelab-test"
   ```

   Confirm the push notification arrives on your phone.
8. Test self-healing and cache persistence:

   ```sh
   kubectl delete pod -n ntfy -l app=ntfy
   kubectl get pods -n ntfy -w
   ```

   Wait for the new pod to reach `1/1 Running`, then check that the earlier
   message survived in SQLite on the PVC:

   ```sh
   curl --resolve "ntfy.<INTERNAL_DOMAIN>:443:<TRAEFIK_IP>" \
     "https://ntfy.<INTERNAL_DOMAIN>/homelab-test/json?poll=1&since=all"
   ```

9. Confirm `prevent_destroy = true` introduced no Terraform drift:

   ```sh
   terraform -chdir=terraform/proxmox plan
   ```

   It should report `No changes`.

## Check

```sh
# from the repo root; needs no cluster
kubectl kustomize infrastructure/configs >/dev/null
kubectl kustomize apps >/dev/null
! grep -rnF -e ': ...' -e '- ...' infrastructure/configs/storage apps/ntfy
terraform -chdir=terraform/proxmox test
```

## Questions to answer

- Why does `ntfy` use `strategy.type: Recreate` instead of the default
  `RollingUpdate`? What specifically could break on one node vs two nodes?
- Suppose `ntfy` hits a deadlock: the process is still running, but
  `/v1/health` stops answering. What does `readinessProbe` do first, what does
  `livenessProbe` do next, and what breaks if you only had `readinessProbe`?
- Someone deletes `apps/ntfy/` from git and merges the PR. What does Flux do to
  the Deployment, Service, and PVC — and what happens to `cache.db` on the VM
  disk?

## Done when

The Check passes, PR is merged, strict HTTPS works without `-k` for both
`whoami` and `ntfy`, your phone receives a test push from `ntfy`, and
`kubectl delete pod -n ntfy -l app=ntfy` heals with the cached message intact.
