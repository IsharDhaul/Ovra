import Foundation
import Testing

@testable import OvraCore

/// What makes a template well formed (docs/features/templates.md, AC3–AC13).
@Suite struct TemplateValidationTests {
    private let id = TemplateSamples.idString

    /// A one-exercise template whose bench press is built by the caller.
    private func bench(
        sets: Int = 3, reps: (Int?, Int?) = (nil, nil), rest: Int? = nil
    ) throws -> Template {
        try TemplateSamples.template([
            TemplateSamples.exercise(
                "barbell_bench_press", at: 0, sets: sets, reps: reps, rest: rest)
        ])
    }

    /// A template of real exercises with these superset groups, in order.
    private func grouped(_ groups: [Int?]) throws -> Template {
        let slugs = [
            "barbell_bench_press", "cable_fly", "dumbbell_lateral_raise",
            "cable_triceps_pushdown", "dumbbell_curl",
        ]
        return try TemplateSamples.template(
            zip(slugs, groups).enumerated().map { index, pair in
                try TemplateSamples.exercise(pair.0, at: index, group: pair.1)
            })
    }

    // AC3
    @Test func positionsRunFromZeroWithoutGaps() throws {
        let slugs = ["barbell_bench_press", "cable_fly", "dumbbell_curl"]
        func json(_ positions: [Int]) -> [String: Any] {
            TemplateSamples.templateJSON(
                zip(slugs, positions).map { TemplateSamples.exerciseJSON($0, at: $1) })
        }
        let sorted = try TemplateSamples.decode(json([2, 0, 1]))
        #expect(
            sorted.exercises.map(\.exerciseID.rawValue) == [
                "cable_fly", "dumbbell_curl", "barbell_bench_press",
            ])
        #expect(sorted.exercises.map(\.position) == [0, 1, 2])

