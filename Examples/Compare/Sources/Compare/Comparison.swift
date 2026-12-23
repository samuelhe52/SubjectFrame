import SubjectFrame
import SwiftUI

struct Comparison: View {
  let artwork: Artwork
  let ratio: CGFloat
  let captions: Bool

  // The label occupies the same fraction of the output frame in each corner.
  private static let corners = [
    CGRect(x: 0.51, y: 0.10, width: 0.42, height: 0.14),
    CGRect(x: 0.07, y: 0.10, width: 0.42, height: 0.14),
    CGRect(x: 0.51, y: 0.76, width: 0.42, height: 0.14),
    CGRect(x: 0.07, y: 0.76, width: 0.42, height: 0.14),
  ]

  var body: some View {
    VStack(spacing: 12) {
      HStack(spacing: 24) {
        Text(captions ? "Fixed caption" : "Centered").frame(maxWidth: .infinity)
        Text("SubjectFrame").frame(maxWidth: .infinity)
      }
      .font(.headline)
      GeometryReader { proxy in
        let width = min((proxy.size.width - 24) / 2, proxy.size.height * ratio)
        let frame = CGSize(width: width, height: width / ratio)
        let size = CGSize(width: artwork.image.width, height: artwork.image.height)
        let crop = artwork.analysis.crop(
          imageSize: size, frameSize: frame, captions: captions ? Self.corners : [])

        // Compare one decision at a time. In caption mode, both views use the same crop.
        HStack(spacing: 24) {
          panel(frame, crop: captions ? crop : nil, caption: captions ? 0 : nil)
          panel(frame, crop: crop, caption: crop.captionIndex)
        }
      }
    }
  }

  private func panel(_ frame: CGSize, crop: ArtworkCrop?, caption: Int?) -> some View {
    Image(decorative: artwork.image, scale: 1)
      .resizable()
      .scaledToFill()
      .frame(width: frame.width, height: frame.height)
      .offset(crop?.offset(in: frame) ?? .zero)
      .clipped()
      .overlay {
        if let caption {
          let box = Self.corners[caption].applying(
            CGAffineTransform(scaleX: frame.width, y: frame.height))
          Text(artwork.title)
            .font(.system(size: min(box.width / 5, box.height / 2), weight: .semibold))
            .lineLimit(1)
            .padding(.horizontal, 6)
            .frame(width: box.width, height: box.height)
            .foregroundStyle(.white)
            .background(.black.opacity(0.78), in: RoundedRectangle(cornerRadius: 8))
            .position(x: box.midX, y: box.midY)
        }
      }
      .clipShape(RoundedRectangle(cornerRadius: 12))
      .frame(maxWidth: .infinity, maxHeight: .infinity)
  }
}
