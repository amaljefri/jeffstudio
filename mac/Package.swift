// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "JeffStudio",
    platforms: [.macOS(.v13)],
    targets: [
        .executableTarget(
            name: "JeffStudio",
            path: "Sources/JeffStudio",
            linkerSettings: [
                .linkedFramework("Carbon"),
                .linkedFramework("ScreenCaptureKit"),
                .linkedFramework("CoreAudio"),
                .linkedFramework("AudioToolbox"),
                .linkedFramework("AVFoundation"),
                .linkedFramework("Accelerate"),
            ]
        )
    ]
)
