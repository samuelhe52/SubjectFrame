# SubjectFrame

[![Swift versions](https://img.shields.io/endpoint?url=https%3A%2F%2Fswiftpackageindex.com%2Fapi%2Fpackages%2Fsamuelhe52%2FSubjectFrame%2Fbadge%3Ftype%3Dswift-versions)](https://swiftpackageindex.com/samuelhe52/SubjectFrame)
[![Platforms](https://img.shields.io/endpoint?url=https%3A%2F%2Fswiftpackageindex.com%2Fapi%2Fpackages%2Fsamuelhe52%2FSubjectFrame%2Fbadge%3Ftype%3Dplatforms)](https://swiftpackageindex.com/samuelhe52/SubjectFrame/builds)

**Aspect fill for Swift.** The subject doesn't have to be in the middle.

![Hiroshige's original print alongside two crops. Centering cuts off the pheasant's head. SubjectFrame shifts the crop up at the same scale.](docs/framing.svg)

SubjectFrame uses Apple Vision to find important parts of an image on device. Analyze it once, then ask for a crop at any size. Your app gets a rectangle to draw and, optionally, a place for a caption.

## Try it on your images

From a checkout on macOS 13 or later, run the [SwiftUI demo](Examples/Compare):

```sh
swift run --package-path Examples/Compare
```

Watch what happens to Mount Fuji's summit in the 9:16 frame. Switch on **Compare captions** to hold the crop still and move the title instead. Choose **Open image** to try your own photo.

## Installation

Swift 6.2 or later · iOS 15+ · macOS 12+

In Xcode, add `https://github.com/samuelhe52/SubjectFrame.git` as a package dependency. For `Package.swift`:

```swift
.package(url: "https://github.com/samuelhe52/SubjectFrame.git", .upToNextMinor(from: "0.4.0"))
```

Link both [SubjectFrame](https://swiftpackageindex.com/samuelhe52/SubjectFrame/~/documentation/subjectframe) and [SubjectFrameVision](https://swiftpackageindex.com/samuelhe52/SubjectFrame/~/documentation/subjectframevision) in the app that analyzes images. A widget that reads saved analyses needs only **SubjectFrame**.

## Frame an image in SwiftUI

Run the analysis off the main thread when you load the image. Pass an upright `CGImage` with any rotation or mirroring already applied. A thumbnail works if it shows the whole image.

```swift
import CoreGraphics
import SubjectFrame
import SubjectFrameVision

@concurrent
func analyze(_ image: CGImage) async throws -> ArtworkAnalysis {
    try ArtworkAnalysis.analyze(image)
}
```

Call `try await analyze(image)` and keep the `Codable` result with the image. During layout, offset the image **before** clipping it.

```swift
import SwiftUI
import SubjectFrame

struct FramedImage: View {
    let image: CGImage
    let analysis: ArtworkAnalysis

    var body: some View {
        GeometryReader { proxy in
            let frame = proxy.size
            let source = CGSize(width: image.width, height: image.height)
            let crop = analysis.crop(imageSize: source, frameSize: frame)

            Image(decorative: image, scale: 1)
                .resizable()
                .scaledToFill()
                .frame(width: frame.width, height: frame.height)
                .offset(crop.offset(in: frame))
                .clipped()
        }
    }
}
```

In UIKit, set the image view's frame to `crop.imageFrame(in: frame)` and clip its parent. `crop.rect` describes the visible part of the **source image** in normalized, top-left coordinates.

SubjectFrame keeps a detected group together when it fits. Otherwise it favors areas that draw attention, so a narrow crop can still cut someone off. With no usable observations the crop stays centered.

## Choose a caption position

<picture>
  <source media="(max-width: 600px)" srcset="docs/widgets-mobile.webp">
  <img src="docs/widgets.webp" alt="Watchlist widgets before and after framing. The squares bring Chihiro back into view. In the wide widget, the title moves from her arm to the empty wall on the right.">
</picture>

In the square widgets, only the image moves. In the wide widget, only the caption moves.

Pass the bounds of one label at each allowed position, preferred position first. These rectangles are fractions of the **output frame**, measured from the top left.

```swift
let left = CGRect(x: 0.04, y: 0.60, width: 0.33, height: 0.31)
let right = left.offsetBy(dx: 0.59, dy: 0)
let positions = [left, right]
let crop = analysis.crop(imageSize: source, frameSize: frame, captions: positions)
let labelFrame = crop.captionIndex.map {
    positions[$0].applying(CGAffineTransform(scaleX: frame.width, y: frame.height))
}
```

Draw the label over the clipped frame. SubjectFrame estimates overlap, not text contrast. The first position wins close calls.

If the preferred label is in the bottom half, SubjectFrame gives less weight to detail near the bottom when choosing a vertical crop. Adding alternatives never changes that crop.

For a fixed bottom label, pass `hasBottomCaption: true` instead. If you never need to choose between positions, use `includeAttentionGrid: false` when analyzing the image to save cache space.

To browse the API reference offline, open the package in Xcode and choose **Product > Build Documentation**.

## License

SubjectFrame's code and documentation are licensed under the [MIT License](LICENSE). The license does not cover the third-party artwork below.

### Artwork

[Hiroshige's pheasant](https://www.metmuseum.org/art/collection/search/56592) and [Hokusai's *Red Fuji*](https://www.metmuseum.org/art/collection/search/55736) are public-domain prints from The Metropolitan Museum of Art. The widget examples use [*Spirited Away* stills](https://www.ghibli.jp/works/chihiro/) © 2001 Hayao Miyazaki/Studio Ghibli, NDDTM.
