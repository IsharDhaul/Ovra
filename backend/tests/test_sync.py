"""The sync endpoint against an in-memory store. Risk R5 in docs/TESTING.md."""

import json
import logging
from datetime import UTC, datetime, timedelta
from uuid import UUID

import pytest
from sync_fakes import (
    BENCH,
    BENCH_SET,
    CUSTOM_EXERCISE,
    LISTS,
    NOW,
    OTHER_USER,
    URL,
    USER,
    WORKOUT,
    FakeStore,
    Phone,
    find,
    new_id,
    push_day,
    statuses,
)

LATER = "2026-12-22T08:00:00.000Z"
LATEST = "2026-12-22T09:00:00.000Z"
EARLIER = "2026-12-01T08:00:00.000Z"


@pytest.fixture
def store():
    return FakeStore()


@pytest.fixture
def phone(store):
    return Phone(store)


@pytest.fixture
def synced(phone):
    phone.sync(push_day())
    return phone


def bench_set(**changes):
    return {**find(push_day(), BENCH_SET), **changes}


# ---------------------------------------------------------------- R5: duplicates and conflicts


def test_replaying_same_batch_creates_no_duplicates(phone, store):
    first = phone.sync(push_day())
    assert set(statuses(first)) == {"applied"}
    rows, count = {k: dict(v) for k, v in store.rows.items()}, store.count()
    assert count == sum(len(records) for records in push_day().values())

    second = phone.sync(push_day())
    assert set(statuses(second)) == {"superseded"}
    assert store.count() == count
    assert store.rows == rows


def test_later_edit_wins(synced, store):
    later = bench_set(reps=9, rir=None, updated_at=LATER)
    assert synced.sync_one("sets", later)["status"] == "applied"
    assert store.get("set", BENCH_SET).reps == 9
    assert store.get("set", BENCH_SET).rir is None

    before = store.get("set", BENCH_SET)
    earlier = bench_set(reps=3, updated_at=EARLIER)
    assert synced.sync_one("sets", earlier)["status"] == "superseded"
    assert store.get("set", BENCH_SET) == before


def test_delete_beats_older_edit(synced, store):
    gone = bench_set(updated_at=LATEST, deleted_at=LATEST)
    assert synced.sync_one("sets", gone)["status"] == "applied"
    assert synced.sync_one("sets", bench_set(reps=9, updated_at=LATER))["status"] == "superseded"
    assert store.get("set", BENCH_SET).deleted_at is not None


def test_unseen_tombstone_is_stored_and_blocks_older_copy(synced, store):
    record_id = new_id(1)
    live = bench_set(id=record_id, updated_at=LATER)
    tombstone = {**live, "updated_at": LATEST, "deleted_at": LATEST}
    assert synced.sync_one("sets", tombstone)["status"] == "applied"
    assert synced.sync_one("sets", live)["status"] == "superseded"
    assert store.get("set", record_id).deleted_at is not None


def test_later_edit_restores_a_deleted_record(synced, store):
    synced.sync_one("sets", bench_set(updated_at=LATER, deleted_at=LATER))
    assert synced.sync_one("sets", bench_set(updated_at=LATEST))["status"] == "applied"
    assert store.get("set", BENCH_SET).deleted_at is None


@pytest.mark.parametrize("later_first", [True, False])
def test_same_record_twice_in_one_batch_keeps_the_later(synced, store, later_first):
    copies = [bench_set(reps=9, updated_at=LATER), bench_set(reps=10, updated_at=LATEST)]
    if later_first:
        copies.reverse()
    results = synced.sync({"sets": copies})
    assert statuses(results) == ["applied", "superseded" if later_first else "applied"]
    assert [r["index"] for r in results] == [0, 1]
    assert store.get("set", BENCH_SET).reps == 10
    assert store.count() == sum(len(records) for records in push_day().values())


def test_replay_after_partial_sync_fills_the_gap(phone, store):
    batch = push_day()
    phone.sync({**batch, "sets": batch["sets"][:3]})
    results = phone.sync(batch)
    sets = [r for r in results if r["type"] == "set"]
    assert statuses(sets) == ["superseded"] * 3 + ["applied"] * (len(batch["sets"]) - 3)
    assert {r["status"] for r in results if r["type"] != "set"} == {"superseded"}


def test_deleting_a_workout_leaves_child_rows_untouched(synced, store):
    children = {k: dict(store.rows[k]) for k in ("workout_exercise", "set")}
    workout = {**find(push_day(), WORKOUT), "updated_at": LATER, "deleted_at": LATER}
    assert synced.sync_one("workouts", workout)["status"] == "applied"
    assert store.get("workout", WORKOUT).deleted_at is not None
    assert {k: store.rows[k] for k in children} == children


def test_created_at_never_changes(synced, store):
    first = store.get("set", BENCH_SET).created_at
    edit = bench_set(reps=9, updated_at=LATER, created_at=LATER)
    assert synced.sync_one("sets", edit)["status"] == "applied"
    assert store.get("set", BENCH_SET).created_at == first


