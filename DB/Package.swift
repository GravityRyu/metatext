// swift-tools-version:5.3

import PackageDescription

let package = Package(
    name: "DB",
    platforms: [
        .iOS("27.0"),
        .macOS(.v11)
    ],
    products: [
        .library(
            name: "DB",
            targets: ["DB"])
    ],
    dependencies: [
        .package(
            name: "GRDB",
            url: "https://github.com/feditext/GRDB.swift.git",
            .revision("3ceeed29f951c3b285c1599d91c92748c24a221c")),
        .package(path: "../Mastodon"),
        .package(path: "../Keychain"),
        .package(path: "../Secrets")
    ],
    targets: [
        .target(
            name: "DB",
            dependencies: ["GRDB", "Mastodon", "Secrets"]),
        .testTarget(
            name: "DBTests",
            dependencies: ["DB", "GRDB", "Mastodon", .product(name: "MockKeychain", package: "Keychain")])
    ]
)
