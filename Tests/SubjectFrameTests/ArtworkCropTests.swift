//
//  ArtworkCropTests.swift
//  SubjectFrame
//
//  Created by OpenAI Codex on behalf of Samuel He on 2026/12/13.
//

import SubjectFrame
import CoreVideo
import Foundation
import Testing

@testable import SubjectFrameVision

struct ArtworkCropTests {
  private let square = CGSize(width: 200, height: 200)
  private let wide = CGSize(width: 400, height: 200)
  private let left = CGRect(x: 0, y: 0.65, width: 0.45, height: 0.35)
  private let right = CGRect(x: 0.55, y: 0.65, width: 0.45, height: 0.35)

  private func map(_ peaks: (Int, Int)...) -> Data {
    let n = ArtworkAnalysis.gridSize
    var data = Data(repeating: 0, count: n * n)
    for (x, y) in peaks { data[y * n + x] = 255 }
    return data
  }

  @Test func identicalMarginalsNeedOppositeCaptionCorners() throws {
    for (grid, expected) in [(map((4, 4), (29, 29)), 0), (map((29, 4), (4, 29)), 1)] {
      let data = try JSONEncoder().encode(ArtworkAnalysis(attention: grid))
      let analysis = try JSONDecoder().decode(ArtworkAnalysis.self, from: data)
      let crop = analysis.crop(imageSize: square, frameSize: square, captions: [left, right])
      #expect(crop.captionIndex == expected)
      #expect(crop.imageFrame(in: square) == CGRect(origin: .zero, size: square))
    }
  }

  @Test func alternativesMoveOnlyTheCaptionWithinTheChosenCrop() {
    let analysis = ArtworkAnalysis(attention: map((12, 29)))
    let plain = analysis.crop(imageSize: wide, frameSize: square)
    let fixed = analysis.crop(imageSize: wide, frameSize: square, captions: [left])
    let adaptive = analysis.crop(imageSize: wide, frameSize: square, captions: [left, right])
    #expect(fixed.rect == plain.rect)
    #expect(fixed.captionIndex == 0)
    #expect(adaptive.rect == fixed.rect)
    #expect(adaptive.captionIndex == 1)
    #expect(analysis.crop(imageSize: wide, frameSize: square, captions: []) == plain)
  }

  @Test func verticalCropRespectsBottomTextAndIgnoresLoneBoxConfidence() {
    let image = CGSize(width: 200, height: 400)
    let bottom = CGRect(x: 0, y: 0.6, width: 1, height: 0.4)
    let subject = CGRect(x: 0, y: 0, width: 0.2, height: 0.5)
    for confidence: Float in [0.4, 0.6494, 0.6519, 0.9] {
      let analysis = ArtworkAnalysis(
        subjects: [.init(bounds: subject, confidence: confidence)], attention: map((16, 19)))
      let plain = analysis.crop(imageSize: image, frameSize: square)
      let captioned = analysis.crop(imageSize: image, frameSize: square, captions: [bottom])
      #expect(plain.offset(in: square) == .zero)
      #expect(captioned.offset(in: square).height < 0)
      #expect(
        captioned.rect
          == analysis.crop(imageSize: image, frameSize: square, hasBottomCaption: true).rect)
    }

