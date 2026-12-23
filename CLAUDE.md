# Ovra

Ovra is an iOS app for intermediate lifters (US, ages 16–32) that replaces a food tracker, a workout
log and a wearable app, with one AI coach that connects them. Native Swift/SwiftUI (iOS 18+), Python
FastAPI backend on Supabase. The repo is public: keep it low-profile and never commit a secret.

Start every task by reading docs/PROGRESS.md. Plan: docs/PLAN.md. Features and slugs: docs/FEATURES.md.

## Repo layout
```
ios/Ovra.xcodeproj    app project; synchronized folders: create files on disk, never edit project.pbxproj
ios/Ovra/             SwiftUI app: Features/<Feature>/, Shared/
ios/OvraCore/         Swift package with every number and rule (units, macros, targets, progression,
                      1RM, day boundaries, barcodes, HRV). Foundation only: no UI, no network.
ios/OvraTests/        app unit tests (Swift Testing)    ios/OvraUITests/  a few XCUITest flows
backend/              FastAPI app (app/), pytest (tests/); app/domain/ for server-side calculations
supabase/             migrations and row-level-security policies (always tier 3)
fixtures/             shared test data: demo_lifter, demo_minor, new_user (both Swift and Python use it)
docs/                 plan, feature specs (docs/features/), TESTING, LOOPS, DECISIONS, BUGS, SWIFT
scripts/pr_tier.py    decides a PR's tier          .claude/  skills, reviewer agent, hooks, settings
```
`ios/OvraCore` exists (CI runs it on Linux too); `ios/Ovra.xcodeproj` comes with Xcode in wave 2.

