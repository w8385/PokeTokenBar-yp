// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "PokeTokenBar",
    platforms: [.macOS(.v14)],
    products: [
        .executable(name: "PokeTokenBar", targets: ["PokeTokenBar"]),
        .executable(name: "ptb", targets: ["ptb"]),
    ],
    targets: [
        .target(
            name: "PTBControl",
            path: "Sources/PTBControl"
        ),
        .executableTarget(
            name: "PokeTokenBar",
            dependencies: ["PTBControl"],
            path: "Sources/PokeTokenBar",
            linkerSettings: [.linkedLibrary("sqlite3")]
        ),
        .executableTarget(
            name: "ptb",
            dependencies: ["PTBControl"],
            path: "Sources/ptb"
        ),
        .testTarget(
            name: "PokeTokenBarTests",
            dependencies: ["PokeTokenBar", "PTBControl"],
            path: "Tests/PokeTokenBarTests",
            exclude: ["Fixtures/evolution-steps.json", "Fixtures/kanto-gym-catalog.json", "Fixtures/legendary-base-lines.json"],
            resources: [
                .copy("Fixtures/CodexFork"),
                .copy("Fixtures/CodexSubagent"),
            ]
        ),
    ]
)
