/// Which estimate of a one-rep max the lifter chose in settings (contract `e1rm_formula`).
public enum OneRepMaxFormula: String, Codable, Sendable, Hashable {
    case epley
    case brzycki
}

/// Estimated one-rep max: the one place Ovra computes it (docs/features/prs-and-e1rm.md).
public enum EstimatedOneRepMax {
    /// Only sets in this range get an estimate; above 10 reps the formulas are unreliable.
    public static let countedReps = 1...10

    /// Nil unless `reps` is 1–10 and the load is above 0. One rep is the weight itself, with either formula.
    public static func estimate(weight: Weight, reps: Int, formula: OneRepMaxFormula) -> Weight? {
        guard countedReps.contains(reps), weight.kilograms > 0 else { return nil }
        if reps == 1 { return weight }
        let repCount = Double(reps)
        switch formula {
        case .epley: return Weight(kilograms: weight.kilograms * (1 + repCount / 30))
        case .brzycki: return Weight(kilograms: weight.kilograms * 36 / (37 - repCount))
        }
    }
}
