# Loops

How Ovra work runs unattended: `/goal` for building toward an end state, `/loop` for watching
something on a timer, scheduled tasks for checks that run with no session open.

## /goal in one paragraph
`/goal <condition>` keeps Claude working turn after turn until a separate evaluator model judges
the condition met. The evaluator **only reads the conversation**: it doesn't run commands. So every
goal must make Claude print its proof (command, exit code, pass/fail counts) each turn. Run goals in
auto mode so turns aren't stopped by permission prompts. `/goal` with no argument shows progress;
`/goal clear` stops it.

## Every goal has four parts
1. **One measurable end state** — tests pass, a bug can't be reproduced, a list is empty.
2. **The command that proves it** — `make test-core exits 0`, not "it works".
3. **What must not change** — no existing test edited, no files outside the spec's scope, no tier-3 paths.
4. **A turn limit** — `or stop after N turns and report what is left`. Features 25, bugs 15, small chores 10.

## What a goal may do on its own (auto mode)
May: edit code and tests on its branch, run any `make` target, use MobileBuildMCP, commit, push its
branch, open a PR, merge a **tier 1** PR once CI and the ovra-review skill pass.
Must stop and report: a hook blocks something · a tier-3 path is needed and the spec isn't approved ·
3 failed fix attempts (write docs/BUGS.md first) · a new dependency is needed · a product decision is
needed · the turn limit is hit. Stopping early with a clear report is a good outcome, not a failure.

## Why goals pause, and how to write ones that don't
The evaluator is a small model that reads only the conversation. It can't run commands or see
earlier sessions. A goal pauses ("goal checks kept finding it unmet") when Claude replies several
turns in a row without using a tool: usually because Claude thinks it is done or is waiting for
Ishar, but the evaluator can't see proof of every item. Three rules prevent that:
1. **Prove everything in the final message.** End with a DONE CHECKLIST that pastes real output
   for each item. Don't rely on proof from earlier turns or earlier sessions.
2. **Use proof that can be re-shown any time.** "Tests were red first" is proved by `git log`
   showing a `test:` commit before the first `feat:` commit, not by a test run from hours ago.
3. **Never wait inside a goal.** No "stop and ask me", no "wait for the merge". If a decision is
   needed, pick the safer default, write it under Open questions in the spec and in the PR, and
   carry on. Things only Ishar can do (approving a tier 3 spec, merging) happen outside goals.
4. **Name only skills Claude can run.** Project skills share one namespace with global skills and
   Claude Code's built-in commands, and the global or built-in one wins. The project's `ship` and
   `review` were hidden by Claude Code's built-in `/ship` (which Claude may not run itself) and by
   gstack's `review`, so goals asking for them could never finish. They are now `ovra-ship` and
   `ovra-review`; give any new project skill an `ovra-` name.
When a goal pauses anyway: press Ctrl+O to read the evaluator's reason. If the work is really done,
run `/goal clear`.

## Templates
**Feature goal**
```text
/goal Build docs/features/<slug>.md on branch feat/<slug>. Done when your latest message has a
DONE CHECKLIST with real output for each line: (1) git log --oneline origin/main..HEAD showing a
test: commit before the first feat: commit; (2) the summary line of make test-core (and make
test-ios / make test-backend if those areas changed) with 0 failures; (3) lint exit code 0;
(4) both ovra-review skill verdicts, SPEC PASS and CODE PASS; (5) git diff --stat origin/main, only
files in the spec's scope; (6) the PR URL from the ovra-ship skill. Never stop to ask: if a decision is
needed, choose the safer default, note it under Open questions in the spec and in the PR, and
continue. Don't edit existing tests, CLAUDE.md, .claude/ or files owned by other worktrees. Stop
after 30 turns and report what is left.
```

**Bug goal**
```text
/goal Fix BUG-<n> in docs/BUGS.md on branch fix/<slug>. Done when your latest message has a DONE
CHECKLIST with real output for each line: (1) git log --oneline origin/main..HEAD showing a test:
commit reproducing the bug before the fix: commit; (2) the summary line of the touched area's
suite with 0 failures; (3) git diff --stat origin/main showing no existing test edited or deleted;
(4) the BUGS.md entry with root cause, fix and regression test; (5) the PR URL. Follow the
investigate skill; after 3 failed fix attempts, write up what was tried in BUGS.md, print the
checklist with what is missing, and stop. Stop after 15 turns.
```

## Phase 1 goals
Each needs its spec written and plan-reviewed first (`docs/features/<slug>.md`). Order: the core
logic features before the screens that use them.

