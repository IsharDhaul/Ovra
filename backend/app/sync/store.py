"""Where synced records are kept: what the service needs, and the Postgres version of it."""

import logging
from collections.abc import Collection, Iterator
from contextlib import AbstractContextManager, contextmanager
from datetime import UTC, datetime
from typing import Any, Protocol
from uuid import UUID

from sqlalchemy import (
    ARRAY,
    Boolean,
    Column,
    Connection,
    DateTime,
    Double,
    Engine,
    Integer,
    MetaData,
    Table,
    Text,
    Uuid,
    select,
)
from sqlalchemy.dialects.postgresql import insert
from sqlalchemy.exc import DBAPIError, SQLAlchemyError

from app.db import user_transaction
from app.sync.schemas import LIST_NAMES, RECORD_TYPES, Kind, Record

logger = logging.getLogger(__name__)


class StoreUnavailable(Exception):
    """The database can't be used. Nothing was stored; the phone sends the batch again."""


class IdUnavailable(Exception):
    """The store refused this id because the row is not this user's."""


class RecordRefused(Exception):
    """A table refused this record's values. The service's own checks should catch it first."""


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
        """Insert or replace one row. Raises IdUnavailable or RecordRefused, and either one leaves
        the other rows alone."""
        ...


class SyncStore(Protocol):
    def transaction(self, user_id: UUID) -> AbstractContextManager[SyncSession]:
        """All or nothing, and one at a time per user. Raises StoreUnavailable."""
        ...


class NoStore:
    """Used when no database is configured: every sync answers 503."""

    def transaction(self, user_id: UUID) -> AbstractContextManager[SyncSession]:
        raise StoreUnavailable("no sync store is configured")


# ---------------------------------------------------------------- Postgres

_metadata = MetaData(schema="public")


def _table(name: str, *columns: Column[Any]) -> Table:
    """The tables themselves come from supabase/migrations/; this only names their columns."""
    return Table(
        name,
        _metadata,
        Column("id", Uuid, primary_key=True),
        Column("user_id", Uuid),
        *columns,
        Column("created_at", DateTime(timezone=True)),
        Column("updated_at", DateTime(timezone=True)),
        Column("deleted_at", DateTime(timezone=True)),
    )


TABLES: dict[Kind, Table] = {
    "exercise": _table(
        LIST_NAMES["exercise"],
        Column("is_custom", Boolean),
        Column("name", Text),
        Column("primary_muscles", ARRAY(Text)),
        Column("secondary_muscles", ARRAY(Text)),
        Column("equipment", Text),
        Column("movement_pattern", Text),
        Column("load_type", Text),
        Column("is_unilateral", Boolean),
        Column("based_on_exercise_id", Text),
    ),
    "workout": _table(
        LIST_NAMES["workout"],
        Column("template_id", Uuid),
        Column("started_at", DateTime(timezone=True)),
        Column("ended_at", DateTime(timezone=True)),
        Column("time_zone", Text),
        Column("notes", Text),
    ),
    "workout_exercise": _table(
        LIST_NAMES["workout_exercise"],
        Column("workout_id", Uuid),
        Column("exercise_id", Text),
        Column("position", Integer),
        Column("superset_group", Integer),
        Column("notes", Text),
    ),
    "set": _table(
        LIST_NAMES["set"],
        Column("workout_exercise_id", Uuid),
        Column("position", Integer),
        Column("kind", Text),
        Column("entered_unit", Text),
        Column("weight_kg", Double),
        Column("reps", Integer),
        Column("rir", Integer),
        Column("side", Text),
        Column("completed_at", DateTime(timezone=True)),
    ),
}
_TEMPLATES = Table("templates", _metadata, Column("id", Uuid), Column("user_id", Uuid))
_FIXED = {"id", "user_id", "created_at"}


