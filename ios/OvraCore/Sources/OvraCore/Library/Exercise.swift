import Foundation

/// An exercise as the contract describes it (docs/contracts/training-model.md, version 0.2.0):
/// descriptive fields only. A user's rest times and progression rule live in `ExerciseSettings`.
public struct Exercise: Identifiable, Hashable, Sendable {
    public static let maxNameLength = 60

    public let id: ExerciseID
    public var name: String
    public var primaryMuscles: [Muscle]
    public var secondaryMuscles: [Muscle]
    public var equipment: Equipment
    public var movementPattern: MovementPattern
    public var loadType: LoadType
    /// One arm or leg at a time, all reps on one side then the other; each side is its own set.
    public var isUnilateral: Bool
    public var isCustom: Bool
    /// Custom only: the library exercise this one counts as. History stays separate.
    public var basedOnExerciseID: ExerciseID?

    public init(
        id: ExerciseID,
        name: String,
        primaryMuscles: [Muscle],
        secondaryMuscles: [Muscle],
        equipment: Equipment,
        movementPattern: MovementPattern,
        loadType: LoadType,
        isUnilateral: Bool,
        isCustom: Bool,
        basedOnExerciseID: ExerciseID?
    ) {
        self.id = id
        self.name = name
        self.primaryMuscles = primaryMuscles
        self.secondaryMuscles = secondaryMuscles
        self.equipment = equipment
        self.movementPattern = movementPattern
        self.loadType = loadType
        self.isUnilateral = isUnilateral
        self.isCustom = isCustom
        self.basedOnExerciseID = basedOnExerciseID
    }

    /// Checks the rules every exercise follows, custom or not. Name uniqueness needs the other
    /// exercises, so `ExerciseLibrary` and `CustomExercise` check it themselves.
    public func validate() throws(ExerciseValidationError) {
        let exercise = id.rawValue
        switch (isCustom, id.kind) {
        case (true, .uuid), (false, .slug): break
        default: throw .idKindMismatch(exercise: exercise)
        }
        if let base = basedOnExerciseID {
            if !isCustom {
                throw .basedOnNotAllowed(exercise: exercise)
            }
            // Only library exercises (slugs) can be a base; a custom one never can.
            if base.kind != .slug {
                throw .unknownBase(base.rawValue)
            }
        }
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty {
            throw .emptyName(exercise: exercise)
        }
        if trimmed.count > Self.maxNameLength {
            throw .nameTooLong(exercise: exercise)
        }
        if primaryMuscles.isEmpty {
            throw .noPrimaryMuscle(exercise: exercise)
        }
        var seen: Set<Muscle> = []
        for muscle in primaryMuscles + secondaryMuscles where !seen.insert(muscle).inserted {
            if primaryMuscles.contains(muscle) && secondaryMuscles.contains(muscle) {
                throw .muscleInBothLists(exercise: exercise, muscle: muscle)
            }
            throw .repeatedMuscle(exercise: exercise, muscle: muscle)
        }
        if equipment == .bodyweight && loadType != .bodyweight {
            throw .bodyweightEquipmentNeedsBodyweightLoad(exercise: exercise)
        }
    }

    /// The key two names clash on: trimmed, ignoring case and accents ("Café row" = "cafe row").
    static func nameKey(_ name: String) -> String {
        name.trimmingCharacters(in: .whitespacesAndNewlines)
            .folding(options: [.caseInsensitive, .diacriticInsensitive], locale: nil)
    }
}

extension Exercise: Codable {
    enum CodingKeys: String, CodingKey, CaseIterable {
        case id
        case name
        case primaryMuscles = "primary_muscles"
        case secondaryMuscles = "secondary_muscles"
        case equipment
        case movementPattern = "movement_pattern"
        case loadType = "load_type"
        case isUnilateral = "is_unilateral"
        case isCustom = "is_custom"
        case basedOnExerciseID = "based_on_exercise_id"
    }

    /// Decodes contract JSON (for example from the backend) and rejects anything that
    /// `validate()` would.
    public init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.init(
            id: try container.decode(ExerciseID.self, forKey: .id),
            name: try container.decode(String.self, forKey: .name),
            primaryMuscles: try container.decode([Muscle].self, forKey: .primaryMuscles),
            secondaryMuscles: try container.decode([Muscle].self, forKey: .secondaryMuscles),
            equipment: try container.decode(Equipment.self, forKey: .equipment),
            movementPattern: try container.decode(MovementPattern.self, forKey: .movementPattern),
            loadType: try container.decode(LoadType.self, forKey: .loadType),
            isUnilateral: try container.decode(Bool.self, forKey: .isUnilateral),
            isCustom: try container.decode(Bool.self, forKey: .isCustom),
            basedOnExerciseID: try container.decodeIfPresent(
                ExerciseID.self, forKey: .basedOnExerciseID)
        )
        try validate()
    }

    public func encode(to encoder: any Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(id, forKey: .id)
        try container.encode(name, forKey: .name)
        try container.encode(primaryMuscles, forKey: .primaryMuscles)
        try container.encode(secondaryMuscles, forKey: .secondaryMuscles)
        try container.encode(equipment, forKey: .equipment)
        try container.encode(movementPattern, forKey: .movementPattern)
        try container.encode(loadType, forKey: .loadType)
        try container.encode(isUnilateral, forKey: .isUnilateral)
        try container.encode(isCustom, forKey: .isCustom)
        // Written as null rather than left out, so every contract key is always present.
        try container.encode(basedOnExerciseID, forKey: .basedOnExerciseID)
    }
}
