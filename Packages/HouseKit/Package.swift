// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "HouseKit",
    platforms: [
        .iOS(.v17),
        .macOS(.v14),
    ],
    products: [
        .library(name: "HouseDomain", targets: ["HouseDomain"]),
        .library(name: "HouseApplication", targets: ["HouseApplication"]),
        .library(name: "HouseExportFormats", targets: ["HouseExportFormats"]),
        .library(name: "HouseInfrastructure", targets: ["HouseInfrastructure"]),
    ],
    targets: [
        .target(name: "HouseDomain"),
        .target(name: "HouseApplication", dependencies: ["HouseDomain"]),
        .target(name: "HouseExportFormats", dependencies: ["HouseDomain"]),
        .target(
            name: "HouseInfrastructure",
            dependencies: ["HouseApplication", "HouseDomain", "HouseExportFormats"]
        ),
        .target(
            name: "HouseTestFixtures",
            dependencies: ["HouseDomain"],
            path: "Tests/HouseTestFixtures"
        ),
        .testTarget(
            name: "HouseDomainTests",
            dependencies: ["HouseDomain", "HouseTestFixtures"]
        ),
        .testTarget(
            name: "HouseApplicationTests",
            dependencies: [
                "HouseApplication",
                "HouseDomain",
                "HouseInfrastructure",
                "HouseTestFixtures",
            ]
        ),
        .testTarget(
            name: "HouseExportFormatsTests",
            dependencies: ["HouseExportFormats", "HouseDomain", "HouseTestFixtures"]
        ),
        .testTarget(
            name: "HouseInfrastructureTests",
            dependencies: [
                "HouseInfrastructure",
                "HouseApplication",
                "HouseDomain",
                "HouseExportFormats",
                "HouseTestFixtures",
            ]
        ),
    ]
)
