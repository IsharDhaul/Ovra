import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))

from pr_tier import FileChange, classify  # noqa: E402


def change(path, added=1, deleted=0):
    return FileChange(path=path, additions=added, deletions=deleted)


def test_small_fix_branch_with_code_and_test_is_tier_1():
    tier, _ = classify(
        "fix/midnight-log",
        [
            change("ios/Ovra/Features/Food/DiaryView.swift", 10, 4),
            change("ios/OvraCore/Tests/OvraCoreTests/DayBoundaryTests.swift", 20),
        ],
    )
    assert tier == 1


def test_feature_branch_is_tier_2():
    tier, _ = classify("feat/food-search", [change("ios/Ovra/Features/Food/SearchView.swift", 80)])
    assert tier == 2


def test_fix_branch_over_200_lines_is_tier_2():
    tier, reasons = classify("fix/big", [change("backend/app/main.py", 150, 60)])
    assert tier == 2
    assert any("200" in r for r in reasons)


def test_supabase_migration_is_tier_3_even_on_fix_branch():
    tier, _ = classify("fix/rls", [change("supabase/migrations/0002_food_logs.sql", 5)])
    assert tier == 3


def test_product_rule_code_is_tier_3():
    tier, _ = classify(
        "feat/starting-targets",
        [change("ios/OvraCore/Sources/OvraCore/Rules/MinorDeficitRule.swift", 30)],
    )
    assert tier == 3


def test_entitlements_info_plist_claude_and_ci_files_are_tier_3():
    for path in (
        "ios/Ovra/Ovra.entitlements",
        "ios/Ovra/Info.plist",
        "CLAUDE.md",
        ".claude/skills/ship/SKILL.md",
        ".github/workflows/backend.yml",
    ):
        tier, _ = classify("chore/x", [change(path)])
        assert tier == 3, path


def test_removing_lines_from_an_existing_test_is_tier_3():
    tier, reasons = classify(
        "fix/rounding",
        [change("ios/OvraCore/Tests/OvraCoreTests/MacroTests.swift", 2, 3)],
    )
    assert tier == 3
    assert any("test" in r for r in reasons)


def test_removing_lines_from_a_python_test_is_tier_3():
    tier, _ = classify("fix/x", [change("backend/tests/test_health.py", 1, 1)])
    assert tier == 3


def test_docs_only_branch_is_tier_1():
    tier, _ = classify("docs/progress", [change("docs/PROGRESS.md", 5, 2)])
    assert tier == 1
