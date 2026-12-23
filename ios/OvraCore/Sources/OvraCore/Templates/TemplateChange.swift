/// One way a finished workout differs from its template. The app shows these when it asks
/// "Update the template too?"; nothing is applied without the lifter's yes.
public enum TemplateChange: Hashable, Sendable {
    case removed(ExerciseID)
    /// `position` is the exercise's place among the exercises done, from 0.
    case added(ExerciseID, position: Int)
    case setCountChanged(ExerciseID, from: Int, to: Int)
    /// The exercise is now supersetted with different exercises, or no longer supersetted.
    case supersetChanged(ExerciseID)
    /// The exercises kept from the template were done in a different order.
    case reordered
}