def test_far_future_updated_at_is_rejected(synced, store):
    too_far = (NOW + timedelta(hours=24, seconds=1)).isoformat()
    assert synced.sync_one("sets", bench_set(updated_at=too_far)) == {
        "type": "set",
        "index": 0,
        "id": BENCH_SET,
        "status": "rejected",
        "code": "clock_ahead",
        "retry": True,
        "field": "updated_at",
    }
    limit = (NOW + timedelta(hours=24)).isoformat()
    assert synced.sync_one("sets", bench_set(updated_at=limit))["status"] == "applied"


# ---------------------------------------------------------------- the contract


def test_weight_and_entered_unit_are_stored_as_sent(synced, store):
    row = store.get("set", BENCH_SET)
    assert row.weight_kg == 102.05828325
    assert row.weight_kg == 225 * 0.45359237
    assert row.entered_unit == "lb"
    assert row.updated_at == datetime(2026, 12, 21, 22, 42, 7, 120000, tzinfo=UTC)


def test_new_user_can_sync_nothing_and_then_a_first_batch(phone, store):
    assert phone.sync({}) == []
    assert phone.sync({name: [] for name in LISTS}) == []
    assert store.count() == 0
    assert set(statuses(phone.sync(push_day()))) == {"applied"}


def bad(name, record_id, /, **changes):
    return name, {**find(push_day(), record_id), "id": new_id(77), **changes}


@pytest.mark.parametrize(
    "name,record,field",
    [
        (*bad("sets", BENCH_SET, rir=5), "rir"),
        (*bad("sets", BENCH_SET, reps=-1), "reps"),
        (*bad("sets", BENCH_SET, reps="8"), "reps"),
        (*bad("sets", BENCH_SET, reps=8.0), "reps"),
        (*bad("sets", BENCH_SET, reps=True), "reps"),
        (*bad("sets", BENCH_SET, reps=2**31), "reps"),
        (*bad("sets", BENCH_SET, weight_kg=float("nan")), "weight_kg"),
        (*bad("sets", BENCH_SET, weight_kg=float("inf")), "weight_kg"),
        (*bad("sets", BENCH_SET, weight_kg=10**400), "weight_kg"),
        (*bad("sets", BENCH_SET, kind="drop"), "kind"),
        (*bad("sets", BENCH_SET, id="ABCDEF00-0000-4000-8000-000000000402"), "id"),
        (*bad("sets", BENCH_SET, id=7), "id"),
        (*bad("workout_exercises", BENCH, superset_group=-(2**31) - 1), "superset_group"),
        (*bad("workout_exercises", BENCH, exercise_id="Bench Press"), "exercise_id"),
        (*bad("workout_exercises", BENCH, notes="a\x00b"), "notes"),
        (*bad("workout_exercises", BENCH, notes="a\ud800b"), "notes"),
        (*bad("workouts", WORKOUT, ended_at="2026-12-21T22:29:59Z"), "ended_at"),
        (*bad("exercises", CUSTOM_EXERCISE, name="  "), "name"),
        (*bad("exercises", CUSTOM_EXERCISE, name="\t\n"), "name"),
        (
            *bad("exercises", CUSTOM_EXERCISE, based_on_exercise_id=new_id(1)),
            "based_on_exercise_id",
        ),
        (*bad("exercises", CUSTOM_EXERCISE, primary_muscles=["wings"]), "primary_muscles"),
        (*bad("exercises", CUSTOM_EXERCISE, primary_muscles=[]), "primary_muscles"),
        (*bad("exercises", CUSTOM_EXERCISE, primary_muscles=[["chest"]]), "primary_muscles"),
        (*bad("exercises", CUSTOM_EXERCISE, is_custom=False), "is_custom"),
        ("sets", "not an object", None),
        ("sets", None, None),
    ],
)
def test_one_bad_record_does_not_block_the_rest(phone, store, name, record, field):
    batch = push_day()
    batch[name].insert(0, record)
    results = phone.sync(batch)
    [rejected] = [r for r in results if r["status"] != "applied"]
    assert (rejected["code"], rejected["retry"], rejected["index"]) == ("invalid", False, 0)
    assert rejected.get("field") == field
    assert rejected["id"] == (new_id(77) if isinstance(record, dict) and field != "id" else None)
    assert store.count() == len(results) - 1


def test_children_need_a_stored_parent(phone, store):
    batch = push_day()
    alone = phone.sync({"sets": batch["sets"]})
    assert {(r["code"], r["field"]) for r in alone} == {("missing_parent", "workout_exercise_id")}
    orphans = phone.sync({"workout_exercises": batch["workout_exercises"], "sets": batch["sets"]})
    assert {(r["code"], r["retry"]) for r in orphans} == {("missing_parent", True)}
    assert store.count() == 0

    broken = push_day()
    broken["workouts"][0]["time_zone"] = "Mars/Base"
    results = phone.sync(broken)
    assert {r["type"]: r.get("code") for r in results} == {
        "exercise": None,
        "workout": "invalid",
        "workout_exercise": "missing_parent",
        "set": "missing_parent",
    }
    assert set(statuses(phone.sync({**push_day(), "exercises": []}))) == {"applied"}


