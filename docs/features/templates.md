# Templates

| Field | Value |
|---|---|
| Slug | `templates` |
| Phase | 1 |
| Tier | 2 (OvraCore types, a bundled JSON resource and tests; no Rules/, supabase/, CI or .claude/ paths) |
| Status | reviewed (defaults chosen by Claude, Ishar may overrule; see Decisions) |
| Branch | `feat/templates` |

## Summary
OvraCore gets a Template type: an ordered list of exercises, each with target sets and optional rep
range, rest and superset settings. It checks that a template is well formed and that every exercise in
it exists. Ovra ships Push, Pull and Legs starter templates built from the exercise library. When a
workout started from a template ends, OvraCore lists what changed from the template, so the app can
ask "Update the template too?" (contract open question 3). No screens: those come in wave 2.

## User story
As an intermediate lifter, I want to save my routine once and start each session from it, and to
choose whether a changed session updates the routine, so that I don't rebuild my plan every workout
and it never changes behind my back.

## Screens
None. This feature is OvraCore only. The template screens are WT2's wave 2 work ("library, templates
and settings screens", docs/PHASE1.md). Design reference: none needed (DESIGN.md doesn't exist yet).

## Data touched
| Data | Read / write | Where it lives (OvraCore type, Supabase table) | Units stored |
|---|---|---|---|
| Template | read / write (in memory, JSON) | `Template` (`Templates/Template.swift`); `templates` table is WT3's (#12) | none (counts and seconds) |
| TemplateExercise | read / write | `TemplateExercise` (`Templates/TemplateExercise.swift`) | `rest_seconds` in whole seconds |
| Starter templates | read | `Resources/starter_templates.json`, loaded by `StarterTemplates.bundled()` | as above |
| Exercise library | read | `ExerciseLibrary` (exercise-library, #10) | n/a |
| Custom exercises | read | `[Exercise]` passed in by the caller | n/a |
| A finished workout's exercises and sets | read | `LoggedExercise`, `LoggedSet` (`Templates/LoggedExercise.swift`): small input types that wave 2 maps the contract's WorkoutExercise and Set onto | n/a (position, kind, ticked or not) |

New tables, columns or RLS policies? No. WT3's `templates` and `template_exercises` tables (#12)
follow the contract; nothing here changes the contract.

Numbers this feature computes, and the one place each is computed:
- Working rounds an exercise was done for (the "sets" compared with `target_sets`):
  `TemplateChanges.workingRounds(_:)` in OvraCore.
- Nothing else. The rest time and rep range a session actually uses (template override, then
  ExerciseSettings, then the user's default) are worked out by progression-settings (wave 2), not here.

## Product rules that apply
- [x] 1 No model arithmetic: the only number (working rounds) is counted in OvraCore and tested.
- [ ] 2 Nutrients from the database only: no food data.
- [x] 3 Suggest and approve: a template is the user's plan. The comparison only lists changes. It never
  edits the template, so the app must ask the user before applying any of them (contract open question 3).
  Templates carry no progression rule. Suggestions still come from each exercise's own rule in
  ExerciseSettings.
- [ ] 4 SDNN and RMSSD kept apart: no HRV.
- [ ] 5 Under-18 deficit ≤ 300 kcal: no targets.
- [x] 6 No secrets in the app: starter templates are a bundled JSON file we wrote ourselves; no keys, no network.

## Edge cases
Risks in docs/TESTING.md:
- R1 kg/lb: does not apply. Templates hold no weights (only sets, reps and seconds).
- R2 time zones: does not apply. Templates have no times, and the comparison only asks whether a set was ticked, never when.
- R5 offline duplicates: template ids are lowercase UUIDs made on the phone → AC12. Starter ids are
  fixed, and a user always works from a copy with a new id → AC14, AC18.
- R8 new user: the starters work with no history and no custom exercises → AC15. An empty workout
  has no template, so there's nothing to compare.
- R3, R4, R6, R7, R9, R10, R11: do not apply (no food, barcodes, HealthKit, HRV, minors, locale
  parsing or coach text).

Others:
- A template exercise that was deleted (a custom exercise tombstoned later) → reported as unknown,
  with every missing id listed at once → AC13.
- The same exercise twice in a template → rejected → AC10. The same exercise twice in a workout →
  one exercise with its rounds added together, because a template can't repeat it → AC25.
- Sets that were never ticked (`completed_at` is null) → not done, so they never count → AC27.
- A workout abandoned before any working set → no changes, so the app never offers to empty the
  template → AC28.
- One-arm and one-leg exercises: left and right sets of one round share a position, so they count
  as one round → AC21.
- Warm-up sets never count toward the set count → AC21.
- An exercise that was in the workout but has no working sets counts as removed → AC22.
- Superset group numbers are labels, not values: the same pairing under new numbers is not a change → AC24.

## Acceptance criteria
All tests are in `OvraCoreTests`, Swift Testing. Suites: `TemplateCodingTests`,
`TemplateValidationTests`, `StarterTemplateTests`, `TemplateChangesTests`. They build templates and
workouts inline (JSON strings and initializers) and read the bundled library and starters. No
`fixtures/` file is needed, because the demo fixtures hold no templates.

**Type and JSON**
- [x] AC1 Given a template in contract JSON (`id`, `name`, `notes`, `exercises` with `exercise_id`,
  `position`, `target_sets`, `rep_min`, `rep_max`, `rest_seconds`, `superset_group`), when it is decoded
  and encoded again, then the values are equal and the keys are exactly the contract's. Absent optionals
  are written as `null`. `notes` is a required string that may be empty (WT3's `templates.notes` is
  `not null`). → `OvraCoreTests/TemplateCodingTests/roundTripsWithContractKeys()`
- [x] AC2 Given template JSON with an unknown key, or missing a required field, at the template or
  exercise level, when decoded, then it throws `unknownKey` or `missingField`, naming the template id
  (`template` when the id itself is missing) and the key. The four optional exercise fields may be
  absent or `null`. A value of the wrong JSON type throws Foundation's `DecodingError`. → `OvraCoreTests/TemplateCodingTests/rejectsUnknownAndMissingKeys()`
- [x] AC3 Given exercises listed out of position order, when decoded, then `exercises` comes back sorted
  by `position`. Given positions that repeat or don't run 0, 1, 2… without gaps, then it throws
  `invalidPositions`. → `OvraCoreTests/TemplateValidationTests/positionsRunFromZeroWithoutGaps()`

**Validation** (AC3–AC10 run on decode and on `Template.init`; AC11 and AC12 on decode only, because in
Swift the ids are already an `ExerciseID` and a `UUID`)
- [x] AC4 Given a name that is empty after trimming, or longer than 60 characters, then it throws
  `emptyName` or `nameTooLong`. A name of exactly 60 characters passes, and the stored name is
  trimmed. → `OvraCoreTests/TemplateValidationTests/nameIsTrimmedNonEmptyAndAtMost60()`
- [x] AC5 Given a template with no exercises, then it throws `noExercises`.
  → `OvraCoreTests/TemplateValidationTests/templateNeedsAnExercise()`
- [x] AC6 Given `target_sets` of 0 or 11, then it throws `invalidTargetSets`; 1 and 10 pass.
  → `OvraCoreTests/TemplateValidationTests/targetSetsAreOneToTen()`
- [x] AC7 Given only one of `rep_min` and `rep_max`, or `rep_min` > `rep_max`, or either outside 1–30,
  then it throws `invalidRepRange`. Both null passes, and 8–8 passes.
  → `OvraCoreTests/TemplateValidationTests/repRangeIsBothOrNeitherAndOrdered()`
- [x] AC8 Given `rest_seconds` of −1 or 601, then it throws `invalidRest`; null, 0 and 600 pass.
  → `OvraCoreTests/TemplateValidationTests/restOverrideIsZeroToTenMinutes()`
- [x] AC9 Given a `superset_group` below 1, a group with only one exercise, or a group whose exercises
  are not next to each other, then it throws `invalidSuperset`. Two adjacent exercises in group 1, and
  three adjacent in group 2, pass.
  → `OvraCoreTests/TemplateValidationTests/supersetsAreAdjacentGroupsOfTwoOrMore()`
- [x] AC10 Given the same `exercise_id` twice, then it throws `repeatedExercise` naming it.
  → `OvraCoreTests/TemplateValidationTests/exerciseCannotAppearTwice()`
- [x] AC11 Given template JSON with an `exercise_id` that is neither a slug nor a lowercase UUID, then it throws
  `invalidExerciseID`. → `OvraCoreTests/TemplateValidationTests/exerciseIDIsSlugOrUUID()`
- [x] AC12 Given template JSON whose `id` is not a lowercase UUID (a slug, or uppercase), then it throws
  `invalidID`. The id is always written in lowercase. → `OvraCoreTests/TemplateValidationTests/templateIDIsLowercaseUUID()`

**Exercises exist**
- [x] AC13 Given a template with a library slug, a custom exercise's UUID that is in the custom list, a
  slug that isn't in the library, and a UUID that isn't in the custom list, when
  `template.checkExercisesExist(library:customExercises:)` runs, then it throws
  `unknownExercises([…])` listing exactly the two missing ids, in template order. With both missing ids
  removed, it passes. → `OvraCoreTests/TemplateValidationTests/unknownExercisesAreAllListed()`

**Starter templates**
- [x] AC14 Given the bundled starters, when loaded, then they are exactly Push, Pull and Legs, in that
  order, with the three fixed ids in Decisions.
  → `OvraCoreTests/StarterTemplateTests/startersArePushPullLegsWithFixedIDs()`
- [x] AC15 Given the bundled starters and the bundled library, then every starter passes validation and
  `checkExercisesExist` with no custom exercises.
  → `OvraCoreTests/StarterTemplateTests/everyStarterExerciseIsInTheLibrary()`
- [x] AC16 Given the bundled starters, then each one's exercises, target sets, rep ranges and superset
  groups match the table in Decisions, entry for entry.
  → `OvraCoreTests/StarterTemplateTests/startersMatchTheSpecTable()`
- [x] AC17 Given the bundled starters, then `rest_seconds` is null everywhere except 0 on the first
  exercise of each superset. → `OvraCoreTests/StarterTemplateTests/startersLeaveRestToTheLifter()`
- [x] AC18 Given a starter and a new UUID, when `template.copy(id:)` runs, then the copy has the new id
  and the same name, notes and exercises, and the starter is unchanged.
  → `OvraCoreTests/StarterTemplateTests/copyGivesANewIDAndKeepsTheExercises()`

**What changed** (`TemplateChanges.between(template:workout:)` → `[TemplateChange]`)
- [x] AC19 Given a workout with the template's exercises, in order, each with `target_sets` ticked
  working rounds and the same superset pairings, then the result is empty (no prompt).
  → `OvraCoreTests/TemplateChangesTests/unchangedWorkoutHasNoChanges()`
- [x] AC20 Given a workout that swapped one template exercise for another, then the result is
  `removed(old)` and `added(new, position:)`, and nothing else.
  → `OvraCoreTests/TemplateChangesTests/swappedExerciseIsRemovedPlusAdded()`
- [x] AC21 Given an exercise done with 2 warm-up sets and 4 working sets, then it is
  `setCountChanged(id, from: 3, to: 4)`. Given a one-arm exercise logged as 3 rounds of left and right
  (6 sets sharing 3 positions) against `target_sets` 3, then there is no change.
  → `OvraCoreTests/TemplateChangesTests/setCountCountsWorkingRounds()`
- [x] AC22 Given a template exercise that is in the workout with only warm-up sets, or no sets, then it
  is `removed`. An exercise outside the template with no working sets is not `added`. → `OvraCoreTests/TemplateChangesTests/exerciseWithNoWorkingSetsIsRemoved()`
- [x] AC23 Given the same exercises and set counts in a different order, then the result is exactly one
  `reordered`. → `OvraCoreTests/TemplateChangesTests/reorderIsReportedOnce()`
- [x] AC24 Given two template exercises that were done as a superset but aren't one in the template,
  then each gets `supersetChanged`. Given the template's pairings under different group numbers, then
  there is no change. Given a kept exercise paired with a new one, or one whose partner was removed,
  then only `added` or `removed` is reported. → `OvraCoreTests/TemplateChangesTests/supersetChangeComparesPartnersNotNumbers()`
- [x] AC25 Given a template exercise with `target_sets` 3 done as 3 rounds and, later in the workout, 2
  more, then the result is exactly `setCountChanged(id, from: 3, to: 5)`.
  → `OvraCoreTests/TemplateChangesTests/repeatedExerciseInWorkoutAddsItsRounds()`
- [x] AC26 Given a workout with one removal, one addition, one set-count change, one superset change and
  a reorder, then the changes come in this order: removed (template order), added (workout order), set
  counts and supersets (workout order, set count first for the same exercise), then `reordered`.
  → `OvraCoreTests/TemplateChangesTests/changesComeInAFixedOrder()`
- [x] AC27 Given an exercise with 3 working sets of which 2 were ticked, against `target_sets` 3, then it
  is `setCountChanged(id, from: 3, to: 2)`. With none ticked it is `removed`.
  → `OvraCoreTests/TemplateChangesTests/untickedSetsDoNotCount()`
- [x] AC28 Given a workout with no ticked working set at all, then the result is empty.
  → `OvraCoreTests/TemplateChangesTests/workoutWithNothingDoneHasNoChanges()`

## Decisions (defaults, Ishar may overrule)
1. **Starter templates** (3 working sets each; rest left to the lifter except 0 inside a superset):

   | Template (id) | # | Exercise | Sets | Reps | Superset |
   |---|---|---|---|---|---|
   | Push (`64131494-71f9-46f7-9d46-6c4c23909508`) | 0 | `barbell_bench_press` | 3 | 5–8 | |
   | | 1 | `dumbbell_incline_bench_press` | 3 | 8–12 | |
   | | 2 | `dumbbell_shoulder_press` | 3 | 8–12 | |
   | | 3 | `dumbbell_lateral_raise` | 3 | 12–15 | 1 (rest 0) |
   | | 4 | `cable_triceps_pushdown` | 3 | 10–15 | 1 |
   | Pull (`2e86bfbb-d28e-4e34-8c25-f21861c3fc66`) | 0 | `pull_up` | 3 | 5–10 | |
   | | 1 | `barbell_row` | 3 | 6–10 | |
   | | 2 | `cable_seated_row` | 3 | 8–12 | |
   | | 3 | `cable_face_pull` | 3 | 12–15 | 1 (rest 0) |
   | | 4 | `dumbbell_curl` | 3 | 8–12 | 1 |
   | Legs (`e9961142-e339-40c8-a92f-de1758f89ee8`) | 0 | `barbell_back_squat` | 3 | 5–8 | |
   | | 1 | `barbell_romanian_deadlift` | 3 | 6–10 | |
   | | 2 | `machine_leg_press` | 3 | 10–15 | |
   | | 3 | `machine_seated_leg_curl` | 3 | 10–15 | 1 (rest 0) |
   | | 4 | `machine_standing_calf_raise` | 3 | 10–15 | 1 |

   Notes: Push "Chest, shoulders and triceps.", Pull "Back and biceps.", Legs "Quads, hamstrings and calves."
   Only two-sided lifts are used, so the starters need no switch rest.
2. **Starter ids:** the three fixed lowercase UUIDs above (the contract's Workout `template_id` is a
   UUID). Starters are read-only. Choosing one makes the user's own copy with a new UUID (`copy(id:)`),
   so the user's template and its sync never touch the shared starter.
3. **Rest in starters:** null (the lifter's ExerciseSettings or default rest applies), except 0 on the
   first exercise of a superset (the contract's "0 = no timer").
4. **Rest and progression rule on TemplateExercise:** follow the contract. TemplateExercise has an
   optional `rest_seconds` override and an optional rep range override, and no progression rule (that
   stays in ExerciseSettings). The order of precedence is template override, then ExerciseSettings,
   then the user's default. Progression-settings (wave 2) works this out, because ExerciseSettings has
   no OvraCore type yet.
5. **Limits:** `target_sets` 1–10; rep range both or neither, 1–30, min ≤ max; `rest_seconds` 0–600;
   name trimmed, 1–60 characters (same as Exercise); at least one exercise; template names need not be
   unique.
6. **Positions:** 0, 1, 2… in order, with no gaps or repeats. `exercises` is always sorted by position.
7. **Supersets:** `superset_group` ≥ 1. A group has 2 or more exercises next to each other. The group
   number is only a label.
8. **No repeats:** an exercise appears at most once in a template. Repeat a lift by raising its sets.
9. **Custom exercises:** allowed in user templates by UUID. `checkExercisesExist` takes the live custom
   list, so a deleted custom exercise shows up as unknown. Starters use library slugs only.
10. **Record fields:** `Template` holds the contract's descriptive fields only. `user_id`, `created_at`,
    `updated_at` and `deleted_at` are added by the sync layer, as with custom exercises in
    exercise-library.
11. **What counts as a change:** an exercise added or removed, its working-round count, its superset
    partners (compared by exercise, not group number) and the order of the shared exercises. Rep range
    and rest are not compared, because a workout doesn't record them. Reps achieved are progression,
    not a template change. An exercise with no ticked working set counts as not done. A swap is a
    removal plus an addition. An exercise done twice is one exercise at its first place, with its
    rounds added together (decision 8). `added` carries its place among the exercises done, from 0.
    `reordered` means the shared exercises appear in a different relative order, so an addition or
    removal alone is not a reorder. Superset partners are compared among shared exercises only. A
    round counts once either side is ticked. A workout with nothing done has no changes.
12. **Workout input:** `LoggedExercise(exerciseID, supersetGroup, sets: [LoggedSet(position, kind,
    isDone)])`, with `kind` the existing `SetKind`. A small input type, like WT1's `StrengthSession`, so
    this PR doesn't define the contract's Workout/Set types (wave 2 logger, WT1). `isDone` is
    "`completed_at` is set". Working rounds are the distinct positions among ticked working sets.
13. **One PR:** about 900 changed lines plus this spec, a little over the ~800 guide and mostly tests.
    Ishar's goal (2026-12-21) asks for the types, the starters and the comparison in one PR.
14. **Database limits:** OvraCore is stricter than WT3's checks in #12, because rows always come
    through OvraCore. The tables allow `target_sets` above 10, `rest_seconds` above 600 and a single
    null in the rep range, and they don't check name length. Nothing breaks. If WT3 wants the
    both-or-neither rep-range check in SQL too, that belongs in their PR, not this one.

## Files in scope
- `docs/features/templates.md`, `docs/PROGRESS.md`, `docs/DECISIONS.md`
- `docs/PHASE1.md` (WT2 row path adds `Templates/`)
- `ios/OvraCore/Package.swift` (bundle `starter_templates.json`)
- `ios/OvraCore/Sources/OvraCore/Templates/` (`Template.swift`, `Template+Codable.swift`, `TemplateExercise.swift`,
  `TemplateValidationError.swift`, `StarterTemplates.swift`, `LoggedExercise.swift`, `TemplateChange.swift`,
  `TemplateChanges.swift`)
- `ios/OvraCore/Sources/OvraCore/Resources/starter_templates.json`
- `ios/OvraCore/Tests/OvraCoreTests/Templates/` (one file per suite, plus `TemplateSamples.swift` builders)

## Out of scope
- Template screens: list, edit, start a workout, the "Update the template too?" prompt → WT2 wave 2.
- Applying the listed changes to the template (making the updated template) → wave 2 logger (WT1), on the user's "yes".
  A workout can go past a template's limits (more than 10 rounds), so that step must handle it.
- The contract's Workout, WorkoutExercise and Set Swift types, and mapping them to `LoggedExercise` → wave 2 logger (WT1).
- Working out the rest and rep range a session actually uses, and the ExerciseSettings type → progression-settings (wave 2).
- Supabase tables and RLS for templates → WT3 (#12).
- More starter templates (upper/lower, full body) → later, if Ishar wants them.

## How QA verifies it on the simulator
None: no screens. `make test-core` (also on Linux in CI) runs every AC. AC14–AC17 check the shipped
starters against this spec's table.

## Open questions
None. Every question has a default under Decisions, and Ishar may overrule any of them.
