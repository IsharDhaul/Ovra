"""The exercise library, read from OvraCore's own file so there is only one list."""

import json
from pathlib import Path

from app.domain.training_checks import Traits

LIBRARY_FILE = (
    Path(__file__).resolve().parents[3] / "ios/OvraCore/Sources/OvraCore/Resources/exercises.json"
)


class LibraryUnavailable(RuntimeError):
    """The library file is missing or unreadable, so no workout could be checked."""


def load_library(path: Path = LIBRARY_FILE) -> dict[str, Traits]:
    try:
        return {
            e["id"]: Traits(load_type=e["load_type"], is_unilateral=e["is_unilateral"])
            for e in json.loads(path.read_text(encoding="utf-8"))
        }
    except (OSError, ValueError, KeyError, TypeError) as error:
        raise LibraryUnavailable(f"can't read the exercise library at {path}") from error