**1. settings-and-units** (tier 2)
```text
/goal Build docs/features/settings-and-units.md on branch feat/settings-and-units. Done when, with
the output printed: OvraCoreTests UnitsTests and LocaleTests (lbToKgToLbRoundTripsExactly,
displayRoundsToPlateStepWithoutChangingStoredValue, commaDecimalParsesInGerman and every other
acceptance test in the spec) were shown failing first and pass now; make test-core and make test-ios
exit 0; make lint-ios is clean; qa-ios walked the Settings screen in kg and lb, Dynamic Type XXL and
dark mode with no new open bugs; the ovra-review skill passes both stages; only files in the spec's scope
changed; docs/PROGRESS.md is updated and the PR is open. Don't edit existing tests, CLAUDE.md, .claude/
or supabase/. Stop after 25 turns and report what is left.
```

**2. starting-targets** (tier 3: touches the under-18 rule; Ishar approves the spec before this runs)
```text
/goal Build docs/features/starting-targets.md on branch feat/starting-targets. Done when, with the
output printed: every acceptance test in the spec, including MinorDeficitRuleTests
deficitClampedTo300ForUnder18 and turns18OnBirthdayNotBefore run against fixtures/demo_minor.json,
was shown failing first and passes now; targets for fixtures/demo_lifter.json match the spec's
worked example exactly; make test-core, make test-ios and make test-backend exit 0; lint is clean;
qa-ios walked onboarding to the targets screen for the demo lifter, the demo minor and a new user
with no new open bugs; the ovra-review skill passes both stages; docs/PROGRESS.md is updated and the PR is
open for Ishar. Don't edit existing tests, fixtures, CLAUDE.md or .claude/. Stop after 25 turns.
```

**3. next-session-targets** (tier 2; progression suggestions)
```text
/goal Build docs/features/next-session-targets.md on branch feat/next-session-targets. Done when,
with the output printed: every acceptance test in the spec was shown failing first and passes now,
including the default rule for the demo lifter's bench (first working set of 9 at 225 lb gives the
spec's suggested next weight), a custom rule (add weight at 6 reps) giving a different suggestion,
and progressionIncrementUsesDisplayUnit; no number shown in the logger is computed
outside OvraCore; make test-core and make test-ios exit 0; lint is clean; qa-ios logged a Push
session in lb and in kg and found no new open bugs; the ovra-review skill passes both stages; only files
in the spec's scope changed; docs/PROGRESS.md is updated and the PR is open. Don't edit existing
tests, CLAUDE.md or .claude/. Stop after 25 turns and report what is left.
```

**Bug example — food logged after midnight shows on the wrong day** (tier 1 if small)
```text
/goal Fix BUG-1 in docs/BUGS.md (a food logged at 00:30 local appears in the previous day's diary)
on branch fix/midnight-log. Done when, with the output printed: DayBoundaryTests
logAfterMidnightBelongsToNewDay, using fixtures/demo_lifter.json entry f-0003, was committed and shown
failing before any fix and passes now; make test-core and make test-ios exit 0; git diff origin/main
shows no existing test edited or deleted; the BUGS.md entry has symptom, root cause, fix, regression
test and date. Follow the investigate skill; after 3 failed attempts write up and stop. Stop after
15 turns.
```

## /loop: watching, not building
Use `/loop <interval> <prompt>` when the next step depends on something outside the session.
- Watch a PR's CI: `/loop 5m check gh pr checks <n>. If a check failed, read the log with gh run view
  --log-failed and fix it with the investigate skill. When all checks pass, run the ovra-ship skill's
  merge step (tier 1) or tell Ishar it is ready (tier 2/3). Stop when merged or handed over.`
- Watch review comments on a tier 2/3 PR: `/loop 15m read new comments on PR <n> with gh pr view
  --comments, address each in a new commit, reply on the PR, stop when Ishar approves.`
Don't use /loop for building; use /goal.

## Scheduled tasks (backend only)
Cloud runs have no Mac, so they can't build or test iOS. They can run:
- **Nightly, on main:** `make lint-backend test-backend-all test-scripts`; if anything fails, open an
  issue-style entry in docs/BUGS.md on a `fix/` branch and a tier 1 PR with the failing output.
- **Weekly, Monday:** dependency check (`cd backend && uv lock --upgrade --dry-run` and
  `uvx pip-audit`), report outdated or vulnerable packages; don't upgrade without a goal.
- **Weekly, Sunday evening:** the retro skill.
iOS checks run in goals on the Mac, and later in a macOS CI job.

## Models and effort
Not in CLAUDE.md, because model names change. Defaults, revisit when models change:
| Work | Model | Effort |
|---|---|---|
| Specs, plan-review, a bug after 2 failed attempts, anything tier 3 | strongest available (Opus today) | high |
| Feature goals, qa-ios, review | default (Opus) | medium |
| Docs, PROGRESS updates, retro, CI watching | Sonnet | low |
Skills can pin their own model in their frontmatter if one consistently needs more or less.
