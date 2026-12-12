// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "Pomo",
    platforms: [.macOS(.v13)],
    products: [.executable(name: "Pomo", targets: ["Pomo"])],
    targets: [
        .target(name: "TimerCore"),
        .executableTarget(name: "Pomo", dependencies: ["TimerCore"], resources: [.copy("Fonts")]),
        .executableTarget(name: "TimerCoreChecks", dependencies: ["TimerCore"], path: "Tests/TimerCoreChecks")
    ]
)
