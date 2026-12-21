import Foundation

/// STUB: signatures only, so the acceptance tests compile and fail one by one.
struct NotBuilt: Error {}

public struct Template: Identifiable, Hashable, Sendable {
    public static let maxNameLength = 60

    public let id: UUID
    public let name: String
    public let notes: String
    public let exercises: [TemplateExercise]

    public init(id: UUID, name: String, notes: String, exercises: [TemplateExercise]) throws {
        throw NotBuilt()
    }

    public func copy(id: UUID) -> Template { self }

    public func checkExercisesExist(library: ExerciseLibrary, customExercises: [Exercise]) throws {
        throw NotBuilt()
    }
}

extension Template: Codable {
    public init(from decoder: any Decoder) throws { throw NotBuilt() }
    public func encode(to encoder: any Encoder) throws { throw NotBuilt() }
}
