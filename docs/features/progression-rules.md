# Progression rules

| Field | Value |
|---|---|
| Slug | `progression-rules` |
| Phase | 1 |
| Tier | 2 (`ios/OvraCore/Sources/OvraCore/Progression/`, one initializer in `Units/Step.swift`, tests and docs; no `Rules/`, no supabase) |
| Status | building (open questions answered by Ishar 2026-12-21) |
| Branch | `feat/progression-rules` (from `origin/main` at 9e81e7c: `units` #11 and `prs-and-e1rm` #17 merged) |

## Summary
OvraCore gets a `ProgressionRule` type: a rep range, an effort target, the rep count on the first
working set that calls for more weight, and a step size in the lifter's own unit. It knows the
default rule (5–8 reps, to failure or 1 RIR, add weight at 9+), the default step for each kind of
equipment, which rule applies to an exercise (the exercise's own override, else the lifter's
default), and whether a finished session's first working set called for more weight. It reads and
writes the contract's JSON. It does not compute next session's weight or reps (`next-session-targets`)
and has no screens (`progression-settings`).

## User story
As an intermediate lifter, I want each exercise to follow a progression rule I can see and change,
starting from a sensible default, so that Ovra knows when I've earned more weight the way I train.

## Screens
none. OvraCore only. The rule editor and setup questionnaire are `progression-settings`; the logger
(wave 2) shows the rule's rep range and effort beside each exercise.
- Design reference: none (no UI).

## Data touched
| Data | Read / write | Where it lives (OvraCore type, Supabase table) | Units stored |
|---|---|---|---|
| A progression rule | read, write (JSON) | `ProgressionRule` (`Progression/ProgressionRule.swift`); stored as one JSON value in `ExerciseSettings.progression_rule` and in user settings `default_progression_rule` (contract 0.2.0) | reps (int), RIR (int 0–4); the step keeps its own `unit` (kg or lb) |
| Step | read | `Step` (`Units/Step.swift`, from `units`); gains one internal initializer for built-in, known-valid steps, behaviour unchanged | the step's own unit |
| Exercise equipment | read | `Equipment` (`Library/Equipment.swift`, from `exercise-library`), unchanged | n/a |
| Display unit, available dumbbells | read | passed in as arguments (`WeightUnit`, `[Double]?`); the settings type comes with `settings-and-units` | the given unit |
| Sets of a finished session | read | `StrengthSession`, `StrengthSet` (`Progression/StrengthInput.swift`, from `prs-and-e1rm`), unchanged | kg (`Weight`) |

New tables, columns or RLS policies? no, and no contract change.

Numbers this feature computes, and the one place each is computed (all `ios/OvraCore/Sources/OvraCore/Progression/`):
- the default rule → `ProgressionRule.standard(step:)` (`ProgressionRule.swift`)
- the default step for a piece of equipment in a unit → `ProgressionRule.defaultStep(for:unit:availableDumbbells:)`
- the rule that applies to an exercise → `ProgressionRule.resolved(override:userDefault:equipment:unit:availableDumbbells:)`
- whether a session's first working set called for more weight → `ProgressionRule.callsForMoreWeight(in:exerciseID:side:)`

Planned API (names may change in review, behaviour may not):
```swift
public struct ProgressionRule: Hashable, Sendable, Codable {
    public enum Effort: Hashable, Sendable {
        case failure                 // JSON "failure", no rir_target
        case rir(Int)                // JSON "rir" + rir_target 0...4
        case failureOrRIR(Int)       // JSON "failure_or_rir" + rir_target 0...4
    }
    public let repMin: Int, repMax: Int      // JSON rep_min, rep_max (not a ClosedRange: 9...8 would crash, not throw)
    public let effort: Effort
    public let addWeightAtReps: Int          // JSON add_weight_at_reps
    public let step: Step
    /// Throws for any rule outside the limits under Rules.
    public init(repMin: Int, repMax: Int, effort: Effort, addWeightAtReps: Int, step: Step)
        throws(ProgressionRuleError)

    /// 5–8 reps, failure or 1 RIR, add weight at 9, with the given step.
    public static func standard(step: Step) -> ProgressionRule
    public static func defaultStep(for equipment: Equipment, unit: WeightUnit,
                                   availableDumbbells: [Double]?) -> Step
    public static func resolved(override: ProgressionRule?, userDefault: ProgressionRule?,
                                equipment: Equipment, unit: WeightUnit,
                                availableDumbbells: [Double]?) -> ProgressionRule
    /// True when the first working set of this exercise (and side) in the session reached
    /// addWeightAtReps. False when there is no such set.
    public func callsForMoreWeight(in session: StrengthSession, exerciseID: String, side: Side?) -> Bool
}
public enum ProgressionRuleError: Error, Equatable, Sendable {
    case repRangeOutOfBounds, rirTargetOutOfBounds, addWeightAtRepsOutOfBounds
}
```

## Rules (decided 2026-12-21)
- **Four parts (contract):** rep range, effort, add-weight-at reps, step. A rule is always whole:
  an exercise override replaces the lifter's default rule entirely, never field by field (the
  contract stores `progression_rule` as one JSON value).
