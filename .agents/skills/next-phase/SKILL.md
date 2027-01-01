---
name: next-phase
description: Orchestrator step. Review the last tutor handoff, update state and docs, then prepare the next phase brief and its code blanks.
---

# Next phase (orchestrator)

Keep this session small. Read only what is listed here, plus the files a
brief or handoff names.

## 1. Load context

- `.handoff/STATE.md`: current phase, private facts, open follow-ups.
- `docs/phases/README.md`: the phase list.
- The newest `.handoff/NN-*.md` that STATE.md hasn't recorded as reviewed.
- Don't read `docs/PLAN.md` unless the phase needs its detail, and then
  only the relevant section.

## 2. Review the handoff and open PRs (skip if none)

- Read the files the user changed and run the brief's check command.
- Give feedback in a few lines: what's right, one thing to improve.
  Don't rewrite their code.
- Carry the handoff's shaky or missed exam answers into the next
  brief's Warm-up section.
- Answer the "For the orchestrator" items, or ask the user if one is
  genuinely their decision.
- Check for open PRs (`gh pr list --state open`). If an open PR from a
  previous phase exists, fetch any existing PR reviews and inline review
  comments (e.g. Copilot) with `gh api repos/{owner}/{repo}/pulls/<n>/comments`
  and `.../reviews`, and spawn **one** read-only code review subagent
  (using the review model in `.handoff/STATE.md`, if set) with web and MCP
  doc-lookup access (`define_subagent` with `EnableWriteTools: false` and
  `EnableMCPTools: true` — not the offline `research` subagent; pass the
  changed file list / `gh pr diff` in the prompt since read-only subagents
  cannot run shell commands) scoped to the PR diff and the surrounding
  codebase across four lenses in a single pass:
  1. Correlation with existing code & conventions.
  2. Best practices (idiomatic tooling, security/data-safety hygiene, no
     deprecated APIs, and checking provider/tool schemas and upstream
     runtime behavior against official docs/source via Context7 MCP when
     available, otherwise web search / Exa / Tavily).
  3. Overengineering (unnecessary abstractions, redundant logic, unused
     knobs).
  4. Missed edge cases — actively try to break every script, playbook,
     manifest, and loop with adversarial scenarios:
     - Duplicate/repeated CLI args or list items, empty inputs, whitespace
       or quoting in config strings, and verifying identity fields (e.g.
       mount `SOURCE`/target path, not just `FSTYPE`/existence).
     - Preflight caches or state assumptions invalidated mid-loop, partial
       failure leaving half-applied state, `--check`/dry-run mode before
       files exist on disk, and idempotency on second run.
     - Reboot-time and failure-mode assumptions verified against upstream
       docs/source (e.g. missing hardware, `nofail` stub dirs, exit codes
       on warnings vs errors).
  Drop linter-enforced style nitpicks; apply the valid fixes from both
  existing PR comments and the subagent directly on the PR branch
  (without committing and without rewriting the user's `TODO(you)`
  answers unless broken), re-run the brief's check command and
  pre-commit, and re-review any non-trivial fix diff with the same
  read-only reviewer before pushing. Ask the user if anything needs their
  decision.
- Update `.handoff/STATE.md`: mark the phase reviewed, add new facts and
  decisions, drop follow-ups that are done. Keep it under ~80 lines.
- Move finished items in `LEARNING.md` to Done.
- Add a short entry in the private journal (path in STATE.md): what was
  done, what was hard, a blog angle if there is one.
- If a previous phase's PR is still open, stop here so the user can
  review, push, and merge it into `main` first; proceed to Step 3 once
  `main` includes the merged PR.

## 3. Prepare the next phase

- Take the next row in `docs/phases/README.md`. If it needs the server
  and STATE.md says there's no access, take the next row that doesn't.
- Before writing any boilerplate, manifests, or runbook steps, check the
  latest stable version and current official docs for every library,
  framework, Helm chart, provider, container image, or CLI tool the phase
  introduces or configures. Use the Context7 MCP first when docs are
  available there, and fall back to web search otherwise. Pin current
  versions and avoid deprecated config keys or legacy repositories.
- Write the boilerplate and the `...` blanks. Each blank is one
  expression or line, with the API explained in a comment above it, and
  must fail until filled. `TODO(you) [TAG]` on every blank.
- Write `docs/phases/NN-name.md` with sections: header (plan phase,
  tags), Goal, Context (facts from STATE.md the tutor needs, no private
  values), Files, Concepts, Check, Done when (end the tutor gate at an
  open, described PR — review and merge happen in Step 2 of `/next-phase`).
  For ops phases, add a Runbook section with exact commands and the data
  safety rules from PLAN.md that apply.
- Run pre-commit on the new files.
- Spawn one general-purpose subagent (using the review model in
  `.handoff/STATE.md`, if set) with web and MCP doc-lookup access (Context7
  MCP when available, otherwise web search / Exa / Tavily) to review the
  brief and blank files (edit only those): check APIs, flags,
  provider/tool/CRD schemas (e.g. `terraform providers schema -json` or
  current docs/source), and runbook commands against the boilerplate so
  schema or import quirks are caught before a PR is ever opened; make sure
  each blank is worth reasoning about and isn't ambiguous; add missing
  concepts or end-of-phase questions only if genuinely useful. It must
  keep the `...` count equal to the `TODO(you)` count, keep blanks
  failing, run no write or server commands, rerun pre-commit, and report
  what it changed. Review its diff before handing off.
- Tell the user, in two lines, which tutor model to start, and stop.
