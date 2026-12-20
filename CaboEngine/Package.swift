// swift-tools-version:5.7
import PackageDescription

let package = Package(
    name: "CaboEngine",
    platforms: [.iOS(.v16), .macOS(.v12)],
    products: [
        .library(name: "CaboEngine", targets: ["CaboEngine"]),
    ],
    targets: [
        .target(name: "CaboEngine"),
        .testTarget(name: "CaboEngineTests", dependencies: ["CaboEngine"]),
    ]
)
