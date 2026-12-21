#!/usr/bin/env python3
"""PreToolUse hook for Edit/Write/MultiEdit/NotebookEdit. Exit 2 blocks the edit.

Protected: Xcode project file (synchronized folders make edits unnecessary), signing and
entitlement files, secrets, merged Supabase migrations, and Claude's own settings and hooks.
"""

import json
import os
import re
import subprocess
import sys

RULES = [
    (
        r"\.pbxproj$|\.xcodeproj/",
        "never edit the Xcode project file. Files in synchronized "
        "folders are picked up automatically; if a target or setting must change, ask Ishar.",
    ),
    (
        r"\.(p12|p8|cer|mobileprovision|xcconfig)$|ExportOptions\.plist$",
        "signing files are off-limits.",
    ),
    (r"\.entitlements$", "entitlements are tier 3. Describe the change and ask Ishar to make it."),
    (
        r"(^|/)\.env(\.(?!example$)[\w-]+)?$",
        ".env files hold real keys. Edit .env.example (names only).",
    ),
    (r"(^|/)secrets/", "secrets/ is off-limits."),
    (
        r"(^|/)\.claude/(settings\.json|hooks/)",
        "Claude's own guardrails can't be edited by Claude. Propose the change to Ishar instead.",
    ),
]


def is_merged_migration(rel: str) -> bool:
    if not re.match(r"supabase/migrations/", rel):
        return False
    try:
        out = subprocess.run(
            ["git", "ls-tree", "--name-only", "origin/main", "--", rel],
            capture_output=True,
            text=True,
            check=True,
        ).stdout
    except (subprocess.CalledProcessError, FileNotFoundError):
        return False
    return bool(out.strip())


def main() -> None:
    data = json.load(sys.stdin)
    tool_input = data.get("tool_input", {})
    path = tool_input.get("file_path") or tool_input.get("notebook_path") or ""
    root = os.environ.get("CLAUDE_PROJECT_DIR", os.getcwd())
    rel = os.path.relpath(os.path.abspath(path), root) if path else ""
    for pattern, reason in RULES:
        if re.search(pattern, rel):
            print(f"Blocked by .claude/hooks/protect_files.py: {rel}: {reason}", file=sys.stderr)
            sys.exit(2)
    if is_merged_migration(rel):
        print(
            f"Blocked: {rel} is already on main. Add a new migration instead of editing it.",
            file=sys.stderr,
        )
        sys.exit(2)
    sys.exit(0)


if __name__ == "__main__":
    main()
