# 0003: Flux for GitOps

- Status: accepted
- Date: 2026-12-26

## Context

With k3s running (ADR-0001), we need a way to deploy controllers and apps from
this public GitHub repo without running `kubectl apply` by hand or giving
GitHub Actions direct network access into the home LAN.

Constraints: single-node cluster with limited RAM, public repo, branch ruleset
on `main` requiring pull requests for every change.

## Decision

Use Flux v2 to pull manifests from `rumbogs/homelab` on `main` and reconcile
them inside the cluster.

## Alternatives considered

| Option | Why not |
|---|---|
| Argo CD | Heavier memory footprint on a single node; requires an extra plugin for native SOPS decryption |
| GitHub Actions pushing via `kubectl` | Push-based: requires exposing the k3s API or running a self-hosted runner with cluster-admin credentials |
| Manual `kubectl apply` | Drift goes unnoticed and rebuilds depend on remembering which commands ran |

## Consequences

- GitHub holds no credentials into the home network; Flux pulls over HTTPS from
  the public repo.
- Rebuilding the cluster means installing k3s, installing Flux, loading the age
  key, and letting Flux reconcile the repo.
- Native SOPS decryption and `postBuild.substituteFrom` work out of the box in
  `kustomize-controller`.
- Every cluster change goes through a PR and waits for reconciliation instead
  of taking effect immediately.
