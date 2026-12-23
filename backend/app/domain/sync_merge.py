"""Which version of a synced record wins. Nothing else in the backend compares these timestamps."""

from dataclasses import dataclass
from datetime import datetime, timedelta

MAX_CLOCK_LEAD = timedelta(hours=24)


@dataclass(frozen=True)
class Version:
    updated_at: datetime
    deleted: bool


def incoming_wins(stored: Version | None, incoming: Version) -> bool:
    """The later edit wins. At the same instant a delete beats a live record, and anything else
    keeps what is stored, so the result never depends on arrival order and a replay does nothing."""
    if stored is None:
        return True
    if incoming.updated_at != stored.updated_at:
        return incoming.updated_at > stored.updated_at
    return incoming.deleted and not stored.deleted


def is_too_far_ahead(updated_at: datetime, now: datetime) -> bool:
    """A phone clock far in the future would win every later edit."""
    return updated_at - now > MAX_CLOCK_LEAD
