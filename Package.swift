// swift-tools-version:5.9
// The app is built from Philidor.xcodeproj. This package only exists so the pure-Swift core
// (chess rules, computer opponent, progress) can be compiled and tested with `swift test`, on any platform.
import PackageDescription

let package = Package(
    name: "PhilidorCore",
    targets: [
        .target(name: "PhilidorCore", path: "Philidor/Core"),
        .testTarget(
            name: "PhilidorCoreTests",
            dependencies: ["PhilidorCore"],
            path: "Tests/PhilidorCoreTests",
            exclude: ["legal-move-counts.json"]
        ),
    ]
)
