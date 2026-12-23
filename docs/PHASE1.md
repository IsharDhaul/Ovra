# Phase 1 build plan

The MVP: log workouts, log food, see today. Built in waves of up to three parallel worktrees, each
worktree running one `/goal` at a time (templates in docs/LOOPS.md). Every feature still gets its spec from
`docs/features/_TEMPLATE.md` and a plan-review just before its goal starts, not all up front.

## Decisions that shape this plan (2026-12-20)
- **Training first, then food.** The target lifters care most about the workout log.
- **First version is for Ishar only.** No TestFlight yet, so Sign in with Apple, delete/export and
  the App Store items move to a "before friends" wave. The backend still stores data per user from day one.
- **Barcode scanning waits.** Food search covers logging until then.
- **Up to three worktrees at once** (Worktree 1, 2, 3), each in its own folder and branch.
- **Loops may run overnight** if the goal has a turn limit and the Mac stays awake and plugged in.
- **Xcode comes later.** Waves 0–1 need only Apple's command line tools (`xcode-select --install`, a few GB).

## Waves at a glance
| Wave | Needs | Worktrees (run in parallel) | Done when |
|---|---|---|---|
| 0 Foundations | command line tools | one setup session, no parallel worktrees | OvraCore builds, `make test-core` runs, the training data model is agreed |
| 1 Training logic | command line tools | WT1 training maths · WT2 exercise library and templates · WT3 backend for training | all wave 1 PRs merged, every test green |
| 2 Training screens | Xcode | WT1 live workout logger · WT2 library, templates and settings screens · WT3 history and charts | Ishar logs a real Push day on his phone |
| 3 Food | Xcode | WT1 food search backend then diary · WT2 targets and trend weight · WT3 dashboard | a full day of food and training shows on Today |
| 4 Before friends | Xcode | Sign in with Apple · delete and export · barcode scan | ready for a TestFlight build |

## Wave 0 · Foundations (one session, not parallel)
Ishar:
1. Turn on branch protection for `main` (require PRs and the `backend` check).
2. Run `xcode-select --install` on the Mac. Check that `swift --version` works.
Claude (branch `chore/ovracore-package`, tier 1):
3. Create `ios/OvraCore` as a Swift package (Swift 6, iOS 18 / macOS 15 platforms, Swift Testing),
   with one passing test and the `#filePath` fixture loader. `make test-core` exits 0. Add it to CI.
Claude + Ishar (branch `docs/training-model`, tier 2):
4. **Training data model contract** in `docs/contracts/training-model.md`: the shapes of Exercise,
   Template, Workout and Set (fields, units, IDs, time zone), shared by OvraCore and the backend.
   Worktrees 2 and 3 build against it, so it must be merged before wave 1 starts.
5. ~~Answer the open questions~~ done 2026-12-20 (sections above).

## Wave 1 · Training logic (three worktrees, no Xcode)
Worktrees only touch their own folders, so they don't conflict. The one shared file is docs/PROGRESS.md:
each worktree edits only its own line under "In progress".

| Worktree | Branches, in order | Folders it owns | Tier | Turn limit |
|---|---|---|---|---|
| **WT1 · Training maths** | `feat/units` → `feat/prs-and-e1rm` → `feat/progression-rules` → `feat/next-session-targets` | `ios/OvraCore/Sources/OvraCore/{Units,Progression}/` and their tests | 2 | 25 each |
| **WT2 · Library and templates (data)** | `feat/exercise-library` → `feat/templates` | `ios/OvraCore/Sources/OvraCore/{Library,Templates,Resources}/` (SwiftPM bundles resources only inside the target) | 2 | 25 each |
| **WT3 · Backend for training** | `feat/training-schema` → `feat/workout-sync` | `supabase/`, `backend/app/` (training parts), `backend/tests/` | **3** (Ishar approves the spec first) | 25 each |

What each delivers:
- **WT1** · kg↔lb conversion and plate rounding (R1); estimated 1RM and PR detection after a
  session; a ProgressionRule type (see "Progression" below) and the suggestion engine that turns a
  rule plus past sets into next session's suggested weight and reps, in the user's unit. Pure functions,
  tested against `fixtures/demo_lifter.json`.
- **WT2** · A curated starting list of exercises (name, primary and secondary muscles, equipment,
  movement pattern) as validated JSON, plus a Template type (ordered exercises with target sets, rep range and
  rest time), a CustomExercise type with optional "based on" link, and the Push/Pull/Legs starter templates. No screens.
- **WT3** · Supabase migrations and RLS for profiles, exercises, templates, workouts and sets; a
  workout sync endpoint that upserts by client UUID so replays never duplicate (R5). A dev-only
  auth stub for Ishar; real Sign in with Apple waits for wave 4.
  **No database yet (decided 2026-12-20):** WT3 writes the migrations and checks them without a
  running Postgres (SQL parses, every table has RLS on and an owner-only policy, columns match the
  contract). Tests against a real database (`-m slow`) run later, on local Supabase or a hosted dev
  project.

