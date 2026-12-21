/// A record set in a session, compared with every earlier session (docs/features/prs-and-e1rm.md).
public struct PersonalRecord: Sendable, Equatable {
    public enum Kind: Sendable, Hashable {
        case estimatedOneRepMax
        case heaviestWeight
        case reps
    }

    public let kind: Kind
    public let exerciseID: String
    public let side: Side?
    /// The set that set the record.
    public let set: StrengthSet
    /// The new e1RM or load; nil for a rep record.
    public let value: Weight?
    /// The earlier best: e1RM or load in kilograms, or a rep count.
    public let previousBest: Double

    public init(
        kind: Kind, exerciseID: String, side: Side?, set: StrengthSet, value: Weight?,
        previousBest: Double
    ) {
        self.kind = kind
        self.exerciseID = exerciseID
        self.side = side
        self.set = set
        self.value = value
        self.previousBest = previousBest
    }
}

/// PR detection: the one place Ovra decides what is a record.
public enum PersonalRecords {
    /// A record must beat the earlier best by more than this (kg); equal is not a record.
    static let tolerance = 1e-6

    /// The session's records, at most one of each kind per exercise and side. Only working sets of
    /// 1–10 reps count, only sessions that started earlier are history, and an exercise's first
    /// session is a baseline with no records.
    public static func detect(
        in session: StrengthSession, history: [StrengthSession], weighIns: [WeighIn],
        formula: OneRepMaxFormula
    ) -> [PersonalRecord] {
        let today = countedSets(of: session, weighIns: weighIns)
        let earlier = history.filter { $0.startedAt < session.startedAt }
            .flatMap { countedSets(of: $0, weighIns: weighIns) }

        var keys: [Key] = []
        for entry in today where !keys.contains(entry.key) { keys.append(entry.key) }

        return keys.flatMap { key -> [PersonalRecord] in
            let now = today.filter { $0.key == key }
            let before = earlier.filter { $0.key == key }
            guard !before.isEmpty else { return [] }
            return [
                estimatedOneRepMaxRecord(now, before, formula: formula),
                heaviestWeightRecord(now, before),
                repRecord(now, before),
            ].compactMap { $0 }
        }
    }

    private struct Key: Equatable {
        let exerciseID: String
        let side: Side?
    }

    private struct Entry {
        let set: StrengthSet
        let load: Weight?
        var key: Key { Key(exerciseID: set.exerciseID, side: set.side) }
    }

    private static func countedSets(of session: StrengthSession, weighIns: [WeighIn]) -> [Entry] {
        session.sets
            .filter { $0.kind == .working && EstimatedOneRepMax.countedReps.contains($0.reps) }
            .map { Entry(set: $0, load: $0.effectiveLoad(on: session, weighIns: weighIns)) }
    }

    private static func estimatedOneRepMaxRecord(
        _ now: [Entry], _ before: [Entry], formula: OneRepMaxFormula
    ) -> PersonalRecord? {
        func estimate(_ entry: Entry) -> Weight? {
            entry.load.flatMap {
                EstimatedOneRepMax.estimate(weight: $0, reps: entry.set.reps, formula: formula)
            }
        }
        guard let previous = before.compactMap(estimate).map(\.kilograms).max() else { return nil }
        var best: (entry: Entry, value: Weight)?
        for entry in now {
            if let value = estimate(entry), value.kilograms > (best?.value.kilograms ?? -.infinity)
            {
                best = (entry, value)
            }
        }
        guard let best, best.value.kilograms > previous + tolerance else { return nil }
        return record(
            .estimatedOneRepMax, best.entry.set, value: best.value, previousBest: previous)
    }

    private static func heaviestWeightRecord(_ now: [Entry], _ before: [Entry]) -> PersonalRecord? {
        guard let previous = before.compactMap(\.load?.kilograms).max() else { return nil }
        var best: (entry: Entry, load: Weight)?
        for entry in now {
            guard let load = entry.load else { continue }
            if let current = best, load.kilograms <= current.load.kilograms { continue }
            best = (entry, load)
        }
        guard let best, best.load.kilograms > previous + tolerance else { return nil }
        return record(.heaviestWeight, best.entry.set, value: best.load, previousBest: previous)
    }

    /// More reps than any earlier set at this weight or heavier. Compares the set's own weight, which for
    /// bodyweight exercises is the added weight, so a new weigh-in doesn't change "the same weight".
    private static func repRecord(_ now: [Entry], _ before: [Entry]) -> PersonalRecord? {
        var best: (set: StrengthSet, previous: Int)?
        for entry in now {
            let set = entry.set
            let previous = before.filter {
                $0.set.weight.kilograms >= set.weight.kilograms - tolerance
            }
            .map(\.set.reps).max()
            guard let previous, set.reps > previous else { continue }
            if let current = best {
                let heavier = set.weight.kilograms > current.set.weight.kilograms + tolerance
                let sameWeight =
                    abs(set.weight.kilograms - current.set.weight.kilograms) <= tolerance
                guard heavier || (sameWeight && set.reps > current.set.reps) else { continue }
            }
            best = (set, previous)
        }
        guard let best else { return nil }
        return record(.reps, best.set, value: nil, previousBest: Double(best.previous))
    }

    private static func record(
        _ kind: PersonalRecord.Kind, _ set: StrengthSet, value: Weight?, previousBest: Double
    ) -> PersonalRecord {
        PersonalRecord(
            kind: kind, exerciseID: set.exerciseID, side: set.side, set: set, value: value,
            previousBest: previousBest)
    }
}
