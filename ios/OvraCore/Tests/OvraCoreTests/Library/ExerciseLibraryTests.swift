import Foundation
import Testing

@testable import OvraCore

/// The bundled list of library exercises (docs/features/exercise-library.md, AC1–AC10, AC14).
@Suite struct ExerciseLibraryTests {
    let library: ExerciseLibrary

    init() throws {
        library = try ExerciseLibrary.bundled()
    }

    // AC1
    @Test func bundledLibraryLoadsAboutEightyExercises() {
        #expect((75...85).contains(library.exercises.count))
    }

    // AC2
    @Test func bundledIdsAreUniqueSlugs() {
        let ids = library.exercises.map(\.id)
        #expect(Set(ids).count == ids.count)
        for id in ids {
            #expect(id.kind == .slug, "\(id) is not a slug")
        }
    }

    // AC3
    @Test func bundledNamesAreUnique() {
        let keys = library.exercises.map {
            $0.name.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: nil)
        }
        #expect(Set(keys).count == keys.count)
        for exercise in library.exercises {
            #expect(
                !exercise.name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
                "\(exercise.id) has an empty name")
        }
    }

    // AC4
    @Test func everyExerciseHasPrimaryMusclesAndNoOverlap() {
        for exercise in library.exercises {
            let primary = exercise.primaryMuscles
            let secondary = exercise.secondaryMuscles
            #expect(!primary.isEmpty, "\(exercise.id) has no primary muscle")
            #expect(Set(primary).count == primary.count, "\(exercise.id) repeats a primary muscle")
            #expect(
                Set(secondary).count == secondary.count, "\(exercise.id) repeats a secondary muscle"
            )
            #expect(
                Set(primary).isDisjoint(with: secondary),
                "\(exercise.id) lists a muscle as both primary and secondary")
        }
    }

    // AC5
    @Test func libraryCoversEveryMuscleEquipmentAndPattern() {
        let primaryMuscles = Set(library.exercises.flatMap(\.primaryMuscles))
        #expect(primaryMuscles == Set(Muscle.allCases))

        let equipment = Set(library.exercises.map(\.equipment))
        #expect(equipment == Set(Equipment.allCases))

        // Exempt: carries are timed or distance work, which a reps-only Set can't log (decision 3).
        let exemptPatterns: Set<MovementPattern> = [.carry]
        let patterns = Set(library.exercises.map(\.movementPattern))
        #expect(patterns == Set(MovementPattern.allCases).subtracting(exemptPatterns))
    }

    // AC6
    @Test func bodyweightAndAssistedLiftsUseBodyweightLoad() throws {
        for exercise in library.exercises where exercise.equipment == .bodyweight {
            #expect(exercise.loadType == .bodyweight, "\(exercise.id) should be bodyweight load")
        }
        let bodyweightSlugs = [
            "pull_up", "chin_up", "dip", "push_up", "machine_assisted_pull_up",
            "machine_assisted_dip",
        ]
        for slug in bodyweightSlugs {
            let id = try #require(ExerciseID(slug))
            let exercise = try #require(library.exercise(id: id))
            #expect(exercise.loadType == .bodyweight, "\(slug) should be bodyweight load")
        }
    }

    // AC7
    @Test func libraryEntriesCarryNoUserSettings() {
        for exercise in library.exercises {
            #expect(!exercise.isCustom)
            #expect(exercise.basedOnExerciseID == nil)
        }
    }

    // AC8
    @Test func fixtureExerciseSlugsExistInLibrary() throws {
        let folder = try Fixtures.url("demo_lifter").deletingLastPathComponent()
        let files = try FileManager.default.contentsOfDirectory(
            at: folder, includingPropertiesForKeys: nil
        ).filter { $0.pathExtension == "json" }
        #expect(!files.isEmpty)

        var slugs: Set<String> = []
        for file in files {
            let json = try JSONSerialization.jsonObject(with: Data(contentsOf: file))
            collectExerciseValues(json, into: &slugs)
        }
        #expect(slugs.contains("barbell_bench_press"))
        for slug in slugs {
            let id = try #require(ExerciseID(slug), "\(slug) is not a valid exercise id")
            #expect(library.exercise(id: id) != nil, "\(slug) is used in fixtures/ but missing")
        }
    }

    // AC9
    @Test func everyShippedSlugStillExists() throws {
        let file = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .appendingPathComponent("Support/shipped_exercise_slugs.txt")
        let slugs = try String(contentsOf: file, encoding: .utf8)
            .split(whereSeparator: \.isNewline)
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty && !$0.hasPrefix("#") }
        #expect(slugs.count >= 80)
        for slug in slugs {
            let id = try #require(ExerciseID(slug), "\(slug) is not a valid exercise id")
            #expect(library.exercise(id: id) != nil, "shipped slug \(slug) was removed")
        }
    }

    // AC10
    @Test func libraryFileIsSortedById() throws {
        let json = try JSONSerialization.jsonObject(with: ExerciseLibrary.bundledData())
        let entries = try #require(json as? [[String: Any]])
        let ids = entries.compactMap { $0["id"] as? String }
        #expect(ids.count == entries.count)
        #expect(ids == ids.sorted())
    }

    // AC14
    @Test func lookupByIdReturnsExerciseOrNil() throws {
        let benchID = try #require(ExerciseID("barbell_bench_press"))
        let bench = try #require(library.exercise(id: benchID))
        #expect(bench.name == "Barbell bench press")
        #expect(bench.primaryMuscles == [.chest])
        #expect(bench.equipment == .barbell)
        #expect(bench.movementPattern == .horizontalPush)

        let unknownID = try #require(ExerciseID("barbell_moon_press"))
        #expect(library.exercise(id: unknownID) == nil)
        #expect(library.exercise(id: ExerciseID(uuid: UUID())) == nil)
    }
}

/// Collects every string stored under an `exercise` or `exercise_id` key, at any depth.
private func collectExerciseValues(_ json: Any, into slugs: inout Set<String>) {
    if let object = json as? [String: Any] {
        for (key, value) in object {
            if key == "exercise" || key == "exercise_id", let slug = value as? String {
                slugs.insert(slug)
            } else {
                collectExerciseValues(value, into: &slugs)
            }
        }
    } else if let array = json as? [Any] {
        for element in array {
            collectExerciseValues(element, into: &slugs)
        }
    }
}