        for positions in [[0, 1, 1], [0, 1, 3], [1, 2, 3], [-1, 0, 1]] {
            #expect(throws: TemplateValidationError.invalidPositions(template: id)) {
                try TemplateSamples.decode(json(positions))
            }
            #expect(throws: TemplateValidationError.invalidPositions(template: id)) {
                try TemplateSamples.template(
                    zip(slugs, positions).map { try TemplateSamples.exercise($0, at: $1) })
            }
        }
    }

    // AC4
    @Test func nameIsTrimmedNonEmptyAndAtMost60() throws {
        let exercises = [try TemplateSamples.exercise("barbell_bench_press", at: 0)]
        for name in ["", "  \n"] {
            #expect(throws: TemplateValidationError.emptyName(template: id)) {
                try TemplateSamples.template(name: name, exercises)
            }
        }
        let longest = String(repeating: "a", count: 60)
        #expect(throws: TemplateValidationError.nameTooLong(template: id)) {
            try TemplateSamples.template(name: longest + "a", exercises)
        }
        #expect(try TemplateSamples.template(name: " \(longest) ", exercises).name == longest)
        let decoded = try TemplateSamples.decode(
            TemplateSamples.templateJSON(
                [TemplateSamples.exerciseJSON("barbell_bench_press", at: 0)],
                ["name": " Push day "]))
        #expect(decoded.name == "Push day")
    }

    // AC5
    @Test func templateNeedsAnExercise() {
        #expect(throws: TemplateValidationError.noExercises(template: id)) {
            try TemplateSamples.template([])
        }
        #expect(throws: TemplateValidationError.noExercises(template: id)) {
            try TemplateSamples.decode(TemplateSamples.templateJSON([]))
        }
    }

    // AC6
    @Test func targetSetsAreOneToTen() throws {
        let slug = try TemplateSamples.exerciseID("barbell_bench_press")
        for sets in [0, 11] {
            #expect(
                throws: TemplateValidationError.invalidTargetSets(template: id, exercise: slug)
            ) { try bench(sets: sets) }
        }
        for sets in [1, 10] {
            #expect(try bench(sets: sets).exercises.first?.targetSets == sets)
        }
    }

    // AC7
    @Test func repRangeIsBothOrNeitherAndOrdered() throws {
        let slug = try TemplateSamples.exerciseID("barbell_bench_press")
        let bad: [(Int?, Int?)] = [(5, nil), (nil, 8), (9, 8), (0, 8), (5, 31)]
        for reps in bad {
            #expect(throws: TemplateValidationError.invalidRepRange(template: id, exercise: slug)) {
                try bench(reps: reps)
            }
        }
        let good: [(Int?, Int?)] = [(nil, nil), (8, 8), (1, 30)]
        for reps in good {
            let exercise = try #require(try bench(reps: reps).exercises.first)
            #expect(exercise.repMin == reps.0)
            #expect(exercise.repMax == reps.1)
        }
    }

    // AC8
    @Test func restOverrideIsZeroToTenMinutes() throws {
        let slug = try TemplateSamples.exerciseID("barbell_bench_press")
        for rest in [-1, 601] {
            #expect(throws: TemplateValidationError.invalidRest(template: id, exercise: slug)) {
                try bench(rest: rest)
            }
        }
        for rest in [nil, 0, 600] {
            #expect(try #require(try bench(rest: rest).exercises.first).restSeconds == rest)
        }
    }

    // AC9
    @Test func supersetsAreAdjacentGroupsOfTwoOrMore() throws {
        let bad: [(groups: [Int?], group: Int)] = [
            ([0, 0], 0), ([-1, -1], -1), ([1, nil], 1), ([1, nil, 1], 1), ([1, 1, 2, 1], 1),
        ]
        for (groups, group) in bad {
            #expect(throws: TemplateValidationError.invalidSuperset(template: id, group: group)) {
                try grouped(groups)
            }
        }
        #expect(try grouped([1, 1, 2, 2, 2]).exercises.map(\.supersetGroup) == [1, 1, 2, 2, 2])
    }

    // AC10
    @Test func exerciseCannotAppearTwice() throws {
        let fly = try TemplateSamples.exerciseID("cable_fly")
        #expect(throws: TemplateValidationError.repeatedExercise(template: id, exercise: fly)) {
            try TemplateSamples.template([
                TemplateSamples.exercise("cable_fly", at: 0),
                TemplateSamples.exercise("barbell_bench_press", at: 1),
                TemplateSamples.exercise("cable_fly", at: 2),
            ])
        }
    }

    // AC11
    @Test func exerciseIDIsSlugOrUUID() throws {
        for value in ["Bench Press", "0B6F3C1E-8A52-4D0E-9A51-1F0E2D3C4B5A", ""] {
            #expect(throws: TemplateValidationError.invalidExerciseID(template: id, value: value)) {
                try TemplateSamples.decode(
                    TemplateSamples.templateJSON([TemplateSamples.exerciseJSON(value, at: 0)]))
            }
        }
        for value in ["cable_fly", "0b6f3c1e-8a52-4d0e-9a51-1f0e2d3c4b5a"] {
            let template = try TemplateSamples.decode(
                TemplateSamples.templateJSON([TemplateSamples.exerciseJSON(value, at: 0)]))
            #expect(template.exercises.first?.exerciseID.rawValue == value)
        }
    }

    // AC12
    @Test func templateIDIsLowercaseUUID() throws {
        let exercises = [TemplateSamples.exerciseJSON("cable_fly", at: 0)]
        for value in ["push", id.uppercased()] {
            #expect(throws: TemplateValidationError.invalidID(value)) {
                try TemplateSamples.decode(TemplateSamples.templateJSON(exercises, ["id": value]))
            }
        }
        #expect(
            try TemplateSamples.decode(TemplateSamples.templateJSON(exercises)).id
                == TemplateSamples.id())
    }

    // AC13
    @Test func unknownExercisesAreAllListed() throws {
        let library = try ExerciseLibrary.bundled()
        let customID = try #require(UUID(uuidString: "0B6F3C1E-8A52-4D0E-9A51-1F0E2D3C4B5A"))
        let custom = try CustomExercise.make(
            id: customID, name: "My fly", basedOn: TemplateSamples.exerciseID("cable_fly"),
            library: library)
        let known = ["barbell_bench_press", custom.id.rawValue]
        let missing = ["moon_press", "11111111-2222-4333-8444-555555555555"]
        func template(_ slugs: [String]) throws -> Template {
            try TemplateSamples.template(
                slugs.enumerated().map { try TemplateSamples.exercise($1, at: $0) })
        }

        let missingIDs = try missing.map(TemplateSamples.exerciseID)
        let broken = try template([known[0], missing[0], known[1], missing[1]])
        #expect(throws: TemplateValidationError.unknownExercises(missingIDs)) {
            try broken.checkExercisesExist(library: library, customExercises: [custom])
        }
        let fixed = try template(known)
        #expect(throws: Never.self) {
            try fixed.checkExercisesExist(library: library, customExercises: [custom])
        }
    }
}
