import Foundation
import Testing

@testable import OvraCore

@Suite struct FixtureLoaderTests {
    @Test func demoLifterFixtureLoadsFromRepoRoot() throws {
        let json = try JSONSerialization.jsonObject(with: Fixtures.data("demo_lifter"))
        let root = try #require(json as? [String: Any])
        let profile = try #require(root["profile"] as? [String: Any])
        #expect(profile["display_units"] as? String == "lb")
    }

    @Test func missingFixtureThrowsInsteadOfCrashing() {
        #expect(throws: Fixtures.NotFound.self) {
            try Fixtures.url("does_not_exist")
        }
    }

    @Test func packageVersionIsSet() {
        #expect(!OvraCore.version.isEmpty)
    }
}
