/// How weight goes up on a piece of equipment, in the unit the lifter chose for it
/// (docs/contracts/training-model.md, ProgressionRule). A struct with a validating initializer, so
/// an invalid step (zero, negative, non-finite, no sizes) can't exist.
public struct Step: Hashable, Sendable {
    public enum Kind: Hashable, Sendable {
        /// Plates added to each side: loadable weights are multiples of 2 × value.
        case perSide(Double)
        /// A fixed jump in total weight (machines, cables): loadable weights are multiples of value.
        case total(Double)
        /// Only these sizes exist (dumbbells). Kept sorted ascending without duplicates.
        case nextAvailable([Double])
    }

    public let kind: Kind
    public let unit: WeightUnit

    public init(_ kind: Kind, unit: WeightUnit) throws(StepError) {
        switch kind {
        case .perSide(let value), .total(let value):
            guard value.isFinite, value > 0 else { throw .notPositive }
            self.kind = kind
        case .nextAvailable(let sizes):
            guard !sizes.isEmpty else { throw .noSizes }
            guard sizes.allSatisfy({ $0.isFinite && $0 > 0 }) else { throw .notPositive }
            self.kind = .nextAvailable(Array(Swift.Set(sizes)).sorted())
        }
        self.unit = unit
    }

    /// For built-in steps already known to be valid: positive values, sizes ascending and unique.
    init(knownValid kind: Kind, unit: WeightUnit) {
        self.kind = kind
        self.unit = unit
    }

    /// The loadable weight closest to `weight`. Halfway values go to the lighter load.
    public func nearest(to weight: Weight) -> LoadableWeight {
        let value = weight.value(in: unit)
        switch kind {
        case .perSide(let plate):
            return loadable(Step.nearestCount(value, increment: 2 * plate) * 2 * plate)
        case .total(let increment):
            return loadable(Step.nearestCount(value, increment: increment) * increment)
        case .nextAvailable(let sizes):
            return loadable(sizes[Step.nearestIndex(value, in: sizes)])
        }
    }

    /// One step above the nearest loadable weight, i.e. above what the lifter sees.
    /// Nil when there is no larger size.
    public func next(after weight: Weight) -> LoadableWeight? {
        let value = weight.value(in: unit)
        switch kind {
        case .perSide(let plate):
            return loadable((Step.nearestCount(value, increment: 2 * plate) + 1) * 2 * plate)
        case .total(let increment):
            return loadable((Step.nearestCount(value, increment: increment) + 1) * increment)
        case .nextAvailable(let sizes):
            let index = Step.nearestIndex(value, in: sizes) + 1
            return index < sizes.count ? loadable(sizes[index]) : nil
        }
    }

    /// Absorbs floating-point error from the kg round trip (227.5 lb can come back as 227.4999…).
    private static let tolerance = 1e-9

    private func loadable(_ value: Double) -> LoadableWeight {
        LoadableWeight(value: value, unit: unit)
    }

    /// How many increments the nearest loadable weight is. Halfway rounds down (toward the lighter load).
    private static func nearestCount(_ value: Double, increment: Double) -> Double {
        let count = value / increment
        let whole = count.rounded(.down)
        return count - whole > 0.5 + tolerance ? whole + 1 : whole
    }

    /// The index of the closest size; on a tie, the smaller size.
    private static func nearestIndex(_ value: Double, in sizes: [Double]) -> Int {
        var best = 0
        for index in sizes.indices.dropFirst()
        where abs(sizes[index] - value) < abs(sizes[best] - value) - tolerance {
            best = index
        }
        return best
    }
}

public enum StepError: Error, Equatable, Sendable {
    /// A step value or size that is zero, negative, NaN or infinite.
    case notPositive
    /// A `nextAvailable` step with no sizes.
    case noSizes
}

/// JSON shape from docs/contracts/training-model.md 0.1.1:
/// `{"kind":"per_side","value":2.5,"unit":"lb"}`, `{"kind":"total",…}`,
/// `{"kind":"next_available","sizes":[5,10],"unit":"lb"}`.
extension Step: Codable {
    private enum CodingKeys: String, CodingKey {
        case kind, value, sizes, unit
    }

    public init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let unit = try container.decode(WeightUnit.self, forKey: .unit)
        let kind: Kind
        switch try container.decode(String.self, forKey: .kind) {
        case "per_side": kind = .perSide(try container.decode(Double.self, forKey: .value))
        case "total": kind = .total(try container.decode(Double.self, forKey: .value))
        case "next_available":
            kind = .nextAvailable(try container.decode([Double].self, forKey: .sizes))
        case let other:
            throw DecodingError.dataCorruptedError(
                forKey: .kind, in: container, debugDescription: "Unknown step kind \(other)")
        }
        do {
            try self.init(kind, unit: unit)
        } catch {
            throw DecodingError.dataCorruptedError(
                forKey: .kind, in: container, debugDescription: "Invalid step: \(error)")
        }
    }

    public func encode(to encoder: any Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        switch kind {
        case .perSide(let value):
            try container.encode("per_side", forKey: .kind)
            try container.encode(value, forKey: .value)
        case .total(let value):
            try container.encode("total", forKey: .kind)
            try container.encode(value, forKey: .value)
        case .nextAvailable(let sizes):
            try container.encode("next_available", forKey: .kind)
            try container.encode(sizes, forKey: .sizes)
        }
        try container.encode(unit, forKey: .unit)
    }
}
