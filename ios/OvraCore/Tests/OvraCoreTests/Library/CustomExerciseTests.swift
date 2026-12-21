import Foundation
import Testing

@testable import OvraCore

/// Custom exercises, optionally "based on" a library lift
/// (docs/features/exercise-library.md, AC16–AC21).
@Suite struct CustomExerciseTests {
    let library: ExerciseLibrary
    let uuid = UUID(uuidString: "0B6F3C1E-8A52-4D0E-9A51-1F0E2D3C4B5A")!

    init() throws {
        library = try ExerciseLibrary.bundled()
    }

    // AC16
    @Test func customExerciseHasLowercaseUUIDAndIsCustom() throws {
        let exercise = try CustomExercise.make(
            id: uuid, name: "Landmine press", primaryMuscles: [.frontDelts, .chest],
            equipment: .barbell, movementPattern: .verticalPush, library: library)
        #expect(exercise.id.rawValue == "0b6f3c1e-8a52-4d0e-9a51-1f0e2d3c4b5a")
        #expect(exercise.id.kind == .uuid)
        #expect(exercise.isCustom)
        #expect(exercise.basedOnExerciseID == nil)
        #expect(exercise.name == "Landmine press")
        #expect(exercise.secondaryMuscles == [])
        #expect(exercise.loadType == .external)
        #expect(!exercise.isUnilateral)
    }

    // AC17
    @Test func basedOnCopiesBaseAttributesButKeepsOwnId() throws {
        let benchID = try #require(ExerciseID("barbell_bench_press"))
        let bench = try #require(library.exercise(id: benchID))
        let exercise = try CustomExercise.make(
            id: uuid, name: "Paused bench", basedOn: benchID, library: library)
        #expect(exercise.id != benchID)
        #expect(exercise.id.rawValue == "0b6f3c1e-8a52-4d0e-9a51-1f0e2d3c4b5a")
        #expect(exercise.basedOnExerciseID == benchID)
        #expect(exercise.isCustom)
        #expect(exercise.primaryMuscles == bench.primaryMuscles)
        #expect(exercise.secondaryMuscles == bench.secondaryMuscles)
        #expect(exercise.equipment == bench.equipment)
        #expect(exercise.movementPattern == bench.movementPattern)
        #expect(exercise.loadType == bench.loadType)
        #expect(exercise.isUnilateral == bench.isUnilateral)
    }

    // AC18
    @Test func explicitAttributesOverrideTheBase() throws {
        let exercise = try CustomExercise.make(
            id: uuid, name: "Hammer Strength incline",
            basedOn: try #require(ExerciseID("barbell_incline_bench_press")),
            primaryMuscles: [.chest], secondaryMuscles: [.frontDelts, .triceps],
            equipment: .machine, isUnilateral: true, library: library)
        #expect(exercise.primaryMuscles == [.chest])
        #expect(exercise.secondaryMuscles == [.frontDelts, .triceps])
        #expect(exercise.equipment == .machine)
        #expect(exercise.isUnilateral)
        #expect(exercise.movementPattern == .horizontalPush)
    }

