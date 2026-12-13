# CaptionCrop

Choose an aspect-fill crop for a widget or screen saver. Run Vision once on the host, then reuse a small, Codable analysis across frame sizes. No network, model downloads or rendering framework required.

Swift 6.2 · iOS 15+ · macOS 12+

```swift
.package(url: "https://github.com/samuelhe52/CaptionCrop.git", exact: "0.1.0")
```

Link `CaptionCrop` wherever you select crops. Also link `CaptionCropVision` where you analyze images. Private package resolution requires read access to this repository.

## Fixed bottom caption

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

Use an upright bitmap; apply EXIF orientation when decoding. Analyze off the main thread. A thumbnail is sufficient if it shows the same area as the original. The analyzer caps the longest edge at `ArtworkAnalysis.maximumPixelSize`. Store the result, not the crop. `ArtworkAnalysis()` gives centered aspect fill if analysis fails.

The compact path stores two 34-byte projections plus subject boxes. A fitting group takes priority. Otherwise the crop keeps attention away from the edges, discounting the lower portion of a vertical crop for a bottom caption. Omit `hasBottomCaption` for plain images.

## Choose a caption position

```swift
func chooseCorner(image: CGImage, frame: CGSize, hasEmbeddedText: Bool?) throws -> ArtworkCrop {
    let analysis = try ArtworkAnalysis.analyze(image, hasEmbeddedText: hasEmbeddedText)
    let left = CGRect(x: 0.06, y: 0.8, width: 0.4, height: 0.14)
    let right = CGRect(x: 0.54, y: 0.8, width: 0.4, height: 0.14)
    return analysis.crop(
        imageSize: CGSize(width: image.width, height: image.height),
        frameSize: frame, captions: [left, right])
}
```

`hasEmbeddedText` describes lettering **already in the pixels**. Only `true` asks Vision for text rectangles. No transcription is stored. Unknown (`nil`) and `false` skip this extra pass. Include the hint and grid option in your cache identity. Stylized lettering can be missed; a language code is not proof of a title.

Supply normalized **frame** rectangles in preference order. The first sets the baseline composition. `captionIndex` selects one alternative, or is nil for no caption. The default preserves that crop and moves only the label when a materially clearer location exists. `allowReframing: true` additionally permits small corrections up to 6% of the viewport. A saved grid adds 1,156 bytes before serialization. Without it only detected text regions inform placement.

`rect` is normalized to the **source**. All geometry starts at the top left. Render the original at `crop.imageFrame(in: frame)` in a clipped viewport, flipping Y for a bottom-left coordinate system. In SwiftUI, use `.scaledToFill().offset(crop.offset(in: frame)).frame(width: frame.width, height: frame.height).clipped()` on a resizable image. Draw the caption over the viewport, not the translated image.

## Local comparison on macOS

```sh
swift test
swift run --package-path Examples/CropGallery CropGallery gallery.html --text poster.jpg --clean backdrop.heic --unknown other.png
open gallery.html
```

A flag applies to all following images until the next flag; default is unknown. Portrait and square inputs are grouped as posters, landscape as backdrops. The HTML embeds artwork; keep it private. Export votes as JSON before closing.

| Method | Change relative to the original widget crop (B) |
| --- | --- |
| E | Choose a corner without moving the image |
| F | Keep the lower-left label and allow a small image shift |
| G | Allow both |
| H | Same as G with the source text hint; compare directly to G |

A change is not necessarily an improvement. The gallery hides nearly identical pairs by default. Counts of differences measure how often a policy intervenes, not how often it wins.
