# Progress

Every goal loop updates this file as its last step. Newest first within each section.
Keep it short: one line per item, link the spec or PR.

## Done
- 2026-12-23 · `workout-sync` part (a) (#21): sync endpoint, later-edit-wins, dev-only sign-in; answers 503 until part (b) ([spec](features/workout-sync.md))
- 2026-12-23 · `progression-rules` (#19): ProgressionRule type, default rule and steps, per-exercise overrides ([spec](features/progression-rules.md))
- 2026-12-23 · WT2's wave 1 work finished: `exercise-library` (#10, merged 2026-12-21) and `templates` (#18): Template types, Push/Pull/Legs, template comparison
- 2026-12-23 · Project skills renamed `ovra-ship` and `ovra-review`: built-in `/ship` and gstack's `review` were hiding them and stalling goals (#22)
- 2026-12-23 · `training-schema` (#12): migrations, owner-only RLS, static migration checker
- 2026-12-21 · `prs-and-e1rm`: estimated 1RM and PR detection in OvraCore (#17)
- 2026-12-21 · Merge approvals: `scripts/approve_pr.py` lets Ishar approve tier 2/3 PRs for Claude to merge; hook change in PR description awaits Ishar
- 2026-12-21 · `units`: kg/lb conversion, rounding to the lifter's step, Step type in OvraCore (#11)
- 2026-12-20 · Wave 0 done: branch protection, command line tools, OvraCore package (#5), training data model contract (#6)
- 2026-12-20 · `ios/OvraCore` Swift package: fixture loader, 3 tests, `make test-core`, CI job (wave 0)
- 2026-12-20 · iOS UI skills vendored and wired in (swiftui-pro, swiftui-design-principles, ios-accessibility)
- 2026-12-20 · Working rules: CLAUDE.md, TESTING, LOOPS, spec template, skills, hooks, PR tiers (branch `setup/claude-workflow`)
- 2026-12-20 · Backend skeleton: FastAPI app, `/health`, settings, coach structure, shared fixtures, 7 tests + 9 tooling tests, CI
- 2026-12 · Stack and product decisions (docs/DECISIONS.md)

## In progress
- WT3 · `workout-sync` (tier 3): part (a), endpoint and merge rule, merged (#21); part (b), `workout-sync-store` (Postgres store, per-user transaction), PR open. DB1–DB6 are written but have never run: they need a local Supabase, and must pass before real logs ([spec](features/workout-sync.md))
- WT2 · `food-search` (backend only, tier 3: nutrient rules and one new environment variable name): spec reviewed, waiting for Ishar's okay; no code yet ([spec](features/food-search.md))
- WT1 · `progression-rules`: ProgressionRule type, default rule and steps, per-exercise overrides; PR #19 open for Ishar (tier 2); next is `next-session-targets` ([spec](features/progression-rules.md))

## Blocked
- iOS app work: needs Xcode installed and `ios/Ovra.xcodeproj` created (Ishar + Claude, wave 2 setup session)
- Required CI check on `main`: PRs are required and force-push is off, but no check is. Requiring `backend` as it is would hold docs-only PRs, because its path filter skips them (workflow change + GitHub settings, Ishar)
- Simulator QA: needs Xcode 26 with an iPhone 17 simulator
- DB-backed tests: deferred by choice; migrations are checked statically until a Supabase project or local `supabase start` exists

## Next
Phase 1 build plan: docs/PHASE1.md (waves 0–4, three parallel worktrees).
1. Ishar: review PR #24, `workout-sync` part (b) (Postgres store); DB1–DB6 have never run
2. Rest of wave 1: WT1 `next-session-targets`
3. Xcode and DESIGN.md before wave 2
