// swift-tools-version: 5.10
import PackageDescription

let package = Package(
    name: "Swaypad",
    platforms: [.macOS(.v14)],
    products: [
        .executable(name: "Swaypad", targets: ["Swaypad"]),
        .executable(name: "swaypad-hook", targets: ["swaypad-hook"]),
        // Installed as Contents/Helpers/swaypad. The other name keeps it apart from the app on a
        // disk that ignores case.
        .executable(name: "swaypad-cli", targets: ["swaypad-cli"]),
    ],
    targets: [
        // Profiles, sessions and where they are kept. Foundation only, so the command line tool stays small.
        .target(name: "SwaypadModel"),
        .target(name: "SwaypadCore", dependencies: ["SwaypadModel"]),
        .executableTarget(name: "Swaypad", dependencies: ["SwaypadCore"]),
        .executableTarget(name: "swaypad-hook", dependencies: ["SwaypadCore"]),
        .executableTarget(name: "swaypad-cli", dependencies: ["SwaypadModel"]),
        .testTarget(name: "SwaypadCoreTests", dependencies: ["SwaypadCore"]),
    ]
)
