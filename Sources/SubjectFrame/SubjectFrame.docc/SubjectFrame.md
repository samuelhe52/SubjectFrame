# ``SubjectFrame``

Choose an aspect-fill crop and a place for an optional caption.

## Overview

Use `SubjectFrameVision` to analyze an image in your app. A widget can decode
that same ``ArtworkAnalysis`` and choose a crop without loading Vision.

```swift
import Foundation
import SubjectFrame

func widgetCrop(data: Data, imageSize: CGSize, widgetSize: CGSize) throws -> ArtworkCrop {
    let analysis = try JSONDecoder().decode(ArtworkAnalysis.self, from: data)
    return analysis.crop(imageSize: imageSize, frameSize: widgetSize)
}
```

Keep the image dimensions with the image. The analysis stores relative positions,
so it also works with a smaller rendition of the same composition.

## Topics

### Framing and drawing

- ``ArtworkAnalysis``
- ``ArtworkCrop``
