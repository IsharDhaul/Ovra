# Bugs

Every bug that reaches a branch, a PR or main gets an entry. Written by the investigate skill; read by
the weekly retro. Number bugs in order (BUG-1, BUG-2, …) and never reuse a number.

Status: **open** (not fixed) · **stuck** (3 attempts failed, waiting for Ishar) · **fixed** (merged).

## Entry format
```markdown
### BUG-<n> · <one-line symptom> · <status>
- Found: <date>, by <who/what: qa-ios, review, CI, Ishar>
- Area / risk: <feature slug> / <R1–R11 from docs/TESTING.md, or "new">
- Symptom: what the user sees, with exact steps or the failing command
- Reproduction: <test name that fails> (or recorded steps if no test is possible yet)
- Root cause: the actual reason, one or two sentences. "Unknown" only while open.
- Attempts: 1) hypothesis → result 2) … (required for stuck bugs)
- Fix: what changed and why it addresses the root cause (PR link)
- Regression test: <test name>, shown failing without the fix
- Fixed: <date>
```

## Open

(none)

## Fixed

(none)
