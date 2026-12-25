"""DB1-DB6 of docs/features/workout-sync.md: the sync store on a real Postgres. Risks R5 and R12.

    supabase init         # once: the repo has no supabase/config.toml yet
    supabase start        # applies supabase/migrations/
    OVRA_TEST_DATABASE_URL=postgresql://postgres:postgres@127.0.0.1:54322/postgres \
        uv run pytest -m slow tests/test_sync_db.py

Without that variable these fail; they never skip. Each test makes its own users and removes them.
"""

import json
import os
import re
import threading
from uuid import UUID, uuid4

import pytest
from fastapi.testclient import TestClient
from sqlalchemy import text
from sqlalchemy.engine import make_url
from sync_fakes import NOW, TOKEN, URL, push_day, settings, statuses

from app.db import make_engine, user_transaction
from app.main import create_app
from app.sync.schemas import SetRecord, WorkoutExerciseRecord
from app.sync.store import PostgresStore, RecordRefused, StoreUnavailable

LATER = "2026-12-22T08:00:00.123456Z"
LATEST = "2026-12-22T09:00:00.654321Z"
VARIABLE = "OVRA_TEST_DATABASE_URL"


def local_url(value: str | None) -> str:
    """These tests write and delete rows, so only a database on this machine will do."""
    if not value:
        pytest.fail(f"{VARIABLE} is not set: these tests need a local Supabase (supabase start)")
    url = make_url(value)
    if url.host not in ("localhost", "127.0.0.1", "::1") or url.query:
        pytest.fail(f"{VARIABLE} must point at localhost, with no extra options")
    return value


@pytest.mark.parametrize(
    "value",
    [
        None,
        "",
        "postgresql://u:p@db.example.com/postgres",
        "postgresql://u:p@localhost.example.com/postgres",
        "postgresql://u:p@localhost/postgres?host=db.example.com",
        "postgresql:///postgres",
    ],
)
def test_only_a_local_database_is_accepted(value):
    with pytest.raises(pytest.fail.Exception):
        local_url(value)


def fresh_push_day():
    """push_day() with ids nobody has used, so runs never meet each other's rows."""
    ids: dict[str, str] = {}
    pattern = r"00000000-0000-4000-8000-[0-9]{12}"
    body = json.dumps(push_day())
    return json.loads(re.sub(pattern, lambda m: ids.setdefault(m[0], str(uuid4())), body))


class Database:
    def __init__(self, url: str) -> None:
        # One connection, so a later transaction reuses the one a sync just used.
        self.engine = make_engine(url, pool_size=1, max_overflow=0)
        self.admin = make_engine(url)
        self.store = PostgresStore(make_engine(url))
        self.users: list[UUID] = []

    def add_user(self) -> UUID:
        user_id = uuid4()
        self.run("insert into auth.users (id) values (:id)", id=user_id)
        self.users.append(user_id)
        return user_id

    def run(self, sql: str, **params):
        with self.admin.begin() as connection:
            result = connection.execute(text(sql), params)
            return [dict(row) for row in result.mappings()] if result.returns_rows else []

    def rows(self, table: str, user_id: UUID):
        return self.run(f"select * from public.{table} where user_id = :u order by id", u=user_id)

    def everything(self, user_id: UUID):
        names = ("exercises", "workouts", "workout_exercises", "sets")
        return {name: self.rows(name, user_id) for name in names}

    def sync(self, user_id: UUID, batch):
        app = create_app(
            settings=settings(
                ovra_env="development", ovra_dev_user_id=user_id, ovra_dev_token=TOKEN
            ),
            store=self.store,
            now=lambda: NOW,
        )
        headers = {"Authorization": f"Bearer {TOKEN}"}
        response = TestClient(app).post(URL, json=batch, headers=headers)
        assert response.status_code == 200, response.text
        return response.json()["results"]

    def close(self) -> None:
        for user_id in self.users:
            self.run("delete from auth.users where id = :id", id=user_id)
        for engine in (self.engine, self.admin, self.store.engine):
            engine.dispose()


@pytest.fixture
def db():
    database = Database(local_url(os.environ.get(VARIABLE)))
    yield database
    database.close()


# DB1
@pytest.mark.slow
def test_requests_run_as_authenticated_with_the_users_id(db):
    who = text(
        "select current_user::text as role, auth.uid() as uid, pg_backend_pid() as pid, "
        "nullif(current_setting('request.jwt.claims', true), '') as claims"
    )
    user = db.add_user()

    def after():
        with db.engine.begin() as connection:
            return connection.execute(who).mappings().one()

    before = after()
    with user_transaction(db.engine, user) as connection:
        during = connection.execute(who).mappings().one()
    assert (during["role"], during["uid"]) == ("authenticated", user)

    clean = after()
    assert clean["pid"] == during["pid"], "the pool gave out another connection"
    assert clean["role"] == before["role"] != "authenticated"
    assert (clean["uid"], clean["claims"]) == (None, None)

    with pytest.raises(KeyError), user_transaction(db.engine, user):
        raise KeyError
    assert after() == clean


