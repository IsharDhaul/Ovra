import Foundation
import Testing

@testable import OvraCore

/// Progression rules (docs/features/progression-rules.md, AC1–AC15).
@Suite struct ProgressionRuleTests {
    @Test func standardRuleIsFiveToEightFailureOrOneRIRAddAtNine() throws {
        let step = try Step(.perSide(2.5), unit: .lb)
        let rule = ProgressionRule.standard(step: step)
        #expect(rule.repMin == 5)
        #expect(rule.repMax == 8)
        #expect(rule.effort == .failureOrRIR(1))
        #expect(rule.addWeightAtReps == 9)
        #expect(rule.step == step)
    }

    @Test func rulesAtTheLimitsAreValid() throws {
        let lowest = try rule(1, 1, .rir(0), addAt: 1)
        #expect(lowest.repMin == 1)
        #expect(lowest.repMax == 1)
        #expect(lowest.effort == .rir(0))
        #expect(lowest.addWeightAtReps == 1)
        let highest = try rule(30, 30, .failureOrRIR(4), addAt: 30)
        #expect(highest.repMin == 30)
        #expect(highest.repMax == 30)
        #expect(highest.effort == .failureOrRIR(4))
        #expect(highest.addWeightAtReps == 30)
        // Adding weight at the top of the range, or inside it, is the lifter's choice.
        #expect(try rule(5, 8, .failure, addAt: 8).addWeightAtReps == 8)
        #expect(try rule(5, 8, .failure, addAt: 5).addWeightAtReps == 5)
    }

