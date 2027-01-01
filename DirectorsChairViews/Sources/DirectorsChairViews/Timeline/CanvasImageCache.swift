// DirectorsChairViews/Sources/DirectorsChairViews/Timeline/CanvasImageCache.swift
//
// WS9.2 — no synchronous disk I/O inside Canvas draw closures.
//
// A draw-path lookup either returns an already-loaded image or kicks off a
// background load and returns nil (the caller draws a placeholder). When the
// load lands, `onImageLoaded` fires on the main queue so the view can bump a
// version counter and redraw with the image.
//
// N-055: what is kept is a small picture that is already decoded. It used to
// be `NSImage(contentsOf:)`, which reads nothing until it is drawn, and a
// Canvas that redraws as the playhead moves then decoded every visible
// picture's full PNG again on the main thread at each redraw: 46% of the
// main thread while a film played (docs/perf/playback-clock.md).

import AppKit
import ImageIO

@MainActor
final class CanvasImageCache {
    private var images: [String: NSImage] = [:]
    private var inFlight: Set<String> = []
    private var failed: Set<String> = []

    /// Called on the main queue after a background load completes.
    var onImageLoaded: (() -> Void)?

    /// Draw-path lookup: cached image, or nil while a background load runs.
    func image(forRelativePath path: String, base: URL) -> NSImage? {
        if let img = images[path] { return img }
        guard !inFlight.contains(path), !failed.contains(path) else { return nil }
        inFlight.insert(path)

        let fullPath = base.appendingPathComponent(path)
        DispatchQueue.global(qos: .userInitiated).async {
            let loaded = Self.decoded(fullPath, longestSide: Self.shotPictureSide)
            DispatchQueue.main.async {
                self.inFlight.remove(path)
                if let loaded {
                    self.images[path] = loaded
                    self.onImageLoaded?()
                } else {
                    // Remember the failure so a missing file doesn't retrigger
                    // a load on every redraw (retry storm).
                    self.failed.insert(path)
                }
            }
        }
        return nil
    }

    /// The longest side, in pixels, of a shot's picture on the timeline: a
    /// row at its tallest (240 points) on a Retina screen is 480 pixels
    /// high, 853 wide for a 16:9 picture.
    nonisolated static let shotPictureSide = 864

    /// The longest side of a character's picture in a line's block.
    nonisolated static let avatarSide = 128

    /// A picture read from disk, made no larger than `longestSide` pixels and
    /// decoded now, on the calling thread, so drawing it costs nothing more.
    /// A picture already smaller is kept at its own size.
    nonisolated static func decoded(_ url: URL, longestSide: Int) -> NSImage? {
        guard let source = CGImageSourceCreateWithURL(url as CFURL, [kCGImageSourceShouldCache: false] as CFDictionary) else { return nil }
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceShouldCacheImmediately: true,
            kCGImageSourceThumbnailMaxPixelSize: longestSide,
        ]
        guard let picture = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary) else { return nil }
        return NSImage(cgImage: picture, size: NSSize(width: picture.width, height: picture.height))
    }
}
