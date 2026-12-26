// swift-tools-version: 6.0
// Generated OpenAPI client for Kids-Games. Default isolation stays `nonisolated`
// (see .okf/engineering/swift-concurrency.md and .okf/api/ios-integration.md).
import PackageDescription

let package = Package(
    name: "KidsGamesAPIClient",
    platforms: [
        .iOS(.v18),
    ],
    products: [
        .library(
            name: "KidsGamesAPIClient",
            targets: ["KidsGamesAPIClient"]
        ),
    ],
    dependencies: [
        .package(
            url: "https://github.com/apple/swift-openapi-runtime",
            exact: "1.13.4"
        ),
        .package(
            url: "https://github.com/apple/swift-openapi-urlsession",
            exact: "1.4.0"
        ),
    ],
    targets: [
        .target(
            name: "KidsGamesAPIClient",
            dependencies: [
                .product(name: "OpenAPIRuntime", package: "swift-openapi-runtime"),
                .product(name: "OpenAPIURLSession", package: "swift-openapi-urlsession"),
            ]
        ),
    ]
)
