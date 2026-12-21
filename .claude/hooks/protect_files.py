#!/usr/bin/env python3
"""PreToolUse hook for Edit/Write/MultiEdit/NotebookEdit. Exit 2 blocks the edit.

Safety only: secrets, signing files, and Claude's own settings and hooks. Everything else
(project file, entitlements, migrations) is guidance in CLAUDE.md and gets reviewed at the PR.
"""

import json
import os
import re
import sys

RULES = [
    (
        r"\.(p12|p8|cer|mobileprovision|xcconfig)$|ExportOptions\.plist$",
        "signing files are off-limits.",
    ),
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
    sys.exit(0)


if __name__ == "__main__":
    main()
