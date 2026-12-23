"""The Postgres store against a connection that only records. Proves which SQL is sent and in what
order, not what Postgres does with it: that is test_sync_db.py, which needs a database."""

import json
import logging
from contextlib import contextmanager
from pathlib import Path
from uuid import UUID

import psycopg
import pytest
from pglast import parse_sql
from pydantic import SecretStr
from sql_schema import build_schema, load_migrations
from sqlalchemy.dialects.postgresql import asyncpg
from sqlalchemy.exc import DBAPIError, OperationalError
from sync_fakes import CUSTOM_EXERCISE, TOKEN, URL, USER, dev_settings, push_day

from app.db import make_engine, user_transaction
from app.main import create_app
from app.sync.store import TABLES, NoStore, PostgresStore

MIGRATIONS = Path(__file__).resolve().parents[2] / "supabase" / "migrations"
RLS_CONFLICT = 'new row violates row-level security policy (USING expression) for table "workouts"'


class Empty:
    """A result with no rows."""

    def mappings(self):
        return iter(())

    def scalars(self):
        return iter(())


class RecordingConnection:
    def __init__(self, log, failures):
        self.log = log
        self.failures = failures

    def execute(self, statement, parameters=None):
        compiled = statement.compile(
            dialect=asyncpg.dialect(), compile_kwargs={"render_postcompile": True}
        )
        sql = str(compiled)
        self.log.append((sql, {**compiled.params, **(parameters or {})}))
        for start, error in self.failures.items():
            if sql.startswith(start):
                raise error
        return Empty()

    @contextmanager
    def begin_nested(self):
        self.log.append(("SAVEPOINT", {}))
        try:
            yield
        except BaseException:
            self.log.append(("ROLLBACK TO SAVEPOINT", {}))
            raise
        self.log.append(("RELEASE SAVEPOINT", {}))


class RecordingEngine:
    def __init__(self, failures=None):
        self.log = []
        self.failures = failures or {}

    @contextmanager
    def begin(self):
        self.log.append(("BEGIN", {}))
        try:
            yield RecordingConnection(self.log, self.failures)
        except BaseException:
            self.log.append(("ROLLBACK", {}))
            raise
        self.log.append(("COMMIT", {}))

    @property
    def sql(self):
        return [sql for sql, _ in self.log]

    def tables_touched(self):
        return [sql for sql in self.sql if "public." in sql]


def refused(error_class, message="refused"):
    return DBAPIError("statement", {}, error_class(message))


def post(engine, batch):
    from fastapi.testclient import TestClient

    client = TestClient(create_app(settings=dev_settings(), store=PostgresStore(engine)))
    headers = {"Authorization": f"Bearer {TOKEN}"}
    return client.post(URL, json=batch, headers=headers)


@pytest.fixture(scope="module")
def migrated():
    return build_schema(load_migrations(MIGRATIONS)).tables


def test_every_transaction_becomes_the_user_first():
    engine = RecordingEngine()
    assert post(engine, push_day()).status_code == 200

    begin, role, claim, lock, *rest = engine.log
    assert begin[0] == "BEGIN"
    # `set local` and `true` both mean: gone when this transaction ends.
    assert role[0].lower() == "set local role authenticated"
    assert claim[0].count("set_config(") == claim[0].count(", true)") == 2
    assert json.loads(claim[1]["claims"]) == {"sub": str(USER), "role": "authenticated"}
    assert claim[1]["user_id"] == str(USER)
    assert "'request.jwt.claims'" in claim[0] and "'request.jwt.claim.sub'" in claim[0]
    assert "pg_advisory_xact_lock(" in lock[0]
    assert lock[1]["user_id"] == str(USER)
    assert not any("public." in sql for sql, _ in (role, claim, lock))
    assert any("public." in sql for sql, _ in rest)
    assert rest[-1][0] == "COMMIT"
    assert not any(word in sql.lower() for sql, _ in rest for word in ("role", "set_config"))


def test_the_same_setup_runs_for_every_request():
    engine = RecordingEngine()
    post(engine, push_day())
    first = engine.sql[:4]
    engine.log.clear()
    assert post(engine, {}).status_code == 200
    assert engine.sql[:4] == first


def test_an_error_inside_the_transaction_rolls_it_back():
    engine = RecordingEngine()
    with pytest.raises(KeyError), user_transaction(engine, USER):
        raise KeyError
    assert engine.sql[-1] == "ROLLBACK"


def test_columns_and_types_match_the_migrations(migrated):
    for table in TABLES.values():
        real = migrated[f"public.{table.name}"].columns
        types = {c.name: str(c.type.compile(dialect=asyncpg.dialect())).lower() for c in table.c}
        types = {n: t.replace("timestamp with time zone", "timestamptz") for n, t in types.items()}
        assert types == {name: column.type for name, column in real.items()}, table.name


def test_all_sql_parses_and_writes_only_the_users_rows():
    engine = RecordingEngine()
    post(engine, push_day())
    skip = ("BEGIN", "COMMIT", "SAVEPOINT", "RELEASE")
    for sql, params in engine.log:
        if not sql.startswith(skip):
            parse_sql(sql)
        if "public." in sql:
            owners = {v for k, v in params.items() if k.startswith("user_id")}
            assert owners == {USER}, sql


