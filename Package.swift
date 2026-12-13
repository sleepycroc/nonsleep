// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "NonSleep",
    platforms: [.macOS(.v13)],
    products: [
        .executable(name: "NonSleep", targets: ["NonSleep"])
    ],
    targets: [
        .target(name: "NonSleepCore"),
        .target(name: "NonSleepSystem", dependencies: ["NonSleepCore"]),
        .executableTarget(name: "NonSleep", dependencies: ["NonSleepCore", "NonSleepSystem"]),
        .testTarget(name: "NonSleepCoreTests", dependencies: ["NonSleepCore"]),
        .testTarget(name: "NonSleepSystemTests", dependencies: ["NonSleepSystem"]),
        .testTarget(name: "NonSleepTests", dependencies: ["NonSleep"]),
    ]
)