## Wave 2 · Training screens (Xcode installed)
First, one setup session: create `ios/Ovra.xcodeproj` (synchronized folders, iOS 18, Swift Testing)
and approve MobileBuildMCP. Then three worktrees:
- **WT1 · Live workout logger + rest timer**, the biggest one, with the RIR card, Live Activity, and split rows for one-arm/one-leg
  exercises (45 s switch rest, full rest after both sides; see docs/contracts/training-model.md). Last time's numbers beside each set,
  next-session targets from wave 1's WT1.
- **WT2 · Exercise library, templates, settings/units, and progression settings** (setup questionnaire
  plus per-exercise rules).
- **WT3 · History and charts**, plus PRs surfaced after a session.
Each screen goes through qa-ios (Dynamic Type XXL, dark mode, kg and lb) and the UI skills.
The local-first store on the phone and sync to wave 1's WT3 endpoint come with WT1.

## Wave 3 · Food (no barcode)
- **WT1 · Food search backend** (USDA FoodData Central first, Open Food Facts second, proxied by the
  backend so keys stay server-side) → food diary → serving editor → quick add → copy a day or meal.
  The backend part can start during wave 2 because it doesn't need Xcode.
- **WT2 · Onboarding profile → starting targets** (under-18 rule, tier 3) and **trend weight**.
- **WT3 · Daily dashboard**, last, because it shows everything else.

## Wave 4 · Before anyone else uses it
Sign in with Apple, delete account and export data, barcode scan, then a TestFlight build.

## How each worktree runs (loop engineering)
1. **Spec.** Claude drafts `docs/features/<slug>.md`, runs plan-review. Tier 3: Ishar approves.
2. **Worktree.** `git worktree add ../ovra-wt<N> -b feat/<slug> origin/main`, then `claude` in that
   folder. One terminal tab per worktree, named WT1, WT2, WT3. Worktree numbers are reused each wave.
3. **Goal.** Paste the feature goal from docs/LOOPS.md with the slug filled in, in auto mode.
   It writes failing tests first, builds to green, runs ovra-review, then ovra-ship opens the PR.
4. **Overnight.** Plug the Mac in and run `caffeinate -dis` in a spare tab, or the Mac sleeps and the
   loops stop. Turn limits (25 per feature, 15 per bug) stop a stuck loop; it writes up where it got to.
5. **Morning.** Check docs/PROGRESS.md and the open PRs. Tier 1 PRs are already merged; tier 2 and 3
   wait for Ishar. Then start that worktree's next goal from fresh `origin/main`.
6. **Clean up.** `git worktree remove ../ovra-wt<N>` after its PR merges. Wave 2 worktrees each get
   their own Xcode build folder, so clear DerivedData when space is tight.
Models: strong model for specs and tier 3, default for goals, cheaper for docs (docs/LOOPS.md).

## Progression (decided 2026-12-20)
Progressive overload means different things to different lifters, so Ovra tracks and suggests;
the lifter decides.
- **A rule per exercise** with four parts: rep range, effort (to failure or a set RIR), when to add
  weight (the first working set reaching N reps, N chosen by the user), and step size.
- **Steps fit the equipment:** barbell in plates (default 2.5 lb a side, 5 lb total), dumbbells to the
  next available size, machines by their own step. The user can set any of these.
- **Default rule** (science-based starting point, not a requirement): 5–8 reps, to failure or 1 RIR;
  add weight when the first working set beats the top of the range (9+ reps). Only the first working
  set triggers it.
- **A setup questionnaire** asks how the lifter likes to progress and sets their default rule; any
  exercise can override it.
- **Suggestions, never orders.** OvraCore computes next session's suggested weight and reps from the
  rule and past sets; the logger shows it beside the set and the lifter can take it or type their own.
  Ovra also tracks how each lift is progressing and comments on it. It never changes numbers itself.

## Logging, rest timer and strength numbers (decided 2026-12-20)
- **RIR is optional but one tap away.** Ticking a set done opens a small card with RIR buttons
  (0, 1, 2, 3, 4+, skip). Dismissing it is fine; nothing else asks for RIR.
- **Rest timer starts by itself** when a set is ticked done, using that exercise's rest time, or the
  default from settings when it has none. Quick presets (30 s, 1, 2, 3, 5 min), ±15 s while running,
  countdown on the Lock Screen and Dynamic Island (Live Activity), a haptic and notification when rest
  is over. An exercise set to "no rest" (e.g. the first half of a superset) starts no timer.
- **Estimated 1RM uses Epley by default** (Brzycki selectable in settings). Only working sets of
  1–10 reps count for estimated 1RM and PRs; warm-ups never count.
- **Exercise library:** our own list of about 80 common lifts (name, primary and secondary muscles,
  equipment, movement pattern), written by us to avoid licence issues. Users can add **custom
  exercises**, optionally "based on" a library exercise so they count toward the same muscles; their
  history and PRs stay separate. Every exercise, custom or not, has its own progression rule and rest time.

## Open questions
None blocking wave 1. Wave 0 still needs branch protection on `main` (Ishar).
