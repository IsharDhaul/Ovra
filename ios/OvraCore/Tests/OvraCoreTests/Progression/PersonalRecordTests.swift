import Foundation
import Testing

@testable import OvraCore

/// PR detection after a session (docs/features/prs-and-e1rm.md, AC5–AC16).
@Suite struct PersonalRecordTests {
    @Test func demoLifterSecondPushDaySetsE1RMAndRepPRs() throws {
        let (first, second) = try demoLifterPushDays()

        let epley = PersonalRecords.detect(
            in: second, history: [first], weighIns: [], formula: .epley)
        #expect(epley.count == 2)
        let e1rm = try #require(epley.first { $0.kind == .estimatedOneRepMax })
        #expect(e1rm.exerciseID == "barbell_bench_press")
        #expect(approx(e1rm.value?.kilograms, 132.678))
        #expect(approx(e1rm.previousBest, 129.276))
        let reps = try #require(epley.first { $0.kind == .reps })
        #expect(reps.set.reps == 9)
        #expect(reps.set.weight.kilograms == 102.06)
        #expect(reps.previousBest == 8)
        #expect(!epley.contains { $0.kind == .heaviestWeight })

        let brzycki = PersonalRecords.detect(
            in: second, history: [first], weighIns: [], formula: .brzycki)
        let brzyckiE1RM = try #require(brzycki.first { $0.kind == .estimatedOneRepMax })
        #expect(approx(brzyckiE1RM.value?.kilograms, 131.22))
        #expect(approx(brzyckiE1RM.previousBest, 102.06 * 36 / 29))
    }

