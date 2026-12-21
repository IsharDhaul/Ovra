/// A weight the lifter can actually load, in the unit of the step that produced it.
public struct LoadableWeight: Equatable, Sendable {
    /// In `unit`: an exact multiple of the step's increment, or one of its listed sizes.
    public let value: Double
    public let unit: WeightUnit

    /// The same amount in kilograms, for storing.
    public var weight: Weight {
        Weight(finiteKilograms: Weight.kilograms(value, in: unit))
    }
}
