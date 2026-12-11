// swift-tools-version: 6.0
import PackageDescription

let package = Package(
  name: "CauldronKit",
  platforms: [.iOS("27.0"), .macOS("27.0")],
  products: [
    .library(name: "CauldronKit", targets: ["CauldronKit"])
  ],
  dependencies: [
    .package(url: "https://github.com/scinfu/SwiftSoup.git", from: "2.14.2"),
    // Property tests and the brew timer model (docs/native/tear.md). Tests only.
    .package(url: "https://github.com/anomalyco/tear", .upToNextMinor(from: "0.3.1")),
  ],
  targets: [
    .target(
      name: "CauldronKit",
      dependencies: [.product(name: "SwiftSoup", package: "SwiftSoup")]),
    .testTarget(
      name: "CauldronKitTests",
      dependencies: [
        "CauldronKit",
        .product(name: "TearPBT", package: "tear"),
        .product(name: "TearPBTSwiftTesting", package: "tear"),
      ],
      resources: [.copy("Imports/Fixtures")]),
    // A tear host serving the brew timer model; `make test-models` runs it.
    .executableTarget(
      name: "brew-timer-model",
      dependencies: ["CauldronKit", .product(name: "TearHost", package: "tear")],
      path: "Models/BrewTimers"),
  ],
  swiftLanguageModes: [.v6]
)
