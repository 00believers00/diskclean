// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "DiskCleanUI",
    platforms: [.macOS(.v13)],
    targets: [
        .executableTarget(
            name: "DiskCleanUI",
            path: "Sources/DiskCleanUI"
        )
    ],
    swiftLanguageVersions: [.v5]
)
