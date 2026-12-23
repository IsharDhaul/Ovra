"""Checks on logged training that the database tables can't make.

`set_problem` and `changed_trait` name the field at fault, or return None when all is well.
"""

from dataclasses import dataclass
from functools import cache
from zoneinfo import available_timezones


@dataclass(frozen=True)
class Traits:
    """The parts of an exercise that decide what a set's weight and side mean."""

    load_type: str
    is_unilateral: bool


def set_problem(exercise: Traits, side: str | None, weight_kg: float | None) -> str | None:
    if exercise.is_unilateral != (side is not None):
        return "side"
    # Negative weight is assistance, which only exists on bodyweight exercises.
    if weight_kg is not None and weight_kg < 0 and exercise.load_type != "bodyweight":
        return "weight_kg"
    return None


def changed_trait(stored: Traits, incoming: Traits) -> str | None:
    """Changing either one would change what the sets already logged mean."""
    if stored.load_type != incoming.load_type:
        return "load_type"
    if stored.is_unilateral != incoming.is_unilateral:
        return "is_unilateral"
    return None


@cache
def _zones() -> frozenset[str]:
    return frozenset(available_timezones())


def is_time_zone(name: str) -> bool:
    """An exact IANA name, the same on every server whatever its file system."""
    return name in _zones()
