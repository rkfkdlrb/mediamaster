// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "MediaMaster",
    platforms: [.macOS(.v13)],
    targets: [
        // Planning and conversion logic (Foundation only).
        .target(name: "MediaCore"),
        // The drag-and-drop Mac app.
        .executableTarget(name: "MediaMaster", dependencies: ["MediaCore"]),
        // Command line runner, used by the build check.
        .executableTarget(name: "mmcli", dependencies: ["MediaCore"]),
    ]
)
