# ``SubjectFrameVision``

Analyze an image on device with Apple Vision.

## Overview

Import both modules to add Vision analysis to `ArtworkAnalysis`. Run this step
off the main thread when you load an upright bitmap, then save the result with
the image for layouts that need it later.

```swift
import CoreGraphics
import Foundation
import SubjectFrame
import SubjectFrameVision

func analysisData(for image: CGImage) throws -> Data {
    let analysis = try ArtworkAnalysis.analyze(image)
    return try JSONEncoder().encode(analysis)
}
```

If you never choose between caption positions, use `includeAttentionGrid: false`
to omit the grid from the saved data. You can still request a crop with a fixed
bottom caption.

## Topics

### Analyzing a bitmap

- ``SubjectFrame/ArtworkAnalysis/analyze(_:includeAttentionGrid:)``
- ``SubjectFrame/ArtworkAnalysis/maximumPixelSize``
