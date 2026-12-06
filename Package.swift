// swift-tools-version: 6.2
import PackageDescription

let package = Package(
    name: "Rebar",
    platforms: [.macOS(.v26)],
    targets: [
        // Rules and data logic with no SwiftUI, so tests run without the app.
        .target(name: "RebarKit"),
        .executableTarget(
            name: "Rebar",
            dependencies: ["RebarKit"],
            // App code runs on the main thread unless you say otherwise.
            swiftSettings: [.defaultIsolation(MainActor.self)]
        ),
        .testTarget(name: "RebarKitTests", dependencies: ["RebarKit"]),
    ]
)
