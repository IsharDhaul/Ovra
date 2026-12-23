from datetime import UTC, datetime, timedelta
from itertools import permutations

from app.domain.sync_merge import Version, incoming_wins

T = datetime(2026, 12, 21, 12, 0, tzinfo=UTC)


def final(versions):
    stored = None
    for version in versions:
        if incoming_wins(stored, version):
            stored = version
    return stored


def test_result_does_not_depend_on_arrival_order():
    edit, delete = Version(T, deleted=False), Version(T, deleted=True)
    later_edit = Version(T + timedelta(microseconds=1), deleted=False)
    earlier_delete = Version(T - timedelta(seconds=1), deleted=True)
    for versions, winner in (
        ([edit, delete], delete),
        ([edit, earlier_delete], edit),
        ([delete, later_edit], later_edit),
        ([edit, delete, later_edit, earlier_delete], later_edit),
    ):
        for order in permutations(versions):
            assert final(order) == winner, order


def test_the_same_version_never_wins_twice():
    for deleted in (False, True):
        version = Version(T, deleted=deleted)
        assert incoming_wins(None, version)
        assert not incoming_wins(version, version)
