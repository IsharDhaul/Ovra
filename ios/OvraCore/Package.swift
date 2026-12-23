// swift-tools-version: 6.1
import PackageDescription

// OvraCore: every number and rule in Ovra (units, progression, 1RM, targets, day boundaries).
// Foundation only: no SwiftUI, UIKit, HealthKit or networking. See CLAUDE.md.
let package = Package(
    name: "OvraCore",
    platforms: [.iOS(.v18), .macOS(.v15)],
    products: [
        .library(name: "OvraCore", targets: ["OvraCore"])
    ],
    targets: [
        .target(
            name: "OvraCore",
            resources: [
                .copy("Resources/exercises.json"),
                .copy("Resources/starter_templates.json"),
            ]),
        .testTarget(name: "OvraCoreTests", dependencies: ["OvraCore"]),
    ],
    swiftLanguageModes: [.v6]
)