    @Test func firstSessionIsABaselineNotAPR() throws {
        let (first, _) = try demoLifterPushDays()
        #expect(
            PersonalRecords.detect(in: first, history: [], weighIns: [], formula: .epley).isEmpty)
    }

    @Test func heavierLoadIsAHeaviestWeightPR() throws {
        let history = try session("2026-11-01T18:00:00-05:00", [lift(100, 5)])
        let today = try session("2026-11-03T18:00:00-05:00", [lift(102.5, 3)])
        let records = PersonalRecords.detect(
            in: today, history: [history], weighIns: [], formula: .epley)
        #expect(records.count == 1)
        let heaviest = try #require(records.first { $0.kind == .heaviestWeight })
        #expect(heaviest.value?.kilograms == 102.5)
        #expect(heaviest.previousBest == 100)
    }

    @Test func moreRepsAtThisLoadOrHeavierIsARepPR() throws {
        let history = try session("2026-11-01T18:00:00-05:00", [lift(100, 8), lift(105, 5)])

        let sameLoad = try session("2026-11-03T18:00:00-05:00", [lift(100, 9)])
        let sameLoadRecords = PersonalRecords.detect(
            in: sameLoad, history: [history], weighIns: [], formula: .epley)
        #expect(sameLoadRecords.first { $0.kind == .reps }?.previousBest == 8)

        let between = try session("2026-11-03T18:00:00-05:00", [lift(102.5, 6)])
        let betweenRecords = PersonalRecords.detect(
            in: between, history: [history], weighIns: [], formula: .epley)
        #expect(betweenRecords.first { $0.kind == .reps }?.previousBest == 5)

        let equal = try session("2026-11-03T18:00:00-05:00", [lift(100, 8)])
        let equalRecords = PersonalRecords.detect(
            in: equal, history: [history], weighIns: [], formula: .epley)
        #expect(!equalRecords.contains { $0.kind == .reps })
    }

    @Test func equallingABestIsNotAPR() throws {
        let history = try session("2026-11-01T18:00:00-05:00", [lift(100, 5)])
        let today = try session("2026-11-03T18:00:00-05:00", [lift(100, 5)])
        #expect(
            PersonalRecords.detect(in: today, history: [history], weighIns: [], formula: .epley)
                .isEmpty)
    }

    @Test func warmUpsAndHighRepSetsNeverCount() throws {
        let history = try session(
            "2026-11-01T18:00:00-05:00", [lift(120, 3, kind: .warmup), lift(100, 5)])
        let today = try session(
            "2026-11-03T18:00:00-05:00", [lift(130, 1, kind: .warmup), lift(100, 12), lift(110, 2)])
        let records = PersonalRecords.detect(
            in: today, history: [history], weighIns: [], formula: .epley)
        let heaviest = try #require(records.first { $0.kind == .heaviestWeight })
        #expect(heaviest.value?.kilograms == 110)
        #expect(heaviest.previousBest == 100)
        #expect(!records.contains { $0.set.kind == .warmup || $0.set.reps == 12 })
    }

    @Test func onePRPerKindPerExercisePerSession() throws {
        let history = try session("2026-11-01T18:00:00-05:00", [lift(100, 5)])
        let today = try session("2026-11-03T18:00:00-05:00", [lift(105, 5), lift(107.5, 3)])
        let records = PersonalRecords.detect(
            in: today, history: [history], weighIns: [], formula: .epley)
        #expect(records.count == 2)
        #expect(records.first { $0.kind == .heaviestWeight }?.value?.kilograms == 107.5)
        let e1rm = try #require(records.first { $0.kind == .estimatedOneRepMax })
        #expect(e1rm.set.weight.kilograms == 105)
        #expect(approx(e1rm.value?.kilograms, 122.5))
    }

    @Test func sidesAreTrackedSeparately() throws {
        let history = try session(
            "2026-11-01T18:00:00-05:00",
            [
                lift(20, 10, exercise: "dumbbell_row", side: .left),
                lift(20, 10, exercise: "dumbbell_row", side: .right),
            ])
        let today = try session(
            "2026-11-03T18:00:00-05:00",
            [
                lift(22.5, 8, exercise: "dumbbell_row", side: .left),
                lift(20, 10, exercise: "dumbbell_row", side: .right),
            ])
        let records = PersonalRecords.detect(
            in: today, history: [history], weighIns: [], formula: .epley)
        #expect(!records.isEmpty)
        #expect(records.allSatisfy { $0.side == .left })
    }

    @Test func bodyweightLoadIsWeighInPlusAddedWeight() throws {
        let weighIns = [try weighIn(2026, 10, 30, kilograms: 80)]
        let history = try session("2026-11-01T18:00:00-05:00", [pullUp(-20, 8)])
        let today = try session("2026-11-03T18:00:00-05:00", [pullUp(0, 8)])
        let records = PersonalRecords.detect(
            in: today, history: [history], weighIns: weighIns, formula: .epley)
        let heaviest = try #require(records.first { $0.kind == .heaviestWeight })
        #expect(heaviest.value?.kilograms == 80)
        #expect(heaviest.previousBest == 60)
        let e1rm = try #require(records.first { $0.kind == .estimatedOneRepMax })
        #expect(approx(e1rm.value?.kilograms, 80 * (1 + 8.0 / 30)))
        #expect(approx(e1rm.previousBest, 60 * (1 + 8.0 / 30)))
    }

    @Test func weighInIsTheLatestOnOrBeforeTheSessionsLocalDay() throws {
        let weighIns = [
            try weighIn(2026, 11, 11, kilograms: 80),
            try weighIn(2026, 11, 12, kilograms: 79),
            try weighIn(2026, 11, 13, kilograms: 78),
        ]
        let set = try pullUp(0, 5)
        let afterMidnight = try session("2026-11-12T00:30:00-05:00", [set])
        let beforeMidnight = try session("2026-11-11T23:30:00-05:00", [set])
        #expect(set.effectiveLoad(on: afterMidnight, weighIns: weighIns)?.kilograms == 79)
        #expect(set.effectiveLoad(on: beforeMidnight, weighIns: weighIns)?.kilograms == 80)
        let tooEarly = try session("2026-11-10T18:00:00-05:00", [set])
        #expect(set.effectiveLoad(on: tooEarly, weighIns: weighIns) == nil)
        // Read in the session's own time zone, not the Mac's: 04:30 UTC on 11-12 is 17:30 in Auckland.
        let auckland = try session("2026-11-11T23:30:00-05:00", [set], timeZone: "Pacific/Auckland")
        #expect(set.effectiveLoad(on: auckland, weighIns: weighIns)?.kilograms == 79)
        // Two weigh-ins on one day: the lighter counts, whatever order they come in.
        let sameDay = [
            try weighIn(2026, 11, 12, kilograms: 79.5), try weighIn(2026, 11, 12, kilograms: 79),
        ]
        #expect(set.effectiveLoad(on: afterMidnight, weighIns: sameDay)?.kilograms == 79)
        #expect(set.effectiveLoad(on: afterMidnight, weighIns: sameDay.reversed())?.kilograms == 79)
    }

    @Test func noWeighInMeansRepPRsOnly() throws {
        let history = try session("2026-11-01T18:00:00-05:00", [pullUp(0, 8)])
        let today = try session("2026-11-03T18:00:00-05:00", [pullUp(0, 10)])
        #expect(try pullUp(0, 10).effectiveLoad(on: today, weighIns: []) == nil)
        let records = PersonalRecords.detect(
            in: today, history: [history], weighIns: [], formula: .epley)
        #expect(records.count == 1)
        #expect(records.first?.kind == .reps)
        #expect(records.first?.previousBest == 8)
    }

    @Test func onlyEarlierSessionsCountInAnyOrder() throws {
        let first = try session("2026-11-01T18:00:00-05:00", [lift(100, 5)])
        let second = try session("2026-11-03T18:00:00-05:00", [lift(102.5, 5)])
        let today = try session("2026-11-05T18:00:00-05:00", [lift(105, 5)])
        let later = try session("2026-11-07T18:00:00-05:00", [lift(110, 5)])
        let ordered = PersonalRecords.detect(
            in: today, history: [first, second], weighIns: [], formula: .epley)
        let shuffled = PersonalRecords.detect(
            in: today, history: [later, second, first], weighIns: [], formula: .epley)
        #expect(ordered == shuffled)
        #expect(ordered.first { $0.kind == .heaviestWeight }?.previousBest == 102.5)
    }
}