    // AC19
    @Test func basedOnMustBeALibraryExercise() throws {
        let unknown = try #require(ExerciseID("barbell_moon_press"))
        #expect(throws: ExerciseValidationError.unknownBase("barbell_moon_press")) {
            try CustomExercise.make(
                id: uuid, name: "Moon press", basedOn: unknown, library: library)
        }
        let customBase = ExerciseID(uuid: UUID())
        #expect(throws: ExerciseValidationError.unknownBase(customBase.rawValue)) {
            try CustomExercise.make(
                id: uuid, name: "Variation of a variation", basedOn: customBase, library: library)
        }
    }

    // AC20
    @Test(arguments: InvalidCustomName.allCases)
    func invalidCustomNameIsRejected(_ invalid: InvalidCustomName) {
        #expect(throws: invalid.expectedError) {
            try CustomExercise.make(
                id: uuid, name: invalid.name, primaryMuscles: [.chest], equipment: .cable,
                movementPattern: .isolation, library: library,
                existingCustomNames: ["Landmine press"])
        }
    }

    @Test func nameIsTrimmedAndSixtyCharactersIsAllowed() throws {
        let trimmed = try CustomExercise.make(
            id: uuid, name: "  Landmine row \n", primaryMuscles: [.upperBack], equipment: .barbell,
            movementPattern: .horizontalPull, library: library)
        #expect(trimmed.name == "Landmine row")

        let sixty = String(repeating: "é", count: 60)
        let long = try CustomExercise.make(
            id: uuid, name: sixty, primaryMuscles: [.chest], equipment: .cable,
            movementPattern: .isolation, library: library)
        #expect(long.name.count == 60)
    }

    // AC21
    @Test func customWithoutBaseNeedsPrimaryMuscle() {
        let id = ExerciseID(uuid: uuid).rawValue
        #expect(throws: ExerciseValidationError.noPrimaryMuscle(exercise: id)) {
            try CustomExercise.make(
                id: uuid, name: "Mystery lift", equipment: .cable, movementPattern: .isolation,
                library: library)
        }
        #expect(throws: ExerciseValidationError.muscleInBothLists(exercise: id, muscle: .chest)) {
            try CustomExercise.make(
                id: uuid, name: "Mystery lift", primaryMuscles: [.chest],
                secondaryMuscles: [.chest], equipment: .cable, movementPattern: .isolation,
                library: library)
        }
        #expect(throws: ExerciseValidationError.repeatedMuscle(exercise: id, muscle: .triceps)) {
            try CustomExercise.make(
                id: uuid, name: "Mystery lift", primaryMuscles: [.chest],
                secondaryMuscles: [.triceps, .triceps], equipment: .cable,
                movementPattern: .isolation, library: library)
        }
        #expect(throws: ExerciseValidationError.missingField(exercise: id, field: "equipment")) {
            try CustomExercise.make(
                id: uuid, name: "Mystery lift", primaryMuscles: [.chest],
                movementPattern: .isolation, library: library)
        }
    }

    @Test func bodyweightEquipmentOverrideOnABaseDefaultsToBodyweightLoad() throws {
        let exercise = try CustomExercise.make(
            id: uuid, name: "Deficit push-up",
            basedOn: try #require(ExerciseID("barbell_bench_press")), equipment: .bodyweight,
            library: library)
        #expect(exercise.equipment == .bodyweight)
        #expect(exercise.loadType == .bodyweight)
    }

    @Test func bodyweightEquipmentDefaultsToBodyweightLoad() throws {
        let exercise = try CustomExercise.make(
            id: uuid, name: "Ring dip", primaryMuscles: [.chest, .triceps],
            equipment: .bodyweight, movementPattern: .verticalPush, library: library)
        #expect(exercise.loadType == .bodyweight)
    }
}

enum InvalidCustomName: String, CaseIterable, Sendable {
    case empty
    case whitespaceOnly
    case sixtyOneCharacters
    case sameAsLibraryName
    case sameAsLibraryNameIgnoringCaseAndAccents
    case sameAsExistingCustomName

    var name: String {
        switch self {
        case .empty: ""
        case .whitespaceOnly: "   \n"
        case .sixtyOneCharacters: String(repeating: "a", count: 61)
        case .sameAsLibraryName: "Cable fly"
        case .sameAsLibraryNameIgnoringCaseAndAccents: "  CÁBLE FLY "
        case .sameAsExistingCustomName: "landmine PRESS"
        }
    }

    var expectedError: ExerciseValidationError {
        let id = "0b6f3c1e-8a52-4d0e-9a51-1f0e2d3c4b5a"
        return switch self {
        case .empty, .whitespaceOnly: .emptyName(exercise: id)
        case .sixtyOneCharacters: .nameTooLong(exercise: id)
        case .sameAsLibraryName: .nameTaken(name: "Cable fly")
        case .sameAsLibraryNameIgnoringCaseAndAccents: .nameTaken(name: "CÁBLE FLY")
        case .sameAsExistingCustomName: .nameTaken(name: "landmine PRESS")
        }
    }
}
