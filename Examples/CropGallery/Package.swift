// swift-tools-version: 6.2
//
//  Package.swift
//  AniShelf
//
//  Created by OpenAI Codex on behalf of Samuel He on 2026/12/13.
//

import PackageDescription

let package = Package(
    name: "CropGallery",
    platforms: [.macOS(.v12)],
    dependencies: [.package(name: "CaptionCrop", path: "../..")],
    targets: [
        .executableTarget(
            name: "CropGallery",
            dependencies: [
                .product(name: "CaptionCrop", package: "CaptionCrop"),
                .product(name: "CaptionCropVision", package: "CaptionCrop")
            ],
            resources: [.copy("Gallery.html")])
    ]
)
