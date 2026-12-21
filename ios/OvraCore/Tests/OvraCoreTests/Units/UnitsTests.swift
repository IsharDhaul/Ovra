import Foundation
import Testing

@testable import OvraCore

/// R1 guards for kg/lb conversion and display (docs/features/units.md, AC1–AC4, AC9, AC10, AC12, AC13).
@Suite struct UnitsTests {
    @Test func poundIsExactly0_45359237Kilograms() throws {
        #expect(Weight.kilogramsPerPound == 0.45359237)
        let pound = try #require(Weight(1, .lb))
        #expect(pound.kilograms == 0.45359237)
        let kilogram = try #require(Weight(1, .kg))
        #expect(kilogram.value(in: .lb) == 1 / 0.45359237)
        #expect(kilogram.value(in: .kg) == 1)
    }

    @Test func lbToKgToLbRoundTripsExactly() throws {
        let step = try Step(.total(0.25), unit: .lb)
        var misses: [Double] = []
        for quarter in 0...4000 {
            let entered = Double(quarter) / 4
            let stored = try #require(Weight(entered, .lb))
            let back = stored.value(in: .lb)
            if abs(back - entered) >= 1e-9 || step.nearest(to: stored).value != entered {
                misses.append(entered)
            }
        }
        #expect(misses.isEmpty)
    }

    @Test func kgToLbToKgRoundTripsExactly() throws {
        let step = try Step(.total(0.25), unit: .kg)
        var misses: [Double] = []
        for quarter in 0...2000 {
            let entered = Double(quarter) / 4
            let stored = try #require(Weight(entered, .kg))
            let viaPounds = try #require(Weight(stored.value(in: .lb), .lb))
            let back = viaPounds.value(in: .kg)
            if abs(back - entered) >= 1e-9 || step.nearest(to: viaPounds).value != entered {
                misses.append(entered)
            }
        }
        #expect(misses.isEmpty)
    }

    @Test func demoLifterWeightsShowAs225And60() throws {
        let lifter = try JSONDecoder().decode(DemoLifter.self, from: Fixtures.data("demo_lifter"))
        let sets = lifter.workouts.flatMap(\.sets)
        let bench = try #require(sets.first { $0.exercise == "barbell_bench_press" })
        let press = try #require(sets.first { $0.exercise == "dumbbell_shoulder_press" })

        let plates = try Step(.perSide(2.5), unit: .lb)
        let dumbbells = try Step(
            .nextAvailable(Array(stride(from: 5.0, through: 100, by: 5))), unit: .lb)

        let benchShown = plates.nearest(to: try #require(Weight(kilograms: bench.weightKg)))
        let pressShown = dumbbells.nearest(to: try #require(Weight(kilograms: press.weightKg)))
        #expect(benchShown.value == 225)
        #expect(benchShown.unit == .lb)
        #expect(pressShown.value == 60)
        #expect(pressShown.unit == .lb)
    }

    @Test func displayRoundsToPlateStepWithoutChangingStoredValue() throws {
        let stored = try #require(Weight(kilograms: 102.06))
        let shown = try Step(.perSide(2.5), unit: .lb).nearest(to: stored)
        #expect(shown.value == 225)
        #expect(shown.unit == .lb)
        #expect(stored.kilograms == 102.06)
        #expect(shown.weight.kilograms == 225 * 0.45359237)
    }

    @Test func conversionFactorLivesInOnePlace() throws {
        let sources = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()  // Units
            .deletingLastPathComponent()  // OvraCoreTests
            .deletingLastPathComponent()  // Tests
            .deletingLastPathComponent()  // OvraCore package
            .appendingPathComponent("Sources/OvraCore")
        let files = try #require(
            FileManager.default.enumerator(at: sources, includingPropertiesForKeys: nil))
        var withFactor: [String] = []
        var withInverse: [String] = []
        for case let url as URL in files where url.pathExtension == "swift" {
            let text = try String(contentsOf: url, encoding: .utf8)
            let name =
                url.deletingLastPathComponent().lastPathComponent + "/" + url.lastPathComponent
            if text.contains("0.45359237") { withFactor.append(name) }
            if text.contains("2.2046") { withInverse.append(name) }
        }
        #expect(withFactor == ["Units/Weight.swift"])
        #expect(withInverse.isEmpty)
    }

    @Test func nonFiniteWeightIsRejected() {
        #expect(Weight(kilograms: .nan) == nil)
        #expect(Weight(kilograms: .infinity) == nil)
        #expect(Weight(.nan, .lb) == nil)
        #expect(Weight(-.infinity, .kg) == nil)
        #expect(Weight(kilograms: 0) != nil)
        #expect(Weight(-18.14, .kg) != nil)
    }

    @Test func loggedSetShowsWhatWasEntered() throws {
        let plates = try Step(.perSide(2.5), unit: .lb)
        for entered in [225.0, 222.0] {
            let stored = try #require(Weight(entered, .lb))
            let shown = LoggedWeight.displayValue(
                of: stored, enteredIn: .lb, shownIn: .lb, step: plates)
            #expect(shown == entered)
        }
    }

    @Test func loggedSetRoundsToStepAfterUnitSwitch() throws {
        let plates = try Step(.perSide(2.5), unit: .lb)
        let stored = try #require(Weight(100, .kg))
        #expect(
            LoggedWeight.displayValue(of: stored, enteredIn: .kg, shownIn: .lb, step: plates) == 220
        )
        #expect(
            LoggedWeight.displayValue(of: stored, enteredIn: nil, shownIn: .lb, step: plates) == 220
        )
    }
}

/// The parts of fixtures/demo_lifter.json these tests read.
private struct DemoLifter: Decodable {
    struct Workout: Decodable {
        let sets: [LoggedSet]
    }

    struct LoggedSet: Decodable {
        let exercise: String
        let weightKg: Double

        enum CodingKeys: String, CodingKey {
            case exercise
            case weightKg = "weight_kg"
        }
    }

    let workouts: [Workout]
}
