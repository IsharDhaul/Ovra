import Foundation

/// The Push, Pull and Legs templates that ship with Ovra, from `Resources/starter_templates.json`.
/// They are read-only: the app gives the lifter a `copy(id:)`.
public enum StarterTemplates {
    /// Push, Pull, Legs, in that order.
    public static func bundled() throws -> [Template] {
        guard
            let url = Bundle.module.url(forResource: "starter_templates", withExtension: "json")
        else {
            throw CocoaError(.fileNoSuchFile)
        }
        return try JSONDecoder().decode([Template].self, from: Data(contentsOf: url))
    }
}
