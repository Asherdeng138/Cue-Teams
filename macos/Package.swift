// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "CueTeamsMac",
    platforms: [.macOS(.v13)],
    products: [.executable(name: "CueTeamsMac", targets: ["CueTeamsMac"])],
    targets: [
        .target(name: "CaptionCore"),
        .executableTarget(name: "CueTeamsMac", dependencies: ["CaptionCore"]),
        .testTarget(name: "CaptionCoreTests", dependencies: ["CaptionCore"])
    ]
)
