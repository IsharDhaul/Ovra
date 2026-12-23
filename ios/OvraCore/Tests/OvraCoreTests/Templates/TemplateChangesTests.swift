import Foundation
import Testing

@testable import OvraCore

/// "Update the template too?": what a finished workout changed (docs/features/templates.md,
/// AC19–AC28).
@Suite struct TemplateChangesTests {
    private let bench = "barbell_bench_press"
    private let fly = "cable_fly"
    private let raise = "dumbbell_lateral_raise"
    private let pushdown = "cable_triceps_pushdown"
    private let curl = "dumbbell_curl"

    /// A template of these exercises, 3 sets each, with optional superset groups.
    private func template(_ slugs: [String], groups: [Int?] = []) throws -> Template {
        try TemplateSamples.template(
            slugs.enumerated().map { index, slug in
                try TemplateSamples.exercise(
                    slug, at: index, group: index < groups.count ? groups[index] : nil)
            })
    }

    /// `done` ticked working sets, after `warmups` ticked warm-ups and before `unticked` ones.
    private func logged(
        _ slug: String, done: Int = 3, warmups: Int = 0, unticked: Int = 0, group: Int? = nil
    ) throws -> LoggedExercise {
        let sets = (0..<(warmups + done + unticked)).map { position in
            LoggedSet(
                position: position, kind: position < warmups ? .warmup : .working,
                isDone: position < warmups + done)
        }
        return LoggedExercise(
            exerciseID: try TemplateSamples.exerciseID(slug), supersetGroup: group, sets: sets)
    }

    private func id(_ slug: String) throws -> ExerciseID { try TemplateSamples.exerciseID(slug) }

    // AC19
    @Test func unchangedWorkoutHasNoChanges() throws {
        let template = try template([bench, raise, pushdown], groups: [nil, 1, 1])
        let workout = [
            try logged(bench), try logged(raise, group: 1), try logged(pushdown, group: 1),
        ]
        #expect(TemplateChanges.between(template: template, workout: workout) == [])
    }

    // AC20
    @Test func swappedExerciseIsRemovedPlusAdded() throws {
        let changes = TemplateChanges.between(
            template: try template([bench, fly, curl]),
            workout: [try logged(bench), try logged(raise), try logged(curl)])
        #expect(changes == [.removed(try id(fly)), .added(try id(raise), position: 1)])
    }

    // AC21
    @Test func setCountCountsWorkingRounds() throws {
        let extraSet = TemplateChanges.between(
            template: try template([bench]), workout: [try logged(bench, done: 4, warmups: 2)])
        #expect(extraSet == [.setCountChanged(try id(bench), from: 3, to: 4)])

        let leftAndRight = (0..<6).map {
            LoggedSet(position: $0 / 2, kind: .working, isDone: true)
        }
        let oneArm = "dumbbell_row"
        let rounds = TemplateChanges.between(
            template: try template([oneArm]),
            workout: [LoggedExercise(exerciseID: try id(oneArm), sets: leftAndRight)])
        #expect(rounds == [])
    }

    // AC22
    @Test func exerciseWithNoWorkingSetsIsRemoved() throws {
        let changes = TemplateChanges.between(
            template: try template([bench, fly, curl]),
            workout: [
                try logged(bench), try logged(raise, done: 0, warmups: 2),
                try logged(fly, done: 0, warmups: 2), try logged(curl, done: 0),
            ])
        #expect(changes == [.removed(try id(fly)), .removed(try id(curl))])
    }

    // AC23
    @Test func reorderIsReportedOnce() throws {
        let changes = TemplateChanges.between(
            template: try template([bench, fly, curl]),
            workout: [try logged(curl), try logged(fly), try logged(bench)])
        #expect(changes == [.reordered])
    }

    // AC24
    @Test func supersetChangeComparesPartnersNotNumbers() throws {
        let plain = try template([bench, fly, curl])
        let paired = try template([bench, fly, curl], groups: [nil, 1, 1])

        let newPair = [try logged(bench), try logged(fly, group: 1), try logged(curl, group: 1)]
        #expect(
            TemplateChanges.between(template: plain, workout: newPair)
                == [.supersetChanged(try id(fly)), .supersetChanged(try id(curl))])
        let unpaired = [try logged(bench), try logged(fly), try logged(curl)]
        #expect(
            TemplateChanges.between(template: paired, workout: unpaired)
                == [.supersetChanged(try id(fly)), .supersetChanged(try id(curl))])

        let renumbered = [try logged(bench), try logged(fly, group: 7), try logged(curl, group: 7)]
        #expect(TemplateChanges.between(template: paired, workout: renumbered) == [])

        let pairedWithNew = [
            try logged(bench), try logged(fly), try logged(curl, group: 1),
            try logged(raise, group: 1),
        ]
        #expect(
            TemplateChanges.between(template: plain, workout: pairedWithNew)
                == [.added(try id(raise), position: 3)])
        let partnerSkipped = [try logged(bench), try logged(fly, group: 1)]
        #expect(
            TemplateChanges.between(template: paired, workout: partnerSkipped)
                == [.removed(try id(curl))])
    }

    // AC25
    @Test func repeatedExerciseInWorkoutAddsItsRounds() throws {
        let changes = TemplateChanges.between(
            template: try template([bench, fly]),
            workout: [try logged(bench), try logged(fly), try logged(bench, done: 2)])
        #expect(changes == [.setCountChanged(try id(bench), from: 3, to: 5)])
    }

    // AC26
    @Test func changesComeInAFixedOrder() throws {
        let changes = TemplateChanges.between(
            template: try template([bench, fly, raise, pushdown]),
            workout: [
                try logged(curl), try logged(pushdown, group: 1),
                try logged(raise, done: 4, group: 1), try logged(bench),
            ])
        #expect(
            changes == [
                .removed(try id(fly)),
                .added(try id(curl), position: 0),
                .supersetChanged(try id(pushdown)),
                .setCountChanged(try id(raise), from: 3, to: 4),
                .supersetChanged(try id(raise)),
                .reordered,
            ])
    }

    // AC27
    @Test func untickedSetsDoNotCount() throws {
        let template = try template([bench, fly])
        let skippedLast = [try logged(bench, done: 2, unticked: 1), try logged(fly)]
        #expect(
            TemplateChanges.between(template: template, workout: skippedLast)
                == [.setCountChanged(try id(bench), from: 3, to: 2)])
        let skippedAll = [try logged(bench, done: 0, unticked: 3), try logged(fly)]
        #expect(
            TemplateChanges.between(template: template, workout: skippedAll)
                == [.removed(try id(bench))])
    }

    // AC28
    @Test func workoutWithNothingDoneHasNoChanges() throws {
        let template = try template([bench, fly])
        #expect(TemplateChanges.between(template: template, workout: []) == [])
        let nothingTicked = [try logged(bench, done: 0, warmups: 1, unticked: 3)]
        #expect(TemplateChanges.between(template: template, workout: nothingTicked) == [])
    }
}
