/// The contract's `Pattern`: how an exercise moves. Raw values are the contract's JSON values.
public enum MovementPattern: String, Codable, CaseIterable, Sendable {
    case squat
    case hinge
    case lunge
    case horizontalPush = "horizontal_push"
    case verticalPush = "vertical_push"
    case horizontalPull = "horizontal_pull"
    case verticalPull = "vertical_pull"
    case isolation
    case carry
    case core
}
