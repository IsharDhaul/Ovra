"""Applies one batch: checks each record, decides which version wins, stores the winners."""

from collections import Counter
from collections.abc import Mapping
from dataclasses import dataclass
from datetime import datetime
from typing import Any
from uuid import UUID

from pydantic import ValidationError

from app.domain.sync_merge import Version, incoming_wins, is_too_far_ahead
from app.domain.training_checks import Traits, changed_trait, set_problem
from app.sync.schemas import (
    LIST_NAMES,
    RECORD_TYPES,
    ExerciseRecord,
    Kind,
    Record,
    SetRecord,
    WorkoutExerciseRecord,
    WorkoutRecord,
    parse_id,
)
from app.sync.store import IdUnavailable, RecordRefused, SyncSession, SyncStore

# Code -> whether sending the same record again later can succeed.
RETRY = {
    "invalid": False,
    "id_unavailable": False,
    "locked_field": False,
    "missing_parent": True,
    "unknown_exercise": True,
    "unknown_template": True,
    "clock_ahead": True,
}


@dataclass(frozen=True)
class Problem:
    code: str
    field: str | None = None


@dataclass(frozen=True)
class Result:
    type: Kind
    index: int
    id: UUID | None
    status: str
    problem: Problem | None = None

    def as_json(self) -> dict[str, Any]:
        body: dict[str, Any] = {
            "type": self.type,
            "index": self.index,
            "id": str(self.id) if self.id else None,
            "status": self.status,
        }
        if self.problem:
            body |= {"code": self.problem.code, "retry": RETRY[self.problem.code]}
            if self.problem.field:
                body["field"] = self.problem.field
        return body


@dataclass(frozen=True)
class _Item:
    kind: Kind
    index: int
    id: UUID | None
    parsed: Record | Problem


def sync_batch(
    batch: Mapping[str, list[Any]],
    *,
    user_id: UUID,
    store: SyncStore,
    library: Mapping[str, Traits],
    now: datetime,
) -> list[Result]:
    items = [
        _parse(kind, index, raw)
        for kind in RECORD_TYPES
        for index, raw in enumerate(batch.get(LIST_NAMES[kind], []))
    ]
    with store.transaction(user_id) as session:
        rows = _Rows(session, [i.parsed for i in items if isinstance(i.parsed, Record)], library)
        return [_apply(item, rows, session, now) for item in items]


def summary(results: list[Result]) -> str:
    """For the log: counts, codes, ids and field names, never a logged value."""
    counts = Counter(r.status for r in results)
    rejected = [
        f"{r.type}[{r.index}] {r.id} {r.problem.code} {r.problem.field or ''}".rstrip()
        for r in results
        if r.problem
    ]
    line = " ".join(f"{s}={counts[s]}" for s in ("applied", "superseded", "rejected"))
    return "; ".join([line, *rejected])


def _parse(kind: Kind, index: int, raw: Any) -> _Item:
    model = RECORD_TYPES[kind]
    try:
        record = model.model_validate(raw)
    except ValidationError as error:
        # A misspelt field is the sender's own text, so only names we know are repeated back.
        names = [e["loc"][0] for e in error.errors(include_input=False) if e["loc"]]
        field = names[0] if names and names[0] in model.model_fields else None
        try:
            record_id = parse_id(raw["id"]) if isinstance(raw, dict) else None
        except (KeyError, ValueError):
            record_id = None
        return _Item(kind, index, record_id, Problem("invalid", field))
    return _Item(kind, index, record.id, record)


def _apply(item: _Item, rows: "_Rows", session: SyncSession, now: datetime) -> Result:
    def result(status: str, problem: Problem | None = None) -> Result:
        return Result(item.kind, item.index, item.id, status, problem)

    record = item.parsed
    if isinstance(record, Problem):
        return result("rejected", record)

    stored = rows.get(item.kind, record.id)
    # Decided before the checks below, so a replay never turns into a rejection.
    if not incoming_wins(_version(stored) if stored else None, _version(record)):
        return result("superseded")
    if is_too_far_ahead(record.updated_at, now):
        problem = Problem("clock_ahead", "updated_at")
    else:
        problem = rows.problem(record, stored)
    if problem:
        if RETRY[problem.code]:
            rows.hold(record, stored)
        return result("rejected", problem)

    if stored:
        record = record.model_copy(update={"created_at": stored.created_at})
    try:
        session.upsert(item.kind, record)
    except IdUnavailable:
        return result("rejected", Problem("id_unavailable", "id"))
    except RecordRefused:
        return result("rejected", Problem("invalid"))
    rows.put(item.kind, record)
    return result("applied")


def _version(record: Record) -> Version:
    return Version(record.updated_at, deleted=record.deleted_at is not None)


