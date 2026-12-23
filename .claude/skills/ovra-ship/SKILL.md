---
name: ovra-ship
description: Run all of Ovra's gates for the current branch, then push and open the pull request; merge it only if it is tier 1. Use when a feature or fix is finished, or when asked to ship, open a PR or merge.
---

# Ovra ship

Stop at the first gate that fails and fix it; never skip one.

1. **Branch.** Not on main. `git fetch origin main && git rebase origin/main` (your own branch only).
2. **Gates** — run what applies to the changed paths and paste each result:
   | Changed | Run |
   |---|---|
   | `ios/OvraCore/` | `make test-core` |
   | `ios/` | `make test-core test-ios lint-ios`, and qa-ios if any screen changed |
   | `backend/`, `fixtures/` | `make lint-backend test-backend` |
   | `scripts/` | `make test-scripts` |
   Then the ovra-review skill: both stages PASS.
3. **Docs.** docs/PROGRESS.md updated (move the item to Done). DECISIONS.md if anything was decided.
   BUGS.md entry closed for a fix. Spec checkboxes ticked.
4. **Tier.** `make pr-tier`. Paste the output.
5. **Push and open.** `git push -u origin HEAD`, then `gh pr create` with:
   ```
   Title: <conventional commit style>
   ## What   one paragraph, link docs/features/<slug>.md or BUGS.md entry
   ## Tier   <n> — <reasons from pr-tier>
   ## Evidence   each gate command with its pass line; review verdicts
   ## QA   screenshot list from .claude/tmp/qa/<slug>/ (attach images if Ishar asks)
   ## Not done   known gaps or MINOR review findings
   ```
6. **Merge.**
   - Tier 1: wait for CI (`gh pr checks --watch`), then `gh pr merge --squash --delete-branch`.
     The guard hook checks the tier again and blocks anything else.
   - Tier 2: stop. Tell Ishar the PR is ready, with its link.
   - Tier 3: stop. Tell Ishar it is ready and list the risky paths.
7. After a merge, `git switch main && git pull` and report the merged PR link.
