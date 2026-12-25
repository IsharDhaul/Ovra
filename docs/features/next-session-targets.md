# Next-session targets

| Field | Value |
|---|---|
| Slug | `next-session-targets` |
| Phase | 1 |
| Tier | 2 (`ios/OvraCore/Sources/OvraCore/Progression/`, its tests and docs; no `Rules/`, no supabase) |
| Status | reviewed 2026-12-24, building (open questions carry safe defaults, per the goal) |
| Branch | `feat/next-session-targets` (from `origin/main` at 3bb75ad) |

## Summary
OvraCore gets the suggestion engine: given an exercise's `ProgressionRule` and the lifter's past
sessions, it returns the weight and reps to aim for on the first working set next time, and why.
Reach the rule's add-weight reps and it suggests the next loadable weight; otherwise it suggests the
same weight for one more rep. It only suggests: nothing is stored or changed.

## User story
As an intermediate lifter, I want Ovra to work out my next weight and reps from the rule I chose for
that exercise, so that I can start the set without doing sums, and still type my own numbers.

## Screens
none. OvraCore only. The live workout logger (wave 2) shows the suggestion beside the set.
- Design reference: none (no UI).

## Data touched
| Data | Read / write | Where it lives (OvraCore type, Supabase table) | Units stored |
|---|---|---|---|
| Past sessions and sets | read | `StrengthSession`, `StrengthSet` (`Progression/StrengthInput.swift`); gains one internal lookup, `firstWorkingSet(exerciseID:side:)`, moved out of `ProgressionRule.callsForMoreWeight` so both use the same set | kg (`Weight`), UTC instant + time zone |
| The exercise's rule | read | `ProgressionRule` (from `ProgressionRule.resolved`), behaviour unchanged | the step's own unit |
| The suggestion | computed, never stored (contract: derived numbers are not truth) | `NextSessionTarget` (`Progression/NextSessionTarget.swift`) | `LoadableWeight` in the step's unit; reps (int) |

New tables, columns or RLS policies? no, and no contract change.

Numbers this feature computes, and the one place each is computed:
- next session's suggested weight and reps → `NextSessionTarget.suggest(rule:exerciseID:side:history:before:)`.
  Whether weight goes up stays in `ProgressionRule.callsForMoreWeight`; loadable weights stay in `Step`.

Planned API (names may change in review, behaviour may not):
```swift
public struct NextSessionTarget: Equatable, Sendable {
    public enum Reason: Sendable {
        case addWeight       // the first working set reached add_weight_at_reps
        case addReps         // it didn't: same weight, one more rep
        case noHeavierLoad   // it did, but there is no larger size: same weight, one more rep
    }
    public let weight: LoadableWeight
    public let reps: Int
    public let reason: Reason

    /// Nil when no session before `date` has a working set of this exercise (and side).
    public static func suggest(
        rule: ProgressionRule, exerciseID: String, side: Side?,
        history: [StrengthSession], before date: Date) -> NextSessionTarget?
}
```

## Rules
- **Basis:** the first working set of the exercise (and side) in the latest session that has one and
  started before `date`. Sessions without the exercise are skipped. History order doesn't matter; if two
  sessions started at the same instant, the one with the greater `id` is used. The logger passes the
  current workout's start as `date`, so sets logged today never move today's suggestion.
- **Add weight** (reps ≥ `add_weight_at_reps`): `Step.next(after:)`, for `rep_min` reps.
- **Add reps** (fewer): `Step.nearest(to:)`, for one more rep than last time, but at least `rep_min`.
  It can reach `add_weight_at_reps`, which may be above `rep_max`: 8 reps on the default rule suggests
  9, the count that earns more weight.
- **No larger size:** the largest size, for one more rep than last time.
- **Always loadable (contract):** an unloadable weight rounds to the nearest loadable one, halfway to
  the lighter load. One exception: an external load that would round to 0 or less keeps the logged weight,
  because "0 lb" is not a suggestion. It is given in the step's unit to two decimals (1 kg on an lb step
  is 2.2 lb), the only case where a suggestion can be a converted number.
- **Bodyweight exercises:** weight is the added weight, so assistance goes −40 → −35 → … → 0 → +5. A
  `next_available` step lists added weights, never assistance or "nothing added". So at 0 or below,
  the weight moves by the default bodyweight step (5 lb / 2.5 kg) up to 0, and the first increase
  from 0 is the smallest size.
