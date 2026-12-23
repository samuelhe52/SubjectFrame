//
//  ArtworkAnalysis.swift
//  SubjectFrame
//
//  Created by OpenAI Codex on behalf of Samuel He on 2026/12/13.
//

import CoreGraphics
import Foundation

/// The subjects and visual attention in one upright image, independent of the output frame.
///
/// Import `SubjectFrameVision` to analyze a bitmap, or supply your own observations.
/// You can encode this value alongside the image and reuse it at any display size.
/// Reanalyze if you rotate, mirror, or crop the source.
///
/// ## Topics
///
/// ### Framing an image
///
/// - ``crop(imageSize:frameSize:hasBottomCaption:)``
/// - ``crop(imageSize:frameSize:captions:)``
/// - ``ArtworkCrop``
///
/// ### Supplying observations
///
/// - ``init(subjects:attention:columns:rows:)``
/// - ``Subject``
/// - ``subjects``
/// - ``group``
///
/// ### Reading attention weights
///
/// - ``gridSize``
/// - ``attention``
/// - ``columns``
/// - ``rows``
public struct ArtworkAnalysis: Codable, Equatable, Sendable {
  /// A detected region that can contribute to a ``group``.
  public struct Subject: Codable, Equatable, Sendable {
    /// The bounding box in unit coordinates, measured from the image's top left.
    public let bounds: CGRect

    /// The detector's confidence, from zero to one.
    public let confidence: Float

    /// Creates a subject from a normalized image rectangle and a confidence score.
    ///
    /// For a Vision bounding box, set the rectangle's `y` origin to `1 - box.maxY`
    /// to convert from a bottom-left to a top-left origin.
    public init(bounds: CGRect, confidence: Float) {
      self.bounds = bounds
      self.confidence = confidence
    }
  }

  /// The number of cells along each axis of the square attention grid.
  public static let gridSize = 34

  /// All detected regions, including those that don't qualify for the ``group``.
  public let subjects: [Subject]

  /// Visual importance across the image, or `nil` if no grid is available.
  ///
  /// Each cell is one byte. Larger values indicate more important content.
  /// Read cell `(x, y)` at offset `y * gridSize + x`, starting at the top left.
  /// Caption placement needs this grid to distinguish locations on the same row.
  public let attention: Data?

  /// One weight per column, from left to right, for crops that trim the sides.
  public let columns: Data?

  /// One weight per row, from top to bottom, for crops that trim the top and bottom.
  public let rows: Data?

  /// Creates an analysis from observations, or a centered aspect fill with no arguments.
  ///
  /// The crop uses the profile for the axis it trims. If that profile is missing
  /// or has the wrong length, it uses the corresponding sums from ``attention``.
  /// `SubjectFrameVision` computes each profile before rounding the grid to bytes,
  /// so omitting the grid doesn't change the framing.
  ///
  /// - Parameters:
  ///   - subjects: Detected regions in the upright image. A single box alone
  ///     doesn't move the crop.
  ///   - attention: A row-major grid of `gridSize * gridSize` bytes. Other
  ///     lengths are ignored.
  ///   - columns: Horizontal profile of `gridSize` bytes, scaled to a peak of 255.
  ///   - rows: Vertical profile of `gridSize` bytes, scaled to a peak of 255.
  public init(
    subjects: [Subject] = [], attention: Data? = nil, columns: Data? = nil, rows: Data? = nil
  ) {
    self.subjects = subjects
    self.attention = attention
    self.columns = columns
    self.rows = rows
  }

  package static func quantize(_ values: [Float]) -> Data? {
    var bins = [Double](repeating: 0, count: gridSize)
    for (index, value) in values.enumerated() {
      bins[index * gridSize / values.count] += Double(value)
    }
    guard let peak = bins.max(), peak.isFinite, peak > 0 else { return nil }
    return Data(bins.lazy.map { UInt8(($0 / peak * 255).rounded(.toNearestOrEven)) })
  }

  /// The union of eligible subjects, or `nil` if fewer than two qualify.
  ///
  /// A box must have confidence in `0.5...1` and cover at least 2% of the image
  /// after clipping. A lone box can enclose an entire pose, so the crop uses
  /// attention instead. A group takes priority only when it fits in the frame.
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
