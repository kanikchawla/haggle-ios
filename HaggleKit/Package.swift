// swift-tools-version: 6.2
import PackageDescription

let package = Package(
  name: "HaggleKit",
  platforms: [.iOS("26.4"), .macOS("26.0")],
  products: [
    .library(name: "HaggleCore", targets: ["HaggleCore"]),
  ],
  targets: [
    .target(name: "HaggleCore"),
    // Lets the Android app's own tests run against HaggleCore. See ../Tools/parity.
    .executableTarget(name: "ParityBridge", dependencies: ["HaggleCore"]),
    .testTarget(name: "HaggleCoreTests", dependencies: ["HaggleCore"]),
  ],
  swiftLanguageModes: [.v5]
)
