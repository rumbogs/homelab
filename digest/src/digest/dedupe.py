from urllib.parse import parse_qsl, urlencode, urlsplit, urlunsplit

from digest.models import FeedItem

TRACKING_PARAMS: frozenset[str] = frozenset(
    {"ref", "fbclid", "gclid", "mc_cid", "mc_eid"}
)


def _is_tracking_param(name: str) -> bool:
    """Return True for `utm_*` and other known tracking query parameters."""
    # TODO(you) [PY]: decide which query parameters are tracking noise to drop.
    # Dropping *all* query params merges distinct posts (`?id=1` vs `?id=2`);
    # keeping *all* of them lets `?utm_source=rss` defeat deduplication.
    # Return True when `name.lower()` starts with `"utm_"` OR is in
    # `TRACKING_PARAMS`.
    return name.lower().startswith("utm_") or name.lower() in TRACKING_PARAMS


def canonicalize_url(url: str) -> str:
    """Normalize a URL so tracking noise doesn't defeat deduplication."""
    parts = urlsplit(url.strip())
    scheme = parts.scheme.lower()
    netloc = parts.netloc.lower()
    path = parts.path.rstrip("/")

    kept_params = sorted(
        (k, v)
        for k, v in parse_qsl(parts.query, keep_blank_values=True)
        if not _is_tracking_param(k)
    )

    query = urlencode(kept_params)
    return urlunsplit((scheme, netloc, path, query, ""))


def dedupe_key(item: FeedItem) -> str:
    """Return a stable key identifying an article across runs and feeds."""
    url = item.url.strip()
    guid = (item.guid or "").strip()
    if not url and not guid:
        raise ValueError("FeedItem requires either url or guid")

    # TODO(you) [PY]: choose the primary dedupe key and its fallback.
    # RSS `<guid>` and Atom `<id>` are only unique within one feed, so two
    # feeds linking to the same blog post have different GUIDs; on the other
    # hand, some entries omit `<link>` and only provide `<guid>` (which must be
    # namespaced by feed source so local IDs like "42" don't collide across
    # feeds). Return `canonicalize_url(url)` when `url` is non-empty, otherwise
    # `f"guid:{canonicalize_url(item.source)}#{guid}"`.
    return (
        canonicalize_url(url)
        if url
        else f"guid:{canonicalize_url(item.source)}#{guid}"
    )
