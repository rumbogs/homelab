from pathlib import Path

from digest.dedupe import dedupe_key
from digest.feeds import parse_feed
from digest.models import FeedItem
from digest.store import SeenStore

FIXTURES = Path(__file__).parent / "fixtures"


def _sample_items() -> list[FeedItem]:
    rss = parse_feed(
        (FIXTURES / "rss_blog.xml").read_text(encoding="utf-8"),
        source="https://blog.example.com/rss.xml",
    )
    atom = parse_feed(
        (FIXTURES / "atom_news.xml").read_text(encoding="utf-8"),
        source="https://news.example.org/atom.xml",
    )
    return rss + atom


def test_filter_new_dedupes_within_batch_without_writing(
    tmp_path: Path,
) -> None:
    items = _sample_items()
    assert len(items) == 5

    with SeenStore(tmp_path / "digest.db") as store:
        fresh = store.filter_new(items)
        # RSS item 0 and Atom item 0 share the same canonical URL -> 4 unique.
        assert len(fresh) == 4
        # filter_new must NOT mark items seen before downstream work succeeds.
        assert not store.is_seen(dedupe_key(fresh[0]))
        assert len(store.filter_new(items)) == 4


def test_mark_seen_persists_across_reopen_and_is_idempotent(
    tmp_path: Path,
) -> None:
    db_path = tmp_path / "digest.db"
    items = _sample_items()

    with SeenStore(db_path) as store:
        fresh = store.filter_new(items)
        inserted = store.mark_seen(fresh)
        assert inserted == 4
        # Calling mark_seen again with the same items must not fail or re-add.
        assert store.mark_seen(items) == 0

    # Reopen from disk to prove state survived process restart (CronJob run).
    with SeenStore(db_path) as store:
        assert store.filter_new(items) == []
        new_item = FeedItem(
            source="https://blog.example.com/rss.xml",
            url="https://blog.example.com/posts/brand-new",
            title="Brand new post",
            summary="",
            guid="blog-post-102",
        )
        assert store.filter_new([*items, new_item]) == [new_item]


def test_mark_seen_handles_sql_injection_shaped_titles(tmp_path: Path) -> None:
    evil = FeedItem(
        source="https://untrusted.example.com/rss.xml",
        url="https://untrusted.example.com/post-1",
        title="'); DROP TABLE seen_items; --",
        summary="",
        guid="evil-1",
    )
    with SeenStore(tmp_path / "digest.db") as store:
        assert store.mark_seen([evil]) == 1
        assert store.is_seen(dedupe_key(evil))
        assert store.filter_new([evil]) == []
