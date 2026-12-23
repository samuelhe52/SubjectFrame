import ImageIO
import SubjectFrame
import SubjectFrameVision
import SwiftUI
import UniformTypeIdentifiers

@main
struct CompareApp: App {
  init() {
    // A SwiftPM executable has no app bundle to register it with the Dock.
    NSApplication.shared.setActivationPolicy(.regular)
  }

  var body: some Scene {
    Window("SubjectFrame", id: "compare") {
      CompareView()
    }
    .defaultSize(width: 900, height: 600)
    .windowResizability(.contentMinSize)
  }
}

struct Artwork {
  let image: CGImage
  let title: String
  let analysis: ArtworkAnalysis

  @concurrent static func load(_ url: URL) async throws -> Artwork {
    let scoped = url.startAccessingSecurityScopedResource()
    defer { if scoped { url.stopAccessingSecurityScopedResource() } }
    let options: [CFString: Any] = [
      kCGImageSourceCreateThumbnailFromImageAlways: true,
      kCGImageSourceCreateThumbnailWithTransform: true,
      kCGImageSourceThumbnailMaxPixelSize: 2048,
    ]
    guard let source = CGImageSourceCreateWithURL(url as CFURL, nil),
      let image = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary)
    else { throw CocoaError(.fileReadCorruptFile) }

    return Artwork(
      image: image, title: url.deletingPathExtension().lastPathComponent,
      analysis: try ArtworkAnalysis.analyze(image))
  }
}

struct CompareView: View {
  // Hokusai, South Wind, Clear Sky. The Met, public domain.
  // https://www.metmuseum.org/art/collection/search/55736
  @State private var url = Bundle.module.url(forResource: "Red Fuji", withExtension: "webp")!
  @State private var artwork: Artwork?
  @State private var error: String?
  @State private var opening = false
  @State private var ratio = 9.0 / 16
  @State private var captions = false

  var body: some View {
    VStack(spacing: 20) {
      HStack(spacing: 20) {
        Picker("Frame", selection: $ratio) {
          Text("9:16").tag(9.0 / 16)
          Text("4:5").tag(4.0 / 5)
          Text("1:1").tag(1.0)
          Text("16:9").tag(16.0 / 9)
        }
        .pickerStyle(.segmented)
        .fixedSize()
        Toggle("Compare captions", isOn: $captions)
        Spacer()
        Button("Open image…") { opening = true }
          .keyboardShortcut("o")
      }
      Group {
        if let error {
          Text(error).foregroundStyle(.secondary)
        } else if let artwork {
          Comparison(artwork: artwork, ratio: ratio, captions: captions)
        } else {
          ProgressView("Analyzing image…")
        }
      }
      .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
    .padding(24)
    .frame(minWidth: 680, minHeight: 420)
    .fileImporter(isPresented: $opening, allowedContentTypes: [.image]) { result in
      do { url = try result.get() } catch { self.error = error.localizedDescription }
    }
    .task(id: url) {
      artwork = nil
      error = nil
      do {
        let loaded = try await Artwork.load(url)
        if !Task.isCancelled { artwork = loaded }
      } catch {
        if !Task.isCancelled { self.error = error.localizedDescription }
      }
    }
  }
}
