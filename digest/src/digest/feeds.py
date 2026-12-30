import logging
from collections.abc import Mapping, Sequence
from typing import Any

import feedparser
import httpx

from digest.models import FeedItem

logger = logging.getLogger(__name__)

DEFAULT_TIMEOUT = 15.0
USER_AGENT = "homelab-digest/0.1 (+https://github.com/rumbogs/homelab)"

# TODO(you) [PY]: which httpx exception base class catches network errors,
# timeouts, and 4xx/5xx status errors so one broken blog logs a warning and
# skips instead of aborting the whole daily run — without catching bare
# `Exception` (which would hide programming bugs like TypeError)?
# Docs: https://www.python-httpx.org/exceptions/
FETCH_ERROR: type[Exception] = httpx.HTTPError


def _text(entry: Mapping[str, Any], key: str) -> str:
    value = entry.get(key)
    return value.strip() if isinstance(value, str) else ""


def parse_feed(
    content: bytes | str,
    source: str,
    *,
    base_url: str | None = None,
    content_type: str | None = None,
) -> list[FeedItem]:
    """Parse an RSS or Atom document into normalized FeedItem values."""
    # LEARN [PY]: feedparser normalizes RSS 2.0 (<guid>, <description>) and
    # Atom 1.0 (<id>, <summary>) onto the same entry keys (`id`, `summary`).
    # Passing raw bytes + response headers lets feedparser honor the XML
    # encoding declaration (e.g. ISO-8859-1) and resolve relative Atom links
    # against the final post-redirect URI.
    response_headers: dict[str, str] = {}
    effective_base = base_url or source
    if effective_base:
        response_headers["content-location"] = effective_base
    if content_type:
        response_headers["content-type"] = content_type

    parsed = feedparser.parse(
        content,
        response_headers=response_headers or None,
    )
    entries = parsed.get("entries") or []
    if parsed.get("bozo") and not entries:
        logger.warning(
            "Malformed feed from %s: %s", source, parsed.bozo_exception
        )
        return []

    items: list[FeedItem] = []
    for entry in entries:
        url = _text(entry, "link")
        guid = _text(entry, "id") or None
        if not url and not guid:
            continue
        published = _text(entry, "published") or _text(entry, "updated") or None
        items.append(
            FeedItem(
                source=source,
                url=url,
                title=_text(entry, "title"),
                summary=_text(entry, "summary"),
                guid=guid,
                published=published,
            )
        )
    return items


def fetch_feed(
    url: str,
    *,
    client: httpx.Client | None = None,
    timeout: float = DEFAULT_TIMEOUT,
) -> list[FeedItem]:
    """Fetch one feed over HTTP(S) and parse its entries."""
    # LEARN [PY]: unlike `requests`, httpx does NOT follow redirects by default,
    # and does not raise on 4xx/5xx unless you call `raise_for_status()`. Both
    # matter here: blogs redirect feed URLs, and a 500 HTML page shouldn't be
    # silently parsed as an empty feed.
    if client is not None:
        response = client.get(url, timeout=timeout, follow_redirects=True)
        response.raise_for_status()
        return parse_feed(
            response.content,
            source=url,
            base_url=str(response.url),
            content_type=response.headers.get("content-type"),
        )

    with httpx.Client(
        timeout=timeout,
        follow_redirects=True,
        headers={"User-Agent": USER_AGENT},
    ) as own_client:
        response = own_client.get(url)
        response.raise_for_status()
        return parse_feed(
            response.content,
            source=url,
            base_url=str(response.url),
            content_type=response.headers.get("content-type"),
        )


def fetch_feeds(
    urls: Sequence[str],
    *,
    client: httpx.Client | None = None,
    timeout: float = DEFAULT_TIMEOUT,
) -> list[FeedItem]:
    """Fetch multiple feeds, skipping any single feed that fails over HTTP."""
    if client is not None:
        return _fetch_all(urls, client=client, timeout=timeout)

    with httpx.Client(
        timeout=timeout,
        follow_redirects=True,
        headers={"User-Agent": USER_AGENT},
    ) as own_client:
        return _fetch_all(urls, client=own_client, timeout=timeout)


def _fetch_all(
    urls: Sequence[str],
    *,
    client: httpx.Client,
    timeout: float,
) -> list[FeedItem]:
    items: list[FeedItem] = []
    for url in urls:
        try:
            items.extend(fetch_feed(url, client=client, timeout=timeout))
        except FETCH_ERROR as exc:
            logger.warning("Skipping feed %s: %s", url, exc)
    return items
