import Foundation
import Testing

@testable import OvraCore

/// Next-session suggestions (docs/features/next-session-targets.md, AC1–AC11).
@Suite struct NextSessionTargetTests {
    @Test func defaultRuleOnTheDemoLiftersBench() throws {
        let demo = try DemoLifter.load()
        let rule = demo.rule(for: .barbell)

        let afterNine = try #require(demo.suggest(rule, bench))
        #expect(afterNine == target(230, .lb, reps: 5, .addWeight))

        let afterEight = try #require(demo.suggest(rule, bench, before: demo.secondPushDay))
        #expect(afterEight == target(225, .lb, reps: 9, .addReps))
    }

    @Test func customRuleGivesADifferentSuggestion() throws {
        let demo = try DemoLifter.load()
        let standard = demo.rule(for: .barbell)
        let custom = try ProgressionRule(
            repMin: 3, repMax: 5, effort: .rir(2), addWeightAtReps: 6, step: standard.step)

        #expect(
            demo.suggest(custom, bench, before: demo.secondPushDay)
                == target(230, .lb, reps: 3, .addWeight))
        #expect(
            demo.suggest(standard, bench, before: demo.secondPushDay)
                == target(225, .lb, reps: 9, .addReps))

        #expect(demo.suggest(custom, bench) == target(230, .lb, reps: 3, .addWeight))
        #expect(demo.suggest(standard, bench) == target(230, .lb, reps: 5, .addWeight))
    }

    @Test func progressionIncrementUsesDisplayUnit() throws {
        let demo = try DemoLifter.load()
        #expect(demo.displayUnits == .lb)
        let pounds = try #require(demo.suggest(demo.rule(for: .barbell), bench))
        #expect(pounds.weight == LoadableWeight(value: 230, unit: .lb))

        let kilograms = try #require(demo.suggest(demo.rule(for: .barbell, unit: .kg), bench))
        #expect(kilograms.weight == LoadableWeight(value: 105, unit: .kg))
    }

    @Test(arguments: [(0, 5), (3, 5), (4, 5), (5, 6), (8, 9)])
    func holdingWeightAimsForOneMoreRepWithinTheRule(done: Int, suggested: Int) throws {
        let rule = ProgressionRule.standard(step: try Step(.total(5), unit: .lb))
        let history = [session([try set(100, reps: done)])]
        #expect(suggest(rule, history) == target(100, .lb, reps: suggested, .addReps))
    }

    @Test func latestEarlierSessionWithTheExerciseIsTheBasis() throws {
        let demo = try DemoLifter.load()
        for history in [demo.sessions, demo.sessions.reversed()] {
            let benchTarget = NextSessionTarget.suggest(
                rule: demo.rule(for: .barbell), exerciseID: bench, side: nil, history: history,
                before: .distantFuture)
            #expect(benchTarget == target(230, .lb, reps: 5, .addWeight))
            let pressTarget = NextSessionTarget.suggest(
                rule: demo.rule(for: .dumbbell), exerciseID: "dumbbell_shoulder_press", side: nil,
                history: history, before: .distantFuture)
            #expect(pressTarget == target(65, .lb, reps: 5, .addWeight))
            // A session starting exactly at `date` is today's, not history.
            let duringSecondDay = NextSessionTarget.suggest(
                rule: demo.rule(for: .barbell), exerciseID: bench, side: nil, history: history,
                before: demo.secondPushDay)
            #expect(duringSecondDay == target(225, .lb, reps: 9, .addReps))
        }

        let rule = ProgressionRule.standard(step: try Step(.total(5), unit: .lb))
        let first = session(id: "a", [try set(100, reps: 6)])
        let second = session(id: "b", [try set(110, reps: 6)])
        for history in [[first, second], [second, first]] {
            #expect(suggest(rule, history) == target(110, .lb, reps: 7, .addReps))
        }
    }

    @Test func noWorkingSetMeansNoSuggestion() throws {
        let rule = ProgressionRule.standard(step: try Step(.total(5), unit: .lb))
        #expect(suggest(rule, []) == nil)
        #expect(suggest(rule, [session([])]) == nil)
        #expect(suggest(rule, [session([try set(100, reps: 12, kind: .warmup)])]) == nil)
        #expect(suggest(rule, [session([try set(100, reps: 12, exercise: "squat")])]) == nil)
    }

    @Test func topOfTheRackAddsRepsInstead() throws {
        let rule = ProgressionRule.standard(step: try Step(.nextAvailable([50, 60]), unit: .lb))
        let history = [session([try set(60, reps: 10)])]
        #expect(suggest(rule, history) == target(60, .lb, reps: 11, .noHeavierLoad))
    }

    @Test func suggestionsAreLoadableAndNeverZeroForAnExternalLoad() throws {
        let rule = ProgressionRule.standard(step: try Step(.total(5), unit: .lb))
        let cases: [(lifted: Double, reps: Int, suggested: Double)] = [
            (222, 6, 220), (2.5, 6, 2.5), (2.5, 9, 5),
        ]
        for (lifted, reps, suggested) in cases {
            let result = suggest(rule, [session([try set(lifted, reps: reps)])])
            #expect(result?.weight == LoadableWeight(value: suggested, unit: .lb), "\(lifted) lb")
        }
    }

    @Test func keptLightLoadFromTheOtherUnitIsRoundedToHundredths() throws {
        let rule = ProgressionRule.standard(step: try Step(.total(5), unit: .lb))
        let oneKilogram = StrengthSet(
            exerciseID: "lift", side: nil, kind: .working, loadType: .external,
            weight: try #require(Weight(kilograms: 1)), reps: 6)
        let result = suggest(rule, [session([oneKilogram])])
        #expect(result?.weight == LoadableWeight(value: 2.2, unit: .lb))
    }

    @Test func bodyweightMovesFromAssistanceToAddedWeight() throws {
        let rule = ProgressionRule.standard(step: try Step(.total(5), unit: .lb))
        let cases: [(added: Double, reps: Int, suggested: Double)] = [
            (-40, 9, -35), (-5, 9, 0), (0, 9, 5), (20, 9, 25), (0, 6, 0),
        ]
        for (added, reps, suggested) in cases {
            let history = [session([try set(added, reps: reps, loadType: .bodyweight)])]
            #expect(
                suggest(rule, history)?.weight == LoadableWeight(value: suggested, unit: .lb),
                "\(added) lb × \(reps)")
        }
    }

    @Test func bodyweightWithListedSizesStartsFromNothingAdded() throws {
        let rule = ProgressionRule.standard(step: try Step(.nextAvailable([10, 20]), unit: .lb))
        let cases: [(added: Double, reps: Int, suggested: Double)] = [
            (0, 6, 0), (0, 9, 10), (-40, 6, -40), (-40, 9, -35), (10, 9, 20),
        ]
        for (added, reps, suggested) in cases {
            let history = [session([try set(added, reps: reps, loadType: .bodyweight)])]
            #expect(
                suggest(rule, history)?.weight == LoadableWeight(value: suggested, unit: .lb),
                "\(added) lb × \(reps)")
        }
    }

    @Test func eachSideGetsItsOwnSuggestion() throws {
        let rule = ProgressionRule.standard(step: try Step(.total(5), unit: .lb))
        let history = [
            session([try set(50, reps: 9, side: .left), try set(50, reps: 8, side: .right)])
        ]
        #expect(suggest(rule, history, side: .left) == target(55, .lb, reps: 5, .addWeight))
        #expect(suggest(rule, history, side: .right) == target(50, .lb, reps: 9, .addReps))
        #expect(suggest(rule, history) == nil)
    }
}