def test_template_must_exist_or_be_null(phone, store):
    template = UUID(new_id(5))
    workout = {**find(push_day(), WORKOUT), "template_id": str(template)}
    store.templates.add((OTHER_USER, template))
    result = phone.sync_one("workouts", workout)
    assert (result["code"], result["retry"]) == ("unknown_template", True)
    assert result["field"] == "template_id"
    store.templates.add((USER, template))
    assert phone.sync_one("workouts", workout)["status"] == "applied"
    assert store.get("workout", WORKOUT).template_id == template
    unlinked = {**workout, "template_id": None, "updated_at": LATER}
    assert phone.sync_one("workouts", unlinked)["status"] == "applied"
    assert store.get("workout", WORKOUT).template_id is None


def test_odd_json_in_one_record_does_not_block_the_rest(phone, store):
    good = json.dumps(bench_set(id=new_id(1), workout_exercise_id=BENCH))
    endless = good.replace(new_id(1), new_id(2)).replace('"reps": 8', '"reps": ' + "9" * 5000)
    repeated = good.replace(new_id(1), new_id(3)).replace('"reps": 8', '"reps": 8, "reps": 9')
    phone.sync({**push_day(), "sets": []})
    body = f'{{"sets": [{endless}, {repeated}, {good}]}}'
    results = phone.client.post(URL, content=body).json()["results"]
    assert statuses(results) == ["rejected", "rejected", "applied"]
    assert results[0]["field"] == "reps"
    nested = good.replace(new_id(1), new_id(4)).replace('"rir": 2', '"rir": {"a": 1, "a": 2}')
    [result] = phone.client.post(URL, content=f'{{"sets": [{nested}]}}').json()["results"]
    assert (result["status"], result["field"]) == ("rejected", "rir")
    twice = phone.client.post(URL, content=f'{{"sets": [{good}], "sets": []}}')
    assert twice.status_code == 422


# ---------------------------------------------------------------- whole requests and safety


def test_refused_id_rejects_only_that_record_and_its_children(phone, store):
    Phone(store).sync({"workouts": push_day()["workouts"]})
    [(_, workout)] = store.rows["workout"].values()
    store.rows["workout"][workout.id] = (OTHER_USER, workout)

    results = phone.sync(push_day())
    by_type = {}
    for r in results:
        by_type.setdefault(r["type"], set()).add((r["status"], r.get("code"), r.get("retry")))
    assert by_type == {
        "exercise": {("applied", None, None)},
        "workout": {("rejected", "id_unavailable", False)},
        "workout_exercise": {("rejected", "missing_parent", True)},
        "set": {("rejected", "missing_parent", True)},
    }
    assert store.rows["workout"][workout.id] == (OTHER_USER, workout)


def test_bad_requests_store_nothing(phone, store):
    workout = push_day()["workouts"][0]
    many = [{**workout, "id": new_id(n)} for n in range(501)]
    assert phone.post({"workouts": many}).status_code == 413
    assert phone.post({"workouts": [{**workout, "notes": "x" * 2**20}]}).status_code == 413
    for body in ("{", "", "[]", "null", "[" * 100_000, "1" * 5000, b"\xff\xfe\x00"):
        assert phone.client.post(URL, content=body).status_code == 422, body[:10]
    for batch in ({"foods": []}, {"sets": None}, {"sets": {}}, {"workouts": [workout], "x": 1}):
        assert phone.post(batch).status_code == 422, batch
    assert store.count() == 0
    assert set(statuses(phone.sync({"workouts": many[:500]}))) == {"applied"}


def test_database_failure_stores_nothing_and_can_be_retried(phone, store):
    store.writes_left = 4
    assert phone.post(push_day()).status_code == 503
    assert store.count() == 0
    store.writes_left = None
    assert set(statuses(phone.sync(push_day()))) == {"applied"}


def test_the_endpoint_is_unavailable_until_a_store_exists():
    assert Phone(store=None).post(push_day()).status_code == 503


def test_logged_values_never_appear_in_errors_or_logs(phone, caplog):
    caplog.set_level(logging.DEBUG)
    batch = push_day()
    batch["workouts"][0].update(notes="SECRET-NOTE", time_zone="SECRET-ZONE")
    batch["sets"][0].update(weight_kg=777.125, reps="SECRET-REPS")
    batch["sets"][1]["SECRET-FIELD"] = 1
    batch["sets"][2]["id"] = "SECRET-ID"
    response = phone.post(batch)
    assert response.status_code == 200
    invalid = phone.post({"SECRET-LIST": ["SECRET-NOTE"]})
    assert invalid.status_code == 422
    for text in (response.text, invalid.text, caplog.text):
        assert "SECRET" not in text
        assert "777.125" not in text
    assert "invalid" in caplog.text