- **Unit:** the suggestion is in the step's unit, which is the lifter's display unit when the rule is
  resolved. It is never a converted number, apart from the exception above.

## Product rules that apply
- [x] 1 No model arithmetic — the suggested weight and reps are computed only here; the coach and
  screens quote them.
- [ ] 2 Nutrients from the database only — doesn't apply.
- [x] 3 Suggest and approve — returns a value computed from the exercise's own rule; it writes nothing
  and the lifter can type anything else.
- [ ] 4 SDNN and RMSSD kept apart — doesn't apply.
- [ ] 5 Under-18 deficit — doesn't apply.
- [ ] 6 No secrets in the app — doesn't apply (pure functions).

## Edge cases
- **R1 units:** 225 lb stored as 102.06 kg goes to 230 lb, never 227.6; a kg step gives kg → AC1, AC3.
- **R1 rounding:** a held 222 lb suggests 220; a held 2.5 lb on a 5 lb step stays 2.5, not 0 → AC8.
- **R2 time:** sessions are ordered by instant, not by local day or list order → AC5.
- **R8 new user:** no history, only warm-ups, or only other exercises → nil, not 0 → AC6.
- **Skipped exercise:** the latest session without the exercise doesn't hide the earlier one → AC5.
- **Today's sets** and later sessions are ignored → AC5.
- **Below the range** (3 reps on 5–8): same weight, aim for 5; no weight cut is suggested → AC4.
- **Top of the rack** → AC7. **Assisted and weighted bodyweight** → AC9, AC10. **One side at a time** → AC11.
- R3–R7, R9–R12: don't apply (no food, sync, health data, age, parsing, model or tables).

## Acceptance criteria
Tests live in `ios/OvraCore/Tests/OvraCoreTests/Progression/NextSessionTargetTests.swift`. AC1–AC3 and
AC5 read `fixtures/demo_lifter.json` (lb lifter; bench 225 lb: first set 8 in w-0001, 9 in w-0002;
dumbbell shoulder press 60 lb × 10 in w-0001 only). Other cases build sets in the test.
- [x] AC1 Given the demo lifter and the default rule, when bench's first working set was 9 at 225 lb
  (w-0002), then the suggestion is **230 lb × 5**, add weight; and when it was 8 (w-0001), 225 lb × 9,
  add reps → `OvraCoreTests/NextSessionTargetTests/defaultRuleOnTheDemoLiftersBench()`
- [x] AC2 Given a custom rule (3–5 reps, add weight at 6), when bench's first working set was 8 at
  225 lb (w-0001), then the suggestion is 230 lb × 3 where the default rule gives 225 lb × 9; after
  w-0002 it is 230 lb × 3 where the default gives 230 lb × 5
  → `OvraCoreTests/NextSessionTargetTests/customRuleGivesADifferentSuggestion()`
- [x] AC3 Given the demo lifter's 102.06 kg × 9, when the rule is resolved for their display unit (lb),
  then the suggestion is exactly 230 lb; when resolved for kg, exactly 105 kg (102.06 shows as 102.5)
  → `OvraCoreTests/NextSessionTargetTests/progressionIncrementUsesDisplayUnit()`
- [x] AC4 Given the default rule and 100 lb, when the first working set was 3, 4, 5 or 8 reps, then the
  suggestion is 100 lb × 5, 5, 6 or 9; with 0 reps, × 5
  → `OvraCoreTests/NextSessionTargetTests/holdingWeightAimsForOneMoreRepWithinTheRule()`
- [x] AC5 Given the demo history in either order, then bench uses w-0002 and the shoulder press, absent
  from w-0002, uses w-0001 (60 → 65 lb × 5); with `date` at w-0002's start, bench uses w-0001; of
  two sessions at one instant, the greater `id` is used in either order
  → `OvraCoreTests/NextSessionTargetTests/latestEarlierSessionWithTheExerciseIsTheBasis()`
- [x] AC6 Given no sessions, only warm-ups, or only another exercise, then the suggestion is nil
  → `OvraCoreTests/NextSessionTargetTests/noWorkingSetMeansNoSuggestion()`
