// swift-tools-version:6.2
import PackageDescription

let package = Package(
    name: "TakeOff",
    platforms: [.macOS(.v26)],
    products: [
        .library(name: "TakeOffCore", targets: ["TakeOffCore"]),
        .executable(name: "TakeOff", targets: ["TakeOff"]),
    ],
    targets: [
        .target(name: "TakeOffCore"),
        .executableTarget(name: "TakeOff", dependencies: ["TakeOffCore"]),
        .testTarget(name: "TakeOffCoreTests", dependencies: ["TakeOffCore"]),
        .testTarget(name: "TakeOffTests", dependencies: ["TakeOffCore", "TakeOff"]),
    ],
    swiftLanguageModes: [.v6]
)
