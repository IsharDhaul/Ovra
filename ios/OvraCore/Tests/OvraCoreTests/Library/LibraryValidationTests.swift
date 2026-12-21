import Foundation
import Testing

@testable import OvraCore

/// A broken library file fails loudly (docs/features/exercise-library.md, AC11–AC13).
@Suite struct LibraryValidationTests {
    // AC11
    @Test func unknownEnumValueIsRejectedNamingTheExercise() {
        var entry = LibraryJSON.validEntry(id: "cable_fly", name: "Cable fly")
        entry["primary_muscles"] = ["pecs"]
        #expect(
            throws: ExerciseValidationError.invalidValue(
                exercise: "cable_fly", field: "primary_muscles", value: "pecs")
        ) {
            try LibraryJSON.load([entry])
        }
    }

    // AC12
    @Test func unknownKeyIsRejected() {
        var entry = LibraryJSON.validEntry(id: "cable_fly", name: "Cable fly")
        entry["primary_muscle"] = ["chest"]
        #expect(
            throws: ExerciseValidationError.unknownKey(exercise: "cable_fly", key: "primary_muscle")
        ) {
            try LibraryJSON.load([entry])
        }
    }

    // AC13
    @Test(arguments: InvalidLibraryCase.allCases)
    func invalidEntryIsRejected(_ invalid: InvalidLibraryCase) {
        #expect(throws: invalid.expectedError) {
            try LibraryJSON.load(invalid.entries)
        }
    }

    @Test func validEntriesLoadSortedById() throws {
        let library = try LibraryJSON.load([
            LibraryJSON.validEntry(id: "machine_row", name: "Machine row"),
            LibraryJSON.validEntry(id: "cable_fly", name: "Cable fly"),
        ])
        #expect(library.exercises.map(\.id.rawValue) == ["cable_fly", "machine_row"])
    }

    @Test func notAnArrayIsRejected() {
        #expect(throws: ExerciseValidationError.self) {
            try ExerciseLibrary(data: Data(#"{"id": "cable_fly"}"#.utf8))
        }
    }
}

enum InvalidLibraryCase: String, CaseIterable, Sendable, CustomTestStringConvertible {
    case duplicateID
    case duplicateNameIgnoringCaseAndAccents
    case idIsNotASlug
    case idIsAUUID
    case emptyPrimaryMuscles
    case repeatedMuscle
    case muscleInBothLists
    case bodyweightEquipmentWithExternalLoad
    case missingField
    case wrongType

    var testDescription: String { rawValue }

    var entries: [[String: Any]] {
        let base = LibraryJSON.validEntry(id: "cable_fly", name: "Cable fly")
        var entry = base
        switch self {
        case .duplicateID:
            return [base, LibraryJSON.validEntry(id: "cable_fly", name: "Cable fly two")]
        case .duplicateNameIgnoringCaseAndAccents:
            return [base, LibraryJSON.validEntry(id: "cable_fly_two", name: "CÁBLE FLY")]
        case .idIsNotASlug:
            entry["id"] = "Cable-Fly"
        case .idIsAUUID:
            entry["id"] = "0b6f3c1e-8a52-4d0e-9a51-1f0e2d3c4b5a"
        case .emptyPrimaryMuscles:
            entry["primary_muscles"] = [String]()
        case .repeatedMuscle:
            entry["secondary_muscles"] = ["front_delts", "front_delts"]
        case .muscleInBothLists:
            entry["secondary_muscles"] = ["chest"]
        case .bodyweightEquipmentWithExternalLoad:
            entry["equipment"] = "bodyweight"
            entry["load_type"] = "external"
        case .missingField:
            entry.removeValue(forKey: "equipment")
        case .wrongType:
            entry["is_unilateral"] = "no"
        }
        return [entry]
    }

    var expectedError: ExerciseValidationError {
        switch self {
        case .duplicateID: .duplicateID("cable_fly")
        case .duplicateNameIgnoringCaseAndAccents:
            .duplicateName(exercise: "cable_fly_two", name: "CÁBLE FLY")
        case .idIsNotASlug: .invalidID("Cable-Fly")
        case .idIsAUUID: .invalidID("0b6f3c1e-8a52-4d0e-9a51-1f0e2d3c4b5a")
        case .emptyPrimaryMuscles: .noPrimaryMuscle(exercise: "cable_fly")
        case .repeatedMuscle: .repeatedMuscle(exercise: "cable_fly", muscle: .frontDelts)
        case .muscleInBothLists: .muscleInBothLists(exercise: "cable_fly", muscle: .chest)
        case .bodyweightEquipmentWithExternalLoad:
            .bodyweightEquipmentNeedsBodyweightLoad(exercise: "cable_fly")
        case .missingField: .missingField(exercise: "cable_fly", field: "equipment")
        case .wrongType: .invalidValue(exercise: "cable_fly", field: "is_unilateral", value: "no")
        }
    }
}

/// Builds library JSON in memory for validation tests. Fixtures are people; this is file format.
enum LibraryJSON {
    static func validEntry(id: String, name: String) -> [String: Any] {
        [
            "id": id,
            "name": name,
            "primary_muscles": ["chest"],
            "secondary_muscles": ["front_delts"],
            "equipment": "cable",
            "movement_pattern": "isolation",
            "load_type": "external",
            "is_unilateral": false,
        ]
    }

    static func load(_ entries: [[String: Any]]) throws -> ExerciseLibrary {
        try ExerciseLibrary(data: JSONSerialization.data(withJSONObject: entries))
    }
}
