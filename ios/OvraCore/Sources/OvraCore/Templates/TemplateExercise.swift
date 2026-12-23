/// One exercise in a template (docs/contracts/training-model.md, TemplateExercise). It holds no
/// weights and no progression rule; those come from the lifter's own sets and settings.
public struct TemplateExercise: Hashable, Sendable {
    public static let targetSetsRange = 1...10
    public static let repsRange = 1...30
    public static let restSecondsRange = 0...600

    public let exerciseID: ExerciseID
    /// Place in the template, from 0.
    public let position: Int
    public let targetSets: Int
    /// Rep range override; both or neither. Nil means the exercise's own rule decides.
    public let repMin: Int?
    public let repMax: Int?
    /// Rest override in seconds. Nil means the lifter's own rest time; 0 means no timer.
    public let restSeconds: Int?
    /// Exercises sharing a number are done back to back. The number is only a label.
    public let supersetGroup: Int?

    public init(
        exerciseID: ExerciseID,
        position: Int,
        targetSets: Int,
        repMin: Int? = nil,
        repMax: Int? = nil,
        restSeconds: Int? = nil,
        supersetGroup: Int? = nil
    ) {
        self.exerciseID = exerciseID
        self.position = position
        self.targetSets = targetSets
        self.repMin = repMin
        self.repMax = repMax
        self.restSeconds = restSeconds
        self.supersetGroup = supersetGroup
    }
}
