// swift-tools-version: 6.2
//
//  Package.swift
//  AniShelf
//
//  Created by OpenAI Codex on behalf of Samuel He on 2026/12/13.
//

import PackageDescription

let package = Package(
    name: "CaptionCrop",
    platforms: [.macOS(.v12), .iOS(.v15)],
    products: [
        .library(name: "CaptionCrop", targets: ["CaptionCrop"]),
        .library(name: "CaptionCropVision", targets: ["CaptionCropVision"])
    ],
    targets: [
        .target(name: "CaptionCrop"),
        .target(name: "CaptionCropVision", dependencies: ["CaptionCrop"]),
        .testTarget(name: "CaptionCropTests", dependencies: ["CaptionCrop", "CaptionCropVision"])
    ]
)
