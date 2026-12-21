# Units: kg/lb conversion, step rounding and the Step type

| Field | Value |
|---|---|
| Slug | `units` |
| Phase | 1 |
| Tier | 2 (`ios/OvraCore/Sources/OvraCore/Units/`, its tests and docs; no `Rules/`, no supabase) |
| Status | approved (Ishar answered the open questions 2026-12-20) |
| Branch | `feat/units` |

## Summary
OvraCore gets one place that converts weights between kilograms and pounds, rounds a weight to
something the lifter can actually load (a plate step, a machine step or the next dumbbell they own)
in the unit they chose for that step, and the `Step` type from the training contract. Nothing the
user sees changes yet: wave 2's logger, settings and progression use these functions so a lb lifter
sees 225 → 230, never 227.6.

## User story
As an intermediate lifter who trains in pounds, I want every weight Ovra shows or suggests to be a
weight I can load on the bar in my own unit, so that I never have to do the maths or round 227.6 lb in
my head.

## Screens
none. OvraCore only; the settings screen and number formatting are `settings-and-units` (wave 2).
- Design reference: none (no UI).

## Data touched
| Data | Read / write | Where it lives (OvraCore type, Supabase table) | Units stored |
|---|---|---|---|
| A weight | read (input) | `Weight` value type, `Units/Weight.swift`; `Set.weight_kg` in the contract | kg, full precision `Double` |
| Display unit | read | `WeightUnit` (`kg` · `lb`), `Units/WeightUnit.swift`; `display_units` in user settings | n/a |
| Entered unit | read | `WeightUnit?`; `Set.entered_unit` (contract 0.1.1, PR #9) | n/a |
| Step | read, encode/decode | `Step`, `Units/Step.swift`; inside `ProgressionRule` JSON in the contract | value in the step's own unit (kg or lb) |

New tables, columns or RLS policies? no (the `entered_unit` column is WT3's, from contract 0.1.1).
Numbers this feature computes, and the one place each is computed (all `ios/OvraCore/Sources/OvraCore/Units/`):
- kg ↔ lb conversion, factor exactly 0.45359237 kg per lb → `Weight` (`Weight.swift`). Nothing else in
  OvraCore or the app multiplies by a kg/lb factor.
- the loadable weight nearest a given weight, for a step → `Step.nearest(to:)` (`Step.swift`)
- the next loadable weight up, for a step → `Step.next(after:)` (`Step.swift`): one step above the
  *nearest* loadable weight, i.e. one step above what the lifter sees, never "the first loadable
  value above the raw kg" (so a stored 102.05 kg, shown as 225 lb, goes to 230, not 225)
- the number shown for a logged set → `LoggedWeight.displayValue(of:enteredIn:shownIn:step:)`
  (`LoggedWeight.swift`): as entered when shown in the unit it was entered in, otherwise rounded to the step

Planned API (names may change in review, behaviour may not):
```swift
public enum WeightUnit: String, Codable, Sendable { case kg, lb }
public struct Weight: Equatable, Hashable, Sendable {      // stores kilograms
    public static let kilogramsPerPound = 0.45359237
    public let kilograms: Double
    public init?(kilograms: Double)                         // nil if not finite
    public init?(_ value: Double, _ unit: WeightUnit)       // nil if not finite
    public func value(in unit: WeightUnit) -> Double
}
// A struct, not a public enum, so an invalid step (0, negative, NaN, no sizes) can't be built.
public struct Step: Equatable, Hashable, Sendable, Codable {
    public enum Kind: Equatable, Hashable, Sendable {
        case perSide(Double)          // loadable = multiples of 2 × value
        case total(Double)            // loadable = multiples of value
        case nextAvailable([Double])  // loadable = exactly these sizes, sorted, deduped
    }
    public let kind: Kind
    public let unit: WeightUnit
    public init(_ kind: Kind, unit: WeightUnit) throws(StepError)   // validates; decoding too
    public func nearest(to weight: Weight) -> LoadableWeight
    public func next(after weight: Weight) -> LoadableWeight?       // nil past the largest size
}
public struct LoadableWeight: Equatable, Sendable {
    public let value: Double        // in `unit`, an exact multiple of the increment or a listed size
    public let unit: WeightUnit     // the step's unit
    public var weight: Weight       // the same amount as kilograms, for storing
}
public enum LoggedWeight {
    public static func displayValue(of stored: Weight, enteredIn: WeightUnit?,
                                    shownIn: WeightUnit, step: Step) -> Double
}
```

## Product rules that apply
- [x] 1 No model arithmetic — every kg/lb conversion and every rounding in Ovra goes through these
  functions, computed once here. AC9 guards that the factor exists in one place.
- [ ] 2 Nutrients from the database only — doesn't apply (no food).
- [x] 3 Suggest and approve — `next(after:)` only says what the next loadable weight is; deciding
  when to suggest it, and the user's approval, belong to `progression-rules` and
  `next-session-targets`. Nothing here changes a stored weight (AC4).
- [ ] 4 SDNN and RMSSD kept apart — doesn't apply.
- [ ] 5 Under-18 deficit — doesn't apply.
- [ ] 6 No secrets in the app — doesn't apply (pure functions, no network).

## Edge cases
- **R1 kg/lb conversion and rounding** — the whole feature. Factor exactly 0.45359237 → AC1;
  round trip → AC2; fixture weights show as 225 and 60 → AC3; rounding never changes the stored
  value → AC4; increments in the step's unit (225 → 230, not 227.6) → AC5; dumbbells go to the next
  size → AC6; logged sets show as entered → AC12, and rounded after a unit switch → AC13.
- **Floating point:** `x × 0.45359237 ÷ 0.45359237` is not bit-exact for 338 of the 4,001
  quarter-pound values from 0 to 1000 lb (checked 2026-12-20). So "exact" means: within 1e-9 of the
  entered value, and identical once rounded to the step → AC2. Rounding works on the value in the
  step's unit with a 1e-9 tolerance, so 102.06 kg (225.0038 lb) and a 227.5 lb tie that came back as
  227.4999999 both round the same way every time → AC7.
- **Ties (decided 2026-12-20):** halfway values round down to the lighter load (227.5 lb with a 5 lb
  step → 225), so Ovra never shows more than was lifted → AC7.
- **Negative weights** (assistance on bodyweight exercises, contract §Set): −18.14 kg rounds to
  −40 lb; a −37.5 lb tie rounds to −40 (more assistance = lighter load); the next weight up from
  −40 lb with a 5 lb total step is −35 lb (less assistance) → AC8.
- **Zero** (bodyweight with nothing added) rounds to 0 and the next weight up is one step → AC8.
- **Step unit differs from display unit** (kg dumbbells, lb display): rounding happens in the step's
  unit → AC5c. On a display-unit switch, progression-settings offers to convert the steps (decided
  2026-12-20); `displayValue` converts its result to `shownIn` either way.
- **Top of the dumbbell rack:** `next(after:)` returns nil past the largest size; it never invents a
  size → AC6.
- **Invalid input (R8):** non-finite weights are rejected at `Weight` construction; zero, negative or
  non-finite step values and empty size lists are rejected at `Step` construction and in decoding.
  No crash, no NaN → AC10, AC11.
- **Locale (R10):** not here. Parsing `82,5` and formatting belong to `settings-and-units`.
- R2–R7, R9, R11: don't apply.

## Acceptance criteria
Tests live in `ios/OvraCore/Tests/OvraCoreTests/Units/`. Fixture weights come from
`fixtures/demo_lifter.json` (102.06 kg bench, 27.22 kg dumbbell press) via `Fixtures`.
- [ ] AC1 Given 1 lb, when converted to kg, then the result is exactly 0.45359237; and 1 kg is
  1 ÷ 0.45359237 lb → `OvraCoreTests/UnitsTests/poundIsExactly0_45359237Kilograms()`
- [ ] AC2 Given every quarter-pound value from 0 to 1000 lb, when stored as kg and read back in lb,
  then it is within 1e-9 of the entered value, and rounding it with a 0.25 lb total step gives the
  entered value exactly; the same holds for every 0.25 kg value from 0 to 500 kg read back in kg
  → `OvraCoreTests/UnitsTests/lbToKgToLbRoundTripsExactly()`,
  `OvraCoreTests/UnitsTests/kgToLbToKgRoundTripsExactly()`
- [ ] AC3 Given the demo lifter's sets (102.06 kg bench, 27.22 kg dumbbell press), when rounded with a
  2.5 lb per-side step and dumbbell sizes 5–100 lb in 5 lb steps (passed in by the test), then they
  show as exactly 225 lb and 60 lb → `OvraCoreTests/UnitsTests/demoLifterWeightsShowAs225And60()`
- [ ] AC4 Given a stored 102.06 kg, when rounded for display with a 2.5 lb per-side step, then the
  result is 225 lb and the stored `Weight` still reads 102.06 kg; and the rounded result's
  `weight.kilograms` is 225 × 0.45359237, not 102.06
  → `OvraCoreTests/UnitsTests/displayRoundsToPlateStepWithoutChangingStoredValue()`
- [ ] AC5 Given the demo lifter's 102.06 kg bench and a 2.5 lb per-side step, when asked for the
  next weight, then it is exactly 230 lb (not 227.6); given 100 kg and a 1.25 kg per-side step, it is
  102.5 kg; given 100 lb and a 5 lb total machine step, it is 105 lb
  → `OvraCoreTests/StepTests/progressionIncrementUsesDisplayUnit()`
- [ ] AC5b Given a weight that isn't loadable, when asked for the next weight, then it is one step
  above the nearest loadable weight: 223 lb → 230 lb, 102.05 kg (224.98 lb) → 230 lb, both with a
  2.5 lb per-side step → `OvraCoreTests/StepTests/nextIsOneStepAboveWhatTheLifterSees()`
- [ ] AC5c Given a 2.5 kg total step, when 20 kg is rounded and stepped, then the results are in kg
  (20 kg, then 22.5 kg), whatever the lifter's display unit
  → `OvraCoreTests/StepTests/roundingHappensInTheStepsUnit()`
- [ ] AC6 Given dumbbells [10, 12.5, 15, 20, 25] lb, when asked for the next weight after 15 lb, then
  it is 20 lb (the next size, not 15 + a fixed step); after 17 lb (nearest 15) it is 20 lb; and
  nearest to 13 lb is 12.5 lb → `OvraCoreTests/StepTests/dumbbellStepGoesToNextAvailableSize()`;
  after 24 lb (nearest 25) it is nil → `OvraCoreTests/StepTests/nextAfterLargestSizeIsNil()`
- [ ] AC7 Given a 5 lb loadable increment, when rounding 227.5 lb (entered in lb and stored as kg),
  227.5 + 1e-12 and 227.5 − 1e-12, then all give 225 lb; 227.6 gives 230; 227.4 gives 225; and a
  value 1e-12 below a multiple rounds to that multiple
  → `OvraCoreTests/StepTests/halfwayRoundsDownToTheLighterLoadDespiteFloatingPointError()`
- [ ] AC8 Given −18.14 kg with a 5 lb total step, when rounded, then it is −40 lb and the next weight
  up is −35 lb; −37.5 lb rounds to −40 lb; 0 rounds to 0 and the next weight up is 5 lb
  → `OvraCoreTests/StepTests/assistanceRoundsSymmetricallyAndStepsTowardLessAssistance()`
- [ ] AC9 Given the OvraCore sources, when searched, then the literal 0.45359237 appears only in
  `Units/Weight.swift` and 2.2046 appears nowhere → `OvraCoreTests/UnitsTests/conversionFactorLivesInOnePlace()`
  (reads the Swift files under `Sources/OvraCore/` from the test's `#filePath`, so it runs on Linux CI too)
- [ ] AC10 Given NaN or infinity, `Weight` returns nil → `OvraCoreTests/UnitsTests/nonFiniteWeightIsRejected()`;
  given a step value of 0, a negative value, NaN, infinity, an empty size list or a non-positive size,
  `Step` construction throws; sizes [25, 10, 10, 15] become [10, 15, 25]
  → `OvraCoreTests/StepTests/invalidStepsAreRejected()`
- [ ] AC11 Given each Step kind, when encoded to JSON and decoded, then it is unchanged and matches
  contract 0.1.1 exactly (`{"kind":"per_side","value":2.5,"unit":"lb"}`,
  `{"kind":"total",...}`, `{"kind":"next_available","sizes":[...],"unit":"lb"}`); JSON with a zero
  step, an empty size list or an unknown `kind` fails to decode
  → `OvraCoreTests/StepTests/stepJSONMatchesContractShape()`
- [ ] AC12 Given 225 lb and 222 lb entered in lb and stored as kg, when shown in lb with a 2.5 lb
  per-side step, then they show exactly 225 and 222 (222 is not rounded to 220)
  → `OvraCoreTests/UnitsTests/loggedSetShowsWhatWasEntered()`
- [ ] AC13 Given 100 kg entered in kg, when shown in lb with a 2.5 lb per-side step, then it shows
  220 lb; with `enteredIn` nil it also shows 220 lb
  → `OvraCoreTests/UnitsTests/loggedSetRoundsToStepAfterUnitSwitch()`

## Out of scope
- Number formatting and parsing with the user's locale (`82,5`, `FormatStyle`), and the settings
  screen to pick kg or lb → `settings-and-units` (wave 2). R10 stays there.
- Converting the lifter's steps when they switch display unit → `progression-settings`.
- Default step per equipment type (barbell 2.5 lb a side, machine 5 lb, ...) and the default
  `available_dumbbells` list → `progression-rules` / `progression-settings`; `Equipment` is WT2's type.
- Deciding when to add weight, and suggesting it → `progression-rules`, `next-session-targets`.
- Bar weight and plate inventory (which plates you own, "load 2×45 + 10"). Rounding assumes the bar
  is a multiple of the loadable increment (45 lb, 20 kg), which holds for standard bars.
- Rounding down to the loadable weight below (deloads) → `progression-rules` if it needs it.
- Effective load for bodyweight exercises (weigh-in + added) → `prs-and-e1rm`.

## How QA verifies it on the simulator
none: no screens. Proof is `make test-core` output listing every test above, seen failing first,
plus `swift format lint --strict` on `ios/OvraCore`.

## Plan-review notes (2026-12-20)
- `next(after:)` defined as one step above the nearest loadable weight (AC5b); the first draft was
  ambiguous for weights between steps.
- `Step` is a validated struct, not a public enum, so invalid steps can't be built (AC10).
- AC3 no longer depends on default dumbbell sizes; mixed step/display units got their own test (AC5c).
- Size: about 5 source files and 2 test files, well under one PR (~800 lines). Tier 2.
- No DESIGN.md and no screens, so no design pass.

## Open questions
none. Answered by Ishar 2026-12-20 (recorded in docs/DECISIONS.md via PR #9):
1. Step JSON: one JSON `progression_rule` value, Step flat with a `kind` → contract 0.1.1.
2. Rounding: suggestions always round; logged sets show as entered (new `Set.entered_unit`) and round
   to the step only in the other unit; halfway rounds down to the lighter load; steps convert on a
   unit switch (progression-settings).
3. Slug: `units` added to FEATURES.md; R1 guards in TESTING.md now name this feature.
