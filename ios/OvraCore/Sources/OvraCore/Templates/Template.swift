import Foundation

/// A reusable routine such as Push, Pull or Legs (docs/contracts/training-model.md, Template). A
/// `Template` is always well formed: both initializers reject anything the rules in
/// docs/features/templates.md don't allow. To edit one, build a new value.
public struct Template: Identifiable, Hashable, Sendable {
    public static let maxNameLength = 60

    public let id: UUID
    /// Trimmed, 1–60 characters.
    public let name: String
    public let notes: String
    /// Sorted by position, which runs 0, 1, 2… Each exercise appears once.
    public let exercises: [TemplateExercise]

    public init(
        id: UUID, name: String, notes: String, exercises: [TemplateExercise]
    ) throws(TemplateValidationError) {
        self.id = id
        self.name = name.trimmingCharacters(in: .whitespacesAndNewlines)
        self.notes = notes
        self.exercises = exercises.sorted { $0.position < $1.position }
        try validate()
    }

    private init(copying template: Template, id: UUID) {
        self.id = id
        name = template.name
        notes = template.notes
        exercises = template.exercises
    }

    /// The same routine under a new id. A lifter who picks a starter template gets a copy, so their
    /// edits and sync never touch the shared starter.
    public func copy(id: UUID) -> Template {
        Template(copying: self, id: id)
    }

    /// Throws `unknownExercises`, listing every exercise that is neither in the library nor in
    /// `customExercises` (the lifter's own, without deleted ones).
    public func checkExercisesExist(
        library: ExerciseLibrary, customExercises: [Exercise]
    ) throws(TemplateValidationError) {
        let customIDs = Set(customExercises.map(\.id))
        let unknown = exercises.map(\.exerciseID).filter {
            library.exercise(id: $0) == nil && !customIDs.contains($0)
        }
        if !unknown.isEmpty {
            throw .unknownExercises(unknown)
        }
    }

    // MARK: - Rules

    private func validate() throws(TemplateValidationError) {
        let label = id.uuidString.lowercased()
        if name.isEmpty {
            throw .emptyName(template: label)
        }
        if name.count > Self.maxNameLength {
            throw .nameTooLong(template: label)
        }
        if exercises.isEmpty {
            throw .noExercises(template: label)
        }
        if exercises.map(\.position) != Array(exercises.indices) {
            throw .invalidPositions(template: label)
        }
        var seen: Set<ExerciseID> = []
        for exercise in exercises {
            if !seen.insert(exercise.exerciseID).inserted {
                throw .repeatedExercise(template: label, exercise: exercise.exerciseID)
            }
            try exercise.validate(template: label)
        }
        try validateSupersets(label: label)
    }

    private func validateSupersets(label: String) throws(TemplateValidationError) {
        for case let group? in exercises.map(\.supersetGroup) {
            let members = exercises.indices.filter { exercises[$0].supersetGroup == group }
            guard group >= 1, members.count >= 2, let first = members.first,
                let last = members.last, last - first == members.count - 1
            else {
                throw .invalidSuperset(template: label, group: group)
            }
        }
    }
}

extension TemplateExercise {
    fileprivate func validate(template: String) throws(TemplateValidationError) {
        if !Self.targetSetsRange.contains(targetSets) {
            throw .invalidTargetSets(template: template, exercise: exerciseID)
        }
        switch (repMin, repMax) {
        case (nil, nil):
            break
        case (let low?, let high?)
        where low <= high && Self.repsRange.contains(low) && Self.repsRange.contains(high):
            break
        default:
            throw .invalidRepRange(template: template, exercise: exerciseID)
        }
        if let restSeconds, !Self.restSecondsRange.contains(restSeconds) {
            throw .invalidRest(template: template, exercise: exerciseID)
        }
    }
}
