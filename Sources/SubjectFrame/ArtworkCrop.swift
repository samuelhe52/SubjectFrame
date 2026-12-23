//
//  ArtworkCrop.swift
//  SubjectFrame
//
//  Created by OpenAI Codex on behalf of Samuel He on 2026/12/13.
//

import CoreGraphics
import Foundation

/// The part of an image to display and, optionally, where to place a caption.
///
/// To draw the image, use **one** of ``imageFrame(in:)`` or ``offset(in:)``
/// and clip to the output frame. To extract pixels instead, use ``sourceRect(in:)``.
/// All three use a top-left origin.
public struct ArtworkCrop: Equatable, Sendable {
  /// The visible rectangle as fractions of the upright source image.
  ///
  /// For example, `(x: 0.5, y: 0, width: 0.5, height: 1)` shows the right half.
  public let rect: CGRect

  /// The index in the original array of caption positions, or `nil` if none are visible.
  ///
  /// Draw the caption relative to the output frame, not the translated image.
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

  /// Returns the drawing rectangle for the full image in the output frame.
  ///
  /// Pass the size used to choose the crop, or another size with the same
  /// aspect ratio. The origin can be negative. Set the image view's frame
  /// to this rectangle and clip its parent to the output bounds.
  public func imageFrame(in frameSize: CGSize) -> CGRect {
    let width = frameSize.width / rect.width
    let height = frameSize.height / rect.height
    return CGRect(x: -rect.minX * width, y: -rect.minY * height, width: width, height: height)
  }

  /// Returns the translation from centered aspect fill in the units of `frameSize`.
  ///
  /// Positive values move the image right or down. For a resizable SwiftUI
  /// image, apply the offset before clipping:
  ///
  /// ```swift
  /// image.scaledToFill()
  ///     .frame(width: size.width, height: size.height)
  ///     .offset(crop.offset(in: size))
  ///     .clipped()
  /// ```
  public func offset(in frameSize: CGSize) -> CGSize {
    CGSize(
      width: (0.5 - rect.midX) * frameSize.width / rect.width,
      height: (0.5 - rect.midY) * frameSize.height / rect.height)
  }
}

extension ArtworkAnalysis {
  /// Chooses which part of the image to show at aspect fill.
  ///
  /// The crop keeps a ``group`` together when it fits. Otherwise, it favors
  /// areas with more attention and falls back to a centered crop without
  /// usable weights. It never zooms in beyond aspect fill.
  ///
  /// - Parameters:
  ///   - imageSize: The upright source dimensions. Only the aspect ratio matters.
  ///   - frameSize: The size of the visible area after clipping.
  ///   - hasBottomCaption: Give less weight to content near the bottom when
  ///     choosing a vertical crop. This doesn't reserve space, affect horizontal
  ///     crops, or override a fitting group.
  /// - Returns: A crop without a caption index. A nonpositive dimension
  ///   returns the full image.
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

  /// Frames the image and chooses where to draw one caption.
  ///
  /// Put your preferred position first. If its center is at or below the
  /// frame's midpoint, the crop uses the bottom-caption hint from
  /// ``crop(imageSize:frameSize:hasBottomCaption:)``. Adding alternatives
  /// doesn't move the image.
  ///
  /// An alternative must uncover more than 2.5% of the visible attention
  /// to displace the preferred position. Without an ``attention`` grid,
  /// the first visible position wins. This estimates overlap, not contrast
  /// or legibility.
  ///
  /// - Parameters:
  ///   - imageSize: The upright source dimensions.
  ///   - frameSize: The size of the visible area after clipping.
  ///   - captions: The caption's bounds at each allowed position, relative to
  ///     the **output frame**. Divide `x` and `width` by the frame width,
  ///     and `y` and `height` by its height. Measure from the top left.
  ///     Empty, nonfinite and fully offscreen positions are skipped.
  /// - Returns: A crop whose ``ArtworkCrop/captionIndex`` refers to the
  ///   original array. With no visible positions, this is a plain crop.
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
