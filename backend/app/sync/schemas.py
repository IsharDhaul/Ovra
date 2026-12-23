"""The records a phone sends: contract 0.2.0 fields, plus each child's parent id.

Every field is required even when null, so "not sent" is never read as "cleared". Unknown fields
are refused. The value checks mirror the tables' own, so a bad record is refused by name here.
"""

import re
from datetime import UTC, datetime
from typing import Annotated, Any, Literal
from uuid import UUID

from pydantic import (
    AfterValidator,
    BaseModel,
    BeforeValidator,
    ConfigDict,
    Field,
    ValidationInfo,
    field_validator,
)

from app.domain.training_checks import is_time_zone

Kind = Literal["exercise", "workout", "workout_exercise", "set"]

Muscle = Literal[
    "chest", "front_delts", "side_delts", "rear_delts", "triceps", "biceps", "forearms", "lats",
    "upper_back", "traps", "lower_back", "abs", "obliques", "quads", "hamstrings", "glutes",
    "adductors", "abductors", "calves",
]  # fmt: skip
Equipment = Literal[
    "barbell", "dumbbell", "machine", "cable", "smith_machine", "bodyweight", "kettlebell", "band",
    "other",
]  # fmt: skip
MovementPattern = Literal[
    "squat", "hinge", "lunge", "horizontal_push", "vertical_push", "horizontal_pull",
    "vertical_pull", "isolation", "carry", "core",
]  # fmt: skip
LoadType = Literal["external", "bodyweight"]
SetKind = Literal["warmup", "working"]
WeightUnit = Literal["kg", "lb"]
Side = Literal["left", "right"]

_UUID = re.compile(r"[0-9a-f]{8}(-[0-9a-f]{4}){3}-[0-9a-f]{12}")
_SLUG = re.compile(r"[a-z][a-z0-9_]*")
_INSTANT = re.compile(
    r"[0-9]{4}-[0-9]{2}-[0-9]{2}T[0-9]{2}:[0-9]{2}:[0-9]{2}(\.[0-9]{1,9})?"
    r"(Z|[+-][0-9]{2}:[0-9]{2})"
)


def parse_id(value: Any) -> UUID:
    if not isinstance(value, str) or not _UUID.fullmatch(value):
        raise ValueError("not a lowercase UUID")
    return UUID(value)


def _parse_instant(value: Any) -> datetime:
    if not isinstance(value, str) or not _INSTANT.fullmatch(value):
        raise ValueError("not an ISO-8601 instant with an offset")
    try:
        return datetime.fromisoformat(value).astimezone(UTC)
    except OverflowError as error:
        raise ValueError("out of range") from error


def _storable(value: str) -> str:
    """Postgres text can hold neither a null character nor half of a surrogate pair."""
    if "\x00" in value or any("\ud800" <= c <= "\udfff" for c in value):
        raise ValueError("contains characters that can't be stored")
    return value


def _not_blank(value: str) -> str:
    if not value.strip():
        raise ValueError("is blank")
    return value


def _exercise_id(value: str) -> str:
    if not (_UUID.fullmatch(value) or _SLUG.fullmatch(value)):
        raise ValueError("neither a slug nor a lowercase UUID")
    return value


def _slug(value: str) -> str:
    if not _SLUG.fullmatch(value):
        raise ValueError("not a library slug")
    return value


def _time_zone(value: str) -> str:
    if not is_time_zone(value):
        raise ValueError("not an IANA time zone")
    return value


Id = Annotated[UUID, BeforeValidator(parse_id)]
Instant = Annotated[datetime, BeforeValidator(_parse_instant)]
Text = Annotated[str, AfterValidator(_storable)]
ExerciseId = Annotated[str, AfterValidator(_exercise_id)]
Slug = Annotated[str, AfterValidator(_slug)]
Int32 = Annotated[int, Field(ge=-(2**31), le=2**31 - 1)]
Count = Annotated[int, Field(ge=0, le=2**31 - 1)]


class Record(BaseModel):
    model_config = ConfigDict(
        extra="forbid", strict=True, frozen=True, allow_inf_nan=False, hide_input_in_errors=True
    )

    id: Id
    created_at: Instant
    updated_at: Instant
    deleted_at: Instant | None


class ExerciseRecord(Record):
    """A custom exercise. Library exercises are never sent."""

    is_custom: Literal[True]
    name: Annotated[Text, AfterValidator(_not_blank)]
    primary_muscles: Annotated[list[Muscle], Field(min_length=1)]
    secondary_muscles: list[Muscle]
    equipment: Equipment
    movement_pattern: MovementPattern
    load_type: LoadType
    is_unilateral: bool
    based_on_exercise_id: Slug | None


class WorkoutRecord(Record):
    template_id: Id | None
    started_at: Instant
    ended_at: Instant | None
    time_zone: Annotated[str, AfterValidator(_time_zone)]
    notes: Text

    @field_validator("ended_at")
    @classmethod
    def _ends_after_it_starts(cls, ended: datetime | None, info: ValidationInfo) -> datetime | None:
        started = info.data.get("started_at")
        if ended is not None and started is not None and ended < started:
            raise ValueError("before started_at")
        return ended


class WorkoutExerciseRecord(Record):
    workout_id: Id
    exercise_id: ExerciseId
    position: Count
    superset_group: Int32 | None
    notes: Text


class SetRecord(Record):
    workout_exercise_id: Id
    position: Count
    kind: SetKind
    entered_unit: WeightUnit | None
    weight_kg: float | None
    reps: Count
    rir: Annotated[int, Field(ge=0, le=4)] | None
    side: Side | None
    completed_at: Instant | None


# In the order they are written: parents before children.
RECORD_TYPES: dict[Kind, type[Record]] = {
    "exercise": ExerciseRecord,
    "workout": WorkoutRecord,
    "workout_exercise": WorkoutExerciseRecord,
    "set": SetRecord,
}
LIST_NAMES: dict[Kind, str] = {
    "exercise": "exercises",
    "workout": "workouts",
    "workout_exercise": "workout_exercises",
    "set": "sets",
}
