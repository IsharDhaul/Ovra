import Foundation

/// Loads the shared JSON fixtures in the repo's top-level `fixtures/` folder, the same files the
/// backend tests use. Found by walking up from this source file, so it works under `swift test`
/// on any machine without copying the files into the package.
enum Fixtures {
    struct NotFound: Error, CustomStringConvertible {
        let name: String
        var description: String { "fixtures/\(name).json not found above \(#filePath)" }
    }

    static func url(_ name: String, from filePath: String = #filePath) throws -> URL {
        var directory = URL(fileURLWithPath: filePath).deletingLastPathComponent()
        while directory.path != "/" {
            let candidate = directory.appendingPathComponent("fixtures/\(name).json")
            if FileManager.default.fileExists(atPath: candidate.path) {
                return candidate
            }
            directory.deleteLastPathComponent()
        }
        throw NotFound(name: name)
    }

    static func data(_ name: String) throws -> Data {
        try Data(contentsOf: url(name))
    }
}
