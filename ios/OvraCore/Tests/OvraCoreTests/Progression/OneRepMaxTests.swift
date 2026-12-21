import Testing

@testable import OvraCore

/// Estimated 1RM (docs/features/prs-and-e1rm.md, AC1–AC4).
@Suite struct OneRepMaxTests {
    @Test func epleyAndBrzyckiMatchTheirFormulas() throws {
        let load = try #require(Weight(kilograms: 100))
        let epley = try #require(
            EstimatedOneRepMax.estimate(weight: load, reps: 5, formula: .epley))
        let brzycki = try #require(
            EstimatedOneRepMax.estimate(weight: load, reps: 5, formula: .brzycki))
        #expect(abs(epley.kilograms - 100 * (1 + 5.0 / 30)) < 1e-9)
        #expect(abs(brzycki.kilograms - 112.5) < 1e-9)
    }

    @Test func singleRepIsTheWeightLifted() throws {
        let load = try #require(Weight(kilograms: 100))
        #expect(
            EstimatedOneRepMax.estimate(weight: load, reps: 1, formula: .epley)?.kilograms == 100)
        #expect(
            EstimatedOneRepMax.estimate(weight: load, reps: 1, formula: .brzycki)?.kilograms == 100)
    }

    @Test func onlyOneToTenRepsGetAnEstimate() throws {
        let load = try #require(Weight(kilograms: 100))
        for formula in [OneRepMaxFormula.epley, .brzycki] {
            for reps in [0, 11, -1, 37] {
                #expect(
                    EstimatedOneRepMax.estimate(weight: load, reps: reps, formula: formula) == nil)
            }
            #expect(EstimatedOneRepMax.estimate(weight: load, reps: 10, formula: formula) != nil)
        }
    }

    @Test func noEstimateForZeroOrNegativeLoad() throws {
        for kilograms in [0.0, -10] {
            let load = try #require(Weight(kilograms: kilograms))
            #expect(EstimatedOneRepMax.estimate(weight: load, reps: 5, formula: .epley) == nil)
            #expect(EstimatedOneRepMax.estimate(weight: load, reps: 5, formula: .brzycki) == nil)
        }
    }
}
