/// A muscle group an exercise trains. Raw values are the contract's JSON values
/// (docs/contracts/training-model.md).
public enum Muscle: String, Codable, CaseIterable, Sendable {
    case chest
    case frontDelts = "front_delts"
    case sideDelts = "side_delts"
    case rearDelts = "rear_delts"
    case triceps
    case biceps
    case forearms
    case lats
    case upperBack = "upper_back"
    case traps
    case lowerBack = "lower_back"
    case abs
    case obliques
    case quads
    case hamstrings
    case glutes
    case adductors
    case abductors
    case calves
}
