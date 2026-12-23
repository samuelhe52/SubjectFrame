// swift-tools-version: 6.2
import PackageDescription

let package = Package(
  name: "Compare",
  platforms: [.macOS(.v13)],
  dependencies: [.package(name: "SubjectFrame", path: "../..")],
  targets: [
    .executableTarget(
      name: "Compare",
      dependencies: [
        .product(name: "SubjectFrame", package: "SubjectFrame"),
        .product(name: "SubjectFrameVision", package: "SubjectFrame"),
      ],
      resources: [.copy("Red Fuji.webp")])
  ])