# DB2
@pytest.mark.slow
def test_another_users_id_or_parent_is_refused(db):
    mine, theirs = db.add_user(), db.add_user()
    batch = fresh_push_day()
    db.sync(theirs, batch)
    before = db.everything(theirs)

    later = [{**batch["workouts"][0], "notes": "mine now", "updated_at": LATEST}]
    [taken] = db.sync(mine, {"workouts": later})
    assert (taken["status"], taken["code"]) == ("rejected", "id_unavailable")
    link = {**batch["workout_exercises"][0], "id": str(uuid4())}
    [orphan] = db.sync(mine, {"workout_exercises": [link]})
    assert orphan["code"] == "missing_parent"

    # Past the service's own checks, the two-column foreign key still refuses it.
    with pytest.raises(StoreUnavailable), db.store.transaction(mine) as session:
        session.upsert("workout_exercise", WorkoutExerciseRecord.model_validate(link))
    with db.store.transaction(mine) as session:
        assert session.load("workout", {UUID(batch["workouts"][0]["id"])}) == {}

    # Nor does row-level security show the rows without the store's own user filter.
    with user_transaction(db.engine, mine) as connection:
        assert connection.execute(text("select count(*) from public.sets")).scalar_one() == 0
    assert db.everything(theirs) == before
    assert not any(db.everything(mine).values())


# DB3
@pytest.mark.slow
def test_replaying_same_batch_creates_no_duplicates_in_postgres(db):
    user, batch = db.add_user(), fresh_push_day()
    assert set(statuses(db.sync(user, batch))) == {"applied"}
    stored = db.everything(user)
    assert {name: len(rows) for name, rows in stored.items()} == {
        name: len(records) for name, records in batch.items()
    }
    assert set(statuses(db.sync(user, batch))) == {"superseded"}
    assert db.everything(user) == stored


# DB4
@pytest.mark.slow
def test_two_simultaneous_batches_keep_the_later_edit(db):
    user, batch = db.add_user(), fresh_push_day()
    db.sync(user, batch)
    record = batch["sets"][1]
    later = SetRecord.model_validate({**record, "reps": 12, "updated_at": LATEST})
    older = {**record, "reps": 3, "updated_at": LATER}
    results = []

    # The older edit arrives while the later one is written but not yet committed.
    other = threading.Thread(target=lambda: results.extend(db.sync(user, {"sets": [older]})))
    with db.store.transaction(user) as session:
        session.upsert("set", later)
        other.start()
        other.join(timeout=1)
        assert other.is_alive(), "the second batch did not wait for the first"
    other.join(timeout=10)
    assert statuses(results) == ["superseded"]
    [row] = [r for r in db.rows("sets", user) if r["id"] == later.id]
    assert row["reps"] == 12


# DB5
@pytest.mark.slow
def test_weight_and_microseconds_round_trip(db):
    user, batch = db.add_user(), fresh_push_day()
    bench = batch["sets"][1]
    bench.update(weight_kg=225 * 0.45359237, updated_at=LATER)
    db.sync(user, batch)
    sent = {UUID(r["id"]): SetRecord.model_validate(r) for r in batch["sets"]}
    with db.store.transaction(user) as session:
        assert session.load("set", sent.keys()) == sent
    [row] = [r for r in db.rows("sets", user) if r["id"] == UUID(bench["id"])]
    assert row["weight_kg"] == 225 * 0.45359237
    assert row["updated_at"].microsecond == 123456
    assert -18.1436948 in {r["weight_kg"] for r in db.rows("sets", user)}


# DB6
@pytest.mark.slow
def test_a_refused_row_does_not_undo_the_others(db):
    mine, theirs = db.add_user(), db.add_user()
    batch = fresh_push_day()
    taken = {**batch["workouts"][0], "id": str(uuid4())}
    db.sync(theirs, {"workouts": [taken]})
    batch["workouts"].insert(0, {**taken, "updated_at": LATEST})
    results = db.sync(mine, batch)
    assert [r.get("code") for r in results if r["status"] != "applied"] == ["id_unavailable"]
    assert sum(len(rows) for rows in db.everything(mine).values()) == len(results) - 1

    # A value the tables refuse, past the service's own checks.
    good = SetRecord.model_validate({**batch["sets"][0], "id": str(uuid4())})
    with db.store.transaction(mine) as session:
        with pytest.raises(RecordRefused):
            session.upsert("set", good.model_copy(update={"id": uuid4(), "rir": 9}))
        session.upsert("set", good)
    assert good.id in {r["id"] for r in db.rows("sets", mine)}
