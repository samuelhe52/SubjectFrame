//
//  ArtworkCrop.swift
//  SubjectFrame
//
//  Created by OpenAI Codex on behalf of Samuel He on 2026/12/13.
//

import CoreGraphics
import Foundation

public struct ArtworkCrop: Equatable, Sendable {
  /// Visible rectangle normalized to the upright source, with a top-left origin.
  public let rect: CGRect
  /// Index in the original array, or `nil` if no caption has visible bounds.
  public let captionIndex: Int?

  /// Returns the visible part of the upright image in source coordinates.
  ///
  /// Pass the original pixel dimensions, even if you analyzed a thumbnail.
  /// The rectangle starts at the top left and may have fractional edges.
  /// To display the full image behind a clip instead, use ``imageFrame(in:)``.
  ///
  /// ```swift
  /// let pixels = CGSize(width: image.width, height: image.height)
  /// let detail = image.cropping(to: crop.sourceRect(in: pixels))
  /// ```
  public func sourceRect(in imageSize: CGSize) -> CGRect {
    rect.applying(CGAffineTransform(scaleX: imageSize.width, y: imageSize.height))
  }

  /// Full, unclipped image in output points, with the top-left of the frame at zero.
  public func imageFrame(in frameSize: CGSize) -> CGRect {
    let width = frameSize.width / rect.width
    let height = frameSize.height / rect.height
    return CGRect(x: -rect.minX * width, y: -rect.minY * height, width: width, height: height)
  }

  /// Translation to apply after centered aspect fill, before clipping.
  public func offset(in frameSize: CGSize) -> CGSize {
    CGSize(
      width: (0.5 - rect.midX) * frameSize.width / rect.width,
      height: (0.5 - rect.midY) * frameSize.height / rect.height)
  }
}

extension ArtworkAnalysis {
  /// The original widget composition. Prefer a fitting group, otherwise retain attention
  /// with an edge taper and an optional lower-frame discount on vertical crops.
  public func crop(imageSize: CGSize, frameSize: CGSize, hasBottomCaption: Bool = false)
    -> ArtworkCrop
  {
    let x = frameSize.width / imageSize.width
    let y = frameSize.height / imageSize.height
    let horizontal = x < y
    let fraction =
      horizontal
      ? frameSize.width / (imageSize.width * y) : frameSize.height / (imageSize.height * x)
    guard imageSize.width > 0, imageSize.height > 0, frameSize.width > 0, frameSize.height > 0,
      fraction > 0, fraction < 1
    else { return ArtworkCrop(rect: Self.unit, captionIndex: nil) }

    let overflow = (1 - fraction) / 2
    let shift: CGFloat
    if let group, (horizontal ? group.width : group.height) <= fraction {
      let start = horizontal ? group.minX : group.minY
      let end = horizontal ? group.maxX : group.maxY
      let margin = min(fraction * 0.04, (fraction - (end - start)) / 2)
      let lower = overflow + margin - start
      let upper = 1 - overflow - margin - end
      shift = -min(overflow, max(-overflow, min(upper, max(lower, 0))))
    } else if let profile = profile(horizontal: horizontal) {
      shift = Self.bestShift(profile, fraction: fraction, bottom: hasBottomCaption && !horizontal)
    } else {
      shift = 0
    }
    let rect =
      horizontal
      ? CGRect(x: overflow + shift, y: 0, width: fraction, height: 1)
      : CGRect(x: 0, y: overflow + shift, width: 1, height: fraction)
    return ArtworkCrop(rect: rect, captionIndex: nil)
  }

  private func profile(horizontal: Bool) -> Data? {
    let n = Self.gridSize
    if let values = horizontal ? columns : rows, values.count == n { return values }
    // A caller can provide just a grid. Prefer the pre-quantization projections when available.
    guard let attention, attention.count == n * n else { return nil }
    var values = [Float](repeating: 0, count: n)
    for (index, weight) in attention.enumerated() {
      values[horizontal ? index % n : index / n] += Float(weight)
    }
    return Self.quantize(values)
  }