// MARK: - Helpers

private func approx(_ value: Double?, _ expected: Double) -> Bool {
    guard let value else { return false }
    return abs(value - expected) < 1e-9
}

private func lift(
    _ kilograms: Double, _ reps: Int, kind: SetKind = .working,
    exercise: String = "barbell_bench_press", side: Side? = nil
) throws -> StrengthSet {
    StrengthSet(
        exerciseID: exercise, side: side, kind: kind, loadType: .external,
        weight: try #require(Weight(kilograms: kilograms)), reps: reps)
}

private func pullUp(_ addedKilograms: Double, _ reps: Int) throws -> StrengthSet {
    StrengthSet(
        exerciseID: "pull_up", side: nil, kind: .working, loadType: .bodyweight,
        weight: try #require(Weight(kilograms: addedKilograms)), reps: reps)
}

private func session(
    _ startedAt: String, _ sets: [StrengthSet], timeZone: String = "America/New_York"
) throws -> StrengthSession {
    StrengthSession(
        id: startedAt, startedAt: try #require(ISO8601DateFormatter().date(from: startedAt)),
        timeZone: try #require(TimeZone(identifier: timeZone)), sets: sets)
}

private func weighIn(_ year: Int, _ month: Int, _ day: Int, kilograms: Double) throws -> WeighIn {
    WeighIn(
        day: DateComponents(year: year, month: month, day: day),
        weight: try #require(Weight(kilograms: kilograms)))
}

/// The demo lifter's two Push days from fixtures/demo_lifter.json, as sessions.
private func demoLifterPushDays() throws -> (StrengthSession, StrengthSession) {
    let lifter = try JSONDecoder().decode(DemoLifter.self, from: Fixtures.data("demo_lifter"))
    let timeZone = try #require(TimeZone(identifier: lifter.profile.timeZone))
    let sessions = try lifter.workouts.map { workout in
        StrengthSession(
            id: workout.id,
            startedAt: try #require(ISO8601DateFormatter().date(from: workout.startedAt)),
            timeZone: timeZone,
            sets: try workout.sets.map { row in
                StrengthSet(
                    exerciseID: row.exercise, side: nil,
                    kind: try #require(SetKind(rawValue: row.tag)),
                    loadType: .external, weight: try #require(Weight(kilograms: row.weightKg)),
                    reps: row.reps)
            })
    }
    try #require(sessions.count == 2)
    return (sessions[0], sessions[1])
}

private struct DemoLifter: Decodable {
    struct Profile: Decodable {
        let timeZone: String
        enum CodingKeys: String, CodingKey { case timeZone = "time_zone" }
    }

    struct Workout: Decodable {
        let id: String
        let startedAt: String
        let sets: [Row]
        enum CodingKeys: String, CodingKey {
            case id, sets
            case startedAt = "started_at"
        }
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

    let profile: Profile
    let workouts: [Workout]
}
