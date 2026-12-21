# Decisions

One entry per decision, newest first. Never rewrite an old entry; if a decision changes, add a new
one that says which it replaces.

| Date | Decision | Options considered | Why |
|---|---|---|---|
| 2026-12-20 | Migrations are checked with `pglast` (Postgres's own parser), a test-only dependency | `sqlglot`; pattern matching | `create policy` is read as real syntax, so the RLS checks are exact. GPL-3.0-or-later, never imported by `backend/app` or shipped |
| 2026-12-20 | The database tests for the training schema (D1–D9 in docs/features/training-schema.md) must pass before the schema holds real logs | Trust the static checks | A static check shows a policy is written, not that Postgres enforces it |
| 2026-12-20 | `profiles` settings are nullable with no SQL defaults; null means OvraCore's default applies | Defaults in SQL; required columns | Each default lives in one place |
| 2026-12-20 | Template exercises are keyed by template and position and replaced when the template is saved; the only rows an owner may delete | Add an `id` to TemplateExercise (contract 0.2.0) | Matches the contract as agreed; the template is the record that syncs |
| 2026-12-20 | The exercise library is not stored in the database. `exercises` holds custom exercises in full and, for library lifts, only the user's rest and progression settings; `exercise_id` columns carry no foreign key | A full copy of each library lift per user; a shared library table | One source for names and muscles (OvraCore's JSON); every table stays owner-only |
| 2026-12-20 | Switching the display unit offers to convert the lifter's steps to the new unit (built in progression-settings) | Steps keep their unit; past sets round to a fixed precision | Rounding with a kg step after switching to lb would still show 220.46 lb |
| 2026-12-20 | Halfway weights round down to the lighter load (227.5 → 225 lb; assistance −37.5 → −40 lb) | Round half up | Ovra never shows or suggests more than was lifted |
| 2026-12-20 | Each set stores `entered_unit`; logged sets show as entered and round to the step only when shown in the other unit; suggestions always round to a loadable weight | Infer the unit from the number; always round past sets | Exact and simple to test; a 222 lb entry still shows 222 |
| 2026-12-20 | ProgressionRule (with its Step) is stored as one JSON value; Step JSON is flat with a `kind` field | Separate step columns; nested-by-kind JSON | Only the phone reads the step; new step kinds need no migration; flat JSON is easy to validate in Python and SQL |
| 2026-12-20 | Vendor three iOS UI skills (swiftui-pro, swiftui-design-principles, ios-accessibility), pinned, wired into plan-review, qa-ios and the reviewer | Install globally; UI/UX Pro Max; impeccable; AvdLee SwiftUI Expert | UI quality matters most to users; these three are native-iOS, MIT, script-free; pinning keeps updates reviewed |
| 2026-12-20 | Wave 1 writes Supabase migrations without a running database; real-database tests come later | Local Supabase in Docker now; hosted dev project now | Keeps the Mac light; static checks catch most schema mistakes early |
| 2026-12-20 | RIR optional, offered by a one-tap card when a set is ticked done | Required on every working set | Fast mid-workout logging while still collecting effort data |
| 2026-12-20 | Rest timer auto-starts per exercise (default in settings), Lock Screen countdown, "no rest" for supersets | Manual timer | Matches Strong, Boostcamp and Jefit; fewer taps |
| 2026-12-20 | Estimated 1RM: Epley default, Brzycki selectable; only working sets of 1–10 reps count for e1RM and PRs | Both always; all sets | Estimates get unreliable at high reps; warm-ups would distort PRs |
| 2026-12-20 | Own list of ~80 exercises plus user custom exercises (optional "based on" link, separate history) | Import an open database | Avoids licence issues; lifters invent gym-specific variations |
| 2026-12-20 | Progression is a per-exercise rule the user sets (rep range, effort, when to add weight, step size); Ovra suggests next session's numbers and the user decides. Default 5–8 reps to failure or 1 RIR, add weight when the first working set reaches 9+, barbell 2.5 lb a side | One fixed double-progression rule for everyone | Progressive overload differs by lifter and by exercise; science-based lifters expect control |
| 2026-12-20 | Product rule 3 reworded: next-session numbers are suggestions the user can change; plan changes still need approval | Keep "routine progression is automatic" | Matches the per-exercise rule decision |
| 2026-12-20 | Phase 1 order: training first, solo use (no TestFlight), barcode scanning later, up to three parallel worktrees (WT1–WT3), overnight loops allowed with turn limits | Food first; friends on TestFlight early | See docs/PHASE1.md |
| 2026-12-20 | Model and effort choices live in docs/LOOPS.md, not CLAUDE.md | In CLAUDE.md; per-skill only | CLAUDE.md loads every session and model names change often |
| 2026-12-20 | Three PR tiers, decided by `scripts/pr_tier.py`, merges enforced by a hook | Ishar merges everything; Claude merges everything | Small fixes shouldn't wait; risky changes (schema, auth, health data, product rules) always get a human |
| 2026-12-20 | Own small project skills (plan-review, investigate, qa-ios, review, ship, retro) adapted from gstack and Superpowers | Install gstack; install Superpowers | Both add global hooks, many skills and telemetry; gstack's iOS QA needs a USB device; gstack's own evals found /investigate no better than a plain prompt |
| 2026-12-20 | MobileBuildMCP (formerly XcodeBuildMCP) for simulator build, test and UI driving, telemetry off | gstack /ios-qa (real device); Apple's Xcode MCP only | Works with the simulator, structured output, taps and screenshots |
| 2026-12-20 | Swift Testing for logic, XCUITest for a few flows, pytest for the backend | XCTest everywhere | Swift Testing is the current standard; UI tests are slow so kept few |
| 2026-12-20 | Minimum iOS 18 while building; revisit before launch | iOS 26 only | Covers more devices; newest APIs not needed yet |
| 2026-12-20 | Plain Xcode project with synchronized folders + `OvraCore` Swift package | XcodeGen; Tuist | No generator to learn; agents never edit project.pbxproj; logic tests run in seconds without a simulator |
| 2026-12-20 | Python (FastAPI + SQLAlchemy) backend, at least while prototyping | Swift (Vapor); TypeScript | Fast to prototype; good AI and data tooling |
| 2026-12-20 | Supabase (Postgres with row-level security) | Firebase | Relational data fits food and training logs; RLS gives per-user access rules in the database |
| 2026-12 | One coach the user talks to; training, nutrition, recovery and cross-domain specialists behind it; suggest-and-approve | Several user-facing agents; fully automatic changes | Simpler for users; keeps them in control of their plan |
| 2026-12 | AI and wearable calls go through the backend | Direct from the app | Keys never ship in the app binary |
| 2026-12 | Free food data: USDA FoodData Central first, Open Food Facts for barcodes; review paid options before launch | FatSecret, Nutritionix | No cost while building |
| 2026-12 | US market, ages 16–32, under-18s allowed with a 300 kcal deficit cap | 18+ only | Target community includes high-school lifters |
| 2026-12 | Native Swift/SwiftUI, iOS only | React Native, Flutter | HealthKit depth and feel; one platform to start |
