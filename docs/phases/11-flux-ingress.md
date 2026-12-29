# 11: Flux, SOPS, MetalLB, Traefik Gateway and cert-manager

- Plan phase: 2 (Terraform + k3s + Flux), rows 11–12 in one session
- Tags: GITOPS K8S SEC

## Goal

Install Flux so this repo drives the cluster, encrypt private cluster variables
with SOPS + age, deploy MetalLB, cert-manager and Traefik (Gateway API), and
prove that pushing to git serves a test page (`whoami`) over HTTPS with a
trusted certificate.

## Context

- VM 120 (`k3s`) is running with `traefik` and `servicelb` disabled. `kubectl`
  reaches it from the Mac via `KUBECONFIG=~/.kube/homelab.yaml`.
- The repo is public (`rumbogs/homelab`), and `main` has a branch ruleset with
  no bypass list: every change goes through a PR, so we install Flux without
  pushing directly to `main`.
- Legacy containers still occupy `.200–.211` until phase 60. The router's DHCP
  pool was shrunk in phase 08, so pick a free LAN range outside both the DHCP
  pool and `.200–.211`.
- Private topology (`METALLB_IP_RANGE`, `TRAEFIK_IP`, `INTERNAL_DOMAIN`) stays
  out of plaintext git: it lives in a SOPS-encrypted Secret (`cluster-vars`)
  that Flux decrypts and substitutes into manifests at deploy time.
- ADRs 0003–0006 are written for you in `docs/adr/` as part of this merged
  phase.

## For the tutor

There are three blanks, and all are choices. The comments hold everything
needed to answer. You never run commands on the server or cluster, and never
ask to see the age private key or CA private key. If a Flux Kustomization or
HelmRelease is stuck, help the user inspect it with `flux get all -A` and
`kubectl describe`.

## Files

- `.sops.yaml`: 1 blank, which YAML keys SOPS encrypts.
- `clusters/homelab/gateway-api-crds.yaml`: 1 blank, whether Flux should prune
  CRDs.
- `infrastructure/configs/traefik/gateway.yaml`: 1 blank, which namespaces may
  attach `HTTPRoute`s to the shared Gateway.
- `clusters/homelab/`, `infrastructure/`, `apps/whoami/`, `docs/adr/0003–0006`:
  written for you.

## Concepts

- **GitOps (pull-based):** Flux runs inside the cluster and polls git. GitHub
  never needs credentials or network access into your LAN.
- **SOPS + age:** SOPS encrypts only the secret values inside a YAML file using
  your age public key; Flux decrypts them in-cluster using the `sops-age`
  Secret.
- **Flux `dependsOn` + `wait`:** orders reconciliation: CRDs and `cluster-vars`
  first → controllers (MetalLB, cert-manager, Traefik) → configs
  (`IPAddressPool`, `ClusterIssuer`, `Gateway`) → apps (`whoami`).
- **MetalLB L2 mode:** answers ARP on your LAN for IPs in `IPAddressPool`, so a
  `LoadBalancer` Service gets a real LAN address.
- **Gateway API:** splits infrastructure (`Gateway`, owned by the platform in
  `traefik`) from app routing (`HTTPRoute`, owned by each app in its own
  namespace).
- **cert-manager Gateway shim:** watches the `cert-manager.io/cluster-issuer`
  annotation on a `Gateway` and automatically issues the TLS Secret named in
  `tls.certificateRefs`.

## Warm-up (from phases 04 and 08)

- The VM's disk is lost. What comes back from code, what gets regenerated fresh
  (and breaks old clients until updated), and what is lost once apps store
  data?
- Nomad has ACLs and workload identity too. In one sentence, why not Nomad?

## Runbook

Data safety rules that apply: never commit plaintext LAN IPs, hostnames, or
private keys (`check_private` and `gitleaks` guard this); never set
`prune: true` on CRDs.

1. Fill the 3 blanks until the Check command below passes.
2. Install the CLIs and create your age keypair (use a normal terminal):

   ```sh
   brew install fluxcd/tap/flux sops age
   mkdir -p ~/.config/sops/age
   age-keygen -o ~/.config/sops/age/keys.txt
   chmod 600 ~/.config/sops/age/keys.txt
   ```

   Back up `~/.config/sops/age/keys.txt` to your password manager. Copy the
   `age1...` public key from the output into `.sops.yaml` (replacing
   `age1replace-with-your-public-key`).
3. Pick a free LAN IP range (e.g. 10 addresses) outside your router's DHCP pool
   and outside `.200–.211`. Ping them to confirm nothing replies. Then create
   and encrypt `cluster-vars`:

   ```sh
   cp clusters/cluster-vars.example.yaml clusters/homelab/vars/cluster-vars.sops.yaml
   # Edit METALLB_IP_RANGE, TRAEFIK_IP (first IP in the range), INTERNAL_DOMAIN
   sops -e -i clusters/homelab/vars/cluster-vars.sops.yaml
   ```

   Open `clusters/homelab/vars/cluster-vars.sops.yaml` and confirm the values
   under `stringData` are encrypted (`ENC[AES256_GCM,...]`) while `metadata` is
   readable.
