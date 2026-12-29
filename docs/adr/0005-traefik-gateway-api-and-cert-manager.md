# 0005: Traefik with Gateway API and cert-manager

- Status: accepted
- Date: 2026-12-26

## Context

Every web service in the cluster needs HTTPS routing on the LAN. Legacy
`ingress-nginx` is retired, and Kubernetes has standardized on the Gateway API
as the successor to `Ingress`. Devices on the LAN already trust Caddy's local
root CA from the legacy reverse proxy (CT 105).

## Decision

Run Traefik (installed via Flux HelmRelease, with k3s's bundled Traefik
disabled) in Kubernetes Gateway API mode, paired with `cert-manager` configured
with a `ClusterIssuer` backed by Caddy's imported root CA.

## Alternatives considered

| Option | Why not |
|---|---|
| k3s built-in Traefik (`Ingress` / Traefik CRD) | Managed by k3s upgrades rather than git; harder to pin versions and customize cleanly |
| `ingress-nginx` | Retired upstream; Ingress API is frozen in favor of Gateway API |
| Let's Encrypt DNS-01 | Requires a public domain and DNS API token; internal services only need LAN trust |
| Brand-new self-signed CA | Would require reinstalling and re-trusting a new root CA on every phone and laptop |

## Consequences

- One shared `Gateway` in `traefik` terminates TLS with a wildcard certificate,
  while each app owns its own `HTTPRoute` in its own namespace.
- Importing Caddy's existing root CA lets devices trust cluster HTTPS without
  re-trusting a new CA.
- k3s v1.37+ bundles the Gateway API CRDs via its `gateway-api-crd` chart with
  a `safe-upgrades` admission policy; letting k3s own those CRDs exclusively
  (pinned via `k3s_version` in `ansible/k3s.yml`) avoids dual-manager conflicts
  with Flux.
