// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "Board",
    platforms: [
        .macOS(.v15)
    ],
    products: [
        .executable(name: "Board", targets: ["Board"])
    ],
    targets: [
        .executableTarget(
            name: "Board",
            path: "Sources/Board",
            resources: [
                .process("Resources")
            ],
            linkerSettings: [
                .linkedLibrary("sqlite3"),
                .linkedFramework("AppKit"),
                .linkedFramework("Carbon"),
                .linkedFramework("Security"),
                .linkedFramework("ServiceManagement"),
                .linkedFramework("UserNotifications")
            ]
        ),
        .testTarget(name: "BoardTests", dependencies: ["Board"])
    ]
)
