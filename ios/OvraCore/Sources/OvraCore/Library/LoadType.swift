/// What a set's `weight_kg` means for an exercise (docs/contracts/training-model.md, Set).
public enum LoadType: String, Codable, CaseIterable, Sendable {
    /// The load on the bar or machine.
    case external
    /// The body is the load; `weight_kg` is added weight, negative for assistance.
    case bodyweight
}
