from pathlib import Path

import httpx
import pytest

from digest.feeds import fetch_feed, fetch_feeds, parse_feed

FIXTURES = Path(__file__).parent / "fixtures"


def test_parse_rss_fixture() -> None:
    xml = (FIXTURES / "rss_blog.xml").read_text(encoding="utf-8")
    items = parse_feed(xml, source="https://blog.example.com/rss.xml")

    assert len(items) == 3
    assert items[0].title == "Zero-downtime SQLite backups"
    assert items[0].guid == "blog-post-101"
    assert items[0].source == "https://blog.example.com/rss.xml"
    assert items[2].url == ""
    assert items[2].guid == "tag:blog.example.com,2026:note-7"


def test_parse_atom_fixture() -> None:
    xml = (FIXTURES / "atom_news.xml").read_text(encoding="utf-8")
    items = parse_feed(xml, source="https://news.example.org/atom.xml")

    assert len(items) == 2
    assert items[0].title == "Zero-downtime SQLite backups (syndicated)"
    assert (
        items[0].url == "https://BLOG.EXAMPLE.COM/posts/sqlite-backups?ref=atom"
    )
    assert items[1].guid == "tag:news.example.org,2026:item-99"


def test_parse_malformed_xml_returns_empty() -> None:
    assert parse_feed("<<<not valid xml>>>", source="broken") == []


def test_fetch_feed_follows_redirects() -> None:
    rss = (FIXTURES / "rss_blog.xml").read_text(encoding="utf-8")

    def handler(request: httpx.Request) -> httpx.Response:
        if request.url.path == "/old-rss":
            return httpx.Response(301, headers={"Location": "/rss.xml"})
        return httpx.Response(200, text=rss)

    # LEARN [PY]: httpx.MockTransport lets us test HTTP redirects, timeouts,
    # and 5xx errors deterministically with zero network access.
    with httpx.Client(transport=httpx.MockTransport(handler)) as client:
        items = fetch_feed("https://blog.example.com/old-rss", client=client)

    assert len(items) == 3


def test_fetch_feed_raises_on_http_error() -> None:
    def handler(request: httpx.Request) -> httpx.Response:
        return httpx.Response(503, text="Service Unavailable")

    with (
        httpx.Client(transport=httpx.MockTransport(handler)) as client,
        pytest.raises(httpx.HTTPStatusError),
    ):
        fetch_feed("https://blog.example.com/rss.xml", client=client)


def test_fetch_feeds_skips_failing_and_timed_out_feeds() -> None:
    atom = (FIXTURES / "atom_news.xml").read_text(encoding="utf-8")

    def handler(request: httpx.Request) -> httpx.Response:
        if request.url.host == "down.example.com":
            return httpx.Response(502, text="Bad Gateway")
        if request.url.host == "slow.example.com":
            raise httpx.ReadTimeout("timed out", request=request)
        return httpx.Response(200, text=atom)

    urls = [
        "https://down.example.com/rss.xml",
        "https://slow.example.com/rss.xml",
        "https://news.example.org/atom.xml",
    ]
    with httpx.Client(transport=httpx.MockTransport(handler)) as client:
        items = fetch_feeds(urls, client=client)

    assert len(items) == 2
    assert {item.guid for item in items} == {
        "urn:uuid:11111111-2222-3333-4444-555555555555",
        "tag:news.example.org,2026:item-99",
    }


def test_fetch_feeds_does_not_swallow_unexpected_bugs() -> None:
    def handler(request: httpx.Request) -> httpx.Response:
        raise RuntimeError("unexpected programming bug")

    with (
        httpx.Client(transport=httpx.MockTransport(handler)) as client,
        pytest.raises(RuntimeError, match="unexpected programming bug"),
    ):
        fetch_feeds(["https://blog.example.com/rss.xml"], client=client)


def test_fetch_feed_resolves_relative_atom_links_against_final_url() -> None:
    atom = b"""<?xml version="1.0" encoding="utf-8"?>
<feed xmlns="http://www.w3.org/2005/Atom">
  <title>Relative Feed</title>
  <entry>
    <id>entry-1</id>
    <title>First post</title>
    <link href="/posts/1"/>
  </entry>
</feed>
"""

    def handler(request: httpx.Request) -> httpx.Response:
        if request.url.host == "old.example.com":
            return httpx.Response(
                301,
                headers={
                    "Location": "https://final.example.com/feeds/atom.xml"
                },
            )
        return httpx.Response(
            200,
            content=atom,
            headers={"Content-Type": "application/atom+xml"},
        )

    with httpx.Client(transport=httpx.MockTransport(handler)) as client:
        items = fetch_feed("https://old.example.com/atom.xml", client=client)

    assert len(items) == 1
    assert items[0].url == "https://final.example.com/posts/1"
    assert items[0].source == "https://old.example.com/atom.xml"


def test_fetch_feed_preserves_xml_declared_encoding_without_http_charset() -> (
    None
):
    latin1_rss = (
        '<?xml version="1.0" encoding="ISO-8859-1"?>'
        '<rss version="2.0"><channel><title>Caf\xe9</title>'
        "<item><title>Caf\xe9 notes</title>"
        "<link>https://example.com/cafe</link><guid>1</guid></item>"
        "</channel></rss>"
    ).encode("iso-8859-1")

    def handler(request: httpx.Request) -> httpx.Response:
        return httpx.Response(
            200,
            content=latin1_rss,
            headers={"Content-Type": "application/rss+xml"},
        )

    with httpx.Client(transport=httpx.MockTransport(handler)) as client:
        items = fetch_feed("https://example.com/rss.xml", client=client)

    assert len(items) == 1
    assert items[0].title == "Café notes"
