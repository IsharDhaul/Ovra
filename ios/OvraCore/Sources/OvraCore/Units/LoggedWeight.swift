/// The number shown for a set the lifter logged (decided 2026-12-20, docs/DECISIONS.md).
public enum LoggedWeight {
    /// As entered when shown in the unit it was typed in; otherwise (or when that unit is unknown)
    /// rounded to the lifter's step. The stored weight never changes.
    public static func displayValue(
        of stored: Weight, enteredIn: WeightUnit?, shownIn: WeightUnit, step: Step
    ) -> Double {
        if enteredIn == shownIn {
            // The kg round trip can leave noise like 222.00000000000003; nobody types 1e-9 lb.
            return (stored.value(in: shownIn) * 1e9).rounded() / 1e9
        }
        let nearest = step.nearest(to: stored)
        return nearest.unit == shownIn ? nearest.value : nearest.weight.value(in: shownIn)
    }
}
