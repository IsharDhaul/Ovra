import Foundation
import Testing

@testable import OvraCore

/// The shipped Push, Pull and Legs templates (docs/features/templates.md, AC14–AC18).
@Suite struct StarterTemplateTests {
    // AC14
    @Test func startersArePushPullLegsWithFixedIDs() throws {
        let starters = try StarterTemplates.bundled()
        #expect(starters.map(\.name) == ["Push", "Pull", "Legs"])
        #expect(
            starters.map { $0.id.uuidString.lowercased() } == [
                "64131494-71f9-46f7-9d46-6c4c23909508",
                "2e86bfbb-d28e-4e34-8c25-f21861c3fc66",
                "e9961142-e339-40c8-a92f-de1758f89ee8",
            ])
        #expect(
            starters.map(\.notes) == [
                "Chest, shoulders and triceps.", "Back and biceps.",
                "Quads, hamstrings and calves.",
            ])
    }

    // AC15
    @Test func everyStarterExerciseIsInTheLibrary() throws {
        let library = try ExerciseLibrary.bundled()
        for starter in try StarterTemplates.bundled() {
            #expect(throws: Never.self) {
                try starter.checkExercisesExist(library: library, customExercises: [])
            }
        }
    }

    // AC16
    @Test func startersMatchTheSpecTable() throws {
        let rows = try StarterTemplates.bundled().map { starter in
            starter.exercises.map { exercise in
                let reps = "\(exercise.repMin ?? 0)-\(exercise.repMax ?? 0)"
                let group = exercise.supersetGroup.map { " superset \($0)" } ?? ""
                return "\(exercise.exerciseID) \(exercise.targetSets)x\(reps)\(group)"
            }
        }
        #expect(
            rows == [
                [
                    "barbell_bench_press 3x5-8",
                    "dumbbell_incline_bench_press 3x8-12",
                    "dumbbell_shoulder_press 3x8-12",
                    "dumbbell_lateral_raise 3x12-15 superset 1",
                    "cable_triceps_pushdown 3x10-15 superset 1",
                ],
                [
                    "pull_up 3x5-10",
                    "barbell_row 3x6-10",
                    "cable_seated_row 3x8-12",
                    "cable_face_pull 3x12-15 superset 1",
                    "dumbbell_curl 3x8-12 superset 1",
                ],
                [
                    "barbell_back_squat 3x5-8",
                    "barbell_romanian_deadlift 3x6-10",
                    "machine_leg_press 3x10-15",
                    "machine_seated_leg_curl 3x10-15 superset 1",
                    "machine_standing_calf_raise 3x10-15 superset 1",
                ],
            ])
    }

    // AC17
    @Test func startersLeaveRestToTheLifter() throws {
        for starter in try StarterTemplates.bundled() {
            #expect(starter.exercises.map(\.restSeconds) == [nil, nil, nil, 0, nil])
        }
    }

    // AC18
    @Test func copyGivesANewIDAndKeepsTheExercises() throws {
        let starter = try #require(try StarterTemplates.bundled().first)
        let newID = try TemplateSamples.id()
        let copy = starter.copy(id: newID)
        #expect(copy.id == newID)
        #expect(copy.name == starter.name)
        #expect(copy.notes == starter.notes)
        #expect(copy.exercises == starter.exercises)
        #expect(try StarterTemplates.bundled().first == starter)
    }
}
