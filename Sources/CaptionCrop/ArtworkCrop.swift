//
//  ArtworkCrop.swift
//  AniShelf
//
//  Created by OpenAI Codex on behalf of Samuel He on 2026/12/13.
//

import CoreGraphics
import Foundation

public struct ArtworkCrop: Equatable, Sendable {
  /// Visible rectangle normalized to the upright source, with a top-left origin.
  public let rect: CGRect
  /// Selected index in the caller's caption alternatives, or nil if none were offered.
  public let captionIndex: Int?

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

  /// Alternatives are normalized to the frame, top left first in coordinate space. The
  /// first rectangle sets the preferred position and whether the composition reserves bottom space.
  /// By default only the label can move. Optional corrections are bounded to 6% of the viewport.
  public func crop(
    imageSize: CGSize, frameSize: CGSize, captions: [CGRect], allowReframing: Bool = false
  ) -> ArtworkCrop {
    guard let first = captions.first else {
      return crop(imageSize: imageSize, frameSize: frameSize)
    }
    let base = crop(imageSize: imageSize, frameSize: frameSize, hasBottomCaption: first.midY >= 0.5)
      .rect
    let preferred = ArtworkCrop(rect: base, captionIndex: 0)
    let canShift = allowReframing && base != Self.unit
    guard captions.count > 1 || canShift, imageSize.width > 0, imageSize.height > 0,
      frameSize.width > 0, frameSize.height > 0
    else { return preferred }
    let grid = attention?.count == Self.gridSize * Self.gridSize ? attention : nil
    guard grid != nil || textRegions?.isEmpty == false else { return preferred }
    let mass = Self.weight(in: base, grid: grid)
    func interference(_ rect: CGRect, _ label: CGRect) -> CGFloat {
      let box = CGRect(
        x: rect.minX + rect.width * label.minX, y: rect.minY + rect.height * label.minY,
        width: rect.width * label.width, height: rect.height * label.height
      ).intersection(rect)
      guard !box.isEmpty else { return 0 }
      var cost = mass > 0 ? Self.weight(in: box, grid: grid) / mass : 0
      if let textRegions {
        // Avoid stacking captions, without teaching the crop to chase a poster logo.
        var overlap: CGFloat = 0
        for text in textRegions {
          let hit = box.intersection(text)
          if !hit.isEmpty { overlap += hit.width * hit.height }
        }
        cost += 0.25 * min(1, overlap / (box.width * box.height))
      }
      return cost
    }

    // Leave a good composition alone. Require a material reduction in obscured attention.
    var bestCost = interference(base, first) - 0.025
    guard bestCost > 0 else { return preferred }
    var best = preferred
    func consider(_ rect: CGRect, penalty: CGFloat) {
      for i in captions.indices where i != 0 || rect != base {
        let cost = interference(rect, captions[i]) + penalty
        if cost < bestCost {
          bestCost = cost
          best = ArtworkCrop(rect: rect, captionIndex: i)
        }
      }
    }
    consider(base, penalty: 0)
    guard canShift, bestCost > 0, mass > 0 else { return best }
    let group = self.group
    let horizontal = base.width < 1
    if let group, horizontal ? group.width <= base.width : group.height <= base.height {
      return best
    }
    for step in [1, -1, 2, -2, 3, -3] {
      let shift = CGFloat(step) * 0.02
      let rect = base.offsetBy(
        dx: horizontal ? shift * base.width : 0, dy: horizontal ? 0 : shift * base.height)
      guard Self.unit.contains(rect), Self.weight(in: rect, grid: grid) >= mass * 0.99 else {
        continue
      }
      consider(rect, penalty: abs(shift) * 0.5)
    }
    return best
  }

  /// Integrate only cells touched by the rectangle, including fractional edge cells.
  private static func weight(in rect: CGRect, grid: Data?) -> CGFloat {
    guard let grid else { return 0 }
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
