// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "GhostTab",
    platforms: [.macOS(.v14)],
    targets: [
        .executableTarget(
            name: "GhostTab",
            path: "Sources/GhostTab",
            swiftSettings: [.unsafeFlags(["-swift-version", "5"])],
            linkerSettings: [
                .linkedFramework("AppKit"),
                .linkedFramework("ScreenCaptureKit"),
                .linkedFramework("Carbon"),
            ]
        )
    ]
)
