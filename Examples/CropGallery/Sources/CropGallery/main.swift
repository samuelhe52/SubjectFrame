//
//  main.swift
//  AniShelf
//
//  Created by OpenAI Codex on behalf of Samuel He on 2026/12/13.
//

import CaptionCrop
import CaptionCropVision
import Foundation
import ImageIO
import UniformTypeIdentifiers

enum GalleryError: String, Error {
  case usage = "Usage: CropGallery <output.html> [--text|--clean|--unknown] <image paths...>"
  case template = "Gallery template unavailable."
  case caption = "Cannot render a sample caption in the specified frame."
  case decode = "Cannot decode image."
  case encode = "Cannot encode image."
  case analysis = "Artwork analysis failed."
  case output = "Cannot write gallery."
}

func encodeImage(_ image: CGImage, as type: UTType) throws -> Data {
  let data = NSMutableData()
  guard
    let destination = CGImageDestinationCreateWithData(data, type.identifier as CFString, 1, nil)
  else { throw GalleryError.encode }
  let quality = [kCGImageDestinationLossyCompressionQuality: 0.87] as CFDictionary
  CGImageDestinationAddImage(destination, image, type == .jpeg ? quality : nil)
  guard CGImageDestinationFinalize(destination) else { throw GalleryError.encode }
  return data as Data
}

private func thumbnail(_ url: URL) throws -> CGImage {
  let options: [CFString: Any] = [
    kCGImageSourceCreateThumbnailFromImageAlways: true,
    kCGImageSourceCreateThumbnailWithTransform: true,
    kCGImageSourceThumbnailMaxPixelSize: 1440,
  ]
  guard let source = CGImageSourceCreateWithURL(url as CFURL, nil),
    let image = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary),
    let space = CGColorSpace(name: CGColorSpace.sRGB),
    let bitmap = CGContext(
      data: nil, width: image.width, height: image.height, bitsPerComponent: 8, bytesPerRow: 0,
      space: space, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)
  else { throw GalleryError.decode }
  // Flatten transparency and export only upright sRGB pixels, never source metadata or paths.
  bitmap.draw(image, in: CGRect(x: 0, y: 0, width: image.width, height: image.height))
  guard let result = bitmap.makeImage() else { throw GalleryError.decode }
  return result
}

private struct Crop: Encodable {
  let rect: Box
  let captionIndex: Int

  init(_ crop: ArtworkCrop) {
    rect = Box(rect: crop.rect)
    captionIndex = crop.captionIndex ?? 0
  }
}

private struct Comparison: Encodable {
  let B, E, F, G, H: Crop
}

private struct Input {
  let url: URL
  let hasEmbeddedText: Bool?
}

private struct Artwork: Encodable {
  let width: Int
  let height: Int
  let jpeg: Data
  let kind: String
  let hasEmbeddedText: Bool?
  let crops: [String: [String: Comparison]]

  init(input: Input, formats: [String: Format]) throws {
    let image = try thumbnail(input.url)
    kind = image.width > image.height ? "backdrop" : "poster"
    hasEmbeddedText = input.hasEmbeddedText
    width = image.width
    height = image.height
    jpeg = try encodeImage(image, as: .jpeg)
    let hinted: ArtworkAnalysis
    do {
      hinted = try ArtworkAnalysis.analyze(image, hasEmbeddedText: input.hasEmbeddedText)
    } catch {
      throw GalleryError.analysis
    }
    // Use identical saliency for every trial; only H sees the detected lettering.
    let analysis = ArtworkAnalysis(
      subjects: hinted.subjects, attention: hinted.attention, columns: hinted.columns,
      rows: hinted.rows)
    let size = CGSize(width: width, height: height)
    crops = formats.mapValues { format in
      let frame = format.size
      let base = Crop(analysis.crop(imageSize: size, frameSize: frame, hasBottomCaption: true))
      return format.captions.mapValues { caption in
        let boxes = caption.boxes.map(\.rect)
        let joint = Crop(
          analysis.crop(imageSize: size, frameSize: frame, captions: boxes, allowReframing: true))
        return Comparison(
          B: base, E: Crop(analysis.crop(imageSize: size, frameSize: frame, captions: boxes)),
          F: Crop(
            analysis.crop(
              imageSize: size, frameSize: frame, captions: [boxes[0]], allowReframing: true)),
          G: joint,
          H: hinted.textRegions?.isEmpty == false
            ? Crop(
              hinted.crop(imageSize: size, frameSize: frame, captions: boxes, allowReframing: true))
            : joint)
      }
    }
  }
}

private func generate() throws {
  let arguments = CommandLine.arguments
  guard arguments.count >= 3 else { throw GalleryError.usage }
  let output = URL(fileURLWithPath: arguments[1]).standardizedFileURL
  var inputs: [Input] = []
  var hint: Bool?
  for argument in arguments.dropFirst(2) {
    switch argument {
    case "--text": hint = true
    case "--clean": hint = false
    case "--unknown": hint = nil
    default:
      let url = URL(fileURLWithPath: argument).standardizedFileURL
      guard url != output, !argument.hasPrefix("--") else { throw GalleryError.usage }
      inputs.append(Input(url: url, hasEmbeddedText: hint))
    }
  }
  guard output.pathExtension.lowercased() == "html", !inputs.isEmpty else {
    throw GalleryError.usage
  }
  guard let url = Bundle.module.url(forResource: "Gallery", withExtension: "html"),
    let template = try? String(contentsOf: url, encoding: .utf8),
    let marker = template.range(of: "<!--GALLERY-->")
  else { throw GalleryError.template }
  let formats = [
    "square": try Format(width: 164, height: 164, titleSize: 17, inset: CGPoint(x: 14, y: 12)),
    "strip": try Format(
      width: 344, height: 120, titleSize: 16, inset: CGPoint(x: 16, y: 12), singleLine: true),
    "portrait": try Format(width: 360, height: 640, titleSize: 24, inset: CGPoint(x: 25, y: 25)),
  ]
  let encoder = JSONEncoder()
  encoder.outputFormatting = [.withoutEscapingSlashes]
  var html = Data(template[..<marker.lowerBound].utf8)
  html.append(contentsOf: #"{"id":"\#(UUID().uuidString)","formats":"#.utf8)
  let labels = String(decoding: try encoder.encode(formats), as: UTF8.self)
  html.append(contentsOf: labels.replacingOccurrences(of: "<", with: #"\u003c"#).utf8)
  html.append(contentsOf: #", "images":["#.utf8)
  for (index, input) in inputs.enumerated() {
    if index > 0 { html.append(contentsOf: ",".utf8) }
    do {
      // Only numbers, fixed keys and base64 enter the image payload. Release each source
      // and its Vision results before decoding another one.
      try autoreleasepool {
        try html.append(encoder.encode(Artwork(input: input, formats: formats)))
      }
    } catch {
      FileHandle.standardError.write(Data("Image \(index + 1): ".utf8))
      throw error
    }
  }
  html.append(contentsOf: "]}".utf8)
  html.append(contentsOf: template[marker.upperBound...].utf8)
  do {
    try html.write(to: output, options: .atomic)
  } catch {
    throw GalleryError.output
  }
  let comparisons = formats.values.reduce(0) { $0 + $1.captions.count }
  print("Wrote \(inputs.count) images · \(inputs.count * comparisons) comparisons.")
}

do {
  try generate()
} catch {
  let message = (error as? GalleryError)?.rawValue ?? "Cannot create gallery."
  FileHandle.standardError.write(Data("\(message)\n".utf8))
  exit(EXIT_FAILURE)
}
