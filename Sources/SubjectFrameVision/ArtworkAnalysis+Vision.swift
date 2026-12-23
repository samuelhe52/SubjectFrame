//
//  ArtworkAnalysis+Vision.swift
//  SubjectFrame
//
//  Created by OpenAI Codex on behalf of Samuel He on 2026/12/13.
//

import SubjectFrame
import Foundation
import Vision

private enum AnalysisError: Error {
  case cannotCreateThumbnail
}

extension ArtworkAnalysis {
  /// The longest edge, in pixels, of the thumbnail sent to Vision.
  ///
  /// When decoding with Image I/O, set `kCGImageSourceThumbnailMaxPixelSize`
  /// to this value and `kCGImageSourceCreateThumbnailWithTransform` to `true`
  /// to apply the file's orientation.
  public static let maximumPixelSize = 540

  /// Finds subjects and visual attention in an upright bitmap using Apple Vision.
  ///
  /// This call runs synchronously on device. Run it off the main thread,
  /// then cache the result rather than running Vision during layout.
  /// Large images are downsampled to ``maximumPixelSize`` on the longest edge.
  ///
  /// - Parameters:
  ///   - image: A bitmap in display orientation. Apply rotation or mirroring
  ///     from file metadata first. An uncropped thumbnail works too.
  ///   - includeAttentionGrid: Keep the two-dimensional grid for choosing
  ///     between caption positions. Pass `false` for a smaller cache entry
  ///     if the caption is fixed or absent. Both modes keep the same framing.
  /// - Returns: A reusable analysis. Vision can succeed without detecting
  ///   any subjects or usable attention. In that case, crops are centered.
  /// - Throws: An error if thumbnail creation or a Vision request fails.
  public static func analyze(_ image: CGImage, includeAttentionGrid: Bool = true) throws -> Self {
    let objects = VNGenerateObjectnessBasedSaliencyImageRequest()
    objects.revision = VNGenerateObjectnessBasedSaliencyImageRequestRevision1
    // Only objectness needs revision 1. The attention model uses Vision's current default.
    let attention = VNGenerateAttentionBasedSaliencyImageRequest()
    let handler = VNImageRequestHandler(cgImage: try thumbnail(image))
    try handler.perform([objects, attention])
    let subjects = (objects.results?.first?.salientObjects ?? []).map { observation in
      var box = observation.boundingBox
      box.origin.y = 1 - box.maxY  // Vision boxes start at the bottom left, bitmap rows at the top.
      return Subject(bounds: box, confidence: observation.confidence)
    }
    let signals = attention.results?.first.flatMap {
      Self.signals($0.pixelBuffer, includeGrid: includeAttentionGrid)
    }
    return Self(
      subjects: subjects, attention: signals?.grid, columns: signals?.columns, rows: signals?.rows)
  }

  private static func thumbnail(_ image: CGImage) throws -> CGImage {
    let longest = max(image.width, image.height)
    guard longest > maximumPixelSize else { return image }
    let scale = CGFloat(maximumPixelSize) / CGFloat(longest)
    let width = max(1, Int((CGFloat(image.width) * scale).rounded()))
    let height = max(1, Int((CGFloat(image.height) * scale).rounded()))
    guard
      let context = CGContext(
        data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
        space: CGColorSpace(name: CGColorSpace.sRGB)!,
        bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)
    else { throw AnalysisError.cannotCreateThumbnail }
    context.interpolationQuality = .medium
    context.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
    guard let input = context.makeImage() else { throw AnalysisError.cannotCreateThumbnail }
    return input
  }

  /// Sum squared attention in each cell, preserving peaks that would disappear in the average.
  static func signals(_ map: CVPixelBuffer, includeGrid: Bool) -> (
    columns: Data, rows: Data, grid: Data?
  )? {
    guard CVPixelBufferGetPixelFormatType(map) == kCVPixelFormatType_OneComponent32Float,
      CVPixelBufferLockBaseAddress(map, .readOnly) == kCVReturnSuccess
    else { return nil }
    defer { CVPixelBufferUnlockBaseAddress(map, .readOnly) }
    guard let base = CVPixelBufferGetBaseAddress(map) else { return nil }
    let width = CVPixelBufferGetWidth(map)
    let height = CVPixelBufferGetHeight(map)
    let stride = CVPixelBufferGetBytesPerRow(map)
    var weights = [Float](repeating: 0, count: includeGrid ? gridSize * gridSize : 0)
    var columns = [Float](repeating: 0, count: width)
    var rows = [Float](repeating: 0, count: height)
    for y in 0..<height {
      let row = base.advanced(by: y * stride).assumingMemoryBound(to: Float.self)
      let start = y * gridSize / height * gridSize
      for x in 0..<width {
        let value = row[x]
        guard value.isFinite, value > 0 else { continue }
        let weight = value * value
        columns[x] += weight
        rows[y] += weight
        if includeGrid { weights[start + x * gridSize / width] += weight }
      }
    }
    guard let x = quantize(columns), let y = quantize(rows) else { return nil }
    let grid = weights.max().map { peak in
      Data(weights.lazy.map { UInt8(($0 / peak * 255).rounded(.toNearestOrEven)) })
    }
    return (x, y, grid)
  }
}
