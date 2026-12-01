// swift-tools-version: 6.2
import PackageDescription

let package = Package(
    name: "PureEditor",
    platforms: [
        .macOS(.v14)
    ],
    products: [
        .executable(name: "PureEditor", targets: ["PureEditorApp"]),
        .library(name: "PureEditorCore", targets: ["PureEditorCore"])
    ],
    targets: [
        .target(
            name: "PureEditorCore",
            path: "Sources/PureEditorCore"
        ),
        .executableTarget(
            name: "PureEditorApp",
            dependencies: ["PureEditorCore"],
            path: "Sources/PureEditorApp",
            swiftSettings: [
                .defaultIsolation(MainActor.self)
            ]
        ),
        .testTarget(
            name: "PureEditorCoreTests",
            dependencies: ["PureEditorCore"],
            path: "Tests/PureEditorCoreTests"
        )
    ]
)