def _traits(exercise: ExerciseRecord) -> Traits:
    return Traits(load_type=exercise.load_type, is_unilateral=exercise.is_unilateral)


def _custom_ids(records: list[Record]) -> set[UUID]:
    """Custom exercises these workout exercises point at. Library ones are slugs, not UUIDs."""
    ids = set()
    for record in records:
        if isinstance(record, WorkoutExerciseRecord) and "-" in record.exercise_id:
            ids.add(UUID(record.exercise_id))
    return ids


class _Rows:
    """The user's stored rows this batch touches or refers to, kept current as it is applied.

    Everything is read up front, a few queries per batch rather than a few per record.
    """

    def __init__(
        self, session: SyncSession, records: list[Record], library: Mapping[str, Traits]
    ) -> None:
        self._library = library

        def ids(model: type[Record], name: str = "id") -> set[UUID]:
            return {getattr(r, name) for r in records if isinstance(r, model)}

        workouts = ids(WorkoutRecord) | ids(WorkoutExerciseRecord, "workout_id")
        links = ids(WorkoutExerciseRecord) | ids(SetRecord, "workout_exercise_id")
        self._rows: dict[Kind, dict[UUID, Record]] = {
            "workout": session.load("workout", workouts),
            "workout_exercise": session.load("workout_exercise", links),
            "set": session.load("set", ids(SetRecord)),
        }
        customs = ids(ExerciseRecord) | _custom_ids(
            [*records, *self._rows["workout_exercise"].values()]
        )
        self._rows["exercise"] = session.load("exercise", customs)
        self._in_workouts = session.exercises_in_workouts(ids(ExerciseRecord))
        self._held: dict[UUID, datetime] = {}
        self._templates = session.template_ids(ids(WorkoutRecord, "template_id") - {None})

    def get(self, kind: Kind, record_id: UUID) -> Record | None:
        return self._rows[kind].get(record_id)

    def put(self, kind: Kind, record: Record) -> None:
        self._rows[kind][record.id] = record
        if record.id in self._held and record.updated_at >= self._held[record.id]:
            del self._held[record.id]

    def hold(self, record: Record, stored: Record | None) -> None:
        """An exercise edit that will be sent again and changes what its sets mean. Whatever uses
        the exercise waits for it; checked against the old definition, it could be refused for
        good, or lock the exercise before the edit arrives. Once it is locked, waiting is no use."""
        if record.id in self._in_workouts:
            return
        if isinstance(record, ExerciseRecord) and isinstance(stored, ExerciseRecord):
            if changed_trait(_traits(stored), _traits(record)):
                self._held[record.id] = record.updated_at

    def problem(self, record: Record, stored: Record | None) -> Problem | None:
        """Why this record can't be stored next to the rows it refers to, if anything."""
        match record:
            case ExerciseRecord():
                return self._exercise_problem(record, stored)
            case WorkoutRecord():
                if record.template_id is not None and record.template_id not in self._templates:
                    return Problem("unknown_template", "template_id")
            case WorkoutExerciseRecord():
                if self.get("workout", record.workout_id) is None:
                    return Problem("missing_parent", "workout_id")
                if self._exercise(record.exercise_id) is None:
                    return Problem("unknown_exercise", "exercise_id")
            case SetRecord():
                return self._set_problem(record)
        return None

    def _exercise_problem(self, record: ExerciseRecord, stored: Record | None) -> Problem | None:
        base = record.based_on_exercise_id
        if base is not None and base not in self._library:
            return Problem("unknown_exercise", "based_on_exercise_id")
        if isinstance(stored, ExerciseRecord) and record.id in self._in_workouts:
            if field := changed_trait(_traits(stored), _traits(record)):
                return Problem("locked_field", field)
        return None

    def _set_problem(self, record: SetRecord) -> Problem | None:
        parent = self.get("workout_exercise", record.workout_exercise_id)
        if not isinstance(parent, WorkoutExerciseRecord):
            return Problem("missing_parent", "workout_exercise_id")
        if record.deleted_at is not None:
            return None  # a bad row can always be deleted
        exercise = self._exercise(parent.exercise_id)
        if exercise is None:
            return Problem("unknown_exercise")
        field = set_problem(exercise, record.side, record.weight_kg)
        return Problem("invalid", field) if field else None

    def _exercise(self, exercise_id: str) -> Traits | None:
        if exercise_id in self._library:
            return self._library[exercise_id]
        if "-" not in exercise_id:
            return None
        if UUID(exercise_id) in self._held:
            return None
        custom = self.get("exercise", UUID(exercise_id))
        return _traits(custom) if isinstance(custom, ExerciseRecord) else None
