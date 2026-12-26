// swift-tools-version: 6.2
import PackageDescription

let package = Package(
    name: "Brisa",
    platforms: [.macOS(.v26)],
    targets: [
        .target(name: "CSMC", linkerSettings: [.linkedFramework("IOKit")]),
        // La escritura vive aparte y solo la enlaza el componente con permisos, nunca la app.
        .target(name: "CSMCWrite", linkerSettings: [.linkedFramework("IOKit")]),
        .target(name: "BrisaCore", dependencies: ["CSMC"]),
        .executableTarget(name: "Brisa", dependencies: ["BrisaCore"]),
        .executableTarget(name: "BrisaHelper", dependencies: ["BrisaCore", "CSMC", "CSMCWrite"]),
        .testTarget(name: "BrisaCoreTests", dependencies: ["BrisaCore"]),
    ]
)