class PostgresStore:
    def __init__(self, engine: Engine) -> None:
        self.engine = engine

    @contextmanager
    def transaction(self, user_id: UUID) -> Iterator[SyncSession]:
        try:
            with user_transaction(self.engine, user_id) as connection:
                yield _PostgresSession(connection, user_id)
        except SQLAlchemyError as error:
            # Only the type and code: Postgres repeats the row's values in its messages.
            logger.error("sync store failed: %s %s", type(error).__name__, _sqlstate(error))
            raise StoreUnavailable("the sync transaction failed") from error


class _PostgresSession:
    """Filters by user as well as relying on row-level security, so neither stands alone."""

    def __init__(self, connection: Connection, user_id: UUID) -> None:
        self._connection = connection
        self._user_id = user_id

    def load(self, kind: Kind, ids: Collection[UUID]) -> dict[UUID, Record]:
        if not ids:
            return {}
        table, model = TABLES[kind], RECORD_TYPES[kind]
        columns = [c for c in table.c if c.name != "user_id"]
        query = select(*columns).where(table.c.user_id == self._user_id, table.c.id.in_(list(ids)))
        rows = self._connection.execute(query).mappings()
        # Not validated again: these values were checked on the way in, and by the tables.
        records = [model.model_construct(**{k: _utc(v) for k, v in row.items()}) for row in rows]
        return {record.id: record for record in records}

    def template_ids(self, ids: Collection[UUID]) -> set[UUID]:
        if not ids:
            return set()
        owned = _TEMPLATES.c.user_id == self._user_id
        query = select(_TEMPLATES.c.id).where(owned, _TEMPLATES.c.id.in_(list(ids)))
        return set(self._connection.execute(query).scalars())

    def exercises_in_workouts(self, ids: Collection[UUID]) -> set[UUID]:
        if not ids:
            return set()
        links = TABLES["workout_exercise"]
        query = (
            select(links.c.exercise_id)
            .where(links.c.user_id == self._user_id, links.c.exercise_id.in_([str(i) for i in ids]))
            .distinct()
        )
        return {UUID(exercise_id) for exercise_id in self._connection.execute(query).scalars()}

    def upsert(self, kind: Kind, record: Record) -> None:
        statement = insert(TABLES[kind]).values(user_id=self._user_id, **record.model_dump())
        replaced = {c.name: c for c in statement.excluded if c.name not in _FIXED}
        try:
            with self._connection.begin_nested():
                self._connection.execute(
                    statement.on_conflict_do_update(index_elements=["id"], set_=replaced)
                )
        except DBAPIError as error:
            if _is_someone_elses_row(error):
                raise IdUnavailable from error
            if _is_bad_value(error):
                logger.error("a table check refused a synced %s: %s", kind, _sqlstate(error))
                raise RecordRefused from error
            raise


def _utc(value: Any) -> Any:
    """Postgres answers in the session's time zone; the same instant, but records use UTC."""
    return value.astimezone(UTC) if isinstance(value, datetime) else value


def _sqlstate(error: SQLAlchemyError) -> str | None:
    return getattr(getattr(error, "orig", None), "sqlstate", None)


def _is_someone_elses_row(error: DBAPIError) -> bool:
    """Postgres refuses an upsert onto a row the policies hide. The same code also covers missing
    grants and a missing user id, where the phone must keep trying, so the wording decides. If the
    wording ever changes, the batch is retried instead of a record being given up."""
    first_line = str(error.orig).split("\n", 1)[0]
    return (
        _sqlstate(error) == "42501"
        and "row-level security policy" in first_line
        and "(USING expression)" in first_line
    )


def _is_bad_value(error: DBAPIError) -> bool:
    """Data exceptions and check violations: about this row's values, so no retry helps.
    Not a foreign key: the service has checked the parents, which leaves a missing user. Not a
    not-null violation: records always fill their columns, so the tables have changed."""
    code = _sqlstate(error) or ""
    return code.startswith("22") or code == "23514"
