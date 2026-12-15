// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "QuickCapture",
    platforms: [
        .macOS(.v14)
    ],
    targets: [
        .target(
            name: "QuickCaptureCore",
            path: "Sources/QuickCaptureCore"
        ),
        .executableTarget(
            name: "QuickCaptureApp",
            dependencies: ["QuickCaptureCore"],
            path: "Sources/QuickCaptureApp"
        ),
        .testTarget(
            name: "QuickCaptureCoreTests",
            dependencies: ["QuickCaptureCore"],
            path: "Tests/QuickCaptureCoreTests"
        )
    ]
)
