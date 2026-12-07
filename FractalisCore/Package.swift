// swift-tools-version: 6.4

import PackageDescription

let package = Package(
  name: "FractalisCore",
  platforms: [
    .iOS("27.0"),
    .macOS("27.0"),
  ],
  products: [
    .library(
      name: "FractalisCore",
      targets: ["FractalisCore"]
    )
  ],
  targets: [
    .target(
      name: "FractalisCore",
      swiftSettings: [
        .treatAllWarnings(as: .error)
      ]
    ),
    .testTarget(
      name: "FractalisCoreTests",
      dependencies: ["FractalisCore"],
      swiftSettings: [
        .treatAllWarnings(as: .error)
      ]
    ),
  ]
)
