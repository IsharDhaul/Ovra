# Exercise library (data)

| Field | Value |
|---|---|
| Slug | `exercise-library` |
| Phase | 1 (wave 1, Worktree 2) |
| Tier | 2 (OvraCore `Library/`, its resource, `Package.swift`, tests, docs; nothing under `Rules/`, `supabase/` or `.claude/`) |
| Status | in review (approved by Ishar's answers, 2026-12-20) |
| Branch | `feat/exercise-library` |

## Summary
OvraCore gets the types that describe an exercise (Exercise, Muscle, Equipment, MovementPattern,
LoadType) and a bundled, validated list of 80 common lifts we wrote ourselves. It can also build and
validate a user's custom exercise, optionally "based on" a library exercise. Data and rules only:
the library screen comes in wave 2 (WT2), the template type in `feat/templates`.

## User story
As an intermediate lifter, I want the lifts I already do to be there with the right muscles and
equipment, and to add my gym's odd variations myself, so that logging starts in seconds and my
history is filed under the right lift.

## Screens
None. OvraCore only (Foundation, no UI). The library and custom-exercise screens are wave 2 WT2.
- Design reference: none (DESIGN.md does not exist yet and no screen is built).

## Data touched
| Data | Read / write | Where it lives | Units stored |
|---|---|---|---|
| Library exercises | read | `ios/OvraCore/Sources/OvraCore/Resources/exercises.json`, loaded as `[Exercise]` by `ExerciseLibrary` | none (no weights) |
| Custom exercise | built and validated (not stored here) | `Exercise` value with `isCustom == true`; persistence and sync come with the wave 2 local store | none |

New tables, columns or RLS policies? **no**. WT3 owns the `exercises` table in `feat/training-schema`.
Numbers this feature computes: none.

### Types (`ios/OvraCore/Sources/OvraCore/Library/`, one type per file)
Field names follow docs/contracts/training-model.md (camelCase in Swift, snake_case in JSON).
- `Muscle`, `Equipment`, `LoadType`: `String`-backed enums with exactly the contract's cases.
- `MovementPattern`: the contract's `Pattern` (renamed in Swift because `Pattern` is too generic);
  JSON values unchanged.
- `ExerciseID`: a string that is either a library slug (`^[a-z0-9]+(_[a-z0-9]+)*$`) or a lowercase
  UUID (custom). Decoding any other string fails.
- `Exercise`: `id, name, primaryMuscles, secondaryMuscles, equipment, movementPattern, loadType,
  isUnilateral, isCustom, basedOnExerciseID`. Descriptive fields only (decisions 1 and 2).
- `ExerciseLibrary`: `bundled()` loads and validates the resource; `init(data:)` does the same for
  any JSON (used by tests); `exercises` sorted by id; `exercise(id:) -> Exercise?`.
- `CustomExercise.make(...)`: builds a validated custom `Exercise` (rules under AC16–AC21).
- `ExerciseValidationError`: one case per rule. Cases about one entry name its id (and field or
  value); `nameTaken` names the clashing name, `unknownBase` the base id, and `notAnArrayOfObjects`
  is about the whole file.

### Library file rules
- One JSON array, one exercise per line, sorted by `id` (keeps the diff of an 80-entry file ~80 lines).
- Library entries hold the descriptive fields only: `id, name, primary_muscles, secondary_muscles,
  equipment, movement_pattern, load_type, is_unilateral`. The loader sets `is_custom = false`
  and `based_on_exercise_id` to null. Any other key is an error (catches typos such as `primary_muscle`).
- Slug convention: `<equipment>_<lift>` (`dumbbell_row`), except lifts whose name already says the
  equipment (`pull_up`, `dip`, `ez_bar_curl`, `trap_bar_deadlift`, `t_bar_row`).
- **Slugs are permanent once shipped.** History points at them. Names may be reworded freely.
  A committed list of shipped slugs guards this (AC9); taking a line out of it is tier 3.
- `is_unilateral` means all reps on one side, then the other (each side its own set). Alternating
  lifts such as walking lunges are not unilateral.
- `load_type` is `bodyweight` when the body is the load: push-ups, dips, pull-ups, chin-ups, their
  assisted machines, inverted rows, back extensions, hanging leg raises, ab-wheel rollouts.
- Resource location: SwiftPM only bundles resources inside the target folder, so the file lives at
  `Sources/OvraCore/Resources/exercises.json` (not `ios/OvraCore/Resources/` as PHASE1 says), and
  `Package.swift` gains `resources: [.copy("Resources/exercises.json")]`. PHASE1's WT2 row is
  updated to match. `Bundle.module` works on Linux, so CI stays as it is.

## Product rules that apply
- [x] 1 No model arithmetic: the library is hand-written data; nothing is computed. A later AI
  feature reads exercises, it never makes them up.
- [ ] 2 Nutrients from the database only: not food.
- [x] 3 Suggest and approve: library exercises carry no progression rule or rest time, so
  the user's defaults apply until the user changes them. A custom exercise copies muscles and
  equipment from its base only as editable defaults.
- [ ] 4 SDNN and RMSSD kept apart: not recovery data.
- [ ] 5 Under-18 deficit: not targets.
- [x] 6 No secrets: plain JSON with no keys and no network. The list is our own, so no licence issue.

## Edge cases
- R1 kg/lb: exercises hold no weights. Steps and units belong to ProgressionRule (WT1). Not applicable.
- R5 duplicates after offline use: custom ids are client-made lowercase UUIDs (AC16); library ids
  are stable slugs that never change once shipped (AC9); fixture slugs resolve (AC8).
- R8 new user: no custom exercises; the library alone loads and lookups of unknown ids return nil,
  not a crash (AC1, AC14).
- R10 locales: custom-name clashes compare case- and diacritic-insensitively ("Café row" = "cafe
  row") (AC20). Library names are English only; translating them is out of scope.
- Others: a broken library file must fail loudly in tests and CI, never ship half-loaded (AC11–AC13).
  Timed or distance lifts (plank, farmer's carry) don't fit a reps-only Set, so they are left out
  (open question 3).
- R2, R3, R4, R6, R7, R9, R11: not applicable (no times, food, barcodes, health data, ages or model text).

## Acceptance criteria
Tests live in `ios/OvraCore/Tests/OvraCoreTests/Library/`. Bad-data cases use inline JSON in the
test, not fixtures (fixtures are people).

Bundled library
- [x] AC1 Given the bundled resource, when `ExerciseLibrary.bundled()` loads it, then it succeeds
  with 75–85 exercises → `OvraCoreTests/ExerciseLibraryTests/bundledLibraryLoadsAboutEightyExercises()`
- [x] AC2 Every id is unique and is a slug → `OvraCoreTests/ExerciseLibraryTests/bundledIdsAreUniqueSlugs()`
- [x] AC3 Every name is non-empty and unique, ignoring case and diacritics → `OvraCoreTests/ExerciseLibraryTests/bundledNamesAreUnique()`
- [x] AC4 Every exercise has at least one primary muscle, no muscle listed twice, and no muscle in
  both primary and secondary → `OvraCoreTests/ExerciseLibraryTests/everyExerciseHasPrimaryMusclesAndNoOverlap()`
- [x] AC5 Every Muscle is a primary muscle somewhere; every Equipment and MovementPattern is used,
  except an explicit exemption list in the test (`carry` only) → `OvraCoreTests/ExerciseLibraryTests/libraryCoversEveryMuscleEquipmentAndPattern()`
- [x] AC6 Equipment `bodyweight` always means load type `bodyweight`; `pull_up`, `chin_up`, `dip`,
  `push_up`, `machine_assisted_pull_up`, `machine_assisted_dip` are `bodyweight` → `OvraCoreTests/ExerciseLibraryTests/bodyweightAndAssistedLiftsUseBodyweightLoad()`
- [x] AC7 Every library entry has `isCustom == false` and nil `basedOnExerciseID` → `OvraCoreTests/ExerciseLibraryTests/libraryEntriesCarryNoUserSettings()`
- [x] AC8 Every exercise slug used in `fixtures/*.json` exists in the library → `OvraCoreTests/ExerciseLibraryTests/fixtureExerciseSlugsExistInLibrary()`
- [x] AC9 Every slug in `Tests/OvraCoreTests/Support/shipped_exercise_slugs.txt` exists in the
  library (the file starts as this PR's 80 slugs) → `OvraCoreTests/ExerciseLibraryTests/everyShippedSlugStillExists()`
- [x] AC10 The file's entries are sorted by id → `OvraCoreTests/ExerciseLibraryTests/libraryFileIsSortedById()`

Validation of library JSON
- [x] AC11 Given an entry with `"primary_muscles": ["pecs"]`, when loaded, then it throws an error
  naming the entry's id and the value `pecs` → `OvraCoreTests/LibraryValidationTests/unknownEnumValueIsRejectedNamingTheExercise()`
- [x] AC12 Given an entry with an extra or misspelt key, when loaded, then it throws naming the key → `OvraCoreTests/LibraryValidationTests/unknownKeyIsRejected()`
- [x] AC13 Each of these is rejected with its own error case: duplicate id, duplicate name, id that
  isn't a slug, empty `primary_muscles`, muscle in both lists, equipment `bodyweight` with load
  `external`, missing required field → `OvraCoreTests/LibraryValidationTests/invalidEntryIsRejected(_:)` (parameterised)
- [x] AC14 `exercise(id: "barbell_bench_press")` returns the bench press; an unknown id returns nil → `OvraCoreTests/ExerciseLibraryTests/lookupByIdReturnsExerciseOrNil()`

Encoding (shared with the backend)
- [x] AC15 An `Exercise` encodes with exactly the contract 0.2.0 snake_case keys (`id, name,
  primary_muscles, secondary_muscles, equipment, movement_pattern, load_type, is_unilateral,
  is_custom, based_on_exercise_id`; null encoded as null) and decodes back equal → `OvraCoreTests/ExerciseCodingTests/encodesContractKeysAndRoundTrips()`

Custom exercises
- [x] AC16 Given a name and attributes and no base, when made, then the id is the given UUID in
  lowercase, `isCustom` is true and `basedOnExerciseID` is nil → `OvraCoreTests/CustomExerciseTests/customExerciseHasLowercaseUUIDAndIsCustom()`
- [x] AC17 Given base `barbell_bench_press`, when made without other attributes, then muscles,
  equipment, pattern, load type and unilateral are copied from the base, the id is its own, and
  `basedOnExerciseID == "barbell_bench_press"` → `OvraCoreTests/CustomExerciseTests/basedOnCopiesBaseAttributesButKeepsOwnId()`
- [x] AC18 Given a base and explicit muscles or equipment, the explicit values win → `OvraCoreTests/CustomExerciseTests/explicitAttributesOverrideTheBase()`
- [x] AC19 A base that is not in the library (unknown slug or a custom UUID) is rejected → `OvraCoreTests/CustomExerciseTests/basedOnMustBeALibraryExercise()`
- [x] AC20 The name is trimmed; it is rejected when empty, over 60 characters, or equal (ignoring
  case and diacritics) to a library name or one of the given existing custom names → `OvraCoreTests/CustomExerciseTests/invalidCustomNameIsRejected(_:)` (parameterised)
- [x] AC21 Without a base, at least one primary muscle is required and the AC4 muscle rules apply → `OvraCoreTests/CustomExerciseTests/customWithoutBaseNeedsPrimaryMuscle()`
- [x] AC23 Given contract JSON for an Exercise (as the backend will send it), decoding is rejected when
  `is_custom` is true with a slug id, false with a UUID id, or false with a `based_on_exercise_id` → `OvraCoreTests/ExerciseCodingTests/idKindMustMatchIsCustom(_:)` (parameterised)

Name length counts characters as the user sees them (Swift `Character`s), so "Café" is 4.

## Out of scope
- `progression_rule` on Exercise: not on Exercise at all from contract 0.2.0 (decisions 1 and 2).
- `ExerciseSettings` (per-user rest, switch rest and rule for any exercise) and its validation:
  the contract 0.2.0 PR, then progression-settings and rest-timer.
- Search, filters and sorting for the picker: library screen, wave 2 WT2.
- Storing and syncing custom exercises (`user_id`, timestamps, `deleted_at`): local store and sync,
  wave 2 WT1, plus WT3's table.
- Templates and the Push/Pull/Legs starters: `feat/templates`, next on this worktree.
- Timed holds and carries (decision 3); exercise videos, instructions and images; translated names.
- The backend reading the same JSON to check library slugs: later, if WT3 needs it.

## Files in scope
`ios/OvraCore/Sources/OvraCore/Library/*.swift` · `ios/OvraCore/Sources/OvraCore/Resources/exercises.json` ·
`ios/OvraCore/Package.swift` (resources line) · `ios/OvraCore/Tests/OvraCoreTests/Library/*.swift` ·
`ios/OvraCore/Tests/OvraCoreTests/Support/shipped_exercise_slugs.txt` · this spec · docs/PHASE1.md
(WT2 resource path) · docs/PROGRESS.md.
Estimated size: ~85 lines of JSON, ~80 slugs, ~250 lines of types, ~400 lines of tests. One PR, under 800 lines.

## Exercise list (80)
Names are sentence case, equipment first. Flags: **U** unilateral, **BW** bodyweight load. Muscles are
primary; secondary in brackets.

| # | Slug | Muscles | Equipment | Pattern | Flags |
|---|---|---|---|---|---|
| 1 | barbell_bench_press | chest (front_delts, triceps) | barbell | horizontal_push | |
| 2 | barbell_incline_bench_press | chest, front_delts (triceps) | barbell | horizontal_push | |
| 3 | barbell_close_grip_bench_press | triceps, chest (front_delts) | barbell | horizontal_push | |
| 4 | dumbbell_bench_press | chest (front_delts, triceps) | dumbbell | horizontal_push | |
| 5 | dumbbell_incline_bench_press | chest, front_delts (triceps) | dumbbell | horizontal_push | |
| 6 | smith_machine_incline_bench_press | chest, front_delts (triceps) | smith_machine | horizontal_push | |
| 7 | machine_chest_press | chest (front_delts, triceps) | machine | horizontal_push | |
| 8 | machine_incline_chest_press | chest, front_delts (triceps) | machine | horizontal_push | |
| 9 | push_up | chest (front_delts, triceps, abs) | bodyweight | horizontal_push | BW |
| 10 | dip | chest, triceps (front_delts) | bodyweight | vertical_push | BW |
| 11 | machine_assisted_dip | chest, triceps (front_delts) | machine | vertical_push | BW |
| 12 | dumbbell_fly | chest (front_delts) | dumbbell | isolation | |
| 13 | cable_fly | chest (front_delts) | cable | isolation | |
| 14 | machine_pec_deck | chest (front_delts) | machine | isolation | |
| 15 | barbell_overhead_press | front_delts (side_delts, triceps, upper_back) | barbell | vertical_push | |
| 16 | dumbbell_shoulder_press | front_delts (side_delts, triceps) | dumbbell | vertical_push | |
| 17 | dumbbell_arnold_press | front_delts, side_delts (triceps) | dumbbell | vertical_push | |
| 18 | machine_shoulder_press | front_delts (side_delts, triceps) | machine | vertical_push | |
| 19 | dumbbell_lateral_raise | side_delts | dumbbell | isolation | |
| 20 | cable_lateral_raise | side_delts | cable | isolation | U |
| 21 | machine_lateral_raise | side_delts | machine | isolation | |
| 22 | dumbbell_rear_delt_fly | rear_delts (upper_back) | dumbbell | isolation | |
| 23 | machine_reverse_fly | rear_delts (upper_back) | machine | isolation | |
| 24 | cable_face_pull | rear_delts, upper_back (traps) | cable | horizontal_pull | |
| 25 | band_pull_apart | rear_delts (upper_back) | band | isolation | |
| 26 | dumbbell_shrug | traps (forearms) | dumbbell | isolation | |
| 27 | barbell_row | upper_back, lats (rear_delts, biceps, lower_back) | barbell | horizontal_pull | |
| 28 | t_bar_row | upper_back, lats (rear_delts, biceps) | barbell | horizontal_pull | |
| 29 | dumbbell_row | lats, upper_back (rear_delts, biceps) | dumbbell | horizontal_pull | U |
| 30 | dumbbell_chest_supported_row | upper_back, lats (rear_delts, biceps) | dumbbell | horizontal_pull | |
| 31 | machine_row | upper_back, lats (rear_delts, biceps) | machine | horizontal_pull | |
| 32 | cable_seated_row | upper_back, lats (rear_delts, biceps) | cable | horizontal_pull | |
| 33 | inverted_row | upper_back, lats (biceps, rear_delts) | bodyweight | horizontal_pull | BW |
| 34 | pull_up | lats (upper_back, biceps) | bodyweight | vertical_pull | BW |
| 35 | chin_up | lats, biceps (upper_back) | bodyweight | vertical_pull | BW |
| 36 | machine_assisted_pull_up | lats (upper_back, biceps) | machine | vertical_pull | BW |
| 37 | cable_lat_pulldown | lats (upper_back, biceps) | cable | vertical_pull | |
| 38 | cable_straight_arm_pulldown | lats | cable | isolation | |
| 39 | barbell_deadlift | glutes, hamstrings, lower_back (quads, upper_back, traps, forearms) | barbell | hinge | |
| 40 | barbell_sumo_deadlift | glutes, adductors, hamstrings (quads, lower_back, traps, forearms) | barbell | hinge | |
| 41 | trap_bar_deadlift | quads, glutes (hamstrings, lower_back, traps, forearms) | barbell | hinge | |
| 42 | barbell_romanian_deadlift | hamstrings, glutes (lower_back, forearms) | barbell | hinge | |
| 43 | dumbbell_romanian_deadlift | hamstrings, glutes (lower_back, forearms) | dumbbell | hinge | |
| 44 | barbell_hip_thrust | glutes (hamstrings) | barbell | hinge | |
| 45 | back_extension | lower_back, glutes (hamstrings) | bodyweight | hinge | BW |
| 46 | kettlebell_swing | glutes, hamstrings (lower_back, abs) | kettlebell | hinge | |
| 47 | machine_lying_leg_curl | hamstrings (calves) | machine | isolation | |
| 48 | machine_seated_leg_curl | hamstrings | machine | isolation | |
| 49 | cable_glute_kickback | glutes (hamstrings) | cable | isolation | U |
| 50 | barbell_back_squat | quads, glutes (adductors, lower_back) | barbell | squat | |
| 51 | barbell_front_squat | quads (glutes, upper_back, abs) | barbell | squat | |
| 52 | smith_machine_squat | quads, glutes (adductors) | smith_machine | squat | |
| 53 | machine_hack_squat | quads (glutes, adductors) | machine | squat | |
| 54 | machine_leg_press | quads, glutes (adductors) | machine | squat | |
| 55 | dumbbell_goblet_squat | quads, glutes (adductors, abs) | dumbbell | squat | |
| 56 | dumbbell_bulgarian_split_squat | quads, glutes (adductors) | dumbbell | lunge | U |
| 57 | dumbbell_walking_lunge | quads, glutes (adductors, hamstrings) | dumbbell | lunge | |
| 58 | dumbbell_step_up | quads, glutes | dumbbell | lunge | U |
| 59 | machine_leg_extension | quads | machine | isolation | |
| 60 | machine_hip_adduction | adductors | machine | isolation | |
| 61 | machine_hip_abduction | abductors (glutes) | machine | isolation | |
| 62 | machine_standing_calf_raise | calves | machine | isolation | |
| 63 | machine_seated_calf_raise | calves | machine | isolation | |
| 64 | barbell_curl | biceps (forearms) | barbell | isolation | |
| 65 | ez_bar_curl | biceps (forearms) | barbell | isolation | |
| 66 | dumbbell_curl | biceps (forearms) | dumbbell | isolation | |
| 67 | dumbbell_hammer_curl | biceps, forearms | dumbbell | isolation | |
| 68 | dumbbell_incline_curl | biceps | dumbbell | isolation | |
| 69 | cable_curl | biceps (forearms) | cable | isolation | |
| 70 | machine_preacher_curl | biceps | machine | isolation | |
| 71 | dumbbell_wrist_curl | forearms | dumbbell | isolation | |
| 72 | cable_triceps_pushdown | triceps | cable | isolation | |
| 73 | cable_overhead_triceps_extension | triceps | cable | isolation | |
| 74 | dumbbell_overhead_triceps_extension | triceps | dumbbell | isolation | |
| 75 | ez_bar_skull_crusher | triceps | barbell | isolation | |
| 76 | hanging_leg_raise | abs (obliques, forearms) | bodyweight | core | BW |
| 77 | ab_wheel_rollout | abs (obliques, lats) | other | core | BW |
| 78 | cable_crunch | abs (obliques) | cable | core | |
| 79 | machine_crunch | abs | machine | core | |
| 80 | cable_woodchop | obliques (abs) | cable | core | U |

Coverage: every muscle is primary at least once; every equipment is used; every pattern but `carry`.
Both fixture slugs (`barbell_bench_press`, `dumbbell_shoulder_press`) are in.

## How QA verifies it on the simulator
No screens, so no qa-ios run. Proof is `make test-core` (every AC test named and passing, the red run
shown first) and `make lint-ios`. `make test-ios` doesn't apply until the Xcode project exists.

## Decisions (Ishar, 2026-12-20)
1. **ProgressionRule:** left off Exercise in this PR; WT1 owns the type.
2. **Per-user settings:** contract 0.2.0 adds `ExerciseSettings` (`user_id`, `exercise_id`,
   `rest_seconds`, `switch_rest_seconds`, `progression_rule`) for library and custom exercises alike;
   Exercise keeps only descriptive fields. The contract change ships in its own docs PR.
3. **Timed and distance lifts:** left out (no plank, no carries); `carry` stays unused.
4. **"Based on":** the base's attributes are copied at creation as editable defaults.
5. **Names:** sentence case, equipment first ("Dumbbell row").

## Open questions
None.