- [x] AC7 Given dumbbells [50, 60] lb and 60 lb × 10, then the suggestion is 60 lb × 11, no heavier
  load → `OvraCoreTests/NextSessionTargetTests/topOfTheRackAddsRepsInstead()`
- [x] AC8 Given a 5 lb total step and 6 reps, when 222 lb was lifted, then 220 lb is suggested; when
  2.5 lb was lifted, exactly 2.5 lb (with 9 reps, 5 lb)
  → `OvraCoreTests/NextSessionTargetTests/suggestionsAreLoadableAndNeverZeroForAnExternalLoad()`
- [x] AC8b Given a 5 lb total step, when 1 kg × 6 was lifted, then 2.2 lb is suggested, not 2.2046…
  → `OvraCoreTests/NextSessionTargetTests/keptLightLoadFromTheOtherUnitIsRoundedToHundredths()`
- [x] AC9 Given pull-ups with a 5 lb total step and 9 reps, when the added weight was −40, −5, 0 or
  20 lb, then the suggestion is −35, 0, 5 or 25 lb; with 6 reps at 0, it stays 0
  → `OvraCoreTests/NextSessionTargetTests/bodyweightMovesFromAssistanceToAddedWeight()`
- [x] AC10 Given pull-ups with sizes [10, 20] lb, when 0 was added, then 6 reps suggests 0 and 9 reps
  suggests 10; when −40, 6 reps suggests −40 and 9 reps −35
  → `OvraCoreTests/NextSessionTargetTests/bodyweightWithListedSizesStartsFromNothingAdded()`
- [x] AC11 Given a one-arm exercise at 50 lb with left 9 and right 8 reps, then left is 55 lb × 5 and
  right is 50 lb × 9; with side nil there is no suggestion
  → `OvraCoreTests/NextSessionTargetTests/eachSideGetsItsOwnSuggestion()`

## Out of scope
- Showing, accepting or overriding the suggestion → live workout logger (wave 2).
- Suggestions for the second and later working sets → see Open questions.
- Deloads, plateaus and comments on progress → later (coach).
- Applying template rep-range overrides to the rule → `progression-settings` (see Open questions).
- Offering to convert a rule's step when the display unit changes → `progression-settings`.

## How QA verifies it on the simulator
none: no screens and no Xcode project yet. Proof is `make test-core`.

## Plan-review notes (2026-12-24)
- Every template section is filled. R1, R2 and R8 apply and map to ACs; the rest don't.
- Template ranges: the first draft called them undecided; `templates.md` already sets the precedence and
  the owner, so question 4 now covers only what is really open.
- `date` was added so a workout in progress can't move its own suggestion (AC5).
- The nearest-step rule alone would hold a 2.5 lb cable lift at 0 lb, and a listed-sizes step would add
  weight to a plain pull-up; both now have a rule and a test (AC8, AC10).
- One source file, one moved lookup and one test file: well under one PR. Tier 2.

## Open questions
None block the build. Each has a safe default built in; Ishar may overrule any of them in the PR.
1. **Reps after adding weight:** default, the bottom of the rule's range (230 lb × 5).
2. **Later working sets:** default, only the first working set gets a suggestion, because only it
   drives the rule.
3. **Missing the bottom of the range:** default, keep the weight and aim for `rep_min`; Ovra never
   suggests less weight on its own.
4. **Template rep ranges:** `templates.md` (decision 4) puts a template's range ahead of the exercise's
   rule and leaves working that out to `progression-settings`. Default: this feature uses the rule it is
   given and never reads a template. Still to decide in `progression-settings`: how a template's range
   moves `add_weight_at_reps`. It matters for the starters: `cable_face_pull` is 12–15, but the default
   rule adds weight at 9. Until then the logger must not show a template range beside a suggestion.
5. **Long breaks:** default, the last session counts however old it is.
6. **Loads below the smallest listed size** (found in review): default, the plain nearest and next rules
   apply. With 5 lb the smallest dumbbell, 2.5 lb × 6 suggests 5 lb × 7, and 2.5 lb × 9 suggests 10 lb,
   skipping 5. The alternative is to keep the logged load and make the smallest size the first
   increase. A lifter who lists their own dumbbells never meets this.
7. **Wording elsewhere:** the light-load exception (AC8, AC8b) isn't in the `LoadableWeight` comment or
   `docs/DECISIONS.md`, both outside this feature's files. Update them if Ishar keeps the exception.
