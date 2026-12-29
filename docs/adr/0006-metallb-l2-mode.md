# 0006: MetalLB in L2 mode

- Status: accepted
- Date: 2026-12-26

## Context

k3s's built-in `servicelb` binds LoadBalancer ports directly to the node's own
IP, which prevents two services from sharing a port and ties service addresses
to the VM's IP. Later phases need dedicated LAN IPs (for Traefik on 80/443 and
Blocky on port 53).

The legacy containers currently occupy `.200–.211`, so MetalLB uses a free LAN
range outside the router's DHCP pool and outside `.200–.211` until those
containers are retired in phase 60.

## Decision

Disable k3s's `servicelb` and run MetalLB in L2 (ARP) mode with a dedicated
pool of free LAN addresses, configured via `IPAddressPool` and
`L2Advertisement` manifests managed by Flux.

## Alternatives considered

| Option | Why not |
|---|---|
| k3s built-in `servicelb` (Klipper) | Ties LoadBalancer services to the node IP; can't give Blocky and Traefik separate LAN IPs |
| MetalLB BGP mode | Requires a BGP-capable router; unnecessary on a single-node home LAN |
| NodePort services | Ugly high ports (30000–32767); cannot serve DNS on port 53 or standard HTTPS on 443 |

## Consequences

- Services of type `LoadBalancer` receive real, stable LAN IPs announced via
  ARP from the k3s VM.
- The IP range must stay outside the router's DHCP pool to avoid IP conflicts;
  the real range is kept in SOPS-encrypted `cluster-vars` so no LAN subnet
  leaks into the public repo.
- L2 mode sends all traffic for an IP to one node, which is a non-issue on a
  single-node cluster.
