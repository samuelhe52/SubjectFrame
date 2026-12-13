// swift-tools-version: 6.2
//
//  Package.swift
//  SubjectFrame
//
//  Created by OpenAI Codex on behalf of Samuel He on 2026/12/13.
//

import PackageDescription

let package = Package(
    name: "SubjectFrame",
    platforms: [.macOS(.v12), .iOS(.v15)],
    products: [
        .library(name: "SubjectFrame", targets: ["SubjectFrame"]),
        .library(name: "SubjectFrameVision", targets: ["SubjectFrameVision"])
    ],
    targets: [
        .target(name: "SubjectFrame"),
        .target(name: "SubjectFrameVision", dependencies: ["SubjectFrame"]),
        .testTarget(name: "SubjectFrameTests", dependencies: ["SubjectFrame", "SubjectFrameVision"])
    ]
)