  private static func bestShift(_ profile: Data, fraction: CGFloat, bottom: Bool) -> CGFloat {
    profile.withUnsafeBytes { (weights: UnsafeRawBufferPointer) in
      let mass = CGFloat(weights.reduce(0) { $0 + Int($1) })
      guard mass > 0 else { return 0 }
      let overflow = (1 - fraction) / 2
      var bestShift: CGFloat = 0
      var bestScore = -CGFloat.infinity
      for step in -25...25 {
        let shift = overflow * (CGFloat(step) / 25)
        var score: CGFloat = 0
        for (index, weight) in weights.enumerated() where weight > 0 {
          let position = (CGFloat(index) + 0.5) / CGFloat(gridSize)
          let relative = (position - 0.5 - shift) / fraction + 0.5
          guard relative > 0, relative < 1 else { continue }
          var value = min(1, min(relative, 1 - relative) / 0.18)
          if bottom { value *= 1 - 0.25 * min(1, max(0, (relative - 0.4) / 0.45)) }
          score += CGFloat(weight) * value
        }
        score -= mass * 0.4 * shift * shift
        if score > bestScore {
          bestScore = score
          bestShift = shift
        }
      }
      return bestShift
    }
  }

  /// Choose one caption position from normalized frame rectangles with a top-left origin.
  /// The first visible position sets the framing and wins without an attention grid.
  /// Empty, nonfinite and fully offscreen alternatives can't host a label.
  public func crop(imageSize: CGSize, frameSize: CGSize, captions: [CGRect]) -> ArtworkCrop {
    func isVisible(_ box: CGRect) -> Bool {
      box.size.width > 0 && box.size.height > 0 && !box.isInfinite
        && box.maxX.isFinite && box.maxY.isFinite && !box.intersection(Self.unit).isEmpty
    }

    guard let firstIndex = captions.firstIndex(where: isVisible) else {
      return crop(imageSize: imageSize, frameSize: frameSize)
    }
    let first = captions[firstIndex]
    let base = crop(imageSize: imageSize, frameSize: frameSize, hasBottomCaption: first.midY >= 0.5)
      .rect
    let preferred = ArtworkCrop(rect: base, captionIndex: firstIndex)
    guard firstIndex + 1 < captions.count, imageSize.width > 0, imageSize.height > 0,
      frameSize.width > 0, frameSize.height > 0,
      let attention, attention.count == Self.gridSize * Self.gridSize
    else { return preferred }

    func covered(_ label: CGRect) -> CGFloat {
      let box = CGRect(
        x: base.minX + base.width * label.minX, y: base.minY + base.height * label.minY,
        width: base.width * label.width, height: base.height * label.height
      ).intersection(base)
      return box.isEmpty ? 0 : Self.weight(in: box, grid: attention)
    }

    // Switch only if the alternative clears more than 2.5% of the visible attention.
    let initial = covered(first)
    guard initial > 0 else { return preferred }
    var bestWeight = initial - 0.025 * Self.weight(in: base, grid: attention)
    var bestIndex = firstIndex
    for index in (firstIndex + 1)..<captions.count {
      if bestWeight <= 0 { break }
      guard isVisible(captions[index]) else { continue }
      let weight = covered(captions[index])
      if weight < bestWeight {
        bestWeight = weight
        bestIndex = index
      }
    }
    return ArtworkCrop(rect: base, captionIndex: bestIndex)
  }

  /// Integrate only cells touched by the rectangle, including fractional edge cells.
  private static func weight(in rect: CGRect, grid: Data) -> CGFloat {
    let scale = CGFloat(gridSize)
    let left = rect.minX * scale
    let right = rect.maxX * scale
    let top = rect.minY * scale
    let bottom = rect.maxY * scale
    return grid.withUnsafeBytes { (bytes: UnsafeRawBufferPointer) in
      var sum: CGFloat = 0
      for y in max(0, Int(top))..<min(gridSize, Int(ceil(bottom))) {
        var row: CGFloat = 0
        for x in max(0, Int(left))..<min(gridSize, Int(ceil(right))) {
          let dx = min(CGFloat(x + 1), right) - max(CGFloat(x), left)
          row += dx * CGFloat(bytes[y * gridSize + x])
        }
        sum += row * (min(CGFloat(y + 1), bottom) - max(CGFloat(y), top))
      }
      return sum
    }
  }
}
