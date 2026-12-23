import Foundation

/// Contract JSON. Decoding is strict: an unknown key or a missing required field is an error, so a
/// typo in a starter or a contract mismatch with the backend is caught instead of ignored.
extension Template: Codable {
    enum CodingKeys: String, CodingKey, CaseIterable {
        case id
        case name
        case notes
        case exercises
    }

    enum ExerciseKeys: String, CodingKey, CaseIterable {
        case exerciseID = "exercise_id"
        case position
        case targetSets = "target_sets"
        case repMin = "rep_min"
        case repMax = "rep_max"
        case restSeconds = "rest_seconds"
        case supersetGroup = "superset_group"

        static let required: [ExerciseKeys] = [.exerciseID, .position, .targetSets]
    }

    public init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let idString = try container.decodeIfPresent(String.self, forKey: .id)
        let label = idString ?? "template"
        try Self.checkKeys(of: decoder, required: CodingKeys.allCases, template: label)

        let rawID = try container.decode(String.self, forKey: .id)
        guard let id = UUID(uuidString: rawID), id.uuidString.lowercased() == rawID else {
            throw TemplateValidationError.invalidID(rawID)
        }
        var list = try container.nestedUnkeyedContainer(forKey: .exercises)
        var exercises: [TemplateExercise] = []
        while !list.isAtEnd {
            exercises.append(try Self.exercise(from: list.superDecoder(), template: label))
        }
        try self.init(
            id: id,
            name: container.decode(String.self, forKey: .name),
            notes: container.decode(String.self, forKey: .notes),
            exercises: exercises)
    }

    public func encode(to encoder: any Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(id.uuidString.lowercased(), forKey: .id)
        try container.encode(name, forKey: .name)
        try container.encode(notes, forKey: .notes)
        var list = container.nestedUnkeyedContainer(forKey: .exercises)
        for exercise in exercises {
            var item = list.nestedContainer(keyedBy: ExerciseKeys.self)
            try item.encode(exercise.exerciseID, forKey: .exerciseID)
            try item.encode(exercise.position, forKey: .position)
            try item.encode(exercise.targetSets, forKey: .targetSets)
            // Written as null rather than left out, so every contract key is always present.
            try item.encode(exercise.repMin, forKey: .repMin)
            try item.encode(exercise.repMax, forKey: .repMax)
            try item.encode(exercise.restSeconds, forKey: .restSeconds)
            try item.encode(exercise.supersetGroup, forKey: .supersetGroup)
        }
    }

    private static func exercise(
        from decoder: any Decoder, template: String
    ) throws -> TemplateExercise {
        try checkKeys(of: decoder, required: ExerciseKeys.required, template: template)
        let container = try decoder.container(keyedBy: ExerciseKeys.self)
        let rawID = try container.decode(String.self, forKey: .exerciseID)
        guard let exerciseID = ExerciseID(rawID) else {
            throw TemplateValidationError.invalidExerciseID(template: template, value: rawID)
        }
        return TemplateExercise(
            exerciseID: exerciseID,
            position: try container.decode(Int.self, forKey: .position),
            targetSets: try container.decode(Int.self, forKey: .targetSets),
            repMin: try container.decodeIfPresent(Int.self, forKey: .repMin),
            repMax: try container.decodeIfPresent(Int.self, forKey: .repMax),
            restSeconds: try container.decodeIfPresent(Int.self, forKey: .restSeconds),
            supersetGroup: try container.decodeIfPresent(Int.self, forKey: .supersetGroup))
    }

    /// Every key in the object must be one of `Key`'s cases, and every required one present.
    private static func checkKeys<Key: CodingKey & CaseIterable>(
        of decoder: any Decoder, required: [Key], template: String
    ) throws {
        let present = Set(try decoder.container(keyedBy: AnyKey.self).allKeys.map(\.stringValue))
        let known = Set(Key.allCases.map(\.stringValue))
        if let unknown = present.subtracting(known).min() {
            throw TemplateValidationError.unknownKey(template: template, key: unknown)
        }
        for key in required where !present.contains(key.stringValue) {
            throw TemplateValidationError.missingField(template: template, field: key.stringValue)
        }
    }
}

/// Matches any key, so unknown ones can be seen.
private struct AnyKey: CodingKey {
    let stringValue: String
    var intValue: Int? { nil }

    init(stringValue: String) { self.stringValue = stringValue }
    init?(intValue: Int) { nil }
}
