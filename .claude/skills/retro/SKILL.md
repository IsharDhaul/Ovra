---
name: retro
description: Weekly retro for Ovra - what shipped, what broke and why, and one or two changes to the working rules. Run when Ishar asks for a retro or from the weekly scheduled task.
disable-model-invocation: true
---

# Weekly retro

1. Gather the last 7 days (read-only):
   ```bash
   git fetch -q origin main
   git log origin/main --since="7 days ago" --oneline
   gh pr list --state merged --search "merged:>=$(date -v-7d +%F 2>/dev/null || date -d '7 days ago' +%F)" --json number,title,headRefName
   gh pr list --state open --json number,title,createdAt
   ```
   Plus docs/BUGS.md entries found or fixed this week, and docs/PROGRESS.md.
2. Count: PRs merged by tier, bugs found (and by whom: tests, review, qa-ios, CI, Ishar), bugs that
   reached main, stuck bugs, goals that hit their turn limit.
3. For each bug: which risk (R1–R11) it was, and which layer should have caught it earlier.
   Look for a pattern across two or more bugs; one bug is not a pattern.
4. Write the retro as a new section at the top of docs/RETRO.md (create it if missing):
   `## Week of <date>` — shipped, broke (root causes, one line each), slow (what took most turns),
   and at most two proposed changes: a new test, a TESTING.md risk, a skill step, or a CLAUDE.md line.
5. Proposed changes to CLAUDE.md, skills or hooks are proposals only. List them for Ishar; don't
   make them. Docs-only retro commits go on a `docs/retro-<date>` branch as a tier 1 PR.
