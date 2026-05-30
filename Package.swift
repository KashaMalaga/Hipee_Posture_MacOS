// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "HipeePosture",
    platforms: [.macOS(.v14)],
    targets: [
        .executableTarget(
            name: "HipeePosture",
            path: "Sources/HipeePosture"
        )
    ]
)
