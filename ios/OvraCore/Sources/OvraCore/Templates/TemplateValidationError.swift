/// Why a template was rejected. Each case names the template (its id, or `template` when the id
/// itself is missing) so a broken starter or synced template is easy to find.
public enum TemplateValidationError: Error, Equatable, Sendable {
    case unknownKey(template: String, key: String)
    case missingField(template: String, field: String)
    /// Template ids are lowercase UUIDs.
    case invalidID(String)
    case invalidExerciseID(template: String, value: String)
    case emptyName(template: String)
    case nameTooLong(template: String)
    case noExercises(template: String)
    /// Positions must be 0, 1, 2… with no gaps or repeats.
    case invalidPositions(template: String)
    case repeatedExercise(template: String, exercise: ExerciseID)
    case invalidTargetSets(template: String, exercise: ExerciseID)
    case invalidRepRange(template: String, exercise: ExerciseID)
    case invalidRest(template: String, exercise: ExerciseID)
    /// A superset is numbered from 1 and has two or more exercises next to each other.
    case invalidSuperset(template: String, group: Int)
    /// Exercises that are neither in the library nor in the lifter's custom list, in template order.
    case unknownExercises([ExerciseID])
}
