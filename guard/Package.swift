// swift-tools-version:6.0
import PackageDescription

let package = Package(
    name: "NotchGuardKit",
    platforms: [.macOS(.v14)],
    products: [
        .library(name: "GuardCore", targets: ["GuardCore"]),
        .library(name: "FocusCore", targets: ["FocusCore"]),
        .executable(name: "notchguardd", targets: ["notchguardd"]),
        .executable(name: "notchguardctl", targets: ["notchguardctl"]),
    ],
    targets: [
        .target(name: "GuardCore"),
        .target(name: "FocusCore", dependencies: ["GuardCore"]),
        .executableTarget(name: "notchguardd", dependencies: ["GuardCore"]),
        .executableTarget(name: "notchguardctl", dependencies: ["GuardCore"]),
        .testTarget(name: "GuardCoreTests", dependencies: ["GuardCore"]),
        .testTarget(name: "FocusCoreTests", dependencies: ["FocusCore", "GuardCore"]),
    ],
    swiftLanguageModes: [.v5]
)