    // Even at the bottommost crop the subject sits under the label. Move the label, not the crop.
    let low = ArtworkAnalysis(attention: map((16, 28)))
    let top = CGRect(x: 0, y: 0, width: 1, height: 0.3)
    let moved = low.crop(imageSize: image, frameSize: square, captions: [bottom, top])
    #expect(moved.captionIndex == 1)
    #expect(
      moved.rect == low.crop(imageSize: image, frameSize: square, hasBottomCaption: true).rect)
  }

  @Test func groupIsProtectedBeforeAttentionIncludingWithCaptions() throws {
    let subjects: [ArtworkAnalysis.Subject] = [
      .init(bounds: CGRect(x: 0.42, y: 0.25, width: 0.1, height: 0.5), confidence: 0.55),
      .init(bounds: CGRect(x: 0.77, y: 0.25, width: 0.12, height: 0.5), confidence: 0.8),
      .init(bounds: CGRect(x: 0, y: 0, width: 0.05, height: 0.05), confidence: 0.9),
      .init(bounds: CGRect(x: 0, y: 0, width: 0.3, height: 0.3), confidence: 0.45),
    ]
    let analysis = ArtworkAnalysis(subjects: subjects, attention: map((0, 18), (27, 24)))
    let group = try #require(analysis.group)
    for captions in [[], [right], [left, right]] {
      let rect = analysis.crop(imageSize: wide, frameSize: square, captions: captions).rect
      #expect(rect.minX < group.minX && rect.maxX > group.maxX)
    }
    let withoutMap = ArtworkAnalysis(subjects: subjects.reversed())
    #expect(withoutMap.crop(imageSize: wide, frameSize: square).rect.contains(group))
    let narrow = CGSize(width: 100, height: 200)
    #expect(withoutMap.crop(imageSize: wide, frameSize: narrow).offset(in: narrow) == .zero)
    let edge = ArtworkAnalysis(subjects: subjects, attention: map((0, 18)))
    #expect(edge.crop(imageSize: wide, frameSize: narrow).offset(in: narrow).width == 150)
  }

  @Test func invalidOrEmptySignalsCenterAndPreferFirstLocation() {
    for grid in [nil, Data([255]), map()] {
      let analysis = ArtworkAnalysis(attention: grid)
      let crop = analysis.crop(imageSize: wide, frameSize: square, captions: [right, left])
      #expect(crop.rect == CGRect(x: 0.25, y: 0, width: 0.5, height: 1))
      #expect(crop.captionIndex == 0)
      #expect(
        analysis.crop(imageSize: .zero, frameSize: square).rect
          == CGRect(x: 0, y: 0, width: 1, height: 1))
    }
  }

  @Test func invisibleCaptionsCannotWinOrChangeFraming() {
    let image = CGSize(width: 200, height: 400)
    let analysis = ArtworkAnalysis(attention: map((16, 19)))
    let bottom = CGRect(x: 0, y: 0.3, width: 1, height: 0.7)
    let top = CGRect(x: 0, y: 0, width: 1, height: 0.1)
    let fixed = analysis.crop(imageSize: image, frameSize: square, hasBottomCaption: true)
    let plain = analysis.crop(imageSize: image, frameSize: square)
    #expect(fixed.rect != plain.rect)

    let invisible: [CGRect] = [
      .zero, .null, .infinite, CGRect(x: 1, y: 0, width: 0.5, height: 1),
      CGRect(x: CGFloat.nan, y: 0, width: 1, height: 1),
      CGRect(x: 0, y: 0, width: 1, height: CGFloat.infinity),
    ]
    #expect(analysis.crop(imageSize: image, frameSize: square, captions: invisible) == plain)
    for box in invisible {
      let crop = analysis.crop(imageSize: image, frameSize: square, captions: [box, bottom, box, top])
      #expect(crop.rect == fixed.rect)
      #expect(crop.captionIndex == 3)
      let compact = ArtworkAnalysis().crop(imageSize: image, frameSize: square, captions: [box, top])
      #expect(compact.captionIndex == 1)
    }
  }

  @Test func sourceRectScalesTheVisibleRegionToTheOriginalBitmap() {
    let analysis = ArtworkAnalysis(attention: map((33, 0)))
    let trailing = analysis.crop(imageSize: wide, frameSize: square)
    let top = analysis.crop(imageSize: CGSize(width: 200, height: 400), frameSize: square)
    #expect(
      trailing.sourceRect(in: CGSize(width: 2400, height: 1200))
        == CGRect(x: 1200, y: 0, width: 1200, height: 1200))
    #expect(
      top.sourceRect(in: CGSize(width: 1200, height: 2400))
        == CGRect(x: 0, y: 0, width: 1200, height: 1200))

    let centered = ArtworkAnalysis().crop(imageSize: wide, frameSize: square)
    #expect(
      centered.sourceRect(in: CGSize(width: 802, height: 401))
        == CGRect(x: 200.5, y: 0, width: 401, height: 401))
  }

  @Test func extremePortraitAndStripFillWithoutZoomOrGaps() {
    let analysis = ArtworkAnalysis(attention: map((0, 1), (33, 31)))
    let landscape = CGSize(width: 1920, height: 1080)
    let portrait = CGSize(width: 1080, height: 1920)
    for (image, frame) in [(landscape, portrait), (portrait, CGSize(width: 364, height: 65))] {
      let crop = analysis.crop(imageSize: image, frameSize: frame, captions: [left, right])
      let filled = crop.imageFrame(in: frame)
      #expect(filled.minX <= 0 && filled.minY <= 0)
      #expect(filled.maxX >= frame.width - 1e-8 && filled.maxY >= frame.height - 1e-8)
      #expect(abs(filled.width / filled.height - image.width / image.height) < 1e-8)
      #expect(crop.rect.height == 1 || crop.rect.width == 1)
      #expect(abs(filled.midX - frame.width / 2 - crop.offset(in: frame).width) < 1e-8)
      #expect(abs(filled.midY - frame.height / 2 - crop.offset(in: frame).height) < 1e-8)
    }
  }

  @Test func gridKeepsBitmapOrientationAndSquaresIntensity() throws {
    var buffer: CVPixelBuffer?
    let status = CVPixelBufferCreate(
      nil, 68, 68, kCVPixelFormatType_OneComponent32Float, nil, &buffer)
    try #require(status == kCVReturnSuccess)
    let map = try #require(buffer)
    try #require(CVPixelBufferLockBaseAddress(map, []) == kCVReturnSuccess)
    let stride = CVPixelBufferGetBytesPerRow(map)
    let base = try #require(CVPixelBufferGetBaseAddress(map))
    memset(base, 0, stride * 68)
    base.storeBytes(of: Float(1), toByteOffset: 32 * stride + 66 * 4, as: Float.self)
    base.storeBytes(of: Float(1), toByteOffset: 33 * stride + 67 * 4, as: Float.self)
    base.storeBytes(of: Float(0.5), toByteOffset: 6 * stride + 54 * 4, as: Float.self)
    base.storeBytes(of: Float.nan, as: Float.self)
    CVPixelBufferUnlockBaseAddress(map, [])
    let signals = try #require(ArtworkAnalysis.signals(map, includeGrid: true))
    let compact = try #require(ArtworkAnalysis.signals(map, includeGrid: false))
    #expect(compact.grid == nil)
    #expect(compact.columns == signals.columns && compact.rows == signals.rows)
    #expect(compact.columns[33] == 255 && compact.columns[27] == 32 && compact.rows[16] == 255)
    let grid = try #require(signals.grid)
    #expect(grid[16 * 34 + 33] == 255 && grid[3 * 34 + 27] == 32 && grid[0] == 0)
    let crop = ArtworkAnalysis(attention: grid).crop(imageSize: wide, frameSize: square)
    #expect(crop.imageFrame(in: square).maxX == square.width)
  }
}
