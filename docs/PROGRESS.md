# Progress

Every goal loop updates this file as its last step. Newest first within each section.
Keep it short: one line per item, link the spec or PR.

## Done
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
1. Create `ios/Ovra.xcodeproj` (synchronized folders, iOS 18) and `ios/OvraCore`, wire `make test-core` and `make test-ios`
2. Write DESIGN.md
3. Specs, in order: settings-and-units → onboarding-profile → starting-targets → exercise-library → live-workout-logger → next-session-targets → food-search → barcode-scan → food-diary
4. Supabase project, first migration and RLS (tier 3)
