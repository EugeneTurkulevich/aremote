// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "ARemote",
    platforms: [.macOS("27.0")],
    targets: [
        .target(name: "CMultitouch"),
        .target(name: "PointerEngine"),
        .target(name: "Profiles"),
        .target(name: "MenuModel"),
        .target(name: "RemoteInput", dependencies: ["CMultitouch"]),
        .executableTarget(name: "ARemote", dependencies: ["RemoteInput", "PointerEngine", "Profiles", "MenuModel"]),
        .executableTarget(name: "Probe", dependencies: ["RemoteInput"]),
        .testTarget(name: "PointerEngineTests", dependencies: ["PointerEngine"]),
        .testTarget(name: "ProfilesTests", dependencies: ["Profiles"]),
        .testTarget(name: "LocalizationTests"),
        .testTarget(name: "MenuModelTests", dependencies: ["MenuModel"]),
    ]
)
