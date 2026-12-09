// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "Tabby",
    platforms: [.macOS(.v14)],
    targets: [
        .executableTarget(
            name: "Tabby",
            path: "Sources/Tabby",
            swiftSettings: [.unsafeFlags(["-swift-version", "5"])],
            linkerSettings: [
                .linkedFramework("AppKit"),
                .linkedFramework("ScreenCaptureKit"),
                .linkedFramework("Carbon"),
            ]
        )
    ]
)
