# CaptionCrop

Frame artwork to fill a view, then choose where to put a caption without moving the image. CaptionCrop returns geometry; your app draws the artwork and text.

Swift 6.2 · iOS 15+ · macOS 12+

```swift
.package(url: "https://github.com/samuelhe52/CaptionCrop.git", exact: "0.2.0")
```

Link `CaptionCropVision` and `CaptionCrop` in the app that analyzes images. An extension that reads saved analyses needs only `CaptionCrop`. Run Vision off the main thread on an upright bitmap and reuse the `Codable` analysis for different view sizes. A thumbnail works if it shows the same area as the original.

## Frame an image

```swift
import CaptionCrop
import CaptionCropVision
import CoreGraphics

func widgetCrop(image: CGImage, frame: CGSize) throws -> ArtworkCrop {
    let analysis = try ArtworkAnalysis.analyze(image, includeAttentionGrid: false)
    let size = CGSize(width: image.width, height: image.height)
    return analysis.crop(imageSize: size, frameSize: frame, hasBottomCaption: true)
}
```

Use `hasBottomCaption: true` for a fixed label near the bottom. When cropping vertically, this favors keeping important detail higher in the frame. Omit it for plain artwork. The crop keeps groups together when they fit, but a narrow frame can still cut off subjects.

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

Pass the measured bounds of one label at each allowed position, normalized to the **output frame**. Put your preferred position first. Its vertical center determines whether to reserve bottom space. Adding alternatives never changes the crop.

`captionIndex` selects a position (`0` for left or `1` for right here). The first wins close calls. Selection estimates visual importance, not text legibility. If every position overlaps the subject, the label may still cover it. Use the default analysis for placement; the compact analysis in the first example always keeps the first position.

## Draw the result

All coordinates start at the top left. `rect` is the visible portion of the **source image**, normalized to its width and height. To draw the full image inside a clipped viewport, use `crop.imageFrame(in: frame)` or apply `crop.offset(in: frame)` after centered aspect fill. Draw the caption over the viewport, not the translated image.
