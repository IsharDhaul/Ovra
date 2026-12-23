"""Checks that need an exercise's definition, which the tables can't make."""

from uuid import UUID

import pytest
from sync_fakes import (
    BENCH,
    BENCH_SET,
    CUSTOM_EXERCISE,
    OTHER_USER,
    FakeStore,
    Phone,
    find,
    new_id,
    push_day,
)

from app.domain.exercise_library import LibraryUnavailable, load_library

LATER = "2026-12-22T08:00:00.000Z"
LATEST = "2026-12-22T09:00:00.000Z"
PULL_UP_SET = "00000000-0000-4000-8000-000000000404"
LEFT_SET = "00000000-0000-4000-8000-000000000406"


@pytest.fixture
def store():
    return FakeStore()


@pytest.fixture
def synced(store):
    phone = Phone(store)
    phone.sync(push_day())
    return phone


def custom(**changes):
    return {**find(push_day(), CUSTOM_EXERCISE), "updated_at": LATER, **changes}


def test_exercise_must_be_in_the_library_or_the_users_own(synced, store):
    def use(exercise_id):
        record = {**find(push_day(), BENCH), "id": new_id(1), "exercise_id": exercise_id}
        record["updated_at"] = LATER
        store.rows["workout_exercise"].pop(UUID(new_id(1)), None)
        return synced.sync_one("workout_exercises", record)

    assert use("dumbbell_row")["status"] == "applied"
    assert use(CUSTOM_EXERCISE)["status"] == "applied"
    assert synced.sync_one("exercises", custom(deleted_at=LATER))["status"] == "applied"
    assert use(CUSTOM_EXERCISE)["status"] == "applied"

    theirs = new_id(9)
    row = store.get("exercise", CUSTOM_EXERCISE)
    store.rows["exercise"][UUID(theirs)] = (OTHER_USER, row)
    for unknown in ("moon_press", new_id(8), theirs):
        result = use(unknown)
        assert (result["code"], result["retry"]) == ("unknown_exercise", True)
        assert result["field"] == "exercise_id"

    based = synced.sync_one("exercises", custom(id=new_id(2), based_on_exercise_id="moon_press"))
    assert (based["code"], based["field"]) == ("unknown_exercise", "based_on_exercise_id")
    free = custom(id=new_id(2), based_on_exercise_id=None)
    assert synced.sync_one("exercises", free)["status"] == "applied"


def test_side_and_assistance_fit_the_exercise(synced, store):
    def edit(record_id, **changes):
        changes.setdefault("updated_at", LATER)
        return synced.sync_one("sets", {**find(push_day(), record_id), **changes})

    assert store.get("set", PULL_UP_SET).weight_kg == -18.1436948
    for result, field in (
        (edit(LEFT_SET, side=None), "side"),
        (edit(BENCH_SET, side="left"), "side"),
        (edit(BENCH_SET, weight_kg=-1), "weight_kg"),
    ):
        assert (result["code"], result["retry"], result["field"]) == ("invalid", False, field)
    assert edit(BENCH_SET, weight_kg=None)["status"] == "applied"
    gone = edit(BENCH_SET, side="left", weight_kg=-1, updated_at=LATEST, deleted_at=LATEST)
    assert gone["status"] == "applied"


def test_logged_custom_exercise_keeps_its_meaning(synced, store):
    for change in ({"load_type": "bodyweight"}, {"is_unilateral": False}):
        result = synced.sync_one("exercises", custom(**change))
        assert (result["code"], result["retry"]) == ("locked_field", False)
        assert result["field"] == next(iter(change))
    assert synced.sync_one("exercises", custom(name="One-arm press"))["status"] == "applied"
    assert store.get("exercise", CUSTOM_EXERCISE).name == "One-arm press"

    unused = custom(id=new_id(3))
    assert synced.sync_one("exercises", unused)["status"] == "applied"
    changed = {**unused, "load_type": "bodyweight", "is_unilateral": False, "updated_at": LATEST}
    assert synced.sync_one("exercises", changed)["status"] == "applied"


def test_an_old_version_is_superseded_even_if_it_would_now_be_refused(synced):
    synced.sync_one("exercises", custom(name="One-arm press"))
    old = custom(load_type="bodyweight", updated_at="2026-12-02T00:00:00Z")
    assert synced.sync_one("exercises", old)["status"] == "superseded"


def test_a_missing_library_file_stops_the_server(tmp_path):
    with pytest.raises(LibraryUnavailable):
        load_library(tmp_path / "exercises.json")
    assert len(load_library()) >= 80


def test_sets_wait_for_an_exercise_edit_that_must_be_sent_again(store):
    """Judged against the old definition, the sets would be refused for good and the edit locked."""
    phone = Phone(store)
    batch = push_day()
    [exercise] = batch["exercises"]
    phone.sync({"exercises": [{**exercise, "is_unilateral": False}]})

    ahead = {**exercise, "updated_at": "2027-06-01T00:00:00Z"}
    results = {r["id"]: r for r in phone.sync({**batch, "exercises": [ahead]})}
    link = next(r["id"] for r in batch["workout_exercises"] if r["exercise_id"] == CUSTOM_EXERCISE)
    assert results[CUSTOM_EXERCISE]["code"] == "clock_ahead"
    assert (results[link]["code"], results[link]["retry"]) == ("unknown_exercise", True)
    assert (results[LEFT_SET]["code"], results[LEFT_SET]["retry"]) == ("missing_parent", True)
    assert results[BENCH_SET]["status"] == "applied"

    results = phone.sync({**batch, "exercises": [{**exercise, "updated_at": LATER}]})
    assert "rejected" not in {r["status"] for r in results}


def test_a_rejected_rename_does_not_hold_back_sets(synced):
    renamed = custom(name="One-arm press", updated_at="2027-06-01T00:00:00Z")
    edit = {**find(push_day(), LEFT_SET), "reps": 9, "updated_at": LATER}
    results = synced.sync({"exercises": [renamed], "sets": [edit]})
    assert [r["status"] for r in results] == ["rejected", "applied"]


def test_sets_of_an_already_logged_exercise_never_wait(synced):
    """Its meaning is locked, so the edit can only be refused and the stored definition holds."""
    changed = custom(is_unilateral=False, updated_at="2027-06-01T00:00:00Z")
    edit = {**find(push_day(), LEFT_SET), "reps": 9, "updated_at": LATER}
    results = synced.sync({"exercises": [changed], "sets": [edit]})
    assert [r["status"] for r in results] == ["rejected", "applied"]


@pytest.mark.parametrize("ahead_first", [True, False])
def test_waiting_does_not_depend_on_the_order_of_exercise_edits(store, ahead_first):
    phone = Phone(store)
    batch = push_day()
    [exercise] = batch["exercises"]
    two_sided = {**exercise, "is_unilateral": False}
    phone.sync({"exercises": [two_sided]})
    edits = [
        {**exercise, "updated_at": "2027-06-01T00:00:00Z"},
        {**two_sided, "name": "Cable press", "updated_at": LATER},
    ]
    results = phone.sync({**batch, "exercises": edits if ahead_first else edits[::-1]})
    [left] = [r for r in results if r["id"] == LEFT_SET]
    assert (left["code"], left["retry"]) == ("missing_parent", True)
