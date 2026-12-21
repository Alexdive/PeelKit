// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "PeelKit",
    platforms: [.iOS(.v17)],
    products: [.library(name: "PeelKit", targets: ["PeelKit"])],
    targets: [
        .target(name: "FilmPhysics"),
        .target(name: "PeelKit", dependencies: ["FilmPhysics"], resources: [.copy("Shaders"), .copy("Sounds")]),
        .testTarget(name: "FilmPhysicsTests", dependencies: ["FilmPhysics"]),
        .testTarget(name: "PeelKitTests", dependencies: ["PeelKit", "FilmPhysics"])
    ]
)
