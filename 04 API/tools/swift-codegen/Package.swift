// swift-tools-version: 6.0
// Pins swift-openapi-generator for reproducible client generation via scripts/api/codegen.sh.
import PackageDescription

let package = Package(
    name: "swift-codegen",
    platforms: [
        .macOS(.v13),
    ],
    dependencies: [
        .package(
            url: "https://github.com/apple/swift-openapi-generator",
            exact: "1.14.4"
        ),
    ],
    targets: [
        .executableTarget(
            name: "swift-codegen-anchor",
            dependencies: []
        ),
    ]
)
