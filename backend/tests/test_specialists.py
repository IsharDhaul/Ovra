import pytest

from app.agent.specialists import Proposal, ProposalKind, Specialist


def test_plan_changes_require_approval_by_default():
    proposal = Proposal(
        kind=ProposalKind.DELOAD,
        specialist=Specialist.TRAINING,
        summary="Deload next week",
    )
    assert proposal.requires_approval is True


def test_a_plan_change_cannot_skip_approval():
    with pytest.raises(ValueError):
        Proposal(
            kind=ProposalKind.CALORIE_TARGET,
            specialist=Specialist.NUTRITION,
            summary="Lower calories",
            requires_approval=False,
        )
