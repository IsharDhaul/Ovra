import sys
from pathlib import Path

import pytest

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))

from approve_pr import parse_number, record_approval  # noqa: E402


def test_record_approval_writes_head_sha_under_pr_number(tmp_path):
    path = record_approval("14", "abc123", tmp_path / "ovra-approvals")
    assert path == tmp_path / "ovra-approvals" / "14"
    assert path.read_text().strip() == "abc123"


def test_record_approval_replaces_an_older_approval(tmp_path):
    record_approval("14", "old", tmp_path)
    record_approval("14", "new", tmp_path)
    assert (tmp_path / "14").read_text().strip() == "new"


def test_parse_number_accepts_hash_prefix():
    assert parse_number("#10") == "10"
    assert parse_number("11") == "11"


def test_parse_number_rejects_non_numbers():
    with pytest.raises(ValueError):
        parse_number("feat/units")
