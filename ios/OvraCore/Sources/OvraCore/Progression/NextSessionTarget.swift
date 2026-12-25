import Foundation

/// What to aim for on the first working set next time: the one place Ovra computes it
/// (docs/features/next-session-targets.md). A suggestion only; the lifter can always type their own.
public struct NextSessionTarget: Equatable, Sendable {
    public enum Reason: Sendable {
        /// The first working set reached the rule's `addWeightAtReps`.
        case addWeight
        /// It didn't: same weight, one more rep.
        case addReps
        /// It did, but there is no larger size: same weight, one more rep.
        case noHeavierLoad
    }

    /// In the unit of the rule's step.
    public let weight: LoadableWeight
    public let reps: Int
    public let reason: Reason

    /// Works from the first working set in the latest session that has one for this exercise (and
    /// side). Nil when there is none.
    /// - Parameter date: only sessions that started earlier count. Pass the current workout's start,
    ///   so sets logged today don't move today's suggestion.
    public static func suggest(
        rule: ProgressionRule, exerciseID: String, side: Side?, history: [StrengthSession],
        before date: Date
    ) -> NextSessionTarget? {
        let latest =
            history
            .filter {
                $0.startedAt < date && $0.firstWorkingSet(exerciseID: exerciseID, side: side) != nil
            }
            .max { ($0.startedAt, $0.id) < ($1.startedAt, $1.id) }
        guard let latest, let last = latest.firstWorkingSet(exerciseID: exerciseID, side: side)
        else { return nil }

        let loads = Loads(for: last, step: rule.step)
        let oneMoreRep = max(last.reps + 1, rule.repMin)
        guard rule.callsForMoreWeight(in: latest, exerciseID: exerciseID, side: side) else {
            return NextSessionTarget(weight: loads.same, reps: oneMoreRep, reason: .addReps)
        }
        guard let heavier = loads.heavier else {
            return NextSessionTarget(weight: loads.same, reps: oneMoreRep, reason: .noHeavierLoad)
        }
        return NextSessionTarget(weight: heavier, reps: rule.repMin, reason: .addWeight)
    }
}

/// The loadable weights for repeating a set and for going one step heavier.
private struct Loads {
    let same: LoadableWeight
    /// Nil when there is no larger size.
    let heavier: LoadableWeight?

    init(for set: StrengthSet, step: Step) {
        switch (set.loadType, step.kind) {
        case (.bodyweight, .nextAvailable) where set.weight.kilograms <= 0:
            // Listed sizes are added weights: they can't describe assistance or nothing added.
            let jump = ProgressionRule.defaultStep(
                for: .bodyweight, unit: step.unit, availableDumbbells: nil)
            same = jump.nearest(to: set.weight)
            // From nothing added, the nearest listed size is the smallest one.
            heavier = same.value == 0 ? step.nearest(to: same.weight) : jump.next(after: set.weight)
        case (.external, _)
        where set.weight.kilograms > 0 && step.nearest(to: set.weight).value <= 0:
            // Too light for the step to describe. It was lifted, so it can be loaded again. Two
            // decimals, because it may have been typed in the other unit.
            let hundredths = (set.weight.value(in: step.unit) * 100).rounded()
            same = LoadableWeight(value: hundredths / 100, unit: step.unit)
            heavier = step.next(after: set.weight)
        default:
            same = step.nearest(to: set.weight)
            heavier = step.next(after: set.weight)
        }
    }
}
