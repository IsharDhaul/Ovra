/// Stub so the tests compile and fail (docs/features/progression-rules.md).
public struct ProgressionRule: Hashable, Sendable, Codable {
    public enum Effort: Hashable, Sendable, Codable {
        case failure
        case rir(Int)
        case failureOrRIR(Int)
    }

    public let repMin: Int
    public let repMax: Int
    public let effort: Effort
    public let addWeightAtReps: Int
    public let step: Step

    public init(repMin: Int, repMax: Int, effort: Effort, addWeightAtReps: Int, step: Step)
        throws(ProgressionRuleError)
    {
        self.init(stub: step)
        if repMin == repMax { throw .repRangeOutOfBounds }
    }

    private init(stub step: Step) {
        repMin = 0
        repMax = 0
        effort = .failure
        addWeightAtReps = 0
        self.step = step
    }

    public static func standard(step: Step) -> ProgressionRule { ProgressionRule(stub: step) }

    public static func defaultStep(
        for equipment: Equipment, unit: WeightUnit, availableDumbbells: [Double]?
    ) -> Step {
        guard let step = try? Step(.total(999), unit: unit) else { fatalError("stub") }
        return step
    }

    public static func resolved(
        override: ProgressionRule?, userDefault: ProgressionRule?, equipment: Equipment,
        unit: WeightUnit, availableDumbbells: [Double]?
    ) -> ProgressionRule {
        standard(step: defaultStep(for: equipment, unit: unit, availableDumbbells: nil))
    }

    public func callsForMoreWeight(
        in session: StrengthSession, exerciseID: String, side: Side?
    ) -> Bool { true }
}

public enum ProgressionRuleError: Error, Equatable, Sendable {
    case repRangeOutOfBounds
    case rirTargetOutOfBounds
    case addWeightAtRepsOutOfBounds
}
