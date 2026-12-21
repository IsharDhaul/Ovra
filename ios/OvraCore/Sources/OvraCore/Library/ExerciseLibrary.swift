import Foundation

/// The built-in exercises, loaded from `Resources/exercises.json` and checked before use.
/// docs/features/exercise-library.md describes the file's rules.
public struct ExerciseLibrary: Sendable {
    /// Every library exercise, sorted by id.
    public let exercises: [Exercise]
    private let byID: [ExerciseID: Exercise]

    /// The fields a library entry must have. `is_custom` and `based_on_exercise_id` are not
    /// written in the file: every entry is a library exercise.
    static let entryKeys: [String] = [
        "id", "name", "primary_muscles", "secondary_muscles", "equipment", "movement_pattern",
        "load_type", "is_unilateral",
    ]

    /// Loads and validates the library bundled with OvraCore.
    public static func bundled() throws -> ExerciseLibrary {
        try ExerciseLibrary(data: bundledData())
    }

    static func bundledData() throws -> Data {
        guard let url = Bundle.module.url(forResource: "exercises", withExtension: "json") else {
            throw CocoaError(.fileNoSuchFile)
        }
        return try Data(contentsOf: url)
    }

    /// Parses library JSON and rejects the whole file if any entry breaks a rule.
    public init(data: Data) throws {
        let entries: [[String: JSONValue]]
        do {
            entries = try JSONDecoder().decode([[String: JSONValue]].self, from: data)
        } catch {
            throw ExerciseValidationError.notAnArrayOfObjects
        }
        var byID: [ExerciseID: Exercise] = [:]
        var names: Set<String> = []
        for (index, entry) in entries.enumerated() {
            let exercise = try Self.exercise(from: entry, index: index)
            try exercise.validate()
            guard byID[exercise.id] == nil else {
                throw ExerciseValidationError.duplicateID(exercise.id.rawValue)
            }
            guard names.insert(Exercise.nameKey(exercise.name)).inserted else {
                throw ExerciseValidationError.duplicateName(
                    exercise: exercise.id.rawValue, name: exercise.name)
            }
            byID[exercise.id] = exercise
        }
        self.byID = byID
        exercises = byID.values.sorted { $0.id < $1.id }
    }

    /// The library exercise with this id, or nil (custom ids are never in the library).
    public func exercise(id: ExerciseID) -> Exercise? {
        byID[id]
    }

    // MARK: - Reading one entry

    private static func exercise(
        from entry: [String: JSONValue], index: Int
    ) throws(ExerciseValidationError) -> Exercise {
        var label = "entry \(index)"
        if case .string(let rawID) = entry["id"] {
            label = rawID
        }
        for key in entry.keys.sorted() where !entryKeys.contains(key) {
            throw .unknownKey(exercise: label, key: key)
        }
        for key in entryKeys where entry[key] == nil {
            throw .missingField(exercise: label, field: key)
        }
        let reader = EntryReader(entry: entry, label: label)
        let idString = try reader.string("id")
        guard let id = ExerciseID(idString), id.kind == .slug else {
            throw .invalidID(idString)
        }
        return Exercise(
            id: id,
            name: try reader.string("name"),
            primaryMuscles: try reader.enumList("primary_muscles"),
            secondaryMuscles: try reader.enumList("secondary_muscles"),
            equipment: try reader.enumValue("equipment"),
            movementPattern: try reader.enumValue("movement_pattern"),
            loadType: try reader.enumValue("load_type"),
            isUnilateral: try reader.bool("is_unilateral"),
            isCustom: false,
            basedOnExerciseID: nil
        )
    }
}

/// One JSON value, decoded strictly: `true` is a boolean, never the number 1.
enum JSONValue: Decodable, CustomStringConvertible {
    case null
    case bool(Bool)
    case number(Double)
    case string(String)
    case array([JSONValue])
    case object([String: JSONValue])

    init(from decoder: any Decoder) throws {
        let container = try decoder.singleValueContainer()
        if container.decodeNil() {
            self = .null
        } else if let bool = try? container.decode(Bool.self) {
            self = .bool(bool)
        } else if let number = try? container.decode(Double.self) {
            self = .number(number)
        } else if let string = try? container.decode(String.self) {
            self = .string(string)
        } else if let array = try? container.decode([JSONValue].self) {
            self = .array(array)
        } else {
            self = .object(try container.decode([String: JSONValue].self))
        }
    }

    var description: String {
        switch self {
        case .null: "null"
        case .bool(let bool): "\(bool)"
        case .number(let number): "\(number)"
        case .string(let string): string
        case .array(let array): "[" + array.map(\.description).joined(separator: ", ") + "]"
        case .object: "{…}"
        }
    }
}

/// Reads typed values from one JSON object, naming the entry and field in every error.
private struct EntryReader {
    let entry: [String: JSONValue]
    let label: String

    func string(_ field: String) throws(ExerciseValidationError) -> String {
        guard case .string(let string) = entry[field] else { throw invalid(field) }
        return string
    }

    func bool(_ field: String) throws(ExerciseValidationError) -> Bool {
        guard case .bool(let bool) = entry[field] else { throw invalid(field) }
        return bool
    }

    func enumValue<T: RawRepresentable>(
        _ field: String
    ) throws(ExerciseValidationError) -> T where T.RawValue == String {
        let raw = try string(field)
        guard let parsed = T(rawValue: raw) else { throw invalid(field, raw) }
        return parsed
    }

    func enumList<T: RawRepresentable>(
        _ field: String
    ) throws(ExerciseValidationError) -> [T] where T.RawValue == String {
        guard case .array(let elements) = entry[field] else { throw invalid(field) }
        var parsed: [T] = []
        for element in elements {
            guard case .string(let raw) = element, let value = T(rawValue: raw) else {
                throw invalid(field, element.description)
            }
            parsed.append(value)
        }
        return parsed
    }

    private func invalid(_ field: String, _ shown: String? = nil) -> ExerciseValidationError {
        .invalidValue(
            exercise: label, field: field, value: shown ?? entry[field]?.description ?? "null")
    }
}
