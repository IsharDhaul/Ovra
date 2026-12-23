# Progress

Every goal loop updates this file as its last step. Newest first within each section.
Keep it short: one line per item, link the spec or PR.

## Done
- 2026-12-23 · Project skills renamed `ovra-ship` and `ovra-review`: built-in `/ship` and gstack's `review` were hiding them and stalling goals
- 2026-12-23 · `training-schema` (#12): migrations, owner-only RLS, static migration checker · `templates` (#18): Template types, Push/Pull/Legs, template comparison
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
- WT3 · `workout-sync` (tier 3): part (a), endpoint and merge rule, is PR #21; part (b), `workout-sync-store` (Postgres store, per-user transaction), PR open on top of it. DB1–DB6 are written but have never run: they need a local Supabase, and must pass before real logs ([spec](features/workout-sync.md))
- WT1 · `progression-rules`: ProgressionRule type, default rule and steps, per-exercise overrides; PR #19 open for Ishar (tier 2); next is `next-session-targets` ([spec](features/progression-rules.md))

## Blocked
- iOS work: needs the Xcode project and `ios/OvraCore` package created on the Mac (Ishar + Claude, first session on the Mac)
- Claude merging tier 1 PRs: needs branch protection on `main` requiring the `backend` check (GitHub settings, Ishar)
- Simulator QA: needs MobileBuildMCP approved on first launch (`.mcp.json`) and Xcode 26 with an iPhone 17 simulator
- DB-backed tests: deferred by choice; migrations are checked statically until a Supabase project or local `supabase start` exists

## Next
Phase 1 build plan: docs/PHASE1.md (waves 0–4, three parallel worktrees).
1. Wave 1 worktrees: WT1 training maths · WT2 exercise library and templates · WT3 backend for training (tier 3)
2. Xcode and DESIGN.md before wave 2
