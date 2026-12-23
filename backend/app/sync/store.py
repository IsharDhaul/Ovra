"""What the sync service needs from storage. The Postgres version is `workout-sync-store`."""

from collections.abc import Collection
from contextlib import AbstractContextManager
from typing import Protocol
from uuid import UUID

from app.sync.schemas import Kind, Record


class StoreUnavailable(Exception):
    """The database can't be reached. Nothing was stored; the phone sends the batch again."""


class IdUnavailable(Exception):
    """The store refused this id because the row is not this user's."""


class SyncSession(Protocol):
    """One user's rows inside one transaction. Never returns another user's row."""

    def load(self, kind: Kind, ids: Collection[UUID]) -> dict[UUID, Record]: ...

    def template_ids(self, ids: Collection[UUID]) -> set[UUID]:
        """Which of these templates the user has, deleted ones included."""
        ...

    def exercises_in_workouts(self, ids: Collection[UUID]) -> set[UUID]:
        """Which of these custom exercises any stored workout uses."""
        ...

    def upsert(self, kind: Kind, record: Record) -> None:
        """Insert or replace one row. Raises IdUnavailable and leaves the other rows alone."""
        ...


class SyncStore(Protocol):
    def transaction(self, user_id: UUID) -> AbstractContextManager[SyncSession]:
        """All or nothing, and one at a time per user. Raises StoreUnavailable."""
        ...


class NoStore:
    """Used until the Postgres store exists: every sync answers 503."""

    def transaction(self, user_id: UUID) -> AbstractContextManager[SyncSession]:
        raise StoreUnavailable("no sync store is configured")
