# Phases

`docs/PLAN.md` is the why. This file is the order of work, split into
phases small enough for one tutor session (about 30–90 minutes).

## How a phase runs

```
Opus session          Tutor session (haiku/sonnet)         Opus session
/next-phase   ──►     /tutor                       ──►     /next-phase
writes brief NN       guides you through brief NN          reviews handoff NN,
+ code blanks         writes .handoff/NN-name.md           writes brief NN+1
```

- **Brief** (`docs/phases/NN-name.md`, public): self-contained. It holds
  everything the tutor needs, so the tutor never reads the plan or old
  conversations.
- **Handoff** (`.handoff/NN-name.md`, gitignored): what you did, where
  you struggled, and questions for the orchestrator.
- **State** (`.handoff/STATE.md`, gitignored): the only memory carried
  between Opus sessions. It holds the current phase, private facts about
  the server, decisions, and open follow-ups. `/next-phase` updates it
  each time.
- Briefs are written one at a time, just before the phase runs, because
  each one depends on the code the previous phases produced.

Kinds: **code** (fill blanks, tests check them), **ops** (you run
commands from a runbook; the tutor explains, never runs anything on the
server), **write** (prose like ADRs; the tutor critiques, never writes).

Tutor model: haiku for Python exercises and simple steps, sonnet where
debugging infra needs judgment. Start it with `claude --model <model>`.

## The list

Phases 01–04 don't need the server. 05–06 do, and block 07 onwards.

The rows are in working order. A number is only a name, so some are out of
sequence: the app moves (56–59, 64) run right after 21, and the old
containers are deleted (60) only once backups work (61–63).

Merged rows (08–10, 11–12) run as one session with one brief, named after
the first number. They have about three blanks and two or three exam
questions; the rest is written for you.

