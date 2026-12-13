//
//  ArtworkAnalysis.swift
//  AniShelf
//
//  Created by OpenAI Codex on behalf of Samuel He on 2026/12/13.
//

import CoreGraphics
import Foundation

/// Frame-independent signals for one upright image. All rectangles have a top-left origin.
public struct ArtworkAnalysis: Codable, Equatable, Sendable {
  public struct Subject: Codable, Equatable, Sendable {
    /// Normalized to the source image, not the output frame.
    public let bounds: CGRect
    public let confidence: Float

    public init(bounds: CGRect, confidence: Float) {
      self.bounds = bounds
      self.confidence = confidence
    }
  }

  public static let gridSize = 34
  public let subjects: [Subject]
  /// Row-major weights, one byte per cell, starting at the top left. Larger values matter more.
  public let attention: Data?

  /// Independent, peak-normalized projections of squared attention. Unlike the grid, these
  /// preserve the original composition even when a lower-intensity region rounds to zero.
  public let columns: Data?
  public let rows: Data?
  /// Detected lettering in normalized source coordinates, nil when not requested or unavailable.
  public let textRegions: [CGRect]?

  /// Supply observations or use CaptionCropVision. With no observations, aspect fill is centered.
  public init(
    subjects: [Subject] = [], attention: Data? = nil, columns: Data? = nil, rows: Data? = nil,
    textRegions: [CGRect]? = nil
  ) {
    self.subjects = subjects
    self.attention = attention
    self.columns = columns
    self.rows = rows
    self.textRegions = textRegions
  }

  package static func quantize(_ values: [Float]) -> Data? {
    var bins = [Double](repeating: 0, count: gridSize)
    for (index, value) in values.enumerated() {
      bins[index * gridSize / values.count] += Double(value)
    }
    guard let peak = bins.max(), peak.isFinite, peak > 0 else { return nil }
    return Data(bins.lazy.map { UInt8(($0 / peak * 255).rounded(.toNearestOrEven)) })
  }

  /// A lone box may enclose an entire pose. Only multiple reliable boxes constrain cropping.
  public var group: CGRect? {
    var union = CGRect.null
    var count = 0
    for subject in subjects where (0.5...1).contains(subject.confidence) {
      guard !subject.bounds.isEmpty, !subject.bounds.isInfinite else { continue }
      let box = subject.bounds.intersection(Self.unit)
      guard box.width * box.height >= 0.02 else { continue }
      union = union.union(box)
      count += 1
    }
    return count > 1 ? union : nil
  }

  static let unit = CGRect(x: 0, y: 0, width: 1, height: 1)
}
