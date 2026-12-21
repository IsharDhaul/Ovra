# Progress

Every goal loop updates this file as its last step. Newest first within each section.
Keep it short: one line per item, link the spec or PR.

## Done
- 2026-12-20 · `ios/OvraCore` Swift package: fixture loader, 3 tests, `make test-core`, CI job (wave 0)
- 2026-12-20 · iOS UI skills vendored and wired in (swiftui-pro, swiftui-design-principles, ios-accessibility)
- 2026-12-20 · Working rules: CLAUDE.md, TESTING, LOOPS, spec template, skills, hooks, PR tiers (branch `setup/claude-workflow`)
- 2026-12-20 · Backend skeleton: FastAPI app, `/health`, settings, coach structure, shared fixtures, 7 tests + 9 tooling tests, CI
- 2026-12 · Stack and product decisions (docs/DECISIONS.md)

## In progress
- (none)

## Blocked
- iOS work: needs the Xcode project and `ios/OvraCore` package created on the Mac (Ishar + Claude, first session on the Mac)
- Claude merging tier 1 PRs: needs branch protection on `main` requiring the `backend` check (GitHub settings, Ishar)
- Simulator QA: needs MobileBuildMCP approved on first launch (`.mcp.json`) and Xcode 26 with an iPhone 17 simulator
- DB-backed tests: needs a Supabase project and `supabase start` locally

## Next
Phase 1 build plan: docs/PHASE1.md (waves 0–4, three parallel lanes).
1. Wave 0: branch protection, `xcode-select --install`, `ios/OvraCore` package, training data model contract
2. Wave 1 lanes: A training maths · B exercise library and templates · C backend for training (tier 3)
3. Answer the open questions at the end of docs/PHASE1.md before the wave 1 specs
4. Xcode and DESIGN.md before wave 2
