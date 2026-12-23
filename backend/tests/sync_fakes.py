"""An in-memory store and small helpers for the sync tests.

The fake only keeps rows and simulates refusals. Which version wins is decided by the real code.
"""

import copy
import json
from collections.abc import Collection, Iterator
from contextlib import contextmanager
from datetime import UTC, datetime
from pathlib import Path
from typing import Any
from uuid import UUID

from fastapi.testclient import TestClient

from app.config import Settings
from app.main import create_app
from app.sync.schemas import RECORD_TYPES, Kind, Record
from app.sync.store import IdUnavailable, StoreUnavailable

FIXTURE = Path(__file__).resolve().parents[2] / "fixtures" / "training_sync.json"
USER = UUID("00000000-0000-4000-8000-000000000001")
OTHER_USER = UUID("00000000-0000-4000-8000-000000000002")
TOKEN = "test-token-that-is-long-enough-0123456789"
NOW = datetime(2026, 12, 22, 12, 0, tzinfo=UTC)
URL = "/v1/sync/workouts"
LISTS = ("exercises", "workouts", "workout_exercises", "sets")

BENCH, PULL_UP, CUSTOM = (f"00000000-0000-4000-8000-000000000{n}" for n in (301, 302, 303))
CUSTOM_EXERCISE = "00000000-0000-4000-8000-000000000101"
WORKOUT = "00000000-0000-4000-8000-000000000201"
BENCH_SET = "00000000-0000-4000-8000-000000000402"

# Not in the fixture: every exercise named in fixtures/ has to be in the library.
CUSTOM_PART: dict[str, list[dict[str, Any]]] = {
    "exercises": [
        {
            "id": "00000000-0000-4000-8000-000000000101",
            "name": "Single-arm cable press",
            "is_custom": True,
            "primary_muscles": ["chest"],
            "secondary_muscles": ["triceps", "front_delts"],
            "equipment": "cable",
            "movement_pattern": "horizontal_push",
            "load_type": "external",
            "is_unilateral": True,
            "based_on_exercise_id": "barbell_bench_press",
            "created_at": "2026-12-01T18:00:00.000Z",
            "updated_at": "2026-12-01T18:00:00.000Z",
            "deleted_at": None,
        }
    ],
    "workout_exercises": [
        {
            "id": "00000000-0000-4000-8000-000000000303",
            "workout_id": "00000000-0000-4000-8000-000000000201",
            "exercise_id": "00000000-0000-4000-8000-000000000101",
            "position": 2,
            "superset_group": None,
            "notes": "",
            "created_at": "2026-12-21T22:33:00.000Z",
            "updated_at": "2026-12-21T22:33:00.000Z",
            "deleted_at": None,
        }
    ],
    "sets": [
        {
            "id": "00000000-0000-4000-8000-000000000406",
            "workout_exercise_id": "00000000-0000-4000-8000-000000000303",
            "position": 0,
            "kind": "working",
            "entered_unit": "lb",
            "weight_kg": 20.41165665,
            "reps": 12,
            "rir": 2,
            "side": "left",
            "completed_at": "2026-12-21T22:46:07.120Z",
            "created_at": "2026-12-21T22:46:07.120Z",
            "updated_at": "2026-12-21T22:46:07.120Z",
            "deleted_at": None,
        },
        {
            "id": "00000000-0000-4000-8000-000000000407",
            "workout_exercise_id": "00000000-0000-4000-8000-000000000303",
            "position": 0,
            "kind": "working",
            "entered_unit": "lb",
            "weight_kg": 20.41165665,
            "reps": 11,
            "rir": 1,
            "side": "right",
            "completed_at": "2026-12-21T22:47:07.120Z",
            "created_at": "2026-12-21T22:47:07.120Z",
            "updated_at": "2026-12-21T22:47:07.120Z",
            "deleted_at": None,
        },
    ],
}


def new_id(n: int) -> str:
    return f"00000000-0000-4000-9000-{n:012d}"


def push_day() -> dict[str, list[dict[str, Any]]]:
    """The shared fixture plus a one-arm custom exercise, logged left and right."""
    batch = json.loads(FIXTURE.read_text())["batch"]
    for name, records in copy.deepcopy(CUSTOM_PART).items():
        batch[name] += records
    return batch


def find(batch: dict[str, list[dict[str, Any]]], record_id: str) -> dict[str, Any]:
    return next(r for name in LISTS for r in batch.get(name, []) if r["id"] == record_id)


class FakeSession:
    def __init__(self, store: "FakeStore", user_id: UUID) -> None:
        self.store = store
        self.user_id = user_id

    def load(self, kind: Kind, ids: Collection[UUID]) -> dict[UUID, Record]:
        rows = self.store.rows[kind]
        return {i: rows[i][1] for i in ids if i in rows and rows[i][0] == self.user_id}

    def template_ids(self, ids: Collection[UUID]) -> set[UUID]:
        return {i for i in ids if (self.user_id, i) in self.store.templates}

    def exercises_in_workouts(self, ids: Collection[UUID]) -> set[UUID]:
        used = {
            record.exercise_id
            for owner, record in self.store.rows["workout_exercise"].values()
            if owner == self.user_id
        }
        return {i for i in ids if str(i) in used}

    def upsert(self, kind: Kind, record: Record) -> None:
        if self.store.writes_left == 0:
            raise StoreUnavailable("connection lost")
        if self.store.writes_left is not None:
            self.store.writes_left -= 1
        rows = self.store.rows[kind]
        if record.id in rows and rows[record.id][0] != self.user_id:
            raise IdUnavailable
        rows[record.id] = (self.user_id, record)


class FakeStore:
    def __init__(self) -> None:
        self.rows: dict[Kind, dict[UUID, tuple[UUID, Record]]] = {k: {} for k in RECORD_TYPES}
        self.templates: set[tuple[UUID, UUID]] = set()
        self.writes_left: int | None = None
        self.transactions = 0

    @contextmanager
    def transaction(self, user_id: UUID) -> Iterator[FakeSession]:
        self.transactions += 1
        before = copy.deepcopy(self.rows)
        try:
            yield FakeSession(self, user_id)
        except BaseException:
            self.rows = before
            raise

    def get(self, kind: Kind, record_id: str) -> Record:
        return self.rows[kind][UUID(record_id)][1]

    def count(self) -> int:
        return sum(len(rows) for rows in self.rows.values())


def settings(**values: Any) -> Settings:
    """Settings that ignore the developer's own backend env file."""
    return Settings(_env_file=None, **values)


def dev_settings() -> Settings:
    return settings(ovra_env="development", ovra_dev_user_id=USER, ovra_dev_token=TOKEN)


class Phone:
    """Sends batches the way the app will."""

    def __init__(self, store: FakeStore | None, now: datetime = NOW) -> None:
        self.store = store
        app = create_app(settings=dev_settings(), store=store, now=lambda: now)
        self.client = TestClient(app, headers={"Authorization": f"Bearer {TOKEN}"})

    def post(self, batch: Any):
        # json.dumps writes NaN as NaN, which httpx's own encoder refuses to send.
        return self.client.post(URL, content=json.dumps(batch))

    def sync(self, batch: Any) -> list[dict[str, Any]]:
        response = self.post(batch)
        assert response.status_code == 200, response.text
        return response.json()["results"]

    def sync_one(self, name: str, record: dict[str, Any]) -> dict[str, Any]:
        [result] = self.sync({name: [record]})
        return result


def statuses(results: list[dict[str, Any]]) -> list[str]:
    return [r["status"] for r in results]
