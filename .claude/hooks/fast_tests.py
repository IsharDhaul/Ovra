#!/usr/bin/env python3
"""Stop hook: before Claude ends a turn, run the fast tests for whatever part of the repo changed
on this branch. Exit 2 sends Claude back to work with the failure output.

backend/ or fixtures/ changed -> backend fast suite (pytest -m "not slow")
scripts/ changed             -> scripts tests
ios/OvraCore/ or fixtures/   -> swift test on OvraCore (Mac only; skipped if swift is missing)
The full simulator suite (make test-ios) is too slow for every turn; goals and ship run it.
"""

from __future__ import annotations

import os
import shutil
import subprocess
import sys

TIMEOUT = 170


def git(*args: str) -> list[str]:
    try:
        out = subprocess.run(["git", *args], capture_output=True, text=True, check=True).stdout
    except (subprocess.CalledProcessError, FileNotFoundError):
        return []
    return [line for line in out.splitlines() if line]


def changed_paths() -> list[str]:
    base = git("merge-base", "origin/main", "HEAD")
    paths = git("diff", "--name-only", base[0] if base else "HEAD")
    return paths + git("ls-files", "--others", "--exclude-standard")


def run(label: str, cmd: list[str], cwd: str) -> str | None:
    try:
        result = subprocess.run(cmd, cwd=cwd, capture_output=True, text=True, timeout=TIMEOUT)
    except subprocess.TimeoutExpired:
        return f"{label}: timed out after {TIMEOUT}s"
    if result.returncode == 0:
        return None
    tail = "\n".join((result.stdout + result.stderr).splitlines()[-60:])
    return f"{label} failed (exit {result.returncode}):\n{tail}"


def main() -> None:
    root = os.environ.get("CLAUDE_PROJECT_DIR", os.getcwd())
    os.chdir(root)
    paths = changed_paths()
    touched = lambda *prefixes: any(p.startswith(prefixes) for p in paths)  # noqa: E731
    failures = []
    uv = shutil.which("uv")

    if touched("backend/", "fixtures/") and uv:
        failures.append(
            run(
                "Backend fast tests",
                [uv, "run", "pytest", "-m", "not slow", "-q"],
                os.path.join(root, "backend"),
            )
        )
    if touched("scripts/") and uv:
        failures.append(
            run(
                "Scripts tests",
                [uv, "run", "pytest", "../scripts/tests", "-q"],
                os.path.join(root, "backend"),
            )
        )
    core = os.path.join(root, "ios", "OvraCore")
    if touched("ios/OvraCore/", "fixtures/") and os.path.isdir(core) and shutil.which("swift"):
        failures.append(run("OvraCore tests", ["swift", "test", "--package-path", core], root))

    failures = [f for f in failures if f]
    if failures:
        print(
            "Fast tests are failing. Fix the cause (do not loosen or skip tests), "
            "then finish.\n\n" + "\n\n".join(failures),
            file=sys.stderr,
        )
        sys.exit(2)
    sys.exit(0)


if __name__ == "__main__":
    main()
