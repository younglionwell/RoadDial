// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "RoadDialCore",
    products: [.library(name: "RoadDialCore", targets: ["RoadDialCore"])],
    targets: [
        .target(name: "RoadDialCore", path: "Core"),
        .testTarget(name: "RoadDialCoreTests", dependencies: ["RoadDialCore"], path: "Tests")
    ]
)