def test_writes_are_upserts_in_savepoints_parents_first():
    engine = RecordingEngine()
    post(engine, push_day())
    writes = [i for i, sql in enumerate(engine.sql) if sql.startswith("INSERT")]
    assert len(writes) == sum(len(records) for records in push_day().values())
    for i in writes:
        assert engine.sql[i - 1] == "SAVEPOINT"
        assert engine.sql[i + 1] == "RELEASE SAVEPOINT"
        head, update = engine.sql[i].split("ON CONFLICT (id) DO UPDATE SET")
        changed = {part.split("=")[0].strip() for part in update.split(",")}
        assert not changed & {"id", "user_id", "created_at"}
        assert {"updated_at", "deleted_at"} <= changed
    order = [engine.sql[i].split()[2] for i in writes]
    assert list(dict.fromkeys(order)) == [
        "public.exercises",
        "public.workouts",
        "public.workout_exercises",
        "public.sets",
    ]


def test_reads_come_before_writes_and_are_few():
    engine = RecordingEngine()
    post(engine, push_day())
    kinds = [sql.split()[0] for sql in engine.tables_touched()]
    reads = kinds.index("INSERT")
    assert "SELECT" not in kinds[reads:]
    assert reads <= 6

    engine.log.clear()
    post(engine, {})
    assert engine.tables_touched() == []


@pytest.mark.parametrize(
    "error,code,retry",
    [
        (refused(psycopg.errors.InsufficientPrivilege, RLS_CONFLICT), "id_unavailable", False),
        (refused(psycopg.errors.CheckViolation), "invalid", False),
        (refused(psycopg.errors.NumericValueOutOfRange), "invalid", False),
    ],
)
def test_a_refused_row_rejects_only_that_record(error, code, retry):
    engine = RecordingEngine({"INSERT INTO public.workouts": error})
    response = post(engine, push_day())
    assert response.status_code == 200
    by_type = {r["type"]: r for r in response.json()["results"]}
    assert by_type["exercise"]["status"] == "applied"
    assert (by_type["workout"]["code"], by_type["workout"]["retry"]) == (code, retry)
    assert by_type["workout_exercise"]["code"] == "missing_parent"
    assert "ROLLBACK TO SAVEPOINT" in engine.sql
    assert engine.sql[-1] == "COMMIT"


@pytest.mark.parametrize(
    "start,error",
    [
        # Wrong grants or a missing user claim must never look like "this id is taken": the phone
        # would give up on the record.
        ("INSERT", refused(psycopg.errors.InsufficientPrivilege, "permission denied for table x")),
        (
            "INSERT",
            refused(
                psycopg.errors.InsufficientPrivilege,
                'new row violates row-level security policy for table "x"\n'
                "DETAIL: row-level security policy (USING expression)",
            ),
        ),
        ("INSERT", refused(psycopg.errors.ForeignKeyViolation)),  # no such user in auth.users
        ("INSERT", refused(psycopg.errors.NotNullViolation)),  # a column this server doesn't know
        ("INSERT", OperationalError("statement", {}, psycopg.OperationalError("lost"))),
        ("INSERT", refused(psycopg.errors.DeadlockDetected)),
        ("SELECT public", refused(psycopg.errors.UndefinedTable)),
        ("set local", refused(psycopg.errors.InsufficientPrivilege, "permission denied to set")),
    ],
)
def test_any_other_failure_stores_nothing_and_asks_to_retry(start, error):
    engine = RecordingEngine({start: error})
    assert post(engine, push_day()).status_code == 503
    assert engine.sql[-1] == "ROLLBACK"


def test_database_errors_are_logged_without_logged_values(caplog):
    caplog.set_level(logging.DEBUG)
    error = refused(psycopg.errors.ForeignKeyViolation, "DETAIL: Key (notes)=(SECRET-NOTE)")
    response = post(RecordingEngine({"INSERT": error}), push_day())
    assert "SECRET-NOTE" not in caplog.text + response.text
    assert "23503" in caplog.text


@pytest.mark.parametrize("scheme", ["postgres", "postgresql", "postgresql+psycopg"])
def test_engine_uses_psycopg_and_hides_values(scheme):
    engine = make_engine(f"{scheme}://user:pw@localhost:54322/postgres")
    assert engine.dialect.driver == "psycopg"
    assert engine.hide_parameters
    assert "pw" not in repr(engine)


def test_the_postgres_store_is_used_when_a_database_is_configured():
    off, url = dev_settings(), SecretStr("postgresql://localhost:1/none")
    on = off.model_copy(update={"database_url": url})
    assert isinstance(create_app(settings=off).state.sync_store, NoStore)
    assert isinstance(create_app(settings=on).state.sync_store, PostgresStore)


def test_custom_exercises_are_looked_up_in_workouts_by_text_id():
    engine = RecordingEngine()
    with PostgresStore(engine).transaction(USER) as session:
        assert session.exercises_in_workouts({UUID(CUSTOM_EXERCISE)}) == set()
    [(sql, params)] = [entry for entry in engine.log if "public." in entry[0]]
    assert "public.workout_exercises" in sql
    assert CUSTOM_EXERCISE in params.values()
