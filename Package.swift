// swift-tools-version:5.10
import PackageDescription

let package = Package(
    name: "PomoTrack",
    platforms: [.macOS(.v14)],
    targets: [
        .executableTarget(name: "PomoTrack", path: "Sources/PomoTrack"),
        .testTarget(name: "PomoTrackTests", dependencies: ["PomoTrack"], path: "Tests/PomoTrackTests"),
    ]
)
