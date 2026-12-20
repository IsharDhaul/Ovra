"""The coach's shape: one coach the user talks to, specialists behind it.

Phase 3 fills these in. The structure already encodes two product rules:
- Models never do arithmetic: specialists receive numbers computed by tested code and may only
  quote them. Any number in a reply must come from the `facts` they were given.
- Suggest and approve: anything that changes the user's plan is a Proposal that waits for a yes.
"""

from dataclasses import dataclass, field
from enum import StrEnum


class Specialist(StrEnum):
    TRAINING = "training"
    NUTRITION = "nutrition"
    RECOVERY = "recovery"
    CROSS_DOMAIN = "cross_domain"


class ProposalKind(StrEnum):
    CALORIE_TARGET = "calorie_target"
    DELOAD = "deload"
    SESSION_CHANGE = "session_change"


@dataclass(frozen=True)
class Proposal:
    """A change to the user's plan. Never applied until the user approves it."""

    kind: ProposalKind
    specialist: Specialist
    summary: str
    facts: dict[str, float] = field(default_factory=dict)
    requires_approval: bool = True

    def __post_init__(self) -> None:
        if not self.requires_approval:
            raise ValueError("Plan changes always require the user's approval")
