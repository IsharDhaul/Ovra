import Foundation

/// Builds a user's own exercise. With `basedOn`, it starts from that library exercise's muscles,
/// equipment, pattern, load type and sidedness, and any value given here replaces the copied one
/// (decision 4: copied once, editable; later library changes don't flow through).
public enum CustomExercise {
    /// - Parameters:
    ///   - id: made on the phone; stored in lowercase.
    ///   - existingCustomNames: the user's other (not deleted) custom exercise names.
    public static func make(
        id: UUID,
        name: String,
        basedOn baseID: ExerciseID? = nil,
        primaryMuscles: [Muscle]? = nil,
        secondaryMuscles: [Muscle]? = nil,
        equipment: Equipment? = nil,
        movementPattern: MovementPattern? = nil,
        loadType: LoadType? = nil,
        isUnilateral: Bool? = nil,
        library: ExerciseLibrary,
        existingCustomNames: [String] = []
    ) throws(ExerciseValidationError) -> Exercise {
        let exerciseID = ExerciseID(uuid: id)
        let label = exerciseID.rawValue
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty {
            throw .emptyName(exercise: label)
        }
        if trimmed.count > Exercise.maxNameLength {
            throw .nameTooLong(exercise: label)
        }
        let takenNames = library.exercises.map(\.name) + existingCustomNames
        let key = Exercise.nameKey(trimmed)
        if takenNames.contains(where: { Exercise.nameKey($0) == key }) {
            throw .nameTaken(name: trimmed)
        }

        var base: Exercise?
        if let baseID {
            guard let found = library.exercise(id: baseID) else {
                throw .unknownBase(baseID.rawValue)
            }
            base = found
        }
        guard let equipment = equipment ?? base?.equipment else {
            throw .missingField(exercise: label, field: "equipment")
        }
        guard let movementPattern = movementPattern ?? base?.movementPattern else {
            throw .missingField(exercise: label, field: "movement_pattern")
        }
        // Bodyweight equipment means bodyweight load, even when the base was loaded. Other
        // equipment keeps the base's load type (a pull-up done on an assisted machine is still
        // bodyweight load).
        let defaultLoad: LoadType =
            equipment == .bodyweight ? .bodyweight : (base?.loadType ?? .external)

        let exercise = Exercise(
            id: exerciseID,
            name: trimmed,
            primaryMuscles: primaryMuscles ?? base?.primaryMuscles ?? [],
            secondaryMuscles: secondaryMuscles ?? base?.secondaryMuscles ?? [],
            equipment: equipment,
            movementPattern: movementPattern,
            loadType: loadType ?? defaultLoad,
            isUnilateral: isUnilateral ?? base?.isUnilateral ?? false,
            isCustom: true,
            basedOnExerciseID: baseID
        )
        try exercise.validate()
        return exercise
    }
}