4. Generate the Flux system manifests on this branch (no direct push to `main`,
   because of the branch ruleset):

   ```sh
   mkdir -p clusters/homelab/flux-system
   flux install --export > clusters/homelab/flux-system/gotk-components.yaml
   flux create source git flux-system \
     --url=https://github.com/rumbogs/homelab \
     --branch=main \
     --interval=1m \
     --export > clusters/homelab/flux-system/gotk-sync.yaml
   echo "---" >> clusters/homelab/flux-system/gotk-sync.yaml
   flux create kustomization flux-system \
     --source=GitRepository/flux-system \
     --path=./clusters/homelab \
     --prune=true \
     --interval=10m \
     --export >> clusters/homelab/flux-system/gotk-sync.yaml
   cat <<'EOF' > clusters/homelab/flux-system/kustomization.yaml
   apiVersion: kustomize.config.k8s.io/v1beta1
   kind: Kustomization
   resources:
     - gotk-components.yaml
     - gotk-sync.yaml
   EOF
   cat <<'EOF' > clusters/homelab/kustomization.yaml
   apiVersion: kustomize.config.k8s.io/v1beta1
   kind: Kustomization
   resources:
     - flux-system
     - vars.yaml
     - gateway-api-crds.yaml
     - infrastructure-controllers.yaml
     - infrastructure-configs.yaml
     - apps.yaml
   EOF
   ```

   Listing the top-level files explicitly in `clusters/homelab/kustomization.yaml`
   prevents `flux-system` from recursing into `clusters/homelab/vars/` and
   applying `cluster-vars.sops.yaml` without SOPS decryption (that folder is
   owned by the `cluster-vars` Kustomization in `vars.yaml`).

5. Commit everything on branch `flux-ingress`, verify `git status` has no
   plaintext private files, open a PR, and merge it into `main` once CI passes.
6. Install Flux into the cluster and load the age private key:

   ```sh
   export KUBECONFIG=~/.kube/homelab.yaml
   flux install
   kubectl create secret generic sops-age \
     --namespace=flux-system \
     --from-file=age.agekey="$HOME/.config/sops/age/keys.txt"
   kubectl apply -f clusters/homelab/flux-system/gotk-sync.yaml
   ```

7. Import Caddy's existing root CA from CT 105 into `cert-manager` so your
   devices already trust cluster HTTPS. First find Caddy's `root.crt` and
   `root.key` on the Proxmox host:

   ```sh
   ssh <proxmox-host> "pct exec 105 -- find / -name root.crt 2>/dev/null"
   ```

   Copy `root.crt` and `root.key` to `/tmp/caddy-root.crt` and
   `/tmp/caddy-root.key` on the Mac, create the Secret, and delete the temp
   files immediately:

   ```sh
   kubectl create namespace cert-manager --dry-run=client -o yaml | kubectl apply -f -
   kubectl create secret tls homelab-ca-key-pair \
     --namespace=cert-manager \
     --cert=/tmp/caddy-root.crt \
     --key=/tmp/caddy-root.key
   rm -f /tmp/caddy-root.crt /tmp/caddy-root.key
   ```

8. Watch Flux reconcile everything in order:

   ```sh
   flux get kustomizations --watch
   ```

   Once `apps` is `Ready`, verify MetalLB, the Gateway, the wildcard cert, and
   HTTPS (no `-k` flag!):

   ```sh
   kubectl get svc -n traefik
   kubectl get gateway,certificate -n traefik
   kubectl get httproute -n whoami
   curl --resolve "whoami.<INTERNAL_DOMAIN>:443:<TRAEFIK_IP>" \
     "https://whoami.<INTERNAL_DOMAIN>"
   ```

   If `curl` reports an untrusted CA on the Mac, confirm Caddy's root CA is in
   your macOS System Keychain (or test with `--cacert`).

## Check

```sh
# from the repo root; needs no cluster
kubectl kustomize infrastructure/controllers >/dev/null
kubectl kustomize infrastructure/configs >/dev/null
kubectl kustomize apps >/dev/null
! grep -rnF -e ': ...' .sops.yaml clusters infrastructure apps
```

## Questions to answer

- Why does `infrastructure-configs` depend on `infrastructure-controllers`, and
  why is `prune` set to `false` on `gateway-api-crds`?
- Someone clones this public repo. What can they see in `cluster-vars.sops.yaml`,
  and what would they need to decrypt it?
- Trace a request to `https://whoami.<INTERNAL_DOMAIN>` from your Mac to the
  `whoami` pod: which component handles each hop (DNS/resolve, MetalLB,
  Traefik Gateway, cert-manager, HTTPRoute)?

## Done when

The Check passes, PR is merged, `flux get kustomizations` shows all
Kustomizations `Ready`, and `https://whoami.<INTERNAL_DOMAIN>` answers over
HTTPS with a certificate signed by `homelab-ca`.
