/// The parts of a finished workout's exercise that the template comparison needs. Wave 2 maps the
/// contract's WorkoutExercise onto it.
public struct LoggedExercise: Hashable, Sendable {
    public let exerciseID: ExerciseID
    public let supersetGroup: Int?
    public let sets: [LoggedSet]

    public init(exerciseID: ExerciseID, supersetGroup: Int? = nil, sets: [LoggedSet]) {
        self.exerciseID = exerciseID
        self.supersetGroup = supersetGroup
        self.sets = sets
    }
}

/// The parts of a workout set that the template comparison needs.
public struct LoggedSet: Hashable, Sendable {
    /// Order within the exercise. The left and right sets of one round share a position.
    public let position: Int
    public let kind: SetKind
    /// True once the set was ticked (contract `completed_at` is set).
    public let isDone: Bool

    public init(position: Int, kind: SetKind, isDone: Bool) {
        self.position = position
        self.kind = kind
        self.isDone = isDone
    }
}
