import Foundation
import Testing

@testable import OvraCore

/// Exercise JSON shared with the backend (docs/features/exercise-library.md, AC15, AC23).
@Suite struct ExerciseCodingTests {
    // AC15
    @Test func encodesContractKeysAndRoundTrips() throws {
        let custom = Exercise(
            id: ExerciseID(
                uuid: try #require(UUID(uuidString: "0B6F3C1E-8A52-4D0E-9A51-1F0E2D3C4B5A"))),
            name: "Hammer Strength incline",
            primaryMuscles: [.chest, .frontDelts],
            secondaryMuscles: [.triceps],
            equipment: .machine,
            movementPattern: .horizontalPush,
            loadType: .external,
            isUnilateral: false,
            isCustom: true,
            basedOnExerciseID: ExerciseID("barbell_incline_bench_press")
        )
        let library = Exercise(
            id: try #require(ExerciseID("cable_fly")),
            name: "Cable fly",
            primaryMuscles: [.chest],
            secondaryMuscles: [],
            equipment: .cable,
            movementPattern: .isolation,
            loadType: .external,
            isUnilateral: false,
            isCustom: false,
            basedOnExerciseID: nil
        )

        let data = try JSONEncoder().encode(custom)
        let object = try #require(try JSONSerialization.jsonObject(with: data) as? [String: Any])
        #expect(
            Set(object.keys) == [
                "id", "name", "primary_muscles", "secondary_muscles", "equipment",
                "movement_pattern", "load_type", "is_unilateral", "is_custom",
                "based_on_exercise_id",
            ])
        #expect(object["id"] as? String == "0b6f3c1e-8a52-4d0e-9a51-1f0e2d3c4b5a")
        #expect(object["primary_muscles"] as? [String] == ["chest", "front_delts"])
        #expect(object["movement_pattern"] as? String == "horizontal_push")
        #expect(object["based_on_exercise_id"] as? String == "barbell_incline_bench_press")

        let libraryObject = try #require(
            try JSONSerialization.jsonObject(with: JSONEncoder().encode(library)) as? [String: Any])
        #expect(libraryObject["based_on_exercise_id"] is NSNull)

        for exercise in [custom, library] {
            let decoded = try JSONDecoder().decode(
                Exercise.self, from: JSONEncoder().encode(exercise))
            #expect(decoded == exercise)
        }
    }

    // AC23
    @Test(arguments: IDKindMismatch.allCases)
    func idKindMustMatchIsCustom(_ mismatch: IDKindMismatch) {
        #expect(throws: mismatch.expectedError) {
            try JSONDecoder().decode(Exercise.self, from: Data(mismatch.json.utf8))
        }
    }

    @Test func customBasedOnACustomExerciseIsRejected() {
        let otherCustom = "11111111-2222-4333-8444-555555555555"
        let json = IDKindMismatch.json(
            id: IDKindMismatch.uuid, isCustom: true, basedOn: "\"\(otherCustom)\"")
        #expect(throws: ExerciseValidationError.unknownBase(otherCustom)) {
            try JSONDecoder().decode(Exercise.self, from: Data(json.utf8))
        }
    }

    @Test func matchingIdKindDecodes() throws {
        let library = try JSONDecoder().decode(
            Exercise.self, from: Data(IDKindMismatch.json(id: "cable_fly", isCustom: false).utf8))
        #expect(!library.isCustom)
        let custom = try JSONDecoder().decode(
            Exercise.self,
            from: Data(
                IDKindMismatch.json(
                    id: "0b6f3c1e-8a52-4d0e-9a51-1f0e2d3c4b5a", isCustom: true,
                    basedOn: #""machine_pec_deck""#
                ).utf8))
        #expect(custom.basedOnExerciseID?.rawValue == "machine_pec_deck")
    }

    @Test func idAcceptsSlugsAndLowercaseUUIDsOnly() {
        #expect(ExerciseID("barbell_bench_press")?.kind == .slug)
        #expect(ExerciseID("0b6f3c1e-8a52-4d0e-9a51-1f0e2d3c4b5a")?.kind == .uuid)
        #expect(ExerciseID("0B6F3C1E-8A52-4D0E-9A51-1F0E2D3C4B5A") == nil)
        #expect(ExerciseID("Bench Press") == nil)
        #expect(ExerciseID("bench__press") == nil)
        #expect(ExerciseID("_bench") == nil)
        #expect(ExerciseID("") == nil)
    }
}

enum IDKindMismatch: String, CaseIterable, Sendable {
    case customWithSlugID
    case libraryWithUUID
    case libraryWithBasedOn

    var json: String {
        switch self {
        case .customWithSlugID: Self.json(id: "cable_fly", isCustom: true)
        case .libraryWithUUID: Self.json(id: Self.uuid, isCustom: false)
        case .libraryWithBasedOn:
            Self.json(id: "cable_fly", isCustom: false, basedOn: #""machine_pec_deck""#)
        }
    }

    var expectedError: ExerciseValidationError {
        switch self {
        case .customWithSlugID: .idKindMismatch(exercise: "cable_fly")
        case .libraryWithUUID: .idKindMismatch(exercise: Self.uuid)
        case .libraryWithBasedOn: .basedOnNotAllowed(exercise: "cable_fly")
        }
    }

    static let uuid = "0b6f3c1e-8a52-4d0e-9a51-1f0e2d3c4b5a"

    static func json(id: String, isCustom: Bool, basedOn: String = "null") -> String {
        """
        {"id": "\(id)", "name": "Cable fly", "primary_muscles": ["chest"],
         "secondary_muscles": [], "equipment": "cable", "movement_pattern": "isolation",
         "load_type": "external", "is_unilateral": false, "is_custom": \(isCustom),
         "based_on_exercise_id": \(basedOn)}
        """
    }
}
