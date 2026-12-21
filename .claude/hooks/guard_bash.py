#!/usr/bin/env python3
"""PreToolUse hook for Bash. Exit 2 blocks the command and tells Claude why.

Blocks: pushing to main/master, force-pushes, --no-verify, reading .env files from the shell,
and `gh pr merge` on anything that is not a tier 1 PR (scripts/pr_tier.py decides).
"""

import json
import os
import re
import subprocess
import sys


def block(reason: str) -> None:
    print(f"Blocked by .claude/hooks/guard_bash.py: {reason}", file=sys.stderr)
    sys.exit(2)


def current_branch() -> str:
    try:
        return subprocess.run(
            ["git", "rev-parse", "--abbrev-ref", "HEAD"], capture_output=True, text=True, check=True
        ).stdout.strip()
    except (subprocess.CalledProcessError, FileNotFoundError):
        return ""


def check_push(cmd: str) -> None:
    for part in re.split(r"&&|\|\||;|\|", cmd):
        words = part.split()
        if "git" not in words or "push" not in words:
            continue
        args = words[words.index("push") + 1 :]
        if any(a in ("-f", "--force") or a.startswith("--force=") for a in args):
            block("force-push is not allowed. Use --force-with-lease on your own feature branch.")
        if any(a == "--mirror" or a == "--all" for a in args):
            block("pushing all branches is not allowed.")
        refs = [a for a in args if not a.startswith("-")]
        targets = refs[1:] if refs else []
        for ref in targets:
            dest = ref.split(":")[-1].lstrip("+").removeprefix("refs/heads/")
            if dest in ("main", "master"):
                block("never push to main. Open a pull request from a feature branch.")
        if len(refs) <= 1 and current_branch() in ("main", "master"):
            block("you are on main. Create a feature branch first.")


def check_merge(cmd: str) -> None:
    m = re.search(r"\bgh\s+pr\s+merge\b(.*)", cmd)
    if not m:
        return
    rest = m.group(1)
    if "--admin" in rest:
        block("--admin merges bypass branch protection and are never allowed.")
    number = re.search(r"(?:^|\s)#?(\d+)(?:\s|$)", rest)
    root = os.environ.get("CLAUDE_PROJECT_DIR", ".")
    tier_cmd = ["python3", os.path.join(root, "scripts", "pr_tier.py"), "--quiet"]
    if number:
        tier_cmd += ["--pr", number.group(1)]
    try:
        tier = subprocess.run(tier_cmd, capture_output=True, text=True, check=True).stdout.strip()
    except (subprocess.CalledProcessError, FileNotFoundError) as exc:
        block(f"could not work out the PR tier ({exc}); ask Ishar to merge.")
    if tier != "1":
        block(
            f"this is a tier {tier} PR. Only Ishar merges tier 2 and 3 PRs. "
            "Leave the PR open and tell him it is ready."
        )


def check_env_read(cmd: str) -> None:
    for token in re.findall(r"[\w./~-]*\.env(?:\.[\w-]+)?\b", cmd):
        if token.endswith(".env.example"):
            continue
        if re.search(r"(^|/)\.env(\.[\w-]+)?$", token):
            block(f"{token} holds real keys and must not be read, printed or copied.")


def main() -> None:
    data = json.load(sys.stdin)
    cmd = data.get("tool_input", {}).get("command", "")
    if re.search(r"--no-verify\b", cmd):
        block("--no-verify skips the repo's checks.")
    check_env_read(cmd)
    check_push(cmd)
    check_merge(cmd)
    sys.exit(0)


if __name__ == "__main__":
    main()
