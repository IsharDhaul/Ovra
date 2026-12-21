#!/usr/bin/env python3
"""Decide a pull request's tier from the files it changes. Rules: CLAUDE.md "Pull request tiers".

  python3 scripts/pr_tier.py            # this branch vs origin/main, incl. uncommitted work
  python3 scripts/pr_tier.py --pr 12    # an open PR, via `gh pr view`
  add --quiet to print only the number

Tier 1: fix/ test/ docs/ chore/ branch, <= 200 changed lines, nothing risky. Claude may merge.
Tier 2: everything else. Ishar merges.
Tier 3: any risky path, or lines removed from an existing test. Ishar approves plan and merge.
"""

from __future__ import annotations

import argparse
import json
import subprocess
import sys
from dataclasses import dataclass
from fnmatch import fnmatchcase

TIER1_BRANCH_PREFIXES = ("fix/", "test/", "docs/", "chore/")
TIER1_MAX_LINES = 200

TIER3_PATTERNS = (
    "supabase/*",
    "backend/app/auth/*",
    "backend/app/security/*",
    "backend/app/domain/rules/*",
    "ios/OvraCore/Sources/OvraCore/Rules/*",
    "ios/*/Auth/*",
    "ios/*/HealthKit/*",
    "*.entitlements",
    "*Info.plist",
    "*.xcconfig",
    "*.pbxproj",
    "CLAUDE.md",
    ".claude/*",
    ".github/*",
    ".mcp.json",
    ".mobilebuildmcp/*",
    ".gitignore",
    "*.env.example",
    "scripts/pr_tier.py",
)

TEST_PATTERNS = ("*/tests/*", "*/Tests/*", "*Tests/*", "*/test_*.py", "*Tests.swift")


@dataclass(frozen=True)
class FileChange:
    path: str
    additions: int
    deletions: int


def _matches(path: str, patterns: tuple[str, ...]) -> bool:
    return any(fnmatchcase(path, p) for p in patterns)


def classify(branch: str, changes: list[FileChange]) -> tuple[int, list[str]]:
    tier3 = [f"risky path: {c.path}" for c in changes if _matches(c.path, TIER3_PATTERNS)]
    tier3 += [
        f"removes {c.deletions} line(s) from existing test: {c.path}"
        for c in changes
        if _matches(c.path, TEST_PATTERNS) and c.deletions > 0
    ]
    if tier3:
        return 3, tier3

    lines = sum(c.additions + c.deletions for c in changes)
    reasons = []
    if not branch.startswith(TIER1_BRANCH_PREFIXES):
        reasons.append(f"branch '{branch}' is not fix/ test/ docs/ chore/")
    if lines > TIER1_MAX_LINES:
        reasons.append(f"{lines} changed lines is over {TIER1_MAX_LINES}")
    if reasons:
        return 2, reasons
    return 1, [f"{branch}: {lines} changed lines, no risky paths"]


def _git(*args: str) -> str:
    return subprocess.run(["git", *args], check=True, capture_output=True, text=True).stdout


def _local_changes() -> tuple[str, list[FileChange]]:
    branch = _git("rev-parse", "--abbrev-ref", "HEAD").strip()
    try:
        base = _git("merge-base", "origin/main", "HEAD").strip()
    except subprocess.CalledProcessError:
        base = "HEAD"
    changes = []
    for line in _git("diff", "--numstat", "--no-renames", base).splitlines():
        added, deleted, path = line.split("\t", 2)
        changes.append(
            FileChange(
                path,
                int(added or 0) if added != "-" else 0,
                int(deleted or 0) if deleted != "-" else 0,
            )
        )
    for path in _git("ls-files", "--others", "--exclude-standard").splitlines():
        try:
            with open(path, encoding="utf-8", errors="ignore") as fh:
                count = sum(1 for _ in fh)
        except OSError:
            count = 0
        changes.append(FileChange(path, count, 0))
    return branch, changes


def _pr_changes(number: str) -> tuple[str, list[FileChange]]:
    out = subprocess.run(
        ["gh", "pr", "view", number, "--json", "headRefName,files"],
        check=True,
        capture_output=True,
        text=True,
    ).stdout
    data = json.loads(out)
    files = [FileChange(f["path"], f["additions"], f["deletions"]) for f in data["files"]]
    return data["headRefName"], files


def main() -> int:
    parser = argparse.ArgumentParser()
    parser.add_argument("--pr")
    parser.add_argument("--quiet", action="store_true")
    args = parser.parse_args()
    branch, changes = _pr_changes(args.pr) if args.pr else _local_changes()
    tier, reasons = classify(branch, changes)
    if args.quiet:
        print(tier)
    else:
        print(f"Tier {tier}")
        for reason in reasons:
            print(f"- {reason}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
