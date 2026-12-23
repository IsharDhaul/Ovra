import json
from collections.abc import Iterator
from contextlib import contextmanager
from typing import Any
from uuid import UUID

from sqlalchemy import Connection, Engine, create_engine, text
from sqlalchemy.engine import make_url
from sqlalchemy.orm import DeclarativeBase

from app.config import get_settings


class Base(DeclarativeBase):
    """Base for ORM models. Tables are created by Supabase migrations in supabase/migrations/,
    never by create_all(), so row-level security stays the single source of access rules."""


def make_engine(url: str | None = None, **options: Any) -> Engine:
    """An engine for `url`, or for DATABASE_URL. Connects on first use, not here."""
    if url is None:
        configured = get_settings().database_url
        if configured is None:
            raise RuntimeError("DATABASE_URL is not set; see backend/.env.example")
        url = configured.get_secret_value()
    return create_engine(
        make_url(url).set(drivername="postgresql+psycopg"),
        pool_pre_ping=True,
        # Error messages would otherwise carry what someone logged.
        hide_parameters=True,
        # user_transaction reads after taking its lock, so each statement needs a fresh snapshot.
        isolation_level="READ COMMITTED",
        # Supabase's transaction pooler can't keep prepared statements between transactions.
        connect_args={"prepare_threshold": None, "connect_timeout": 5},
        **options,
    )


_BECOME_USER = text("set local role authenticated")
# auth.uid() reads the older setting first, so both are set.
_CLAIM = text(
    "select set_config('request.jwt.claims', :claims, true), "
    "set_config('request.jwt.claim.sub', :user_id, true)"
)
_LOCK = text("select pg_advisory_xact_lock(hashtextextended(:user_id, 0))")


@contextmanager
def user_transaction(engine: Engine, user_id: UUID) -> Iterator[Connection]:
    """One transaction as this user, under row-level security, one at a time per user.

    The backend's own login would skip row-level security. The role, the user's id and the lock
    all end with the transaction, so a pooled connection never carries one user into the next.
    """
    claims = json.dumps({"sub": str(user_id), "role": "authenticated"})
    with engine.begin() as connection:
        connection.execute(_BECOME_USER)
        connection.execute(_CLAIM, {"claims": claims, "user_id": str(user_id)})
        connection.execute(_LOCK, {"user_id": str(user_id)})
        yield connection
