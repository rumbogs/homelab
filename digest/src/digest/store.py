import sqlite3
from collections.abc import Iterable
from datetime import UTC, datetime
from pathlib import Path
from types import TracebackType
from typing import Self

from digest.dedupe import dedupe_key
from digest.models import FeedItem

# LEARN [PY]: dedupe_key is the PRIMARY KEY, so SQLite enforces uniqueness at
# the storage layer and builds an index for O(log n) lookups automatically.
_SCHEMA = """
CREATE TABLE IF NOT EXISTS seen_items (
    dedupe_key TEXT PRIMARY KEY,
    source     TEXT NOT NULL,
    url        TEXT NOT NULL,
    title      TEXT NOT NULL,
    seen_at    TEXT NOT NULL
)
"""


class SeenStore:
    """SQLite-backed record of articles the digest has already processed."""

    def __init__(self, db_path: Path | str) -> None:
        self._conn = sqlite3.connect(db_path)
        self._conn.execute(_SCHEMA)
        self._conn.commit()

    def __enter__(self) -> Self:
        return self

    def __exit__(
        self,
        exc_type: type[BaseException] | None,
        exc: BaseException | None,
        tb: TracebackType | None,
    ) -> None:
        self.close()

    def close(self) -> None:
        self._conn.close()

    def is_seen(self, key: str) -> bool:
        row = self._conn.execute(
            "SELECT 1 FROM seen_items WHERE dedupe_key = ?",
            (key,),
        ).fetchone()
        return row is not None

    def filter_new(self, items: Iterable[FeedItem]) -> list[FeedItem]:
        """Return items not in SQLite and not duplicated earlier in this batch.

        Does NOT write to SQLite: callers should call mark_seen() only after
        downstream drafting/publishing succeeds so a mid-run crash can retry.
        """
        fresh: list[FeedItem] = []
        batch_seen: set[str] = set()
        for item in items:
            key = dedupe_key(item)
            # TODO(you) [PY]: skip `item` if its `key` was already seen earlier
            # in this same batch (`batch_seen`) OR is already persisted in
            # SQLite (`self.is_seen(key)`). Checking `batch_seen` first also
            # avoids a redundant SQLite lookup for in-batch duplicates.
            if key in batch_seen or self.is_seen(key):
                continue
            batch_seen.add(key)
            fresh.append(item)
        return fresh

    def mark_seen(self, items: Iterable[FeedItem]) -> int:
        """Persist items as seen (idempotently) and return newly added count."""
        now = datetime.now(UTC).isoformat()
        rows = [
            (dedupe_key(item), item.source, item.url, item.title, now)
            for item in items
        ]
        if not rows:
            return 0

        # TODO(you) [PY]: write the parameterized SQL statement to insert into
        # `seen_items (dedupe_key, source, url, title, seen_at)` using `?`
        # placeholders (so untrusted feed titles can never inject SQL) and
        # ignoring duplicate `dedupe_key` values instead of raising
        # `sqlite3.IntegrityError`. Wrap across lines (triple-quoted or
        # parenthesized string) to stay within ruff's 80-char line limit.
        sql: str = """
            INSERT OR IGNORE INTO seen_items (dedupe_key, source, url, title,
            seen_at)
            VALUES (?, ?, ?, ?, ?)
            """

        before = self._conn.total_changes
        with self._conn:
            self._conn.executemany(sql, rows)
        return self._conn.total_changes - before
