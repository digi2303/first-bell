// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "BellKit",
    platforms: [.macOS(.v14)],
    products: [
        .library(name: "BellGlance", targets: ["BellGlance"]),
        .library(name: "BellCore", targets: ["BellCore"]),
        .library(name: "BellMail", targets: ["BellMail"]),
        .library(name: "BellSummary", targets: ["BellSummary"])
    ],
    dependencies: [
        .package(url: "https://github.com/groue/GRDB.swift.git", exact: "7.12.1")
    ],
    targets: [
        .target(name: "BellGlance"),
        .target(name: "BellCore", dependencies: ["BellGlance", .product(name: "GRDB", package: "GRDB.swift")]),
        .target(name: "BellSummary", dependencies: ["BellCore"]),
        .target(name: "BellMail", dependencies: ["BellCore", "BellSummary"], resources: [.process("Resources")]),
        .testTarget(name: "BellGlanceTests", dependencies: ["BellGlance"]),
        .testTarget(name: "BellCoreTests", dependencies: ["BellCore", "BellGlance", .product(name: "GRDB", package: "GRDB.swift")]),
        .testTarget(name: "BellSummaryTests", dependencies: ["BellSummary"]),
        .testTarget(name: "BellMailTests", dependencies: ["BellMail"], resources: [.process("Fixtures")])
    ]
)