- **Default rule (PHASE1):** 5–8 reps, `failure_or_rir` with target 1, add weight at 9.
- **Limits:** 1 ≤ `rep_min` ≤ `rep_max` ≤ 30; `rir_target` 0–4 (4 means 4+, as for a set's RIR);
  `rep_min` ≤ `add_weight_at_reps` ≤ 30. A rule outside these can't be built or decoded. Add-at inside or at the top of the
  range is allowed (e.g. 5–8, add at 8: classic double progression).
- **When to add weight (PHASE1):** only the first working set of the exercise in the session counts,
  in the order the sets were logged; warm-ups are skipped. It calls for more weight when its reps ≥
  `add_weight_at_reps`. The effort target does not gate it: RIR is optional, so it is often missing.
  One-arm and one-leg exercises check each side's own first working set (contract).
- **Default steps, in the lifter's display unit (contract defaults; other values decided 2026-12-21):**

  | Equipment | lb lifter | kg lifter |
  |---|---|---|
  | barbell, smith_machine | per side 2.5 lb | per side 1.25 kg |
  | dumbbell | next available from `available_dumbbells`, else 5–120 lb by 5 | else 2.5–50 kg by 2.5 |
  | kettlebell | next available: 10, 15, 20, 25, 30, 35, 40, 45, 50, 60, 70 lb | 4, 6, 8, 10, 12, 14, 16, 20, 24, 28, 32 kg |
  | machine, cable, bodyweight, band, other | total 5 lb | total 2.5 kg |

  `bodyweight` uses a total step because added weight (belt) and assistance (negative) move in fixed
  jumps. `available_dumbbells` is in the display unit; sizes that are zero, negative or not finite are
  ignored, and a list with no usable size counts as none.
- **Which rule applies:** the exercise's override (`ExerciseSettings.progression_rule`) if it has one; else the lifter's default rule with
  the step for this exercise's equipment (the step stored in the
  lifter's default is not used); else the default rule with that step.
  So a new user with no settings gets 5–8 / failure or 1 RIR / 9+ and the equipment's default step.
- **JSON (contract 0.2.0):** `{"rep_min":5,"rep_max":8,"effort":"failure_or_rir","rir_target":1,
  "add_weight_at_reps":9,"step":{"kind":"per_side","value":2.5,"unit":"lb"}}`. `failure` has no
  `rir_target` (absent or null; a number there is invalid). Unknown `effort`, a missing field or a value
  outside the limits fails to decode, so a bad rule from the server never reaches the logger. Key order
  doesn't matter.

## Product rules that apply
- [x] 1 No model arithmetic — the rule, its default step and the "more weight" decision are computed
  only here; the coach and screens quote them.
- [ ] 2 Nutrients from the database only — doesn't apply.
- [x] 3 Suggest and approve — this is "each exercise's own progression rule". The rule only says
  *when* weight should go up; it never changes a weight or the lifter's plan. Changing a rule is the
  lifter's own action in `progression-settings`; the coach may only propose one.
- [ ] 4 SDNN and RMSSD kept apart — doesn't apply.
- [ ] 5 Under-18 deficit — doesn't apply.
- [ ] 6 No secrets in the app — doesn't apply (pure functions).

## Edge cases
- **R1 units:** steps keep the lifter's unit: an lb lifter's default barbell step is 2.5 lb a side,
  a kg lifter's 1.25 kg, never a converted 1.13 kg; JSON round trips keep the unit → AC4, AC5, AC6, AC10.
- **R8 new user:** no settings, no override, no available dumbbells → the default rule with the
  equipment's default step; a session with no working set for the exercise → no "more weight", no
  crash → AC8, AC13.
- **Invalid rules** (rep_min 0, rep_min > rep_max, RIR 5, add-at below rep_min, unknown effort) →
  can't be built or decoded → AC3, AC11.
- **Warm-ups first, sets out of order:** only the first *working* set counts → AC14.
- **Unilateral:** each side on its own → AC15.
- **Assisted and weighted bodyweight:** reps only, so assistance doesn't matter → covered by AC12's
  reps-only check; step is total → AC4.
- R2–R7, R9–R11: don't apply (no days, no food, no HRV, no age, no locale formatting, no model).

## Acceptance criteria
Tests live in `ios/OvraCore/Tests/OvraCoreTests/Progression/ProgressionRuleTests.swift`. Worked
examples use `fixtures/demo_lifter.json` (lb lifter; bench 225 lb, w-0001 first set 8 reps, w-0002
first set 9; dumbbell shoulder press 60 lb × 10 in w-0001); other cases build rules and sets in the test.
- [x] AC1 Given `ProgressionRule.standard(step:)` with a 2.5 lb per-side step, then it is 5–8 reps,
  failure or 1 RIR, add weight at 9, with that step → `ProgressionRuleTests/standardRuleIsFiveToEightFailureOrOneRIRAddAtNine()`
- [x] AC2 Given valid rules at the limits (1–1 reps add at 1; 30–30 add at 30; RIR 0 and 4; failure;
  5–8 adding at 8 or at 5),
  then each builds → `ProgressionRuleTests/rulesAtTheLimitsAreValid()`
- [x] AC3 Given rep_min 0, rep_min 9 > rep_max 8, rep_max 31, RIR −1 or 5, add-at 4 below rep_min 5,
  or add-at 31, then building throws the matching `ProgressionRuleError`
  → `ProgressionRuleTests/rulesOutsideTheLimitsAreRejected()`
- [x] AC4 Given an lb lifter, then the default step is: barbell and smith machine 2.5 lb per side;
  machine, cable, bodyweight, band and other 5 lb total; kettlebell the lb list
  → `ProgressionRuleTests/defaultStepsForAnLbLifter()`
- [x] AC5 Given a kg lifter, then the default step is: barbell 1.25 kg per side; machine 2.5 kg total;
  kettlebell the kg list; each in kg, never a converted lb value → `ProgressionRuleTests/defaultStepsForAKgLifterStayInKg()`
- [x] AC6 Given dumbbells with available sizes [5, 10, 12.5, 15] lb, then the step is next available
  with those sizes in lb; given [0, −5, NaN, 20], then only 20;
  given nil, [] or [0], then 5–120 lb by 5 (kg lifter: 2.5–50 kg by 2.5)
  → `ProgressionRuleTests/dumbbellStepUsesAvailableSizesElseTheDefaultList()`
- [x] AC7 Given an exercise override (6–10, RIR 2, add at 11, 5 lb total), when a lifter default also
  exists, then the override applies unchanged → `ProgressionRuleTests/exerciseOverrideWins()`
- [x] AC8 Given no override and no lifter default, when the exercise is a barbell lift for an lb
  lifter, then the rule is the standard rule with 2.5 lb per side → `ProgressionRuleTests/newUserGetsTheStandardRule()`
- [x] AC9 Given no override and a lifter default of 8–12, RIR 1, add at 13, when the exercise is a
  dumbbell lift, then the rule is 8–12, RIR 1, add at 13 with the dumbbell step, whatever step the
  default was stored with
  → `ProgressionRuleTests/lifterDefaultAppliesWithTheEquipmentsStep()`
- [x] AC10 Given the standard rule with a 2.5 lb per-side step, then it encodes to the same JSON object as
  `{"rep_min":5,"rep_max":8,"effort":"failure_or_rir","rir_target":1,"add_weight_at_reps":9,"step":{"kind":"per_side","value":2.5,"unit":"lb"}}`
  and decodes back equal; `failure` encodes with no `rir_target`
  → `ProgressionRuleTests/ruleJSONMatchesTheContract()`
- [x] AC11 Given JSON with an unknown effort, a missing field, `rir_target` missing on `rir` or
  present on `failure`, an invalid step, or rep_min > rep_max, then decoding throws → `ProgressionRuleTests/invalidRuleJSONFailsToDecode()`
- [x] AC12 Given the demo lifter and the standard rule, then bench in w-0001 (first set 8) does not
  call for more weight, bench in w-0002 (first set 9) does, and the shoulder press in w-0001 (10) does
  → `ProgressionRuleTests/demoLifterFirstWorkingSetDecides()`
- [x] AC13 Given a session with no working set of the exercise (none at all, or warm-ups only), then
  it does not call for more weight → `ProgressionRuleTests/noWorkingSetMeansNoIncrease()`
- [x] AC14 Given warm-ups of 12 reps first, then working sets of 8, 10, 10, then it does not call
  for more weight (the first working set had 8); with working sets 9, 6, 5 it does (later sets don't
  matter) → `ProgressionRuleTests/onlyTheFirstWorkingSetCounts()`
- [x] AC15 Given a one-arm exercise with left 9 reps then right 8 reps as first working sets, then
  the left side calls for more weight and the right does not → `ProgressionRuleTests/eachSideIsCheckedOnItsOwn()`

## Out of scope
- Next session's suggested weight and reps (including what "add weight" means for assistance) → `next-session-targets`.
- The rule editor, setup questionnaire and per-exercise rule screens → `progression-settings`.
- The Swift settings types (`ExerciseSettings`, user training settings) and their storage → `settings-and-units` / wave 2.
- Converting steps when the display unit changes → `progression-settings` (decided 2026-12-20).
- Effort tracking and comments on how a lift is progressing → later (coach).
- Template rep-range overrides (`TemplateExercise.rep_min/rep_max`) → `templates` / `next-session-targets`.

## How QA verifies it on the simulator
none: no screens. Proof is `make test-core` listing every test above, each seen failing first.

## Plan-review notes (2026-12-21)
- Every template section is filled; R1 and R8 apply and map to ACs; R2–R7, R9–R11 don't.
- AC12 is the only case the demo fixture covers; warm-ups, one-arm sets and invalid rules are built
  in the test rather than changing a shared fixture (that would be tier 3).
- The contract gives one `default_progression_rule` with one step, but default steps differ by
  equipment: answered, the step comes from the equipment.
- `ClosedRange` in the first draft would crash on rep_min > rep_max; the initializer takes two ints.
- Invalid `available_dumbbells` sizes were unhandled; now ignored (AC6).
- Size: one new source file, one initializer in `Step.swift`, one test file, the spec and a FEATURES.md row; well under one PR. Tier 2.
- `docs/FEATURES.md` gets a `progression-rules` row (it had only `progression-settings`).
- Rerun on the final spec 2026-12-21: no open questions; the tier paths, AC2 and size now match what was built.

## Open questions
none. Answered by Ishar 2026-12-21: the step comes from the equipment unless the exercise overrides the
rule; the default sizes in the table; add-at may be any value from rep_min to 30; reps alone decide,
effort doesn't gate the increase.
