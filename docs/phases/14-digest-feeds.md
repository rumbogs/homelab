# 14: Digest: fetch feeds, dedupe in SQLite

- Plan phase: 2a (ntfy and the reading digest)
- Tags: PY

## Goal

Build the first stage of `digest/` — fetching RSS/Atom feeds over HTTP,
normalizing article URLs into stable dedupe keys, and tracking seen articles in
SQLite — verified against local fixture feeds with no network access.

## Context

- `ntfy` is live in the cluster (phase 13). Phases 14–17 build the first real
  workload on top of it: a daily CronJob in `digest/` that fetches tech feeds,
  dedupes them in SQLite on a PVC, generates reading notes and private draft
  ideas with `agy -p` for human review, and notifies your phone via `ntfy`.
  Nothing is ever published automatically.
- This phase is pure Python on your Mac (no cluster or server access needed).
  Phases 15–17 layer headless idea generation, private draft storage / ntfy
  notifications, and the GHCR image + Kubernetes CronJob on top of the modules
  you finish here.
- `digest/` mirrors `harness/`: `uv` package (`src/digest/`), Python 3.13,
  `ruff` (80-char line length), `pyright` (standard mode), and `pytest`. A
  `digest` CI job is already added to `.github/workflows/ci.yml`.

## For the tutor

Start with a short overview of what we're building and how the pieces fit
together (`feedparser`, `httpx` + `MockTransport`, `urllib.parse`, `sqlite3`
context managers, and `pytest`'s `tmp_path` — with TS/Node analogies) before
going into the Warm-up and blanks.

There are 5 blanks across 3 files. Never edit the blanks yourself. Let the user
fill one blank at a time and re-run `uv --directory digest run pytest` after
each one so they see the matching tests flip green.

## Files

- `digest/src/digest/dedupe.py`: 2 blanks — tracking-param check in
  `_is_tracking_param` (used by `canonicalize_url`), and primary/fallback
  choice in `dedupe_key`.
- `digest/src/digest/store.py`: 2 blanks — in-batch + SQLite check in
  `filter_new`, and parameterized `INSERT OR IGNORE` SQL in `mark_seen`.
- `digest/src/digest/feeds.py`: 1 blank — narrow `httpx` exception class in
  `FETCH_ERROR` for per-feed fault isolation.
- `digest/src/digest/models.py`, `digest/src/digest/__init__.py`,
  `digest/pyproject.toml`, `digest/tests/fixtures/*.xml`,
  `digest/tests/test_*.py`, `.github/workflows/ci.yml`: written for you.

## Concepts

- **URL canonicalization:** RSS/Atom feeds append tracking noise (`utm_*`,
  `ref`, `fbclid`), `#comments` fragments, trailing slashes, and inconsistent
  casing to the same article URL. Stripping tracking params while keeping
  meaningful ones (`?id=42`, `?print=`) and sorting the rest gives one
  canonical string per article.
- **Dedupe key precedence:** `<guid>` (RSS) and `<id>` (Atom) are feed-local —
  two feeds linking to the same blog post have different GUIDs, and two
  independent feeds can reuse a local ID like `42`. Preferring the canonical
  URL dedupes across feeds, while falling back to
  `guid:<canonical-source>#<id>` namespaces linkless entries per feed.
- **Check vs commit separation:** `filter_new` checks SQLite *and* an in-memory
  `batch_seen` set without writing. `mark_seen` persists rows only after
  downstream drafting and notification steps succeed, so a crash mid-run
  retries safely instead of losing items forever.
- **Parameterized SQL & idempotency:** using `?` placeholders keeps untrusted
  feed titles strictly as data (never executable SQL), and `INSERT OR IGNORE`
  on a `PRIMARY KEY` makes retries safe instead of crashing with
  `sqlite3.IntegrityError`.
- **`sqlite3` context managers:** `with self._conn:` commits on clean exit and
  rolls back on error, but does *not* close the database connection.
  `SeenStore` implements `__enter__`/`__exit__` (`with SeenStore(...)`) so
  callers close the file handle reliably too.
- **Per-feed fault isolation:** catching `httpx.HTTPError` skips one down or
  timed-out blog without aborting the daily run, while still letting unexpected
  programming bugs (`RuntimeError`, `TypeError`) fail loudly.
- **`httpx.MockTransport`:** injects fake HTTP responses (301 redirects, 502s,
  timeouts) into a real `httpx.Client` so tests stay fast and offline.

## Warm-up (from phase 13)

- You have a stateful Deployment using SQLite on a `ReadWriteOnce` PVC. Under
  `RollingUpdate`, what breaks on a single-node cluster, and what breaks
  *before SQLite is even opened* on a two-node cluster?
- Does setting `resources.limits.memory` very high reserve that RAM and block
  other pods from scheduling? What actually controls scheduling vs OOMKill?

## Check

```sh
# from the repo root; needs no network or cluster
uv --directory digest run ruff check .
uv --directory digest run ruff format --check
uv --directory digest run pyright .
uv --directory digest run pytest -v
! grep -rnF '...' digest/src
```

## Questions to answer

- Why does `filter_new` avoid writing to SQLite, leaving `mark_seen` to a
  separate call after downstream steps succeed? What goes wrong on a mid-run
  crash if you mark items seen during fetch?
- Why does `dedupe_key` prefer the canonicalized URL over `<guid>`/`<id>`, and
  why can't `canonicalize_url` just strip the entire query string?
- Why does `mark_seen` use `?` placeholders instead of an f-string, and why
  `INSERT OR IGNORE` instead of a plain `INSERT`?
- Why does `fetch_feeds` catch `httpx.HTTPError` instead of bare `Exception`?

## Done when

All 5 blanks are filled, the Check command passes (ruff, pyright, all fixture
tests green, no `...` left), the questions above are answered, and the PR is
merged into `main`.
