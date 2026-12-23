---
name: ovra-review
description: Two-stage review of the current branch by a fresh, read-only reviewer subagent - first does it match the spec, then is the code sound. Use before shipping any change, and whenever asked to review.
---

# Two-stage review

1. Make the diff file:
   ```bash
   mkdir -p .claude/tmp && git fetch -q origin main && \
   git diff origin/main...HEAD > .claude/tmp/review.diff && git diff --stat origin/main...HEAD
   ```
   Uncommitted work isn't reviewed: commit first.
2. Check tests weren't weakened (deterministic, before any model looks):
   ```bash
   git diff origin/main...HEAD --numstat -- '*Tests*' '*/tests/*' | awk '$2 > 0'
   ```
   Any line printed means lines were removed from an existing test. That's tier 3 and needs Ishar,
   unless the removal is part of a new test added in this branch.
3. **Stage 1, spec.** Start the `reviewer` agent: "Stage SPEC. Diff: .claude/tmp/review.diff.
   Spec: docs/features/<slug>.md" (for a bug: "Bug: BUG-<n> in docs/BUGS.md").
4. If SPEC FAIL: fix each gap (tests first), commit, regenerate the diff, rerun stage 1.
5. **Stage 2, code.** Start a new `reviewer` agent with "Stage CODE" and the same inputs.
6. If CODE FAIL: fix each CRITICAL finding (bug in tests? use the investigate skill), commit, and
   run stage 2 once more. MINOR findings: fix if cheap, otherwise list them in the PR.
7. Two failed rounds on the same stage means the problem is structural: stop and tell Ishar.

Report both verdicts and the findings you fixed, with the final reviewer output pasted.
The reviewer only reads; you make every change.
