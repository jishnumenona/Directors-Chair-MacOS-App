// DC-0137 Editor: the render engine on real media. Each test writes small
// movies, stills and sound to a temporary folder, builds a timeline with the
// same tools an agent uses, renders it and reads pixels (or loudness) back.

import AVFoundation
import CoreImage
import XCTest
@testable import DirectorsChairCore
@testable import DirectorsChairServices

@MainActor
final class EditRenderTests: XCTestCase {
    private var folder: URL!
    private let resources = EditRenderResources()

    override func setUp() async throws {
        folder = FileManager.default.temporaryDirectory.appendingPathComponent("edit-render-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    }

    override func tearDown() async throws {
        try? FileManager.default.removeItem(at: folder)
    }

    // MARK: Fixtures

    /// A movie whose colour changes over time: `colors` are shown for equal stretches.
    private func writeMovie(_ name: String, colors: [(UInt8, UInt8, UInt8)], seconds: Double, size: Int = 160, fps: Int32 = 24) async throws -> URL {
        let url = folder.appendingPathComponent(name)
        let writer = try AVAssetWriter(outputURL: url, fileType: .mov)
        let input = AVAssetWriterInput(mediaType: .video, outputSettings: [
            AVVideoCodecKey: AVVideoCodecType.h264, AVVideoWidthKey: size, AVVideoHeightKey: size * 9 / 16 / 2 * 2
        ])
        let height = size * 9 / 16 / 2 * 2
        let adaptor = AVAssetWriterInputPixelBufferAdaptor(assetWriterInput: input, sourcePixelBufferAttributes: [
            kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA,
            kCVPixelBufferWidthKey as String: size, kCVPixelBufferHeightKey as String: height
        ])
        writer.add(input)
        XCTAssertTrue(writer.startWriting())
        writer.startSession(atSourceTime: .zero)
        let frames = Int(seconds * Double(fps))
        for frame in 0..<frames {
            let color = colors[min(colors.count - 1, frame * colors.count / frames)]
            var buffer: CVPixelBuffer?
            CVPixelBufferCreate(nil, size, height, kCVPixelFormatType_32BGRA, [kCVPixelBufferIOSurfacePropertiesKey: [:]] as CFDictionary, &buffer)
            let pixels = try XCTUnwrap(buffer)
            CVPixelBufferLockBaseAddress(pixels, [])
            let base = CVPixelBufferGetBaseAddress(pixels)!.assumingMemoryBound(to: UInt8.self)
            let rowBytes = CVPixelBufferGetBytesPerRow(pixels)
            for y in 0..<height {
                for x in 0..<size {
                    let offset = y * rowBytes + x * 4
                    base[offset] = color.2; base[offset + 1] = color.1; base[offset + 2] = color.0; base[offset + 3] = 255
                }
            }
            CVPixelBufferUnlockBaseAddress(pixels, [])
            while !input.isReadyForMoreMediaData { try await Task.sleep(nanoseconds: 1_000_000) }
            adaptor.append(pixels, withPresentationTime: CMTime(value: CMTimeValue(frame), timescale: fps))
        }
        input.markAsFinished()
        writer.endSession(atSourceTime: CMTime(value: CMTimeValue(frames), timescale: fps))
        await writer.finishWriting()
        XCTAssertEqual(writer.status, .completed, "\(String(describing: writer.error))")
        return url
    }

    /// A stereo sine tone at an amplitude (0.1 = −20 dBFS).
    private func writeTone(_ name: String, seconds: Double, amplitude: Float = 0.1, frequency: Double = 1000) throws -> URL {
        let url = folder.appendingPathComponent(name)
        let format = AVAudioFormat(standardFormatWithSampleRate: 48_000, channels: 2)!
        let file = try AVAudioFile(forWriting: url, settings: [
            AVFormatIDKey: kAudioFormatLinearPCM, AVSampleRateKey: 48_000, AVNumberOfChannelsKey: 2,
            AVLinearPCMBitDepthKey: 16, AVLinearPCMIsFloatKey: false, AVLinearPCMIsBigEndianKey: false
        ])
        let count = AVAudioFrameCount(seconds * 48_000)
        let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: count)!
        buffer.frameLength = count
        for channel in 0..<2 {
            let samples = buffer.floatChannelData![channel]
            for index in 0..<Int(count) { samples[index] = amplitude * Float(sin(2 * .pi * frequency * Double(index) / 48_000)) }
        }
        try file.write(from: buffer)
        return url
    }

    private func writeStill(_ name: String, color: (CGFloat, CGFloat, CGFloat), width: Int = 200, height: Int = 200) throws -> URL {
        let url = folder.appendingPathComponent(name)
        let context = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
                                space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        context.setFillColor(CGColor(srgbRed: color.0, green: color.1, blue: color.2, alpha: 1))
        context.fill(CGRect(x: 0, y: 0, width: width, height: height))
        try EditRenderer.png(context.makeImage()!).write(to: url)
        return url
    }

    private func makeSession(_ files: [URL]) async -> EditSession {
        var document = EditDocument(name: "Render")
        document.settings = EditSettings(width: 320, height: 180, frameRate: EditFrameRate(numerator: 24))
        let session = EditSession(document: document, projectFolder: folder)
        var sources: [EditSource] = []
        for file in files {
            if var source = await EditMediaProbe.source(for: file, projectFolder: folder) {
                source.id = file.deletingPathExtension().lastPathComponent
                sources.append(source)
            }
        }
        session.upsertSources(sources)
        return session
    }

    private func frame(_ session: EditSession, at seconds: Double) async throws -> CGImage {
        try await EditRenderer.frame(session.document, at: seconds, maxWidth: 320, resources: resources,
                                     resolve: { session.url(for: $0) })
    }

    /// RGB (0…255) at a point given as fractions of the picture from its top-left.
    private func pixel(_ image: CGImage, _ fx: Double, _ fy: Double) -> (r: Int, g: Int, b: Int) {
        let width = image.width, height = image.height
        var data = [UInt8](repeating: 0, count: width * height * 4)
        let context = CGContext(data: &data, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width * 4,
                                space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        context.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
        let x = min(width - 1, Int(fx * Double(width))), y = min(height - 1, Int(fy * Double(height)))
        let offset = y * width * 4 + x * 4
        return (Int(data[offset]), Int(data[offset + 1]), Int(data[offset + 2]))
    }

    private func assertColor(_ pixel: (r: Int, g: Int, b: Int), near expected: (Int, Int, Int), tolerance: Int = 40,
                             _ message: String = "", file: StaticString = #filePath, line: UInt = #line) {
        XCTAssertTrue(abs(pixel.r - expected.0) <= tolerance && abs(pixel.g - expected.1) <= tolerance && abs(pixel.b - expected.2) <= tolerance,
                      "\(message) got \(pixel), expected about \(expected)", file: file, line: line)
    }

    // MARK: Tests

    func testKernelsCompileOnThisMac() {
        XCTAssertTrue(EditKernels.available, "the Metal Core Image kernels (CDL, keyers, mix) must compile at run time")
        for name in ["dcCDL", "dcLiftGammaGain", "dcChromaKey", "dcLumaKey", "dcMix", "dcOpacity"] {
            XCTAssertNotNil(EditKernels.color(name), name)
        }
    }

    func testAClipRendersItsSourceAndGapsShowTheBackground() async throws {
        let red = try await writeMovie("red.mov", colors: [(220, 30, 30)], seconds: 2)
        let session = await makeSession([red])
        try session.perform("timeline_set_settings", ["backgroundColor": "#0000FF"])
        try session.perform("clip_insert", ["sourceId": "red", "mode": "overwrite", "at": 1, "duration": 1])
        assertColor(pixel(try await frame(session, at: 1.5), 0.5, 0.5), near: (220, 30, 30), "the clip")
        assertColor(pixel(try await frame(session, at: 0.5), 0.5, 0.5), near: (0, 0, 255), "the gap before it")
    }

    func testSourceInSlipAndSpeedSelectTheRightFrames() async throws {
        // First second red, second second green, third blue.
        let rgb = try await writeMovie("rgb.mov", colors: [(220, 30, 30), (30, 200, 30), (30, 30, 220)], seconds: 3)
        let session = await makeSession([rgb])
        let inserted = try session.perform("clip_insert", ["sourceId": "rgb", "sourceIn": 1, "duration": 1])
        let clipId = EditValue.string(inserted["clipId"]!.stringValue!)
        assertColor(pixel(try await frame(session, at: 0.5), 0.5, 0.5), near: (30, 200, 30), "sourceIn 1 s shows the green second")
        try session.perform("clip_slip", ["clipId": clipId, "delta": 1])
        assertColor(pixel(try await frame(session, at: 0.5), 0.5, 0.5), near: (30, 30, 220), "slipped a second later shows blue")
        try session.perform("clip_slip", ["clipId": clipId, "delta": -2])
        try session.perform("clip_trim", ["clipId": clipId, "edge": "end", "delta": 2])
        try session.perform("clip_set_speed", ["clipId": clipId, "speed": 2])
        XCTAssertEqual(session.document.duration, EditClock.ticks(seconds: 1.5))
        assertColor(pixel(try await frame(session, at: 0.25), 0.5, 0.5), near: (220, 30, 30), "double speed: 0.25 s is source 0.5 s")
        assertColor(pixel(try await frame(session, at: 0.75), 0.5, 0.5), near: (30, 200, 30), "0.75 s is source 1.5 s")
        assertColor(pixel(try await frame(session, at: 1.25), 0.5, 0.5), near: (30, 30, 220), "1.25 s is source 2.5 s")
    }

    func testFramingPicturesInPictureAndOpacity() async throws {
        let red = try await writeMovie("red.mov", colors: [(220, 30, 30)], seconds: 2)
        let green = try await writeMovie("green.mov", colors: [(30, 200, 30)], seconds: 2)
        let session = await makeSession([red, green])
        try session.perform("clip_insert", ["sourceId": "red", "duration": 2])
        try session.perform("track_add", ["kind": "video"])
        let top = try session.perform("clip_insert", ["sourceId": "green", "duration": 2, "trackId": .string(session.document.videoTracks[1].id)])
        let topId = EditValue.string(top["clipId"]!.stringValue!)
        assertColor(pixel(try await frame(session, at: 1), 0.5, 0.5), near: (30, 200, 30), "the upper track covers the lower")
        try session.perform("comp_picture_in_picture", ["clipId": topId, "corner": "bottomRight", "size": 0.3, "margin": 0.05])
        let pip = try await frame(session, at: 1)
        assertColor(pixel(pip, 0.5, 0.5), near: (220, 30, 30), "the centre shows the lower track again")
        assertColor(pixel(pip, 0.8, 0.8), near: (30, 200, 30), "the corner holds the small picture")
        assertColor(pixel(pip, 0.2, 0.2), near: (220, 30, 30))
        try session.perform("transform_reset", ["clipId": topId])
        try session.perform("clip_update", ["clipId": topId, "opacity": 0.5])
        let mixed = pixel(try await frame(session, at: 1), 0.5, 0.5)
        XCTAssertTrue(mixed.r > 80 && mixed.r < 200 && mixed.g > 80 && mixed.g < 200, "half opacity mixes the two: \(mixed)")
        try session.perform("clip_update", ["clipId": topId, "opacity": 1])
        try session.perform("transform_crop", ["clipId": topId, "left": 0.5])
        let cropped = try await frame(session, at: 1)
        assertColor(pixel(cropped, 0.25, 0.5), near: (220, 30, 30), "the cropped half reveals the lower track")
        assertColor(pixel(cropped, 0.75, 0.5), near: (30, 200, 30))
        try session.perform("transform_reset", ["clipId": topId])
        try session.perform("transform_position", ["clipId": topId, "x": 0.5])
        let moved = try await frame(session, at: 1)
        assertColor(pixel(moved, 0.25, 0.5), near: (220, 30, 30), "moved half a frame right")
        assertColor(pixel(moved, 0.75, 0.5), near: (30, 200, 30))
    }

    func testKeyframedZoomAnimatesOverTheClip() async throws {
        let still = try writeStill("dot.png", color: (1, 1, 1), width: 90, height: 90)
        let session = await makeSession([still])
        let inserted = try session.perform("clip_insert", ["sourceId": "dot", "duration": 2])
        let clipId = EditValue.string(inserted["clipId"]!.stringValue!)
        // A square still fitted into 16:9 leaves bars; zooming to 2× fills the width.
        assertColor(pixel(try await frame(session, at: 0.1), 0.1, 0.5), near: (0, 0, 0), "bars beside the fitted square")
        try session.perform("motion_zoom", ["clipId": clipId, "from": 1, "to": 2, "ease": "linear"])
        assertColor(pixel(try await frame(session, at: 0.05), 0.1, 0.5), near: (0, 0, 0), "still fitted at the start")
        assertColor(pixel(try await frame(session, at: 1.95), 0.1, 0.5), near: (255, 255, 255), "zoomed in by the end")
    }

    func testDissolveAndFadeBlendAcrossTheCut() async throws {
        let red = try await writeMovie("red.mov", colors: [(220, 30, 30)], seconds: 3)
        let blue = try await writeMovie("blue.mov", colors: [(30, 30, 220)], seconds: 3)
        let session = await makeSession([red, blue])
        let first = try session.perform("clip_insert", ["sourceId": "red", "sourceIn": 0, "duration": 2])
        try session.perform("clip_insert", ["sourceId": "blue", "sourceIn": 1, "duration": 2])
        let added = try session.perform("transition_add", ["clipId": .string(first["clipId"]!.stringValue!), "edge": "end", "type": "dissolve", "duration": 1])
        XCTAssertEqual(added["duration"]?.doubleValue, 1)
        assertColor(pixel(try await frame(session, at: 1.0), 0.5, 0.5), near: (220, 30, 30), "before the transition")
        let middle = pixel(try await frame(session, at: 2.0), 0.5, 0.5)
        XCTAssertTrue(middle.r > 70 && middle.r < 190 && middle.b > 70 && middle.b < 190, "the middle of a dissolve mixes both shots: \(middle)")
        assertColor(pixel(try await frame(session, at: 3.0), 0.5, 0.5), near: (30, 30, 220), "after it")
        // A wipe at its midpoint shows one shot on each side.
        try session.perform("transition_update", ["transitionId": .string(added["transitionId"]!.stringValue!), "type": "wipeRight"])
        let wipe = try await frame(session, at: 2.0)
        assertColor(pixel(wipe, 0.1, 0.5), near: (30, 30, 220), "the new shot has wiped in from the left")
        assertColor(pixel(wipe, 0.9, 0.5), near: (220, 30, 30), "the old shot remains on the right")
        // A fade in from nothing.
        try session.perform("transition_add", ["clipId": .string(first["clipId"]!.stringValue!), "edge": "start", "duration": 1])
        let fading = pixel(try await frame(session, at: 0.25), 0.5, 0.5)
        XCTAssertTrue(fading.r > 20 && fading.r < 170, "a quarter of the way into a fade in: \(fading)")
    }

    func testGradeEffectsChangeTheColour() async throws {
        let gray = try await writeMovie("gray.mov", colors: [(110, 110, 110)], seconds: 1)
        let session = await makeSession([gray])
        let inserted = try session.perform("clip_insert", ["sourceId": "gray", "duration": 1])
        let clipId = EditValue.string(inserted["clipId"]!.stringValue!)
        let base = pixel(try await frame(session, at: 0.5), 0.5, 0.5)
        try session.perform("color_grade", ["clipId": clipId, "exposure": 1])
        let brighter = pixel(try await frame(session, at: 0.5), 0.5, 0.5)
        XCTAssertGreaterThan(brighter.g, base.g + 25, "one stop brighter")
        try session.perform("color_grade", ["clipId": clipId, "exposure": 0, "temperature": 60])
        let warm = pixel(try await frame(session, at: 0.5), 0.5, 0.5)
        XCTAssertGreaterThan(warm.r, warm.b + 8, "a positive temperature warms the picture: \(warm)")
        try session.perform("color_grade", ["clipId": clipId, "temperature": -60])
        let cool = pixel(try await frame(session, at: 0.5), 0.5, 0.5)
        XCTAssertGreaterThan(cool.b, cool.r + 8, "a negative temperature cools it: \(cool)")
        try session.perform("effect_remove", ["clipId": clipId])
        try session.perform("effect_add", ["clipId": clipId, "type": "color.cdl", "params": ["slopeR": 2, "slopeB": 0]])
        let cdl = pixel(try await frame(session, at: 0.5), 0.5, 0.5)
        XCTAssertTrue(cdl.r > base.r + 25 && cdl.b < 30, "CDL slope per channel: \(cdl)")
        try session.perform("effect_remove", ["clipId": clipId])
        try session.perform("effect_add", ["clipId": clipId, "type": "color.invert"])
        let inverted = pixel(try await frame(session, at: 0.5), 0.5, 0.5)
        XCTAssertGreaterThan(inverted.g, base.g + 20, "a dark grey inverts to a light one")
    }

    func testEveryBuiltInEffectAndTransitionRendersWithoutBreakingTheFrame() async throws {
        let rgb = try await writeMovie("rgb.mov", colors: [(200, 60, 40), (40, 180, 90)], seconds: 4)
        let session = await makeSession([rgb])
        let first = try session.perform("clip_insert", ["sourceId": "rgb", "sourceIn": 0, "duration": 1.5])
        try session.perform("clip_insert", ["sourceId": "rgb", "sourceIn": 2, "duration": 1.5])
        let clipId = EditValue.string(first["clipId"]!.stringValue!)
        let lutURL = folder.appendingPathComponent("identity.cube")
        var cube = "TITLE \"Identity\"\nLUT_3D_SIZE 2\n"
        for b in 0..<2 { for g in 0..<2 { for r in 0..<2 { cube += "\(r) \(g) \(b)\n" } } }
        try cube.write(to: lutURL, atomically: true, encoding: .utf8)
        for spec in EditCatalog.effects {
            var params: [String: EditValue] = [:]
            if spec.id == "color.lut" { params["lut"] = .string(lutURL.path) }
            try session.perform("effect_add", ["clipId": clipId, "type": .string(spec.id), "params": .object(params)])
            let image = try await frame(session, at: 0.5)
            XCTAssertEqual(image.width, 320, spec.id)
            try session.perform("effect_remove", ["clipId": clipId])
        }
        for spec in EditCatalog.transitions where spec.id != "crossfade" {
            try session.perform("transition_add", ["clipId": clipId, "edge": "end", "type": .string(spec.id), "duration": 0.5])
            let image = try await frame(session, at: 1.5)
            XCTAssertEqual(image.height, 180, spec.id)
        }
    }

    func testLUTParsesAndAppliesAChannelSwap() async throws {
        // A 2-point cube that swaps red and blue.
        var cube = "LUT_3D_SIZE 2\n"
        for b in 0..<2 { for g in 0..<2 { for r in 0..<2 { cube += "\(b) \(g) \(r)\n" } } }
        let lut = try XCTUnwrap(EditLUT.parse(cube: cube))
        XCTAssertEqual(lut.size, 2)
        XCTAssertNil(EditLUT.parse(cube: "LUT_3D_SIZE 2\n0 0 0\n"))
        let url = folder.appendingPathComponent("swap.cube")
        try cube.write(to: url, atomically: true, encoding: .utf8)
        let red = try await writeMovie("red.mov", colors: [(220, 30, 30)], seconds: 1)
        let session = await makeSession([red])
        let inserted = try session.perform("clip_insert", ["sourceId": "red", "duration": 1])
        try session.perform("effect_add", ["clipId": .string(inserted["clipId"]!.stringValue!), "type": "color.lut", "params": ["lut": .string(url.path)]])
        let swapped = pixel(try await frame(session, at: 0.5), 0.5, 0.5)
        XCTAssertTrue(swapped.b > 150 && swapped.r < 90, "red became blue: \(swapped)")
    }

    func testTitlesStillsAndAdjustmentLayersRenderWithNoVideoAtAll() async throws {
        let still = try writeStill("card.png", color: (0.1, 0.2, 0.8), width: 320, height: 180)
        let session = await makeSession([still])
        try session.perform("clip_insert", ["sourceId": "card", "duration": 2])
        try session.perform("clip_add_title", ["text": "HELLO", "at": 0, "duration": 2, "fontSize": 0.4, "color": "#FFFFFF", "shadowOpacity": 0])
        let image = try await frame(session, at: 1)
        assertColor(pixel(image, 0.03, 0.05), near: (25, 51, 204), "the still fills the frame behind the title")
        var white = 0
        for step in 0..<40 {
            let p = pixel(image, 0.2 + Double(step) * 0.015, 0.5)
            if p.r > 200 && p.g > 200 && p.b > 200 { white += 1 }
        }
        XCTAssertGreaterThan(white, 3, "the title's letters are drawn across the middle")
        let adjustment = try session.perform("clip_add_adjustment", ["at": 0, "duration": 2])
        try session.perform("effect_add", ["clipId": .string(adjustment["clipId"]!.stringValue!), "type": "color.blackAndWhite"])
        let gray = pixel(try await frame(session, at: 1), 0.03, 0.05)
        XCTAssertLessThan(abs(gray.r - gray.b), 12, "the adjustment layer desaturates what is beneath it: \(gray)")
    }

    func testExportWritesAMovieOfTheRightLengthAndSize() async throws {
        let red = try await writeMovie("red.mov", colors: [(220, 30, 30)], seconds: 2)
        let tone = try writeTone("tone.wav", seconds: 2)
        let session = await makeSession([red, tone])
        try session.perform("clip_insert", ["sourceId": "red", "duration": 1.5])
        try session.perform("clip_insert", ["sourceId": "tone", "duration": 1.5])
        let output = folder.appendingPathComponent("out/final.mp4")
        let warnings = try await EditRenderer.export(session.document, to: output, preset: EditExportPreset.named("h264")!,
                                                     resources: resources, resolve: { session.url(for: $0) })
        XCTAssertEqual(warnings, [])
        let asset = AVURLAsset(url: output)
        let duration = try await asset.load(.duration).seconds
        XCTAssertEqual(duration, 1.5, accuracy: 0.1)
        let video = try await asset.loadTracks(withMediaType: .video)
        let size = try await XCTUnwrap(video.first).load(.naturalSize)
        XCTAssertEqual(size, CGSize(width: 320, height: 180))
        let audio = try await asset.loadTracks(withMediaType: .audio)
        XCTAssertEqual(audio.count, 1)
        // The exported picture is the edit's picture.
        let generator = AVAssetImageGenerator(asset: asset)
        let exported = try await generator.image(at: CMTime(seconds: 0.7, preferredTimescale: 600)).image
        assertColor(pixel(exported, 0.5, 0.5), near: (220, 30, 30), tolerance: 50, "export matches the preview")
    }

    func testLoudnessFollowsGainFadesAndMute() async throws {
        let tone = try writeTone("tone.wav", seconds: 4, amplitude: 0.1)
        let session = await makeSession([tone])
        let inserted = try session.perform("clip_insert", ["sourceId": "tone", "duration": 4])
        let clipId = EditValue.string(inserted["clipId"]!.stringValue!)
        func measure() async throws -> EditRenderer.Loudness {
            try await EditRenderer.loudness(session.document, resources: resources, resolve: { session.url(for: $0) })
        }
        let base = try await measure()
        XCTAssertEqual(base.integrated, -20, accuracy: 1.2, "a −20 dBFS stereo 1 kHz tone reads about −20 LUFS")
        XCTAssertEqual(base.peak, -20, accuracy: 0.8)
        try session.perform("audio_set_gain", ["clipId": clipId, "gainDb": -6])
        let quieter = try await measure()
        XCTAssertEqual(quieter.integrated, base.integrated - 6, accuracy: 0.6, "−6 dB of clip gain lowers loudness by 6 LU")
        try session.perform("track_update", ["trackId": .string(session.document.audioTracks[0].id), "gainDb": -6])
        let quietest = try await measure()
        XCTAssertEqual(quietest.integrated, base.integrated - 12, accuracy: 0.8, "track gain stacks on clip gain")
        try session.perform("audio_set_gain", ["clipId": clipId, "gainDb": 0, "muted": true])
        let silent = try await measure()
        XCTAssertTrue(silent.silent)
    }

    func testProbeReadsMediaFacts() async throws {
        let movie = try await writeMovie("probe.mov", colors: [(10, 10, 10)], seconds: 2, size: 160)
        let tone = try writeTone("probe.wav", seconds: 1)
        let still = try writeStill("probe.png", color: (1, 0, 0), width: 64, height: 32)
        let probedVideo = await EditMediaProbe.source(for: movie, projectFolder: folder)
        let video = try XCTUnwrap(probedVideo)
        XCTAssertEqual(video.kind, .video)
        XCTAssertEqual(video.path, "probe.mov", "paths inside the project are stored relative to it")
        XCTAssertEqual(EditClock.seconds(video.duration), 2, accuracy: 0.05)
        XCTAssertEqual(video.width, 160)
        XCTAssertFalse(video.hasAudio)
        let probedAudio = await EditMediaProbe.source(for: tone, projectFolder: nil)
        let audio = try XCTUnwrap(probedAudio)
        XCTAssertEqual(audio.kind, .audio)
        XCTAssertTrue(audio.path.hasPrefix("/"))
        XCTAssertEqual(audio.audioChannels, 2)
        let probedImage = await EditMediaProbe.source(for: still, projectFolder: folder)
        let image = try XCTUnwrap(probedImage)
        XCTAssertEqual([image.width, image.height], [64, 32])
        XCTAssertTrue(image.isTimeless)
        let probedMissing = await EditMediaProbe.source(for: folder.appendingPathComponent("gone.mov"), projectFolder: folder)
        let missing = try XCTUnwrap(probedMissing)
        XCTAssertTrue(missing.missing)
        let none = await EditMediaProbe.source(for: folder.appendingPathComponent("notes.txt"), projectFolder: folder)
        XCTAssertNil(none)
        let peaks = await EditMediaProbe.waveform(for: tone, buckets: 20)
        XCTAssertEqual(peaks.count, 20)
        XCTAssertEqual(Double(peaks[10]), 0.1, accuracy: 0.05)
        let thumbnail = await EditMediaProbe.thumbnail(for: movie)
        XCTAssertNotNil(thumbnail)
    }
}
