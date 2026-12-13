//
//  Captions.swift
//  AniShelf
//
//  Created by OpenAI Codex on behalf of Samuel He on 2026/12/13.
//

import AppKit
import CoreText
import UniformTypeIdentifiers

/// Keep the browser format independent of CoreGraphics' Codable representation.
struct Box: Encodable {
  let rect: CGRect

  func encode(to encoder: Encoder) throws {
    try [rect.minX, rect.minY, rect.width, rect.height].encode(to: encoder)
  }
}

struct Format: Encodable {
  let width: Int
  let height: Int
  let captions: [String: Caption]

  var size: CGSize { CGSize(width: width, height: height) }

  init(width: Int, height: Int, titleSize: CGFloat, inset: CGPoint, singleLine: Bool = false) throws
  {
    self.width = width
    self.height = height
    let samples = [
      ("en", "Orbit", ["The Last Train", "Before Sunrise"], "Season 2"),
      ("ja", "星の軌道", ["夜明けを待つ", "最後の列車"], "第2期"),
      ("zh-Hans", "星轨", ["开往黎明的", "最后一班列车"], "第2季"),
    ]
    var captions: [String: Caption] = [:]
    for (language, short, long, subtitle) in samples {
      let joined = long.joined(separator: language == "en" ? " " : "")
      for (length, lines) in [("short", [short]), ("long", singleLine ? [joined] : long)] {
        captions["\(language)-\(length)"] = try Caption(
          language: language, lines: lines, subtitle: subtitle, titleSize: titleSize,
          frame: CGSize(width: width, height: height), inset: inset)
      }
    }
    self.captions = captions
  }
}

/// Render the same glyphs we measure. A different browser font, zoom level or wrapping
/// decision must not change what the cropper was asked to keep clear.
struct Caption: Encodable {
  let text: String
  let png: Data
  let boxes: [Box]

  init(
    language: String, lines: [String], subtitle: String, titleSize: CGFloat, frame: CGSize,
    inset: CGPoint
  ) throws {
    text = (lines + [subtitle]).joined(separator: "\n")
    let leading = titleSize * 1.25
    let runs = (lines + [subtitle]).enumerated().map { index, string in
      let detail = index == lines.count
      let font = NSFont.systemFont(
        ofSize: detail ? 12 : titleSize, weight: detail ? .medium : .semibold)
      let attributes: [NSAttributedString.Key: Any] = [
        .font: font,
        NSAttributedString.Key(kCTLanguageAttributeName as String): language,
        NSAttributedString.Key(kCTForegroundColorFromContextAttributeName as String): true,
      ]
      let line = CTLineCreateWithAttributedString(
        NSAttributedString(string: string, attributes: attributes))
      let baseline = detail ? -leading * CGFloat(index - 1) - 18 : -leading * CGFloat(index)
      return (line, baseline, detail)
    }
    let bounds = runs.reduce(CGRect.null) { result, run in
      result.union(
        CTLineGetBoundsWithOptions(run.0, .useGlyphPathBounds).offsetBy(dx: 0, dy: run.1))
    }.integral
    let scale = 4
    guard bounds.width <= frame.width - 2 * inset.x, bounds.height <= frame.height - 2 * inset.y,
      let context = CGContext(
        data: nil, width: Int(bounds.width) * scale, height: Int(bounds.height) * scale,
        bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpaceCreateDeviceRGB(),
        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
    else { throw GalleryError.caption }
    context.scaleBy(x: CGFloat(scale), y: CGFloat(scale))
    context.translateBy(x: -bounds.minX, y: -bounds.minY)
    for (line, baseline, detail) in runs {
      context.setFillColor(gray: 1, alpha: detail ? 0.86 : 1)
      context.textPosition = CGPoint(x: 0, y: baseline)
      CTLineDraw(line, context)
    }
    guard let bitmap = context.makeImage() else { throw GalleryError.caption }
    png = try encodeImage(bitmap, as: .png)

    let left = inset.x / frame.width
    let top = inset.y / frame.height
    let width = bounds.width / frame.width
    let height = bounds.height / frame.height
    let right = 1 - left - width
    let bottom = 1 - top - height
    boxes = [(left, bottom), (right, bottom), (left, top), (right, top)].map { x, y in
      Box(rect: CGRect(x: x, y: y, width: width, height: height))
    }
  }
}
