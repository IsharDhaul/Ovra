/// When and how a lifter adds weight on an exercise (docs/contracts/training-model.md,
/// ProgressionRule). The validating initializer means a rule outside the limits can't exist.
public struct ProgressionRule: Hashable, Sendable {
    /// How hard the working sets should be. Guidance only: it never decides when weight goes up.
    public enum Effort: Hashable, Sendable {
        case failure
        /// Stop with this many reps in reserve, 0–4 (4 means 4 or more).
        case rir(Int)
        /// To failure, or with this many reps in reserve.
        case failureOrRIR(Int)
    }

    static let repLimits = 1...30
    static let rirLimits = 0...4

    public let repMin: Int
    public let repMax: Int
    public let effort: Effort
    /// The first working set reaching this many reps calls for more weight.
    public let addWeightAtReps: Int
    public let step: Step

    public init(repMin: Int, repMax: Int, effort: Effort, addWeightAtReps: Int, step: Step)
        throws(ProgressionRuleError)
    {
        guard Self.repLimits.contains(repMin), Self.repLimits.contains(repMax), repMin <= repMax
        else { throw .repRangeOutOfBounds }
        switch effort {
        case .failure: break
        case .rir(let target), .failureOrRIR(let target):
            guard Self.rirLimits.contains(target) else { throw .rirTargetOutOfBounds }
        }
        guard addWeightAtReps >= repMin, addWeightAtReps <= Self.repLimits.upperBound
        else { throw .addWeightAtRepsOutOfBounds }
        self.init(
            knownValidRepMin: repMin, repMax: repMax, effort: effort,
            addWeightAtReps: addWeightAtReps, step: step)
    }

    /// For values already known to be within the limits.
    private init(
        knownValidRepMin repMin: Int, repMax: Int, effort: Effort, addWeightAtReps: Int, step: Step
    ) {
        self.repMin = repMin
        self.repMax = repMax
        self.effort = effort
        self.addWeightAtReps = addWeightAtReps
        self.step = step
    }

    /// Ovra's starting rule: 5–8 reps, to failure or 1 RIR, add weight at 9.
    public static func standard(step: Step) -> ProgressionRule {
        ProgressionRule(
            knownValidRepMin: 5, repMax: 8, effort: .failureOrRIR(1), addWeightAtReps: 9,
            step: step)
    }

    /// The rule for an exercise. `override` (the lifter's ExerciseSettings rule) applies whole.
    /// Without one, `userDefault` (else the standard rule) applies with the equipment's default
    /// step, because one stored step can't fit barbells, dumbbells and machines.
    public static func resolved(
        override: ProgressionRule?, userDefault: ProgressionRule?, equipment: Equipment,
        unit: WeightUnit, availableDumbbells: [Double]?
    ) -> ProgressionRule {
        if let override { return override }
        let step = defaultStep(for: equipment, unit: unit, availableDumbbells: availableDumbbells)
        guard let userDefault else { return standard(step: step) }
        return ProgressionRule(
            knownValidRepMin: userDefault.repMin, repMax: userDefault.repMax,
            effort: userDefault.effort, addWeightAtReps: userDefault.addWeightAtReps, step: step)
    }

    /// Whether the first working set of this exercise (and side) in the session reached
    /// `addWeightAtReps`. Warm-ups and later sets never count; false when there is no working set.
    public func callsForMoreWeight(
        in session: StrengthSession, exerciseID: String, side: Side?
    ) -> Bool {
        let firstWorkingSet = session.sets.first {
            $0.kind == .working && $0.exerciseID == exerciseID && $0.side == side
        }
        guard let firstWorkingSet else { return false }
        return firstWorkingSet.reps >= addWeightAtReps
    }
}

public enum ProgressionRuleError: Error, Equatable, Sendable {
    /// Reps outside 1–30, or a minimum above the maximum.
    case repRangeOutOfBounds
    /// An RIR target outside 0–4.
    case rirTargetOutOfBounds
    /// Below the bottom of the rep range, or above 30.
    case addWeightAtRepsOutOfBounds
}

// MARK: - Default steps

