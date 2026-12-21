/// The unit a lifter sees, types or steps in. Stored weights are always kilograms (see `Weight`).
public enum WeightUnit: String, Codable, Hashable, Sendable {
    case kg
    case lb
}
