import Foundation
import Testing

@testable import OvraCore

/// Template JSON shared with the backend (docs/features/templates.md, AC1, AC2).
@Suite struct TemplateCodingTests {
    // AC1
    @Test func roundTripsWithContractKeys() throws {
        let object = TemplateSamples.templateJSON(
            [
                TemplateSamples.exerciseJSON(
                    "barbell_bench_press", at: 0,
                    [
                        "target_sets": 4, "rep_min": 5, "rep_max": 8, "rest_seconds": 0,
                        "superset_group": 1,
                    ]),
                TemplateSamples.exerciseJSON("cable_fly", at: 1, ["superset_group": 1]),
                [
                    "exercise_id": "0b6f3c1e-8a52-4d0e-9a51-1f0e2d3c4b5a", "position": 2,
                    "target_sets": 3,
                ],
            ], ["notes": "Heavy day"])
        let template = try TemplateSamples.decode(object)

        #expect(template.id == (try TemplateSamples.id()))
        #expect(template.name == "Push")
        #expect(template.notes == "Heavy day")
        #expect(
            template.exercises == [
                try TemplateSamples.exercise(
                    "barbell_bench_press", at: 0, sets: 4, reps: (5, 8), rest: 0, group: 1),
                try TemplateSamples.exercise("cable_fly", at: 1, group: 1),
                try TemplateSamples.exercise("0b6f3c1e-8a52-4d0e-9a51-1f0e2d3c4b5a", at: 2),
            ])

        let data = try JSONEncoder().encode(template)
        #expect(try JSONDecoder().decode(Template.self, from: data) == template)

        let written = try #require(try JSONSerialization.jsonObject(with: data) as? [String: Any])
        #expect(Set(written.keys) == ["id", "name", "notes", "exercises"])
        #expect(written["id"] as? String == TemplateSamples.idString)
        let exercises = try #require(written["exercises"] as? [[String: Any]])
        #expect(exercises.count == 3)
        for exercise in exercises {
            #expect(
                Set(exercise.keys) == [
                    "exercise_id", "position", "target_sets", "rep_min", "rep_max",
                    "rest_seconds", "superset_group",
                ])
        }
        #expect(exercises.first?["rest_seconds"] as? Int == 0)
        for key in ["rep_min", "rep_max", "rest_seconds", "superset_group"] {
            #expect(exercises.last?[key] is NSNull)
        }
    }

    // AC2
    @Test func rejectsUnknownAndMissingKeys() throws {
        let id = TemplateSamples.idString
        let bench = TemplateSamples.exerciseJSON("barbell_bench_press", at: 0)

        #expect(throws: TemplateValidationError.unknownKey(template: id, key: "color")) {
            try TemplateSamples.decode(TemplateSamples.templateJSON([bench], ["color": "red"]))
        }
        for key in ["name", "notes", "exercises"] {
            #expect(throws: TemplateValidationError.missingField(template: id, field: key)) {
                try TemplateSamples.decode(TemplateSamples.templateJSON([bench], [key: nil]))
            }
        }
        #expect(throws: TemplateValidationError.missingField(template: "template", field: "id")) {
            try TemplateSamples.decode(TemplateSamples.templateJSON([bench], ["id": nil]))
        }
        #expect(throws: TemplateValidationError.unknownKey(template: id, key: "weight_kg")) {
            let exercise = TemplateSamples.exerciseJSON(
                "barbell_bench_press", at: 0, ["weight_kg": 100])
            return try TemplateSamples.decode(TemplateSamples.templateJSON([exercise]))
        }
        for key in ["exercise_id", "position", "target_sets"] {
            #expect(throws: TemplateValidationError.missingField(template: id, field: key)) {
                let exercise = TemplateSamples.exerciseJSON(
                    "barbell_bench_press", at: 0, [key: nil])
                return try TemplateSamples.decode(TemplateSamples.templateJSON([exercise]))
            }
        }
        #expect(throws: DecodingError.self) {
            let exercise = TemplateSamples.exerciseJSON(
                "barbell_bench_press", at: 0, ["target_sets": "three"])
            return try TemplateSamples.decode(TemplateSamples.templateJSON([exercise]))
        }
    }
}
