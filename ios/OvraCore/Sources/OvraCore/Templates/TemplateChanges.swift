/// Compares a finished workout with the template it came from (contract open question 3). It only
/// lists differences; it never edits the template. Rules: docs/features/templates.md, decision 11.
public enum TemplateChanges {
    /// What changed, in a fixed order: removed (template order), added (workout order), set counts
    /// and supersets (workout order), then `reordered`. Empty means there is nothing to ask.
    ///
    /// - Parameter workout: the workout's exercises in the order they were done.
    public static func between(
        template: Template, workout: [LoggedExercise]
    ) -> [TemplateChange] {
        let done = workout.filter { workingRounds($0.sets) > 0 }
        // Nothing was logged, so there is nothing to learn about the routine.
        if done.isEmpty { return [] }

        // An exercise done twice counts once, at its first place, with its rounds added together.
        var order: [ExerciseID] = []
        var rounds: [ExerciseID: Int] = [:]
        for exercise in done {
            if rounds[exercise.exerciseID] == nil { order.append(exercise.exerciseID) }
            rounds[exercise.exerciseID, default: 0] += workingRounds(exercise.sets)
        }

        let planned = Dictionary(
            uniqueKeysWithValues: template.exercises.map { ($0.exerciseID, $0) })
        let plannedOrder = template.exercises.map(\.exerciseID)
        let shared = order.filter { planned[$0] != nil }
        let plannedPartners = partners(
            template.exercises.map { ($0.exerciseID, $0.supersetGroup) }, among: Set(shared))
        let donePartners = partners(
            done.map { ($0.exerciseID, $0.supersetGroup) }, among: Set(shared))

        var changes: [TemplateChange] = []
        changes += plannedOrder.filter { rounds[$0] == nil }.map { .removed($0) }
        for (position, id) in order.enumerated() where planned[id] == nil {
            changes.append(.added(id, position: position))
        }
        for id in shared {
            if let from = planned[id]?.targetSets, let to = rounds[id], from != to {
                changes.append(.setCountChanged(id, from: from, to: to))
            }
            if plannedPartners[id] != donePartners[id] {
                changes.append(.supersetChanged(id))
            }
        }
        if shared != plannedOrder.filter({ rounds[$0] != nil }) {
            changes.append(.reordered)
        }
        return changes
    }

    /// Rounds done: the distinct positions among ticked working sets. The left and right sets of a
    /// one-arm or one-leg round share a position, so they count once.
    static func workingRounds(_ sets: [LoggedSet]) -> Int {
        Set(sets.filter { $0.isDone && $0.kind == .working }.map(\.position)).count
    }

    /// Who each exercise is supersetted with, ignoring group numbers and any exercise that isn't in
    /// `shared`. Exercises with no partner are left out.
    private static func partners(
        _ exercises: [(id: ExerciseID, group: Int?)], among shared: Set<ExerciseID>
    ) -> [ExerciseID: Set<ExerciseID>] {
        var members: [Int: Set<ExerciseID>] = [:]
        for case (let id, let group?) in exercises where shared.contains(id) {
            members[group, default: []].insert(id)
        }
        var partners: [ExerciseID: Set<ExerciseID>] = [:]
        for group in members.values where group.count > 1 {
            for id in group {
                partners[id, default: []].formUnion(group.subtracting([id]))
            }
        }
        return partners
    }
}
