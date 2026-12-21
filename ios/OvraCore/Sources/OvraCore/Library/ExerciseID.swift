import Foundation

/// An exercise's id: a stable slug for library exercises (`barbell_bench_press`) or a lowercase
/// UUID made on the phone for custom ones. Any other string is not an id.
public struct ExerciseID: Hashable, Comparable, Sendable, CustomStringConvertible {
    public enum Kind: Sendable {
        case slug
        case uuid
    }

    public let rawValue: String
    public let kind: Kind

    /// Accepts a slug (`^[a-z0-9]+(_[a-z0-9]+)*$`) or a lowercase UUID; nil for anything else.
    public init?(_ rawValue: String) {
        if Self.isSlug(rawValue) {
            kind = .slug
        } else if let uuid = UUID(uuidString: rawValue), uuid.uuidString.lowercased() == rawValue {
            kind = .uuid
        } else {
            return nil
        }
        self.rawValue = rawValue
    }

    /// The id of a custom exercise, always written in lowercase.
    public init(uuid: UUID) {
        rawValue = uuid.uuidString.lowercased()
        kind = .uuid
    }

    public var description: String { rawValue }

    public static func < (lhs: ExerciseID, rhs: ExerciseID) -> Bool {
        lhs.rawValue < rhs.rawValue
    }

    private static func isSlug(_ string: String) -> Bool {
        let words = string.split(separator: "_", omittingEmptySubsequences: false)
        return words.allSatisfy { word in
            !word.isEmpty
                && word.unicodeScalars.allSatisfy {
                    ("a"..."z").contains($0) || ("0"..."9").contains($0)
                }
        }
    }
}

extension ExerciseID: Codable {
    public init(from decoder: any Decoder) throws {
        let container = try decoder.singleValueContainer()
        let string = try container.decode(String.self)
        guard let id = ExerciseID(string) else {
            throw ExerciseValidationError.invalidID(string)
        }
        self = id
    }

    public func encode(to encoder: any Encoder) throws {
        var container = encoder.singleValueContainer()
        try container.encode(rawValue)
    }
}
