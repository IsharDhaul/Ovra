import Foundation

/// Whether a set counts toward strength numbers (contract `Set.kind`). Warm-ups never count.
public enum SetKind: String, Sendable, Hashable {
    case warmup
    case working
}

/// The side of a one-arm or one-leg set (contract `Set.side`).
public enum Side: String, Sendable, Hashable {
    case left
    case right
}

/// The parts of a logged set that strength numbers need. Wave 2 maps the contract's Set onto it.
public struct StrengthSet: Sendable, Equatable {
    public let exerciseID: String
    public let side: Side?
    public let kind: SetKind
    public let loadType: LoadType
    /// Contract `weight_kg`: the load, or for bodyweight exercises the added weight (negative = assistance).
    public let weight: Weight
    public let reps: Int

    public init(
        exerciseID: String, side: Side?, kind: SetKind, loadType: LoadType, weight: Weight,
        reps: Int
    ) {
        self.exerciseID = exerciseID
        self.side = side
        self.kind = kind
        self.loadType = loadType
        self.weight = weight
        self.reps = reps
    }

    /// The weight actually moved. Bodyweight: the latest weigh-in on or before the session's local day
    /// plus the added weight; nil when there is no such weigh-in.
    public func effectiveLoad(on session: StrengthSession, weighIns: [WeighIn]) -> Weight? {
        switch loadType {
        case .external:
            return weight
        case .bodyweight:
            guard let body = WeighIn.latest(onOrBefore: session.localDay, in: weighIns) else {
                return nil
            }
            return Weight(kilograms: body.weight.kilograms + weight.kilograms)
        }
    }
}

/// One workout's sets, with the instant it started and the time zone it was logged in (R2).
public struct StrengthSession: Sendable, Equatable {
    public let id: String
    public let startedAt: Date
    public let timeZone: TimeZone
    public let sets: [StrengthSet]

    public init(id: String, startedAt: Date, timeZone: TimeZone, sets: [StrengthSet]) {
        self.id = id
        self.startedAt = startedAt
        self.timeZone = timeZone
        self.sets = sets
    }

    /// The set progression is judged on: the first working set of this exercise (and side).
    func firstWorkingSet(exerciseID: String, side: Side?) -> StrengthSet? {
        sets.first { $0.kind == .working && $0.exerciseID == exerciseID && $0.side == side }
    }

    /// The calendar day the session started on, in its own time zone (not the phone's).
    var localDay: CalendarDay {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone
        let parts = calendar.dateComponents([.year, .month, .day], from: startedAt)
        return CalendarDay(year: parts.year ?? 0, month: parts.month ?? 0, day: parts.day ?? 0)
    }
}

/// A body-weight reading on a local calendar day.
public struct WeighIn: Sendable, Equatable {
    /// Year, month and day.
    public let day: DateComponents
    public let weight: Weight

    public init(day: DateComponents, weight: Weight) {
        self.day = day
        self.weight = weight
    }

    /// The latest weigh-in on or before `day`, the lighter one if that day has two (so order never
    /// matters). Weigh-ins missing a year, month or day are ignored.
    static func latest(onOrBefore day: CalendarDay, in weighIns: [WeighIn]) -> WeighIn? {
        var best: (day: CalendarDay, weighIn: WeighIn)?
        for weighIn in weighIns {
            guard let year = weighIn.day.year, let month = weighIn.day.month,
                let date = weighIn.day.day
            else { continue }
            let candidate = CalendarDay(year: year, month: month, day: date)
            guard candidate <= day else { continue }
            if let current = best {
                let later = candidate > current.day
                let lighterSameDay =
                    candidate == current.day
                    && weighIn.weight.kilograms < current.weighIn.weight.kilograms
                guard later || lighterSameDay else { continue }
            }
            best = (candidate, weighIn)
        }
        return best?.weighIn
    }
}

/// A local calendar day, ordered by date.
struct CalendarDay: Comparable {
    let year: Int
    let month: Int
    let day: Int

    static func < (lhs: CalendarDay, rhs: CalendarDay) -> Bool {
        (lhs.year, lhs.month, lhs.day) < (rhs.year, rhs.month, rhs.day)
    }
}
