from digest.dedupe import canonicalize_url, dedupe_key
from digest.feeds import fetch_feed, fetch_feeds, parse_feed
from digest.models import FeedItem
from digest.store import SeenStore

__all__ = [
    "FeedItem",
    "SeenStore",
    "canonicalize_url",
    "dedupe_key",
    "fetch_feed",
    "fetch_feeds",
    "main",
    "parse_feed",
]


def main() -> None:
    print("digest CLI wired in phase 16")
