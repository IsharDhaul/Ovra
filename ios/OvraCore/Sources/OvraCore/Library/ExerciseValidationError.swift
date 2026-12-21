/// Why an exercise, or the library file, was rejected. Each case names the exercise (its id, or
/// `entry <n>` when the id itself is missing) so a broken library entry is easy to find.
public enum ExerciseValidationError: Error, Equatable, Sendable {
    /// The library file is not a JSON array of objects.
    case notAnArrayOfObjects
    case unknownKey(exercise: String, key: String)
    case missingField(exercise: String, field: String)
    /// A value of the wrong type, or not one of the field's allowed values.
    case invalidValue(exercise: String, field: String, value: String)
    case invalidID(String)
    case duplicateID(String)
    case duplicateName(exercise: String, name: String)
    case emptyName(exercise: String)
    case nameTooLong(exercise: String)
    /// A custom exercise's name matches a library or existing custom name.
    case nameTaken(name: String)
    case noPrimaryMuscle(exercise: String)
    case repeatedMuscle(exercise: String, muscle: Muscle)
    case muscleInBothLists(exercise: String, muscle: Muscle)
    case bodyweightEquipmentNeedsBodyweightLoad(exercise: String)
    /// Library exercises have slug ids; custom exercises have UUIDs.
    case idKindMismatch(exercise: String)
    /// Only custom exercises can be "based on" another exercise.
    case basedOnNotAllowed(exercise: String)
    /// "Based on" must name a library exercise.
    case unknownBase(String)
}