| # | Phase | Plan | Kind | Tutor | Tags | Done when |
|---|---|---|---|---|---|---|
| 01 | Tests for check_private | 1 | code | haiku | PY SEC | 5 tests pass |
| 02 | CI job: lint, types, tests | 1 | code | haiku | CI | job green on a push |
| 03 | Branch ruleset + leak test PR | 1 | ops | haiku | CI SEC | a fake-secret PR can't merge |
| 04 | ADR-0001 in your words | 1 | write | sonnet | ARCH K8S | Decision fits in 30 seconds |
| 05 | Back up bind-mounted data | 0 | ops | sonnet | SEC | `diff -r` clean for every folder |
| 06 | Map bind mounts, restore drill, fix doc drift | 0 | ops | sonnet | SEC | every bind mount mapped, one restore proven |
| 07 | S3 state bucket (bootstrap stack) + ADR-0002 | 2 | code | sonnet | TF | `terraform apply` creates it, state locks |
| 08–10 | k3s VM from code: Proxmox provider, API token, cloud-init, Ansible k3s install | 2 | code | sonnet | TF K8S SEC | `kubectl get nodes` from the Mac |
| 11–12 | Flux + SOPS/age, then MetalLB, Traefik Gateway, cert-manager + ADRs 0003–0006 | 2 | code | sonnet | GITOPS K8S SEC | a push deploys a test page on HTTPS, trusted cert |
| 13 | ntfy by hand (no Helm) | 2a | code | sonnet | K8S | phone gets a test push, `kubectl delete pod` heals |
| 14 | Digest: fetch feeds, dedupe in SQLite | 2a | code | haiku | PY | tests pass on fixture feeds |
| 15 | Digest: agy generates draft ideas headless | 2a | code | sonnet | PY SEC | drafts are valid JSON; injected feed text is ignored |
| 16 | Digest: save private drafts + ntfy notice | 2a | code | haiku | PY | private drafts saved for review, phone is notified |
| 17 | Digest image to GHCR, CronJob | 2a | code | sonnet | K8S CI | the daily digest runs without the Mac |
| 18 | Import two LXCs, read the drift | 2 | code | sonnet | TF | `plan` shows no changes |
| 19 | virtiofs mounts, read-only + ADR-0007 | 2 | code | sonnet | TF SEC | VM sees host dirs, can't write |
| 20 | Ansible: host config (fstab, fstrim) | 2 | code | sonnet | PY | playbook is idempotent |
| 21 | Navidrome on virtiofs | 2 | code | sonnet | K8S | music plays from the read-only mount |
| 38 | Postgres (CloudNativePG) + ADR-0010 | 4 | code | sonnet | K8S DB | a test row survives `kubectl delete pod` |
| 56 | Immich into the cluster | 7 | code | sonnet | K8S DB | photos load, old CT untouched |
| 57 | Nextcloud into the cluster | 7 | code | sonnet | K8S DB | files load, old CT untouched |
| 58 | iGPU into the VM | 7 | ops | sonnet | K8S | `/dev/dri` visible in the VM |
| 59 | Jellyfin + GPU device plugin | 7 | code | sonnet | K8S | hardware transcode works |
| 64 | orchard into the cluster | 7 | code | sonnet | K8S SEC | web UIs load, old CT untouched |
| 22 | CI for infra: validate, tflint, trivy, kubeconform | 2 | code | haiku | CI | broken manifest fails the PR |
| 23 | kube-prometheus-stack, Grafana from git | 3 | code | sonnet | OBS | dashboards load from the repo |
| 24 | Loki, Tempo, OTel Collector | 3 | code | sonnet | OBS | logs and a trace in Grafana |
| 25 | Alertmanager → ntfy, pve-exporter | 3 | code | sonnet | OBS | a test alert reaches the phone |
| 26 | Migrate Blocky (LoadBalancer on :53) | 3 | code | sonnet | K8S | LAN resolves through the cluster |
| 27 | Migrate Homepage, Uptime Kuma | 3 | code | haiku | K8S | both served from the cluster |
| 28 | SLIs, burn-rate alerts, disk alert | 3 | code | sonnet | OBS CCDV-P 3.2 | alert rules pass `promtool test` |
| 29 | Induced outage, retire CTs 109 + 101 | 3 | ops | sonnet | OBS | phone alert for a real outage |
| 30 | Harness: API client, config, first call | 4 | code | haiku | PY | a test call logs tokens and cost |
| 31 | The agent loop, tools passed in | 4 | code | haiku | CCDV-P 1.1 4.1 | loop tests pass with a fake client and a fake tool |
| 32 | Tools: PromQL, Loki | 4 | code | haiku | PY OBS | tools tested against fixtures |
| 33 | Tools: Kubernetes + RBAC Role | 4 | code | sonnet | K8S CCDV-P 7.3 | `kubectl auth can-i` proves read-only |
| 34 | Error classifier + retry | 4 | code | haiku | CCDV-P 2.1 | each error class has a test |
| 35 | Circuit breaker | 4 | code | haiku | CCDV-P 2.1 | state transitions tested |
| 36 | Run and daily budgets | 4 | code | haiku | CCDV-P 2.2 6.1 | a run stops at its budget |
| 37 | Prompt caching | 4 | code | haiku | CCDV-P 6.1 | second call shows cache reads |
| 39 | Alembic migrations, cost ledger, cost-per-task query | 4 | code | haiku | DB CCDV-P 6.1 | migrations up and down, query matches hand math |
| 40 | Checkpoint and resume | 4 | code | haiku | CCDV-P 1.2 | a killed run resumes |
| 41 | OTel GenAI spans + metrics | 4 | code | haiku | OBS CCDV-P 3.1 | a run is one trace in Tempo |
| 42 | Image to GHCR, Deployment, alert webhook | 4 | code | sonnet | K8S CI | an alert starts a run |
| 43 | Daily digest via Batch API | 4 | code | haiku | CCDV-P 6.1 | digest arrives on ntfy |
| 44 | Exit check: outage → diagnosis, cost panel | 4 | ops | sonnet | OBS | diagnosis correct, cost in Grafana |
| 45 | Dashboard app skeleton | 5 | code | haiku | PY | page renders locally |
| 46 | Allowlist sanitiser + tests | 5 | code | haiku | SEC CCDV-P 7.2 | unknown label never reaches the page |
| 47 | Threat model + ADR-0008 | 5 | write | sonnet | SEC | reviewed by the orchestrator |
| 48 | Public via Tailscale Funnel | 5 | ops | sonnet | SEC | reachable from mobile data |
| 49 | MCP server | 6 | code | haiku | CCDV-P 2.3 | Claude Code on the Mac can use it |
| 50 | Golden set + code graders | 6 | code | haiku | CCDV-P 5.1 | eval runs, scores recorded |
| 51 | LLM judge + calibration | 6 | code | haiku | CCDV-P 5.2 | judge agrees with your labels |
| 52 | Eval gate in CI | 6 | code | haiku | CI CCDV-P 5.1 | a worse prompt fails the PR |
| 53 | Guardrails: deny rules, injection in logs | 6 | code | sonnet | SEC CCDV-P 7.1 7.2 | injected log line is ignored |
| 54 | Model routing experiment | 6 | code | haiku | CCDV-P 1.3 6.1 | model chosen on cost per task |
| 55 | Hermes parity decision | 6 | write | sonnet | ARCH | port list agreed |
| 65 | Assistant VM: the same harness with command tools | 6 | code | sonnet | TF SEC | it runs a command; `kubectl` from it is refused |
| 66 | Signal chat with the assistant | 6 | code | sonnet | PY SEC | your phone gets an answer, other senders don't |
| 61 | restic/Kopia to USB + B2 | 8 | code | sonnet | SEC | first snapshot offsite |
| 62 | Postgres backups + k3s snapshots | 8 | code | sonnet | DB | restore of one DB works |
| 63 | Full restore drill + runbook | 8 | ops | sonnet | SEC OBS | fresh VM serves everything |
| 60 | Retire Caddy and old LXCs (deletion runbook) | 7 | ops | sonnet | SEC | Proxmox runs only the two VMs (+ Hermes) |

## Nice to have (after phase 60)

Once the single-node cluster, backups, and CT retirement are complete, an
optional capstone phase exercises multi-node Kubernetes on the same host:

| # | Phase | Plan | Kind | Tutor | Tags | Done when |
|---|---|---|---|---|---|---|
| 67 | Second k3s worker VM (two-node arch) | — | code | sonnet | TF K8S | two nodes `Ready`; drain moves a pod, `RWO` volume-attach behavior observed |
