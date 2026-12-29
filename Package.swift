// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "xiaocai-resume",
    platforms: [.macOS(.v14)],
    products: [
        .library(name: "ResumeCore", targets: ["ResumeCore"]),
        .executable(name: "resume", targets: ["resume-cli"]),
        .executable(name: "ResumeApp", targets: ["ResumeApp"])
    ],
    targets: [
        .target(
            name: "ResumeCore",
            resources: [.copy("Resources/templates")],
            linkerSettings: [.linkedLibrary("sqlite3")]
        ),
        .executableTarget(name: "resume-cli", dependencies: ["ResumeCore"]),
        .executableTarget(name: "ResumeApp", dependencies: ["ResumeCore"]),
        .testTarget(name: "ResumeCoreTests", dependencies: ["ResumeCore"])
    ]
)
