#!/usr/bin/env python3
"""Ishar runs this after reviewing a tier 2 or tier 3 PR, as `! python3 scripts/approve_pr.py <n>`.

It records the PR's head commit in <git common dir>/ovra-approvals/<n>. The Bash guard hook lets
Claude merge that PR only while its head still matches, so a push after the review cancels the
approval. Claude never runs this script or writes the approval files.
"""

import json
import subprocess
import sys
from pathlib import Path


def approvals_dir() -> Path:
    common = subprocess.run(
        ["git", "rev-parse", "--git-common-dir"], capture_output=True, text=True, check=True
    ).stdout.strip()
    return Path(common).resolve() / "ovra-approvals"


def pr_head(number: str) -> dict:
    out = subprocess.run(
        ["gh", "pr", "view", number, "--json", "number,title,headRefOid"],
        capture_output=True,
        text=True,
        check=True,
    ).stdout
    return json.loads(out)


def record_approval(number: str, sha: str, directory: Path) -> Path:
    directory.mkdir(parents=True, exist_ok=True)
    path = directory / number
    path.write_text(sha + "\n")
    return path


def parse_number(arg: str) -> str:
    number = arg.lstrip("#")
    if not number.isdigit():
        raise ValueError(f"not a PR number: {arg}")
    return number


def main(argv: list[str]) -> int:
    if len(argv) != 1:
        print("usage: approve_pr.py <pr number>", file=sys.stderr)
        return 2
    number = parse_number(argv[0])
    pr = pr_head(number)
    record_approval(number, pr["headRefOid"], approvals_dir())
    print(f"Approved #{pr['number']} {pr['title']} at {pr['headRefOid'][:8]}")
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
