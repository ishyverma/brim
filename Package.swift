// swift-tools-version: 6.2
import PackageDescription

let package = Package(
    name: "Brim",
    platforms: [.macOS(.v15)],
    targets: [
        // Search, maths and language parsing. No UI, so it can be tested and benchmarked.
        .target(name: "BrimCore"),
        .executableTarget(
            name: "Brim",
            dependencies: ["BrimCore"],
            swiftSettings: [.defaultIsolation(MainActor.self), .enableUpcomingFeature("NonisolatedNonsendingByDefault")]
        ),
        .executableTarget(name: "brim-bench", dependencies: ["BrimCore"]),
        .testTarget(name: "BrimCoreTests", dependencies: ["BrimCore"]),
    ]
)
