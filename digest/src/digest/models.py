from dataclasses import dataclass


# LEARN [PY]: frozen=True makes FeedItem immutable (like TS `Readonly<T>`) and
# hashable; slots=True avoids a per-instance __dict__ and catches typos in
# attribute names.
@dataclass(frozen=True, slots=True)
class FeedItem:
    source: str
    url: str
    title: str
    summary: str
    guid: str | None = None
    published: str | None = None
