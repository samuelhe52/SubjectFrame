# SubjectFrame

Keep the subject in view when an image fills a frame. SubjectFrame uses Apple Vision to find important regions on device. Analyze an image once, then reuse the result for a square thumbnail, a wide banner or a full-screen backdrop. Your app draws the image and can optionally ask where to place a label.

## Widget comparisons

These sample widgets use the same artwork, scale and typography in each pair. In the square widgets, only the horizontal position of the image changes.

| Centered aspect fill | SubjectFrame |
| :---: | :---: |
| <img src="docs/widgets/pipe-0.png" width="220" alt="Chihiro is cut off at the left edge"> | <img src="docs/widgets/pipe-1.png" width="220" alt="Chihiro and her outstretched arm are visible"> |
| <img src="docs/widgets/pair-0.png" width="220" alt="Haku is at the right edge and Chihiro is outside the frame"> | <img src="docs/widgets/pair-1.png" width="220" alt="Haku and Chihiro fit together in the square"> |

In a wider widget, the same pipe scene already fits across the frame. Give SubjectFrame two possible label positions and it can move the text off Chihiro’s arm while keeping the crop identical.

| Fixed label | Choice of two corners |
| :---: | :---: |
| <img src="docs/widgets/wide-0.png" width="360" alt="Left label overlaps Chihiro’s arm"> | <img src="docs/widgets/wide-1.png" width="360" alt="Right label sits over the empty wall"> |

Selected examples rendered with the same framing code before the package rename using [Spirited Away stills](https://www.ghibli.jp/works/chihiro/) © 2001 Studio Ghibli. The app supplies the gradient, rounded corners and text.

## Installation

Swift 6.2 · iOS 15+ · macOS 12+

```swift
.package(url: "https://github.com/samuelhe52/SubjectFrame.git", exact: "0.3.0")
```

Link `SubjectFrameVision` and `SubjectFrame` in the app that analyzes images. An extension that reads saved analyses needs only `SubjectFrame`. Run Vision off the main thread on an upright bitmap and reuse the `Codable` analysis for different view sizes. A thumbnail works if it shows the same area as the original.

## Frame an image

```swift
import SubjectFrame
import SubjectFrameVision
import CoreGraphics

func artworkCrop(image: CGImage, frame: CGSize) throws -> ArtworkCrop {
    let analysis = try ArtworkAnalysis.analyze(image, includeAttentionGrid: false)
    let size = CGSize(width: image.width, height: image.height)
    return analysis.crop(imageSize: size, frameSize: frame)
}
```

SubjectFrame tries to keep detected subjects together when they fit. A narrow frame can still cut someone off.

For a fixed label near the bottom, pass `hasBottomCaption: true`. This gives less weight to detail near the bottom when scoring vertical crops. It has no effect on horizontal crops or when a detected group fits.

## Choose a caption position

```swift
func captionedCrop(image: CGImage, frame: CGSize) throws -> ArtworkCrop {
    let analysis = try ArtworkAnalysis.analyze(image)
    let size = CGSize(width: image.width, height: image.height)
    let left = CGRect(x: 0.06, y: 0.80, width: 0.40, height: 0.14)
    let right = CGRect(x: 0.54, y: 0.80, width: 0.40, height: 0.14)
    return analysis.crop(imageSize: size, frameSize: frame, captions: [left, right])
}
```

Pass the measured bounds of one label at each allowed position, normalized to the **output frame**. Put your preferred position first. If its center falls in the lower half, SubjectFrame applies the bottom-caption hint described above. Adding alternatives never changes the crop.

`captionIndex` selects a position (`0` for left or `1` for right here). The first wins close calls. Selection estimates visual importance, not text legibility. If every position overlaps the subject, the label may still cover it. Use the default analysis for placement; the compact analysis in the first example always keeps the first position.

## Draw the result

All coordinates start at the top left. `rect` is the visible portion of the **source image**, normalized to its width and height. To draw the full image inside a clipped viewport, use `crop.imageFrame(in: frame)` or apply `crop.offset(in: frame)` after centered aspect fill. Draw the caption over the viewport, not the translated image.