private let bench = "barbell_bench_press"

private func target(
    _ value: Double, _ unit: WeightUnit, reps: Int, _ reason: NextSessionTarget.Reason
) -> NextSessionTarget {
    NextSessionTarget(
        weight: LoadableWeight(value: value, unit: unit), reps: reps, reason: reason)
}

private func suggest(
    _ rule: ProgressionRule, _ history: [StrengthSession], side: Side? = nil
) -> NextSessionTarget? {
    NextSessionTarget.suggest(
        rule: rule, exerciseID: "lift", side: side, history: history, before: .distantFuture)
}

private func set(
    _ pounds: Double, reps: Int, kind: SetKind = .working, side: Side? = nil,
    loadType: LoadType = .external, exercise: String = "lift"
) throws -> StrengthSet {
    StrengthSet(
        exerciseID: exercise, side: side, kind: kind, loadType: loadType,
        weight: try #require(Weight(pounds, .lb)), reps: reps)
}

private func session(id: String = "past", _ sets: [StrengthSet]) -> StrengthSession {
    StrengthSession(
        id: id, startedAt: Date(timeIntervalSince1970: 0), timeZone: .gmt, sets: sets)
}

/// The demo lifter from fixtures/demo_lifter.json: display unit and both Push days.
private struct DemoLifter {
    let displayUnits: WeightUnit
    let sessions: [StrengthSession]
    let secondPushDay: Date

    static func load() throws -> DemoLifter {
        let decoder = JSONDecoder()
        decoder.keyDecodingStrategy = .convertFromSnakeCase
        decoder.dateDecodingStrategy = .iso8601
        let file = try decoder.decode(File.self, from: Fixtures.data("demo_lifter"))
        let zone = try #require(TimeZone(identifier: file.profile.timeZone))
        let sessions = try file.workouts.map { workout in
            StrengthSession(
                id: workout.id, startedAt: workout.startedAt, timeZone: zone,
                sets: try workout.sets.map { row in
                    StrengthSet(
                        exerciseID: row.exercise, side: nil,
                        kind: try #require(SetKind(rawValue: row.tag)), loadType: .external,
                        weight: try #require(Weight(kilograms: row.weightKg)), reps: row.reps)
                })
        }
        try #require(sessions.map(\.id) == ["w-0001", "w-0002"])
        return DemoLifter(
            displayUnits: file.profile.displayUnits, sessions: sessions,
            secondPushDay: sessions[1].startedAt)
    }

    /// The rule a lifter with no settings gets, in their display unit unless another is given.
    func rule(for equipment: Equipment, unit: WeightUnit? = nil) -> ProgressionRule {
        ProgressionRule.resolved(
            override: nil, userDefault: nil, equipment: equipment, unit: unit ?? displayUnits,
            availableDumbbells: nil)
    }

    func suggest(
        _ rule: ProgressionRule, _ exerciseID: String, before date: Date = .distantFuture
    ) -> NextSessionTarget? {
        NextSessionTarget.suggest(
            rule: rule, exerciseID: exerciseID, side: nil, history: sessions, before: date)
    }

    private struct File: Decodable {
        let profile: Profile
        let workouts: [Workout]
    }

    private struct Profile: Decodable {
        let displayUnits: WeightUnit
        let timeZone: String
    }

    private struct Workout: Decodable {
        let id: String
        let startedAt: Date
        let sets: [Row]
    }

    private struct Row: Decodable {
        let exercise: String
        let weightKg: Double
        let reps: Int
        let tag: String
    }
}
