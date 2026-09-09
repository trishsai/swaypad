// swift-tools-version: 5.10
import PackageDescription

let package = Package(
    name: "Swaypad",
    platforms: [.macOS(.v14)],
    products: [
        .executable(name: "Swaypad", targets: ["Swaypad"]),
        .executable(name: "swaypad-hook", targets: ["swaypad-hook"]),
    ],
    targets: [
        .target(name: "SwaypadCore"),
        .executableTarget(name: "Swaypad", dependencies: ["SwaypadCore"]),
        .executableTarget(name: "swaypad-hook", dependencies: ["SwaypadCore"]),
        .testTarget(name: "SwaypadCoreTests", dependencies: ["SwaypadCore"]),
    ]
)
