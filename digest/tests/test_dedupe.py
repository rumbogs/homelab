import pytest

from digest.dedupe import canonicalize_url, dedupe_key
from digest.models import FeedItem


@pytest.mark.parametrize(
    ("raw", "expected"),
    [
        (
            "https://blog.example.com/posts/sqlite-backups/?utm_source=rss&utm_medium=feed#comments",
            "https://blog.example.com/posts/sqlite-backups",
        ),
        (
            "HTTPS://BLOG.EXAMPLE.COM/posts/sqlite-backups?ref=atom",
            "https://blog.example.com/posts/sqlite-backups",
        ),
        (
            "https://news.example.org/item?id=42&utm_campaign=daily",
            "https://news.example.org/item?id=42",
        ),
        (
            "https://news.example.org/item?fbclid=xyz&b=2&a=1&UTM_TERM=k3s",
            "https://news.example.org/item?a=1&b=2",
        ),
        (
            "https://news.example.org/item?id=99",
            "https://news.example.org/item?id=99",
        ),
        (
            "https://news.example.org/item?id=42&print=&utm_source=rss",
            "https://news.example.org/item?id=42&print=",
        ),
        (
            "https://news.example.org/item?download&ref=hn",
            "https://news.example.org/item?download=",
        ),
    ],
)
def test_canonicalize_url(raw: str, expected: str) -> None:
    assert canonicalize_url(raw) == expected


def test_blank_query_param_not_merged_with_absent_param() -> None:
    with_flag = canonicalize_url("https://news.example.org/item?id=42&print=")
    without_flag = canonicalize_url("https://news.example.org/item?id=42")
    assert with_flag != without_flag


def test_distinct_query_ids_do_not_collide() -> None:
    first = canonicalize_url("https://news.example.org/item?id=42")
    second = canonicalize_url("https://news.example.org/item?id=99")
    assert first != second


def test_dedupe_key_matches_across_feeds_with_different_guids() -> None:
    from_rss = FeedItem(
        source="https://blog.example.com/rss.xml",
        url="https://blog.example.com/posts/sqlite-backups/?utm_source=rss#top",
        title="Zero-downtime SQLite backups",
        summary="",
        guid="blog-post-101",
    )
    from_atom = FeedItem(
        source="https://news.example.org/atom.xml",
        url="HTTPS://BLOG.EXAMPLE.COM/posts/sqlite-backups?ref=atom",
        title="Zero-downtime SQLite backups (syndicated)",
        summary="",
        guid="urn:uuid:11111111-2222-3333-4444-555555555555",
    )
    assert dedupe_key(from_rss) == dedupe_key(from_atom)
    assert (
        dedupe_key(from_rss) == "https://blog.example.com/posts/sqlite-backups"
    )


def test_dedupe_key_falls_back_to_guid_when_url_is_empty() -> None:
    item = FeedItem(
        source="https://blog.example.com/rss.xml",
        url="",
        title="Short release note without link",
        summary="",
        guid="tag:blog.example.com,2026:note-7",
    )
    assert (
        dedupe_key(item)
        == "guid:https://blog.example.com/rss.xml#tag:blog.example.com,2026:note-7"
    )


def test_dedupe_key_namespaces_fallback_guids_by_source() -> None:
    first = FeedItem(
        source="https://blog-a.example.com/rss.xml",
        url="",
        title="Note from A",
        summary="",
        guid="42",
    )
    second = FeedItem(
        source="https://blog-b.example.com/rss.xml",
        url="",
        title="Note from B",
        summary="",
        guid="42",
    )
    assert dedupe_key(first) != dedupe_key(second)


def test_dedupe_key_raises_when_both_url_and_guid_missing() -> None:
    item = FeedItem(
        source="broken",
        url="   ",
        title="Orphan",
        summary="",
        guid=None,
    )
    with pytest.raises(ValueError, match="url or guid"):
        dedupe_key(item)
