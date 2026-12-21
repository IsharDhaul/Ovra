# PRs and estimated 1RM

| Field | Value |
|---|---|
| Slug | `prs-and-e1rm` |
| Phase | 1 |
| Tier | 2 (`ios/OvraCore/Sources/OvraCore/Progression/`, its tests and docs; no `Rules/`, no supabase) |
| Status | reviewed |
| Branch | `feat/prs-and-e1rm` (starts from `origin/main` once `units`, PR #11, is merged; it uses `Weight`) |

## Summary
OvraCore can estimate a one-rep max from any working set of 1–10 reps (Epley by default, Brzycki
selectable), and after a session it can say which sets were personal records: a best estimated 1RM, a
heaviest weight, or more reps than ever at a weight. Nothing is shown yet. Wave 2's history screens
(WT3) and the logger (WT1) call these functions.

## User story
As an intermediate lifter, I want Ovra to tell me when I set a record after a session, and to show
my estimated 1RM, so that I can see I'm getting stronger without working it out myself.

## Screens
none. OvraCore only; PRs are shown by wave 2's history screens (WT3) and the logger (WT1).
- Design reference: none (no UI).

## Data touched
| Data | Read / write | Where it lives (OvraCore type, Supabase table) | Units stored |
|---|---|---|---|
| Sets of a session and earlier sessions | read | `StrengthSet`, `StrengthSession` (`Progression/StrengthInput.swift`), a small input type that wave 2 maps the contract's Workout/Set onto (decided 2026-12-20) | kg (`Weight`); UTC instant + IANA time zone per session |
| Exercise load type | read | `LoadType` (`external` · `bodyweight`) on `StrengthSet`, copied from the contract's `Exercise.load_type` | n/a |
| Weigh-ins | read | `WeighIn` (local calendar date + `Weight`) | kg, local date |
| e1RM formula setting | read | `OneRepMaxFormula` (`epley` · `brzycki`), the contract's `e1rm_formula` setting | n/a |
| Estimated 1RM, PRs | computed, never stored as truth (contract) | `EstimatedOneRepMax`, `PersonalRecord` | kg (`Weight`) |

New tables, columns or RLS policies? no.
Numbers this feature computes, and the one place each is computed (all `ios/OvraCore/Sources/OvraCore/Progression/`):
- estimated 1RM of a set → `EstimatedOneRepMax.estimate(weight:reps:formula:)` (`OneRepMax.swift`)
- effective load of a bodyweight set (latest weigh-in on or before the session's local day + added
  weight) → `StrengthSet.effectiveLoad(...)` (`StrengthInput.swift`)
- the PRs of a session → `PersonalRecords.detect(in:history:weighIns:formula:)` (`PersonalRecords.swift`)

Planned API (names may change in review, behaviour may not):
```swift
public enum OneRepMaxFormula: String, Codable, Sendable { case epley, brzycki }
public enum EstimatedOneRepMax {
    /// nil unless 1...10 reps and a load above 0. One rep returns the weight itself.
    public static func estimate(weight: Weight, reps: Int, formula: OneRepMaxFormula) -> Weight?
}
public enum SetKind: String, Sendable { case warmup, working }
public enum Side: String, Sendable { case left, right }
// LoadType (external, bodyweight) comes from Library/LoadType.swift (exercise-library); not redeclared here
public struct StrengthSet: Sendable, Equatable {
    public let exerciseID: String, side: Side?, kind: SetKind, loadType: LoadType
    public let weight: Weight      // contract weight_kg: load, or for bodyweight the added weight (negative = assistance)
    public let reps: Int
}
public struct StrengthSession: Sendable, Equatable {
    public let id: String, startedAt: Date, timeZone: TimeZone, sets: [StrengthSet]
}
public struct WeighIn: Sendable, Equatable { public let day: DateComponents; public let weight: Weight }  // year, month, day
public struct PersonalRecord: Sendable, Equatable {
    public enum Kind: Sendable { case estimatedOneRepMax, heaviestWeight, reps }
    public let kind: Kind, exerciseID: String, side: Side?
    public let set: StrengthSet          // the set that set the record
    public let value: Weight?            // e1RM or load for the first two kinds; nil for reps
    public let previousBest: Double      // previous e1RM or load in kg, or previous rep count
}
public enum PersonalRecords {
    public static func detect(in session: StrengthSession, history: [StrengthSession],
                              weighIns: [WeighIn], formula: OneRepMaxFormula) -> [PersonalRecord]
}
```

## Rules (decided 2026-12-20 unless marked)
- **Counting sets:** only `working` sets with 1–10 reps, in the session and in history. Warm-ups never
  count (contract).
- **Formulas:** Epley `w × (1 + r/30)`, Brzycki `w × 36 / (37 − r)`, for 2–10 reps. **1 rep = the
  weight lifted** with either formula.
- **PR kinds:** best estimated 1RM; heaviest weight (load, any 1–10 reps); rep PR = more reps than any
  earlier set at this load or heavier. Session volume is not a PR.
- **First time:** the first session with an exercise (per side) sets a baseline, so it has no PRs.
- **Beat, not tie:** a PR must beat the earlier best by more than 1e-6 (kg or reps); equal is not a PR.
- **One per kind:** at most one PR of each kind per exercise and side per session: the best e1RM set,
  the heaviest set, and for reps the heaviest rep-PR set (more reps on a tie). Rep PRs only count where
  an earlier set exists at that load or heavier; otherwise the set is a heaviest-weight PR.
- **History:** only sessions that started before this one count, whatever order they're passed in.
- **Unilateral:** left and right are tracked separately (contract).
- **Bodyweight (contract):** load = latest weigh-in on or before the session's local calendar day (in
  the session's own time zone, R2) + added weight, so assistance counts as negative. Two weigh-ins
  on one day: the lighter counts, so their order never matters (code review 2026-12-20). Load ≤ 0 gives no
  e1RM. With no weigh-in yet: no e1RM and no heaviest-weight PR, only rep PRs.
- **Rep PRs on bodyweight exercises compare added weight, not load** (spec choice, plan-review
  2026-12-20): otherwise a lighter weigh-in would change "the same weight" from week to week.

## Product rules that apply
- [x] 1 No model arithmetic — e1RM and PRs are computed only here, from the sets; the coach and
  screens quote these numbers, never compute them. Derived numbers are never stored as truth (contract).
- [ ] 2 Nutrients from the database only — doesn't apply.
- [ ] 3 Suggest and approve — doesn't apply: PRs and e1RM describe the past; nothing is suggested or
  changed.
- [ ] 4 SDNN and RMSSD kept apart — doesn't apply.
- [ ] 5 Under-18 deficit — doesn't apply.
- [ ] 6 No secrets in the app — doesn't apply (pure functions).

## Edge cases
- **R1 units:** everything is compared in kg (`Weight`), so a lb lifter and a kg lifter get the same
  PRs; display rounding is the `units` feature. 102.06 kg × 9 gives e1RM 132.678 kg (292.5 lb) → AC5.
- **R2 day boundary:** a session at 00:30 local time uses that new day's weigh-in; a weigh-in later
  that day or after is ignored; the day is read in the session's own time zone, not the phone's → AC14.
- **R8 new user / no data:** no history → no PRs (baseline) and no crash; no weigh-in → no bodyweight
  e1RM; 0 or 11+ reps, or load ≤ 0 → nil e1RM, never 0 or NaN → AC3, AC4, AC6, AC15.
- **Warm-ups and high-rep sets** ignored in the session and in history → AC10.
- **Ties** are not PRs → AC9. **Several record sets in one session** → one per kind → AC11.
- **Unilateral** sides kept apart → AC12. **Assistance going down then added weight going up** is one
  continuous load line → AC13.
- **History order and future sessions** → AC16.
- R3–R7, R9–R11: don't apply.

## Acceptance criteria
Tests live in `ios/OvraCore/Tests/OvraCoreTests/Progression/`. Values compare within 1e-9 kg.
The worked example uses `fixtures/demo_lifter.json` (bench 102.06 kg: w-0001 8/7/6 reps, w-0002 9/8/8);
other cases build sets in the test.
- [x] AC1 Given 100 kg × 5, then Epley gives 116.666… kg and Brzycki 112.5 kg
  → `OneRepMaxTests/epleyAndBrzyckiMatchTheirFormulas()`
- [x] AC2 Given 100 kg × 1, then both formulas give exactly 100 kg
  → `OneRepMaxTests/singleRepIsTheWeightLifted()`
- [x] AC3 Given 0, 11 or −1 reps, then the estimate is nil → `OneRepMaxTests/onlyOneToTenRepsGetAnEstimate()`
- [x] AC4 Given a load of 0 or below (bodyweight with more assistance than body weight), then the estimate is nil
  → `OneRepMaxTests/noEstimateForZeroOrNegativeLoad()`
- [x] AC5 Given the demo lifter's w-0001 as history and w-0002 as the session, then the PRs are exactly:
  bench e1RM 132.678 kg (Epley, previous best 129.276 kg) and bench rep PR 102.06 kg × 9 (previous 8);
  no heaviest-weight PR; with Brzycki the e1RM PR is 131.22 kg (previous 126.695…)
  → `PersonalRecordTests/demoLifterSecondPushDaySetsE1RMAndRepPRs()`
- [x] AC6 Given an exercise's first session (demo lifter w-0001 with no history), then there are no PRs
  → `PersonalRecordTests/firstSessionIsABaselineNotAPR()`
- [x] AC7 Given history 100 kg × 5, when the session has 102.5 kg × 3, then there is a heaviest-weight PR
  (102.5, previous 100) and no e1RM PR (112.75 < 116.67) and no rep PR
  → `PersonalRecordTests/heavierLoadIsAHeaviestWeightPR()`
- [x] AC8 Given history 100 × 8 and 105 × 5, then a session of 100 × 9 has a rep PR (previous 8); a
  separate session of 102.5 × 6 has a rep PR (previous 5, from the heavier 105); a session of 100 × 8
  has none → `PersonalRecordTests/moreRepsAtThisLoadOrHeavierIsARepPR()`
- [x] AC9 Given a session that only equals the earlier bests (same e1RM, same top load, same reps),
  then there are no PRs → `PersonalRecordTests/equallingABestIsNotAPR()`
- [x] AC10 Given a warm-up of 120 × 3 in history, a 130 × 1 warm-up and a 100 × 12 working set in the
  session, and history 100 × 5 working, when the session also has 110 × 2 working, then the
  heaviest-weight PR is 110 with previous best 100 (not 120), and no PR points at the warm-up or the
  12-rep set → `PersonalRecordTests/warmUpsAndHighRepSetsNeverCount()`
- [x] AC11 Given history 100 × 5, when the session has 105 × 5 and 107.5 × 3, then there is one
  heaviest-weight PR (107.5) and one e1RM PR (the 105 × 5 set, 122.5 kg)
  → `PersonalRecordTests/onePRPerKindPerExercisePerSession()`
- [x] AC12 Given a unilateral exercise with left 20 × 10 and right 20 × 10 in history, when the session
  has left 22.5 × 8 and right 20 × 10, then only the left side has PRs
  → `PersonalRecordTests/sidesAreTrackedSeparately()`
- [x] AC13 Given a pull-up (bodyweight) with weigh-in 80 kg, history −20 kg × 8 (assisted, load 60),
  when the session has 0 × 8, then there is a heaviest-weight PR at load 80 kg and an e1RM PR, both
  using load = weigh-in + added weight → `PersonalRecordTests/bodyweightLoadIsWeighInPlusAddedWeight()`
- [x] AC14 Given weigh-ins 80 kg on 2026-11-11 and 79 kg on 2026-11-12, when a session starts
  2026-11-12 00:30 in America/New_York (05:30 UTC), then its load uses 79 kg; when it starts
  2026-11-11 23:30 New York (2026-11-12 04:30 UTC), it uses 80 kg
  → `PersonalRecordTests/weighInIsTheLatestOnOrBeforeTheSessionsLocalDay()`
- [x] AC15 Given a bodyweight exercise and no weigh-ins, then there is no e1RM and no heaviest-weight PR,
  but 0 × 10 after a best of 0 × 8 is a rep PR → `PersonalRecordTests/noWeighInMeansRepPRsOnly()`
- [x] AC16 Given history passed in any order and a session that started after the one being checked,
  then the result is the same and the later session is ignored
  → `PersonalRecordTests/onlyEarlierSessionsCountInAnyOrder()`

## Out of scope
- Showing PRs and e1RM (badges, history, charts, e1RM over time) → WT3 history and charts (wave 2).
- Session volume PRs (decided 2026-12-20: not a PR kind).
- The Workout/Set Swift types from the contract and their mapping to `StrengthSession` → wave 2 logger (WT1).
- The e1RM formula setting screen → `settings-and-units`.
- Progression suggestions → `progression-rules`, `next-session-targets`.
- Number formatting and display rounding → `units` / `settings-and-units`.

## How QA verifies it on the simulator
none: no screens. Proof is `make test-core` listing every test above, each seen failing first.

## Plan-review notes (2026-12-20)
- The demo fixture has no warm-ups, bodyweight, unilateral or 11+ rep sets, so AC7–AC16 build sets in
  the test rather than changing a fixture (fixture changes read by tests are tier 3).
- Rep PRs on bodyweight exercises compare added weight (Rules section); flagged to Ishar.
- AC14 covers R2 with a session either side of local midnight.
- Size: about 3 source files and 2 test files, well under one PR. Tier 2.

## Open questions
none. Answered by Ishar 2026-12-20: PR kinds (e1RM, heaviest, reps; not volume), first session is a
baseline, a small input type in this feature, one rep = the weight lifted.