extension ProgressionRule {
    /// The step for a kind of equipment, in the lifter's display unit.
    /// - Parameter availableDumbbells: the lifter's own sizes in `unit`. Unusable sizes (zero,
    ///   negative, not finite) are ignored; with none left, a typical gym rack is used.
    public static func defaultStep(
        for equipment: Equipment, unit: WeightUnit, availableDumbbells: [Double]?
    ) -> Step {
        switch equipment {
        case .barbell, .smithMachine:
            return Step(knownValid: .perSide(unit == .lb ? 2.5 : 1.25), unit: unit)
        case .dumbbell:
            let usable = (availableDumbbells ?? []).filter { $0.isFinite && $0 > 0 }
            if let own = try? Step(.nextAvailable(usable), unit: unit) { return own }
            return Step(knownValid: .nextAvailable(gymDumbbells(in: unit)), unit: unit)
        case .kettlebell:
            return Step(knownValid: .nextAvailable(gymKettlebells(in: unit)), unit: unit)
        case .machine, .cable, .bodyweight, .band, .other:
            return Step(knownValid: .total(unit == .lb ? 5 : 2.5), unit: unit)
        }
    }

    private static func gymDumbbells(in unit: WeightUnit) -> [Double] {
        switch unit {
        case .lb: Array(stride(from: 5, through: 120, by: 5))
        case .kg: Array(stride(from: 2.5, through: 50, by: 2.5))
        }
    }

    private static func gymKettlebells(in unit: WeightUnit) -> [Double] {
        switch unit {
        case .lb: [10, 15, 20, 25, 30, 35, 40, 45, 50, 60, 70]
        case .kg: [4, 6, 8, 10, 12, 14, 16, 20, 24, 28, 32]
        }
    }
}

// MARK: - JSON

/// JSON shape from docs/contracts/training-model.md 0.2.0: flat, with `effort` as a word and
/// `rir_target` beside it (absent for `failure`).
extension ProgressionRule: Codable {
    private enum CodingKeys: String, CodingKey {
        case repMin = "rep_min"
        case repMax = "rep_max"
        case effort
        case rirTarget = "rir_target"
        case addWeightAtReps = "add_weight_at_reps"
        case step
    }

    private enum EffortName: String, Codable {
        case failure
        case rir
        case failureOrRIR = "failure_or_rir"
    }

    public init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let effort: Effort
        switch try container.decode(EffortName.self, forKey: .effort) {
        case .failure:
            guard try container.decodeIfPresent(Int.self, forKey: .rirTarget) == nil else {
                throw DecodingError.dataCorruptedError(
                    forKey: .rirTarget, in: container,
                    debugDescription: "failure takes no rir_target")
            }
            effort = .failure
        case .rir:
            effort = .rir(try container.decode(Int.self, forKey: .rirTarget))
        case .failureOrRIR:
            effort = .failureOrRIR(try container.decode(Int.self, forKey: .rirTarget))
        }
        let repMin = try container.decode(Int.self, forKey: .repMin)
        let repMax = try container.decode(Int.self, forKey: .repMax)
        let addWeightAtReps = try container.decode(Int.self, forKey: .addWeightAtReps)
        let step = try container.decode(Step.self, forKey: .step)
        do {
            try self.init(
                repMin: repMin, repMax: repMax, effort: effort, addWeightAtReps: addWeightAtReps,
                step: step)
        } catch {
            throw DecodingError.dataCorrupted(
                .init(
                    codingPath: container.codingPath,
                    debugDescription: "Invalid progression rule: \(error)"))
        }
    }

    public func encode(to encoder: any Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(repMin, forKey: .repMin)
        try container.encode(repMax, forKey: .repMax)
        switch effort {
        case .failure:
            try container.encode(EffortName.failure, forKey: .effort)
        case .rir(let target):
            try container.encode(EffortName.rir, forKey: .effort)
            try container.encode(target, forKey: .rirTarget)
        case .failureOrRIR(let target):
            try container.encode(EffortName.failureOrRIR, forKey: .effort)
            try container.encode(target, forKey: .rirTarget)
        }
        try container.encode(addWeightAtReps, forKey: .addWeightAtReps)
        try container.encode(step, forKey: .step)
    }
}
