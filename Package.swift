// swift-tools-version:5.9
// The app is built from Bobby.xcodeproj. This package only exists so the pure-Swift core
// (chess rules, computer opponent, progress) can be compiled and tested with `swift test`, on any platform.
import PackageDescription

let package = Package(
    name: "BobbyCore",
    targets: [
        .target(name: "BobbyCore", path: "Bobby/Core"),
        .testTarget(
            name: "BobbyCoreTests",
            dependencies: ["BobbyCore"],
            path: "Tests/BobbyCoreTests",
            exclude: ["legal-move-counts.json"]
        ),
    ]
)
