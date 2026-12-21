import Foundation
import Testing

@testable import OvraCore

/// R1 guards for rounding to a loadable weight and stepping up (docs/features/units.md, AC5–AC8,
/// AC10, AC11).
@Suite struct StepTests {
    @Test func progressionIncrementUsesDisplayUnit() throws {
        let plates = try Step(.perSide(2.5), unit: .lb)
        let bench = try #require(Weight(kilograms: 102.06))
        let next = try #require(plates.next(after: bench))
        #expect(next.value == 230)
        #expect(next.unit == .lb)

        let kgPlates = try Step(.perSide(1.25), unit: .kg)
        #expect(kgPlates.next(after: try kilograms(100))?.value == 102.5)

        let machine = try Step(.total(5), unit: .lb)
        #expect(machine.next(after: try pounds(100))?.value == 105)
    }

    @Test func nextIsOneStepAboveWhatTheLifterSees() throws {
        let plates = try Step(.perSide(2.5), unit: .lb)
        #expect(plates.next(after: try pounds(223))?.value == 230)
        let stored = try #require(Weight(kilograms: 102.05))
        #expect(plates.nearest(to: stored).value == 225)
        #expect(plates.next(after: stored)?.value == 230)
    }

    @Test func roundingHappensInTheStepsUnit() throws {
        let step = try Step(.total(2.5), unit: .kg)
        let nearest = step.nearest(to: try kilograms(20))
        #expect(nearest.value == 20)
        #expect(nearest.unit == .kg)
        let next = try #require(step.next(after: try kilograms(20)))
        #expect(next.value == 22.5)
        #expect(next.unit == .kg)
    }

    @Test func dumbbellStepGoesToNextAvailableSize() throws {
        let dumbbells = try Step(.nextAvailable([10, 12.5, 15, 20, 25]), unit: .lb)
        #expect(dumbbells.next(after: try pounds(15))?.value == 20)
        #expect(dumbbells.next(after: try pounds(17))?.value == 20)
        #expect(dumbbells.nearest(to: try pounds(13)).value == 12.5)
    }

    @Test func nextAfterLargestSizeIsNil() throws {
        let dumbbells = try Step(.nextAvailable([10, 12.5, 15, 20, 25]), unit: .lb)
        #expect(dumbbells.next(after: try pounds(24)) == nil)
        #expect(dumbbells.next(after: try pounds(25)) == nil)
    }

    @Test func halfwayRoundsDownToTheLighterLoadDespiteFloatingPointError() throws {
        let step = try Step(.total(5), unit: .lb)
        #expect(step.nearest(to: try pounds(227.5)).value == 225)
        #expect(step.nearest(to: try pounds(227.5 + 1e-12)).value == 225)
        #expect(step.nearest(to: try pounds(227.5 - 1e-12)).value == 225)
        #expect(step.nearest(to: try pounds(227.6)).value == 230)
        #expect(step.nearest(to: try pounds(227.4)).value == 225)
        #expect(step.nearest(to: try pounds(230 - 1e-12)).value == 230)
    }

    @Test func assistanceRoundsSymmetricallyAndStepsTowardLessAssistance() throws {
        let step = try Step(.total(5), unit: .lb)
        let assisted = try #require(Weight(kilograms: -18.14))
        #expect(step.nearest(to: assisted).value == -40)
        #expect(step.next(after: assisted)?.value == -35)
        #expect(step.nearest(to: try pounds(-37.5)).value == -40)
        #expect(step.nearest(to: try pounds(0)).value == 0)
        #expect(step.next(after: try pounds(0))?.value == 5)
    }

    @Test func invalidStepsAreRejected() throws {
        let invalid: [Step.Kind] = [
            .total(0), .total(-5), .perSide(.nan), .perSide(.infinity),
            .nextAvailable([]), .nextAvailable([10, 0]), .nextAvailable([-5, 10]),
            .nextAvailable([10, .nan]),
        ]
        for kind in invalid {
            #expect(throws: StepError.self) { try Step(kind, unit: .lb) }
        }
        let tidied = try Step(.nextAvailable([25, 10, 10, 15]), unit: .lb)
        #expect(tidied.kind == .nextAvailable([10, 15, 25]))
    }

    @Test func stepJSONMatchesContractShape() throws {
        let cases: [(Step, NSDictionary)] = [
            (try Step(.perSide(2.5), unit: .lb), ["kind": "per_side", "value": 2.5, "unit": "lb"]),
            (try Step(.total(5), unit: .kg), ["kind": "total", "value": 5, "unit": "kg"]),
            (
                try Step(.nextAvailable([5, 10, 12.5]), unit: .lb),
                ["kind": "next_available", "sizes": [5, 10, 12.5], "unit": "lb"]
            ),
        ]
        for (step, expected) in cases {
            let data = try JSONEncoder().encode(step)
            let object = try #require(try JSONSerialization.jsonObject(with: data) as? NSDictionary)
            #expect(object == expected)
            #expect(try JSONDecoder().decode(Step.self, from: data) == step)
        }

        let invalid = [
            #"{"kind":"total","value":0,"unit":"lb"}"#,
            #"{"kind":"next_available","sizes":[],"unit":"lb"}"#,
            #"{"kind":"plates","value":2.5,"unit":"lb"}"#,
            #"{"kind":"per_side","value":2.5,"unit":"stone"}"#,
        ]
        for json in invalid {
            #expect(throws: (any Error).self) {
                try JSONDecoder().decode(Step.self, from: Data(json.utf8))
            }
        }
    }
}

private func pounds(_ value: Double) throws -> Weight {
    try #require(Weight(value, .lb))
}

private func kilograms(_ value: Double) throws -> Weight {
    try #require(Weight(value, .kg))
}