## Commands (from the repo root)
```
make test-core          OvraCore tests: seconds, no simulator
make test-ios           full app tests on the iPhone 17 simulator (SIM="iPhone 16" make … to change)
make test-ios-ui        XCUITest flows only
make lint-ios           swift format lint --strict
make test-backend       pytest fast suite (no DB, no network)
make test-backend-all   includes tests marked slow (needs local Supabase)
make lint-backend       ruff check + format check (backend and scripts)
make test-scripts       tests for repo tooling
make pr-tier            this branch's PR tier and why
```
These are references, not a checklist: run the narrowest test while working, the full gates in ovra-ship.
For the simulator prefer MobileBuildMCP tools (`build_sim`, `test_sim`, `build_run_sim`, `snapshot_ui`,
`tap`, `screenshot`) over raw xcodebuild. Hooks only block unsafe actions (main, force-push, secrets,
signing files, Claude's own settings); everything else is yours, and Ishar reviews at the merge.

## Product rules
Never break these. The reviewer checks every PR against them; changing one or its code is tier 3.
1. Models never do arithmetic. Every number shown or stored comes from plain, tested code
   (OvraCore or backend/app/domain), and each number is computed in exactly one place.
2. Nutrient values come only from the food database (USDA FoodData Central, then Open Food Facts).
   Photo and voice logging produce drafts the user confirms.
3. Suggest and approve: next-session weights and reps are suggestions, computed from each
   exercise's own progression rule; the user can always change them. Any change to the user's plan
   is a proposal the user approves.
4. HRV as SDNN (Apple) and RMSSD (Whoop, Oura) are stored separately and never compared.
5. Users under 18 are never offered a deficit deeper than 300 kcal below estimated expenditure.
6. No secrets or privileged API keys in the app or the repo; AI and wearable calls go through the
   backend. Only `.env.example` files (names only) are committed.
7. Never push to main; one branch and one pull request per feature.

## Bug rules
- Tests first: acceptance criteria become failing tests before any feature code.
- Reproduce before fixing: every bug gets a failing test or a recorded reproduction first.
- Root cause before fix: investigate, form one hypothesis, test it, then fix. No guess-and-check edits.
- After 3 failed fix attempts, stop, write up what was tried in docs/BUGS.md and ask Ishar.
- Every fix ships with a regression test that fails without the fix.
- Never delete, skip or loosen a test, or change an assertion to match wrong output, to pass a check.
- Evidence before "done": show the command output that proves it. No claims without proof.
- A fresh-context reviewer checks every change: spec first, then code (ovra-review skill).
Bugs: use the investigate skill. Known risks R1–R11 and their tests: docs/TESTING.md.

## Definition of done
All of these, each shown with its output:
- every acceptance criterion in docs/features/<slug>.md has its named test, seen failing, now passing
- the gates for the changed areas pass (ovra-ship skill lists them); lint clean
- qa-ios ran on the simulator for any UI change and found no new open bugs
- ovra-review skill: SPEC PASS and CODE PASS
- docs/PROGRESS.md updated; DECISIONS.md and BUGS.md updated when something was decided or fixed
- `git diff --stat origin/main` shows only files in the spec's scope

## Feature workflow
spec (copy docs/features/_TEMPLATE.md) → plan-review skill → branch `feat/<slug>` → failing tests,
committed → minimal code to pass (logic in OvraCore first, UI last) → refactor green → qa-ios →
ovra-review → ovra-ship. Tier 3 waits for Ishar's okay on the spec before the branch starts.
Swift conventions: docs/SWIFT.md.

## UI work
UI quality decides whether people stay, so every screen uses three vendored skills (pinned; overrides in
`.claude/skills/VENDORED.md`): `swiftui-pro` while writing and reviewing SwiftUI,
`swiftui-design-principles` for spacing, type and colour, `ios-accessibility` for VoiceOver and
Dynamic Type. DESIGN.md decides the look; text always uses Dynamic Type styles; iOS 18 stays the
target, newer APIs go behind `if #available`. Every screen is QA'd at Dynamic Type XXL and in dark mode.

## Goal loops
Run substantial work as `/goal`: one measurable end state, the command that proves it, what must not
change, a turn limit. Templates and the Phase 1 goals are in docs/LOOPS.md; read it before starting
one. The goal evaluator only sees what you print, so print the proof (command, exit code, counts)
every turn. Last step of every goal: update docs/PROGRESS.md.
Stop and report instead of pushing on when: a hook blocks you, a tier-3 path is needed without an
approved spec, a new dependency or product decision is needed, or 3 fix attempts failed.

## Pull request tiers
`make pr-tier` decides; a hook re-checks before any merge.
- **Tier 1** · `fix/`, `test/`, `docs/` or `chore/` branch, ≤200 changed lines, nothing risky.
  Claude opens and merges (squash) once CI and review pass.
- **Tier 2** · features. Claude opens the PR with evidence and screenshots; Ishar merges.
- **Tier 3** · supabase/, auth, HealthKit, entitlements, Info.plist, product-rule code
  (`OvraCore/Sources/OvraCore/Rules/`, `backend/app/domain/rules/`), CLAUDE.md, .claude/, CI,
  or lines removed from an existing test. Ishar approves the spec first and merges.
- **Tier 2 and 3 merges by Claude** · only after Ishar reviews and runs
  `! python3 scripts/approve_pr.py <n>`, which records the PR's head commit; the hook then lets
  Claude merge that exact commit once CI passes. A new push cancels it. Claude never runs that
  script or writes `.git/ovra-approvals/`.

## Git
- Branch from fresh `origin/main`: `feat/`, `fix/`, `test/`, `docs/`, `chore/` + slug.
- Conventional commits (`feat:`, `fix:`, `test:`, `docs:`, `chore:`); commit failing tests separately.
- Author: `IsharDhaul <64447698+IsharDhaul@users.noreply.github.com>`. No other email, ever.
- Never push to main, force-push (use `--force-with-lease` on your own branch), or use `--no-verify`.

## Never touch
- `.env` files, keys, and signing files (`*.p12`, `*.p8`, `*.mobileprovision`, `*.cer`, `*.xcconfig`)
- `project.pbxproj` and `*.entitlements`: describe the change and ask Ishar
- `.claude/settings.json` and `.claude/hooks/`: propose changes, don't make them
- merged migrations in `supabase/migrations/`: add a new one instead
- real user or health data: use fixtures/
Hooks and deny rules enforce most of this. If one blocks you, stop and tell Ishar; never work around it.
