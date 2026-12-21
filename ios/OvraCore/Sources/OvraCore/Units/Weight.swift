/// A weight, stored as kilograms at full precision (docs/contracts/training-model.md, R1).
///
/// This file is the only place in Ovra that converts between kilograms and pounds.
public struct Weight: Equatable, Hashable, Sendable {
    /// One international avoirdupois pound, exactly.
    public static let kilogramsPerPound = 0.45359237

    public let kilograms: Double

    /// Returns nil for NaN or infinity, so no non-finite weight ever exists.
    public init?(kilograms: Double) {
        guard kilograms.isFinite else { return nil }
        self.kilograms = kilograms
    }

    /// A weight typed in `unit`. Returns nil for NaN or infinity.
    public init?(_ value: Double, _ unit: WeightUnit) {
        guard value.isFinite else { return nil }
        self.kilograms = Weight.kilograms(value, in: unit)
    }

    /// For values already known to be finite.
    init(finiteKilograms: Double) {
        self.kilograms = finiteKilograms
    }

    public func value(in unit: WeightUnit) -> Double {
        switch unit {
        case .kg: kilograms
        case .lb: kilograms / Weight.kilogramsPerPound
        }
    }

    static func kilograms(_ value: Double, in unit: WeightUnit) -> Double {
        switch unit {
        case .kg: value
        case .lb: value * Weight.kilogramsPerPound
        }
    }
}