    @Test func rulesOutsideTheLimitsAreRejected() {
        for (low, high) in [(0, 8), (9, 8), (5, 31)] {
            #expect(throws: ProgressionRuleError.repRangeOutOfBounds) {
                try rule(low, high, .failure, addAt: 9)
            }
        }
        for effort: ProgressionRule.Effort in [
            .rir(-1), .rir(5), .failureOrRIR(-1), .failureOrRIR(5),
        ] {
            #expect(throws: ProgressionRuleError.rirTargetOutOfBounds) {
                try rule(5, 8, effort, addAt: 9)
            }
        }
        for addAt in [4, 31] {
            #expect(throws: ProgressionRuleError.addWeightAtRepsOutOfBounds) {
                try rule(5, 8, .failure, addAt: addAt)
            }
        }
    }

    @Test func defaultStepsForAnLbLifter() throws {
        for equipment: Equipment in [.barbell, .smithMachine] {
            #expect(try defaultStep(equipment, .lb) == Step(.perSide(2.5), unit: .lb))
        }
        for equipment: Equipment in [.machine, .cable, .bodyweight, .band, .other] {
            #expect(try defaultStep(equipment, .lb) == Step(.total(5), unit: .lb))
        }
        let kettlebells: [Double] = [10, 15, 20, 25, 30, 35, 40, 45, 50, 60, 70]
        #expect(
            try defaultStep(.kettlebell, .lb) == Step(.nextAvailable(kettlebells), unit: .lb))
    }

    @Test func defaultStepsForAKgLifterStayInKg() throws {
        for equipment: Equipment in [.barbell, .smithMachine] {
            #expect(try defaultStep(equipment, .kg) == Step(.perSide(1.25), unit: .kg))
        }
        for equipment: Equipment in [.machine, .cable, .bodyweight, .band, .other] {
            #expect(try defaultStep(equipment, .kg) == Step(.total(2.5), unit: .kg))
        }
        let kettlebells: [Double] = [4, 6, 8, 10, 12, 14, 16, 20, 24, 28, 32]
        #expect(
            try defaultStep(.kettlebell, .kg) == Step(.nextAvailable(kettlebells), unit: .kg))
    }

    @Test func dumbbellStepUsesAvailableSizesElseTheDefaultList() throws {
        let own = try defaultStep(.dumbbell, .lb, dumbbells: [5, 10, 12.5, 15])
        #expect(try own == Step(.nextAvailable([5, 10, 12.5, 15]), unit: .lb))
        let partlyBroken = try defaultStep(.dumbbell, .lb, dumbbells: [0, -5, .nan, 20])
        #expect(try partlyBroken == Step(.nextAvailable([20]), unit: .lb))

        for unusable: [Double]? in [nil, [], [0]] {
            let pounds = try sizes(defaultStep(.dumbbell, .lb, dumbbells: unusable), in: .lb)
            #expect(pounds == (1...24).map { Double($0) * 5 })
            let kilograms = try sizes(defaultStep(.dumbbell, .kg, dumbbells: unusable), in: .kg)
            #expect(kilograms == (1...20).map { Double($0) * 2.5 })
        }
    }

    @Test func exerciseOverrideWins() throws {
        let override = try rule(6, 10, .rir(2), addAt: 11, step: Step(.total(5), unit: .lb))
        let userDefault = try rule(8, 12, .rir(1), addAt: 13)
        let resolved = ProgressionRule.resolved(
            override: override, userDefault: userDefault, equipment: .barbell, unit: .lb,
            availableDumbbells: nil)
        #expect(resolved == override)
        #expect(resolved.repMin == 6)
        #expect(try resolved.step == Step(.total(5), unit: .lb))
    }

    @Test func newUserGetsTheStandardRule() throws {
        let resolved = ProgressionRule.resolved(
            override: nil, userDefault: nil, equipment: .barbell, unit: .lb,
            availableDumbbells: nil)
        #expect(
            try resolved
                == rule(5, 8, .failureOrRIR(1), addAt: 9, step: Step(.perSide(2.5), unit: .lb)))
    }

    @Test func lifterDefaultAppliesWithTheEquipmentsStep() throws {
        let userDefault = try rule(
            8, 12, .rir(1), addAt: 13, step: Step(.perSide(2.5), unit: .lb))
        let resolved = ProgressionRule.resolved(
            override: nil, userDefault: userDefault, equipment: .dumbbell, unit: .lb,
            availableDumbbells: [10, 20, 30])
        #expect(resolved.repMin == 8)
        #expect(resolved.repMax == 12)
        #expect(resolved.effort == .rir(1))
        #expect(resolved.addWeightAtReps == 13)
        #expect(try resolved.step == Step(.nextAvailable([10, 20, 30]), unit: .lb))
    }

    @Test func ruleJSONMatchesTheContract() throws {
        let standard = ProgressionRule.standard(step: try Step(.perSide(2.5), unit: .lb))
        #expect(try jsonObject(encoding: standard) == jsonObject(ruleJSON()))
        #expect(try decode(ruleJSON()) == standard)

        let rir = try rule(5, 8, .rir(2), addAt: 9)
        let rirJSON = ruleJSON(effort: #""effort":"rir","rir_target":2"#)
        #expect(try jsonObject(encoding: rir) == jsonObject(rirJSON))
        #expect(try decode(rirJSON) == rir)

        let failure = try rule(5, 8, .failure, addAt: 9)
        let failureJSON = ruleJSON(effort: #""effort":"failure""#)
        #expect(try jsonObject(encoding: failure) == jsonObject(failureJSON))
        #expect(try decode(failureJSON) == failure)
        #expect(try decode(ruleJSON(effort: #""effort":"failure","rir_target":null"#)) == failure)
    }

    @Test func invalidRuleJSONFailsToDecode() throws {
        // The unchanged JSON decodes, so each case below fails for its own reason.
        #expect(throws: Never.self) { try decode(ruleJSON()) }

        let invalid = [
            ruleJSON(effort: #""effort":"easy","rir_target":1"#),
            ruleJSON(effort: #""effort":"rir""#),
            ruleJSON(effort: #""effort":"failure_or_rir""#),
            ruleJSON(effort: #""effort":"failure","rir_target":1"#),
            ruleJSON(effort: #""effort":"rir","rir_target":5"#),
            ruleJSON(effort: #""rir_target":1"#),
            ruleJSON(reps: #""rep_min":9,"rep_max":8"#),
            ruleJSON(reps: #""rep_min":5"#),
            ruleJSON(addAt: #""add_weight_at_reps":4"#),
            ruleJSON(step: #"{"kind":"total","value":0,"unit":"lb"}"#),
        ]
        for json in invalid {
            #expect(throws: DecodingError.self, "\(json)") { try decode(json) }
        }
    }

    @Test func demoLifterFirstWorkingSetDecides() throws {
        let (first, second) = try demoLifterPushDays()
        let standard = ProgressionRule.standard(step: try Step(.perSide(2.5), unit: .lb))
        #expect(
            !standard.callsForMoreWeight(in: first, exerciseID: "barbell_bench_press", side: nil))
        #expect(
            standard.callsForMoreWeight(in: second, exerciseID: "barbell_bench_press", side: nil))
        #expect(
            standard.callsForMoreWeight(
                in: first, exerciseID: "dumbbell_shoulder_press", side: nil))
    }

    @Test func noWorkingSetMeansNoIncrease() throws {
        let standard = ProgressionRule.standard(step: try Step(.perSide(2.5), unit: .lb))
        for sets in [[], [try set(12, kind: .warmup)], [try set(12, exercise: "squat")]] {
            #expect(
                !standard.callsForMoreWeight(in: session(sets), exerciseID: "bench", side: nil))
        }
    }

    @Test func onlyTheFirstWorkingSetCounts() throws {
        let standard = ProgressionRule.standard(step: try Step(.perSide(2.5), unit: .lb))
        let laterSetsReachIt = session([
            try set(12, kind: .warmup), try set(8), try set(10), try set(10),
        ])
        #expect(!standard.callsForMoreWeight(in: laterSetsReachIt, exerciseID: "bench", side: nil))
        let firstSetReachesIt = session([
            try set(3, kind: .warmup), try set(9), try set(6), try set(5),
        ])
        #expect(standard.callsForMoreWeight(in: firstSetReachesIt, exerciseID: "bench", side: nil))
    }

    @Test func eachSideIsCheckedOnItsOwn() throws {
        let standard = ProgressionRule.standard(step: try Step(.total(5), unit: .lb))
        let today = session([try set(9, side: .left), try set(8, side: .right)])
        #expect(standard.callsForMoreWeight(in: today, exerciseID: "bench", side: .left))
        #expect(!standard.callsForMoreWeight(in: today, exerciseID: "bench", side: .right))
    }
}

private func rule(
    _ repMin: Int, _ repMax: Int, _ effort: ProgressionRule.Effort, addAt: Int, step: Step? = nil
) throws -> ProgressionRule {
    try ProgressionRule(
        repMin: repMin, repMax: repMax, effort: effort, addWeightAtReps: addAt,
        step: step ?? Step(.perSide(2.5), unit: .lb))
}

private func defaultStep(
    _ equipment: Equipment, _ unit: WeightUnit, dumbbells: [Double]? = nil
) throws -> Step {
    ProgressionRule.defaultStep(for: equipment, unit: unit, availableDumbbells: dumbbells)
}

/// The sizes of a `nextAvailable` step in `unit`; fails for any other step.
private func sizes(_ step: Step, in unit: WeightUnit) throws -> [Double] {
    #expect(step.unit == unit)
    guard case .nextAvailable(let sizes) = step.kind else {
        Issue.record("not a next_available step: \(step.kind)")
        return []
    }
    return sizes
}

/// The standard rule's contract JSON, with any part replaced.
private func ruleJSON(
    reps: String = #""rep_min":5,"rep_max":8"#,
    effort: String = #""effort":"failure_or_rir","rir_target":1"#,
    addAt: String = #""add_weight_at_reps":9"#,
    step: String = #"{"kind":"per_side","value":2.5,"unit":"lb"}"#
) -> String {
    "{\(reps),\(effort),\(addAt),\"step\":\(step)}"
}

private func decode(_ json: String) throws -> ProgressionRule {
    try JSONDecoder().decode(ProgressionRule.self, from: Data(json.utf8))
}

private func jsonObject(_ json: String) throws -> NSDictionary {
    try #require(try JSONSerialization.jsonObject(with: Data(json.utf8)) as? NSDictionary)
}

private func jsonObject(encoding rule: ProgressionRule) throws -> NSDictionary {
    try #require(
        try JSONSerialization.jsonObject(with: JSONEncoder().encode(rule)) as? NSDictionary)
}

private func set(
    _ reps: Int, kind: SetKind = .working, side: Side? = nil, exercise: String = "bench"
) throws -> StrengthSet {
    StrengthSet(
        exerciseID: exercise, side: side, kind: kind, loadType: .external,
        weight: try #require(Weight(kilograms: 100)), reps: reps)
}

private func session(_ sets: [StrengthSet]) -> StrengthSession {
    StrengthSession(
        id: "today", startedAt: Date(timeIntervalSince1970: 0), timeZone: .gmt, sets: sets)
}

/// The demo lifter's two Push days from fixtures/demo_lifter.json, as sessions.
private func demoLifterPushDays() throws -> (StrengthSession, StrengthSession) {
    let lifter = try JSONDecoder().decode(DemoLifter.self, from: Fixtures.data("demo_lifter"))
    let sessions = try lifter.workouts.map { workout in
        session(
            try workout.sets.map { row in
                StrengthSet(
                    exerciseID: row.exercise, side: nil,
                    kind: try #require(SetKind(rawValue: row.tag)), loadType: .external,
                    weight: try #require(Weight(kilograms: row.weightKg)), reps: row.reps)
            })
    }
    try #require(sessions.count == 2)
    return (sessions[0], sessions[1])
}

private struct DemoLifter: Decodable {
    struct Workout: Decodable {
        let sets: [Row]
    }

    struct Row: Decodable {
        let exercise: String
        let weightKg: Double
        let reps: Int
        let tag: String
        enum CodingKeys: String, CodingKey {
            case exercise, reps, tag
            case weightKg = "weight_kg"
        }
    }

    let workouts: [Workout]
}
