"""The shape of each record the phone sends."""

from datetime import UTC, datetime
from pathlib import Path
from typing import get_args

import pytest
from sql_schema import build_schema, load_migrations, string_literals
from sync_fakes import BENCH_SET, LISTS, WORKOUT, FakeStore, Phone, find, push_day

from app.sync import schemas
from app.sync.schemas import RECORD_TYPES

MIGRATIONS = Path(__file__).resolve().parents[2] / "supabase" / "migrations"
TABLES = dict(zip(RECORD_TYPES, LISTS, strict=True))


@pytest.fixture
def store():
    return FakeStore()


@pytest.fixture
def phone(store):
    return Phone(store)


@pytest.fixture(scope="module")
def tables():
    schema = build_schema(load_migrations(MIGRATIONS))
    return {kind: schema.tables[f"public.{name}"] for kind, name in TABLES.items()}


def test_instants_need_an_offset_and_zones_must_exist(phone, store):
    workout = find(push_day(), WORKOUT)
    for field, value in (
        ("started_at", "2026-12-21T22:30:00"),
        ("started_at", "2026-12-21"),
        ("started_at", 1797892200),
        ("started_at", "2026-13-21T22:30:00Z"),
        ("ended_at", "0001-01-01T00:00:00+14:00"),
        ("updated_at", "yesterday"),
        ("time_zone", "Mars/Base"),
        ("time_zone", ""),
        ("time_zone", "america/new_york"),
        ("time_zone", "../../etc/passwd"),
    ):
        result = phone.sync_one("workouts", {**workout, field: value})
        assert (result["status"], result.get("field")) == ("rejected", field), value

    # Clocks went back in New York at 06:00 UTC: 01:30 happens twice, 90 real minutes apart here.
    night = {
        **workout,
        "started_at": "2026-11-01T01:15:00.123456-04:00",
        "ended_at": "2026-11-01T01:45:00-05:00",
    }
    assert phone.sync_one("workouts", night)["status"] == "applied"
    row = store.get("workout", WORKOUT)
    assert row.started_at == datetime(2026, 11, 1, 5, 15, 0, 123456, tzinfo=UTC)
    assert row.ended_at == datetime(2026, 11, 1, 6, 45, tzinfo=UTC)
    assert row.time_zone == "America/New_York"


def test_fields_must_match_exactly(phone, store):
    record = find(push_day(), BENCH_SET)
    for extra in ("user_id", "weight_lb"):
        result = phone.sync_one("sets", {**record, extra: "x"})
        assert (result["code"], result.get("field")) == ("invalid", None)
    for field in record:
        partial = {k: v for k, v in record.items() if k != field}
        result = phone.sync_one("sets", partial)
        assert (result["code"], result["field"]) == ("invalid", field)
    assert store.count() == 0


def test_record_fields_match_the_migrations(tables):
    for kind, model in RECORD_TYPES.items():
        columns = {n: not c.not_null for n, c in tables[kind].columns.items() if n != "user_id"}
        columns["id"] = False  # a primary key is never null, whether or not it says so
        fields = {n: type(None) in get_args(f.annotation) for n, f in model.model_fields.items()}
        assert fields == columns, kind
        assert all(f.is_required() for f in model.model_fields.values()), kind


@pytest.mark.parametrize(
    "allowed,kind,check",
    [
        (schemas.Muscle, "exercise", "exercises_primary_muscles_known"),
        (schemas.Muscle, "exercise", "exercises_secondary_muscles_known"),
        (schemas.Equipment, "exercise", "exercises_equipment_known"),
        (schemas.MovementPattern, "exercise", "exercises_movement_pattern_known"),
        (schemas.LoadType, "exercise", "exercises_load_type_known"),
        (schemas.SetKind, "set", "sets_kind_known"),
        (schemas.WeightUnit, "set", "sets_entered_unit_known"),
        (schemas.Side, "set", "sets_side_known"),
    ],
)
def test_allowed_values_match_the_migrations(tables, allowed, kind, check):
    assert set(get_args(allowed)) == string_literals(tables[kind].checks[check])
