import Foundation
import Testing

@testable import OvraCore

/// Small builders shared by the template suites.
enum TemplateSamples {
    static let idString = "7c9e6679-7425-40de-944b-e07fc1f90ae7"

    static func id() throws -> UUID { try #require(UUID(uuidString: idString)) }

    static func exerciseID(_ raw: String) throws -> ExerciseID { try #require(ExerciseID(raw)) }

    /// A template exercise with 3 sets and no overrides unless given.
    static func exercise(
        _ raw: String, at position: Int, sets: Int = 3, reps: (Int?, Int?) = (nil, nil),
        rest: Int? = nil, group: Int? = nil
    ) throws -> TemplateExercise {
        TemplateExercise(
            exerciseID: try exerciseID(raw), position: position, targetSets: sets,
            repMin: reps.0, repMax: reps.1, restSeconds: rest, supersetGroup: group)
    }

    static func template(
        name: String = "Push", _ exercises: [TemplateExercise]
    ) throws -> Template {
        try Template(id: id(), name: name, notes: "", exercises: exercises)
    }

    /// Contract JSON for one template exercise; `extra` replaces or adds keys, nil removes one.
    static func exerciseJSON(
        _ raw: String, at position: Int, _ extra: [String: Any?] = [:]
    ) -> [String: Any] {
        let base: [String: Any] = [
            "exercise_id": raw, "position": position, "target_sets": 3, "rep_min": NSNull(),
            "rep_max": NSNull(), "rest_seconds": NSNull(), "superset_group": NSNull(),
        ]
        return merged(base, extra)
    }

    static func templateJSON(
        _ exercises: [[String: Any]], _ extra: [String: Any?] = [:]
    ) -> [String: Any] {
        merged(["id": idString, "name": "Push", "notes": "", "exercises": exercises], extra)
    }

    static func decode(_ object: [String: Any]) throws -> Template {
        try JSONDecoder().decode(
            Template.self, from: JSONSerialization.data(withJSONObject: object))
    }

    private static func merged(_ base: [String: Any], _ extra: [String: Any?]) -> [String: Any] {
        var result = base
        for (key, value) in extra {
            if let value {
                result[key] = value
            } else {
                result.removeValue(forKey: key)
            }
        }
        return result
    }
}
