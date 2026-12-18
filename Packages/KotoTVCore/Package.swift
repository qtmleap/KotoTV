// swift-tools-version: 6.0

import PackageDescription

let package = Package(
    name: "KotoTVCore",
    defaultLocalization: "ja",
    platforms: [
        .iOS(.v18),
        .macOS(.v15),
        .tvOS(.v18),
    ],
    products: [
        .library(
            name: "KotoTVCore",
            targets: ["KotoTVCore"],
        ),
    ],
    dependencies: [
        .package(url: "https://github.com/Alamofire/Alamofire.git", from: "5.10.0"),
        .package(url: "https://github.com/onevcat/Kingfisher.git", from: "8.0.0"),
        .package(url: "https://github.com/SwiftyBeaver/SwiftyBeaver.git", from: "2.0.0"),
    ],
    targets: [
        .target(
            name: "KotoTVCore",
            dependencies: [
                .product(name: "Alamofire", package: "Alamofire"),
                .product(name: "Kingfisher", package: "Kingfisher"),
                .product(name: "SwiftyBeaver", package: "SwiftyBeaver"),
            ],
            resources: [
                .process("Resources"),
            ],
            swiftSettings: [
                .enableUpcomingFeature("ExistentialAny"),
            ],
        ),
        .testTarget(
            name: "KotoTVCoreTests",
            dependencies: [
                "KotoTVCore",
                .product(name: "Alamofire", package: "Alamofire"),
            ],
        ),
    ],
)
