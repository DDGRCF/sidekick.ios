// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "BotMotion",
    products: [.library(name: "BotMotion", targets: ["BotMotion"])],
    targets: [
        .target(name: "BotMotion", resources: [.process("Resources")]),
        .testTarget(name: "BotMotionTests", dependencies: ["BotMotion"])
    ]
)
