// swift-tools-version: 6.4
// Copyright (c) 2026 RemoteiOS Contributors
// SPDX-License-Identifier: AGPL-3.0-or-later

import PackageDescription

let package = Package(
    name: "WebOSClient",
    platforms: [
        .iOS(.v27),
        // Host-testing support for `swift test` on macOS; shipping targets are iOS 27.0 only.
        .macOS(.v27)
    ],
    products: [
        .library(
            name: "WebOSClient",
            targets: ["WebOSClient"]
        )
    ],
    targets: [
        .target(
            name: "WebOSClient",
            swiftSettings: [
                .swiftLanguageMode(.v6)
            ]
        ),
        .testTarget(
            name: "WebOSClientTests",
            dependencies: ["WebOSClient"],
            swiftSettings: [
                .swiftLanguageMode(.v6)
            ]
        )
    ]
)
