// DC-0137 Editor: the engine pieces added after the first pass, on real
// media — speed ramps, reverse, stereo pan, stabilisation and HDR. Each test
// writes its own small files, edits with the tools an agent uses, renders,
// and reads pixels or samples back.

import AVFoundation
import CoreImage
import XCTest
@testable import DirectorsChairCore
@testable import DirectorsChairServices

@MainActor
final class EditTimeAndRangeTests: XCTestCase {
    private var folder: URL!
    private let resources = EditRenderResources()

    override func setUp() async throws {
        folder = FileManager.default.temporaryDirectory.appendingPathComponent("edit-time-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        resources.projectFolder = folder
    }

    override func tearDown() async throws {
        try? FileManager.default.removeItem(at: folder)
    }

    // MARK: Fixtures

    /// A movie drawn frame by frame: `draw` fills a BGRA buffer for each frame index.
    private func writeMovie(_ name: String, seconds: Double, width: Int = 320, height: Int = 180, fps: Int32 = 24,
                            draw: (Int, UnsafeMutablePointer<UInt8>, Int) -> Void) async throws -> URL {
        let url = folder.appendingPathComponent(name)
        let writer = try AVAssetWriter(outputURL: url, fileType: .mov)
        let input = AVAssetWriterInput(mediaType: .video, outputSettings: [
            AVVideoCodecKey: AVVideoCodecType.h264, AVVideoWidthKey: width, AVVideoHeightKey: height
        ])
        let adaptor = AVAssetWriterInputPixelBufferAdaptor(assetWriterInput: input, sourcePixelBufferAttributes: [
            kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA,
            kCVPixelBufferWidthKey as String: width, kCVPixelBufferHeightKey as String: height
        ])
        writer.add(input)
        XCTAssertTrue(writer.startWriting())
        writer.startSession(atSourceTime: .zero)
        let frames = Int(seconds * Double(fps))
        for frame in 0..<frames {
            var buffer: CVPixelBuffer?
            CVPixelBufferCreate(nil, width, height, kCVPixelFormatType_32BGRA, [kCVPixelBufferIOSurfacePropertiesKey: [:]] as CFDictionary, &buffer)
            let pixels = try XCTUnwrap(buffer)
            CVPixelBufferLockBaseAddress(pixels, [])
            draw(frame, CVPixelBufferGetBaseAddress(pixels)!.assumingMemoryBound(to: UInt8.self), CVPixelBufferGetBytesPerRow(pixels))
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

    /// Red, green, blue, white — one second each.
    private func writeColours(_ name: String) async throws -> URL {
        let colours: [(UInt8, UInt8, UInt8)] = [(255, 0, 0), (0, 255, 0), (0, 0, 255), (255, 255, 255)]
        return try await writeMovie(name, seconds: 4) { frame, base, rowBytes in
            let colour = colours[min(3, frame / 24)]
            for y in 0..<180 {
                for x in 0..<320 {
                    let offset = y * rowBytes + x * 4
                    base[offset] = colour.2; base[offset + 1] = colour.1; base[offset + 2] = colour.0; base[offset + 3] = 255
                }
            }
        }
    }

    private func writeTone(_ name: String, seconds: Double, channels: Int) throws -> URL {
        let url = folder.appendingPathComponent(name)
        let format = AVAudioFormat(standardFormatWithSampleRate: 48_000, channels: AVAudioChannelCount(channels))!
        let file = try AVAudioFile(forWriting: url, settings: [
            AVFormatIDKey: kAudioFormatLinearPCM, AVSampleRateKey: 48_000, AVNumberOfChannelsKey: channels,
            AVLinearPCMBitDepthKey: 16, AVLinearPCMIsFloatKey: false, AVLinearPCMIsBigEndianKey: false
        ])
        let count = AVAudioFrameCount(seconds * 48_000)
        let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: count)!
        buffer.frameLength = count
        for channel in 0..<channels {
            let samples = buffer.floatChannelData![channel]
            for index in 0..<Int(count) { samples[index] = 0.2 * Float(sin(2 * .pi * 440 * Double(index) / 48_000)) }
        }
        try file.write(from: buffer)
        return url
    }

    private func makeSession(_ files: [URL], settings: EditSettings = EditSettings(width: 320, height: 180, frameRate: EditFrameRate(numerator: 24))) async -> EditSession {
        var document = EditDocument(name: "Time")
        document.settings = settings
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

    private func rgba(_ image: CGImage) -> [UInt8] {
        var data = [UInt8](repeating: 0, count: image.width * image.height * 4)
        let context = CGContext(data: &data, width: image.width, height: image.height, bitsPerComponent: 8, bytesPerRow: image.width * 4,
                                space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        context.draw(image, in: CGRect(x: 0, y: 0, width: image.width, height: image.height))
        return data
    }

    private func centre(_ image: CGImage) -> (r: Int, g: Int, b: Int) {
        let data = rgba(image)
        let offset = (image.height / 2 * image.width + image.width / 2) * 4
        return (Int(data[offset]), Int(data[offset + 1]), Int(data[offset + 2]))
    }

    private func name(_ pixel: (r: Int, g: Int, b: Int)) -> String {
        switch (pixel.r > 128, pixel.g > 128, pixel.b > 128) {
        case (true, false, false): return "red"
        case (false, true, false): return "green"
        case (false, false, true): return "blue"
        case (true, true, true): return "white"
        default: return "other(\(pixel.r),\(pixel.g),\(pixel.b))"
        }
    }

    /// RMS of each channel of the finished mix between two times.
    private func channelLevels(_ session: EditSession, from: Double, to: Double) async throws -> (left: Double, right: Double) {
        let compiled = try await EditCompiler.compile(session.document, renderScale: 0.25, resources: resources, resolve: { session.url(for: $0) })
        XCTAssertEqual(compiled.warnings, [])
        let tracks = try await compiled.composition.loadTracks(withMediaType: .audio)
        let reader = try AVAssetReader(asset: compiled.composition)
        let output = AVAssetReaderAudioMixOutput(audioTracks: tracks, audioSettings: [
            AVFormatIDKey: kAudioFormatLinearPCM, AVSampleRateKey: 48_000, AVNumberOfChannelsKey: 2,
            AVLinearPCMBitDepthKey: 32, AVLinearPCMIsFloatKey: true, AVLinearPCMIsNonInterleaved: false,
            AVLinearPCMIsBigEndianKey: false
        ])
        output.audioMix = compiled.audioMix
        reader.add(output)
        XCTAssertTrue(reader.startReading())
        var samples: [Float] = []
        while let sample = output.copyNextSampleBuffer(), let block = CMSampleBufferGetDataBuffer(sample) {
            var length = 0
            var pointer: UnsafeMutablePointer<Int8>?
            guard CMBlockBufferGetDataPointer(block, atOffset: 0, lengthAtOffsetOut: nil, totalLengthOut: &length, dataPointerOut: &pointer) == noErr,
                  let pointer else { continue }
            pointer.withMemoryRebound(to: Float.self, capacity: length / 4) { samples.append(contentsOf: UnsafeBufferPointer(start: $0, count: length / 4)) }
        }
        let first = Int(from * 48_000), last = min(samples.count / 2, Int(to * 48_000))
        var left = 0.0, right = 0.0
        for index in first..<last {
            left += Double(samples[index * 2] * samples[index * 2]); right += Double(samples[index * 2 + 1] * samples[index * 2 + 1])
        }
        let count = Double(max(1, last - first))
        return ((left / count).squareRoot(), (right / count).squareRoot())
    }

    // MARK: Speed ramp

    func testSpeedRampPlaysFastThenSlow() async throws {
        let session = await makeSession([try await writeColours("c.mov")])
        try session.perform("clip_insert", ["sourceId": "c", "sourceIn": 0, "duration": 4])
        let id = session.document.videoTracks[0].clips[0].id
        // Double speed for a second, easing down to quarter speed by 1.5 s.
        try session.perform("clip_speed_ramp", ["clipId": .string(id), "points": [
            ["time": 0, "speed": 2, "interpolation": "linear"], ["time": 1, "speed": 2, "interpolation": "linear"],
            ["time": 1.5, "speed": 0.25, "interpolation": "linear"], ["time": 4, "speed": 0.25]
        ]])
        // Source reached: 0.25 s → 0.5 (red), 0.75 s → 1.5 (green), 1.5 s → 2.56 (blue), 3.9 s → 3.16 (white).
        var seen: [String] = []
        for time in [0.25, 0.75, 1.5, 3.9] { seen.append(name(centre(try await frame(session, at: time)))) }
        XCTAssertEqual(seen, ["red", "green", "blue", "white"])
    }

    // MARK: Reverse

    func testReversedClipPlaysItsStretchBackwards() async throws {
        let session = await makeSession([try await writeColours("c.mov")])
        try session.perform("clip_insert", ["sourceId": "c", "sourceIn": 0, "duration": 4])
        let id = session.document.videoTracks[0].clips[0].id
        try session.perform("clip_reverse", ["clipId": .string(id)])
        var seen: [String] = []
        for time in [0.5, 1.5, 2.5, 3.5] { seen.append(name(centre(try await frame(session, at: time)))) }
        XCTAssertEqual(seen, ["white", "blue", "green", "red"])
        // A part of the source, reversed, then cut in two: each half still shows the right frames.
        let second = await makeSession([try await writeColours("d.mov")])
        try second.perform("clip_insert", ["sourceId": "d", "sourceIn": 1, "sourceOut": 3])
        let part = second.document.videoTracks[0].clips[0].id
        try second.perform("clip_reverse", ["clipId": .string(part)])
        try second.perform("clip_split", ["clipId": .string(part), "at": 1])
        var halves: [String] = []
        for time in [0.5, 1.5] { halves.append(name(centre(try await frame(second, at: time)))) }
        XCTAssertEqual(halves, ["blue", "green"])
    }

    func testReversedSoundIsTheSameLengthAndAudible() async throws {
        let session = await makeSession([try writeTone("tone.wav", seconds: 3, channels: 2)])
        try session.perform("clip_insert", ["sourceId": "tone", "sourceIn": 0.5, "sourceOut": 2.5])
        try session.perform("clip_reverse", ["clipId": .string(session.document.audioTracks[0].clips[0].id)])
        let levels = try await channelLevels(session, from: 0.2, to: 1.8)
        XCTAssertEqual(levels.left, 0.2 / 2.0.squareRoot(), accuracy: 0.02)
        XCTAssertEqual(session.document.duration, EditClock.ticks(seconds: 2))
    }

    // MARK: Pan

    func testPanMovesStereoAndMonoSoundAndFollowsTheTimeline() async throws {
        let session = await makeSession([try writeTone("stereo.wav", seconds: 2, channels: 2), try writeTone("mono.wav", seconds: 2, channels: 1)])
        try session.perform("clip_insert", ["sourceId": "stereo", "duration": 1])
        try session.perform("clip_insert", ["sourceId": "mono", "duration": 1])
        let clips = session.document.audioTracks[0].clips
        try session.perform("audio_pan", ["clipId": .string(clips[0].id), "pan": -1])
        try session.perform("audio_pan", ["clipId": .string(clips[1].id), "pan": 1])
        let first = try await channelLevels(session, from: 0.1, to: 0.9)
        let second = try await channelLevels(session, from: 1.1, to: 1.9)
        // All the power on one side: √2 × the centre level; the other side silent.
        XCTAssertEqual(first.left, 0.2, accuracy: 0.02)
        XCTAssertLessThan(first.right, 0.005)
        XCTAssertLessThan(second.left, 0.005)
        XCTAssertEqual(second.right, 0.2, accuracy: 0.02)
        // Centred sound is untouched.
        try session.perform("audio_pan", ["clipId": .string(clips[0].id), "pan": 0])
        let centred = try await channelLevels(session, from: 0.1, to: 0.9)
        XCTAssertEqual(centred.left, centred.right, accuracy: 0.005)
        XCTAssertEqual(centred.left, 0.2 / 2.0.squareRoot(), accuracy: 0.02)
    }

    // MARK: Stabilise

    /// Horizontal position of the bright marker's centre, in pixels.
    private func marker(_ image: CGImage) -> (x: Double, y: Double) {
        let data = rgba(image)
        var totalX = 0.0, totalY = 0.0, count = 0.0
        for y in 0..<image.height {
            for x in 0..<image.width where data[(y * image.width + x) * 4] > 200 && data[(y * image.width + x) * 4 + 2] < 90 {
                totalX += Double(x); totalY += Double(y); count += 1
            }
        }
        return count > 0 ? (totalX / count, totalY / count) : (-1, -1)
    }

    func testStabiliseRemovesShake() async throws {
        // A fixed pseudo-random shake of up to ±7 pixels per frame.
        var seed: UInt64 = 42
        func next() -> Int { seed = seed &* 6364136223846793005 &+ 1442695040888963407; return Int((seed >> 33) % 15) - 7 }
        let shakes = (0..<72).map { _ in (next(), next()) }
        let url = try await writeMovie("shaky.mov", seconds: 3) { frame, base, rowBytes in
            let (sx, sy) = shakes[frame]
            for y in 0..<180 {
                for x in 0..<320 {
                    // A textured background of grey blocks plus one red marker, all moved together.
                    let u = x - sx + 64, v = y - sy + 64
                    // No repeating pattern: every block's shade comes from a hash of its position.
                    var hash = UInt32(truncatingIfNeeded: (u / 11) &* 73_856_093 ^ (v / 9) &* 19_349_663)
                    hash ^= hash >> 13; hash = hash &* 1_274_126_177; hash ^= hash >> 16
                    var r = UInt8(30 + hash % 120), g = r, b = r
                    if abs(u - 64 - 160) < 14, abs(v - 64 - 90) < 14 { r = 240; g = 30; b = 30 }
                    let offset = y * rowBytes + x * 4
                    base[offset] = b; base[offset + 1] = g; base[offset + 2] = r; base[offset + 3] = 255
                }
            }
        }
        let session = await makeSession([url])
        try session.perform("clip_insert", ["sourceId": "shaky", "sourceIn": 0, "duration": 3])
        let id = session.document.videoTracks[0].clips[0].id
        func spread() async throws -> Double {
            var positions: [(x: Double, y: Double)] = []
            for index in 6..<30 { positions.append(marker(try await frame(session, at: (Double(index) + 0.5) / 24))) }
            XCTAssertFalse(positions.contains { $0.x < 0 }, "the marker must be visible in every frame")
            let meanX = positions.map(\.x).reduce(0, +) / Double(positions.count), meanY = positions.map(\.y).reduce(0, +) / Double(positions.count)
            return (positions.map { ($0.x - meanX) * ($0.x - meanX) + ($0.y - meanY) * ($0.y - meanY) }.reduce(0, +) / Double(positions.count)).squareRoot()
        }
        let before = try await spread()
        let host = EditorToolHost(session: session, engine: nil)
        host.resources.projectFolder = folder
        let outcome = await host.call("clip_stabilize", arguments: ["clipId": .string(id), "smoothing": 2], actor: "test")
        XCTAssertFalse(outcome.isError, outcome.text)
        XCTAssertNotNil(session.document.clip(id)?.stabilization)
        resources.forgetCaches()
        let after = try await spread()
        XCTAssertGreaterThan(before, 4, "the fixture should shake")
        XCTAssertLessThan(after, before * 0.4, "shake before \(before) px, after \(after) px")
        // One undo takes the stabilisation off again.
        _ = session.undo()
        XCTAssertNil(session.document.clip(id)?.stabilization)
    }

    // MARK: HDR

    private func exportedVideoFacts(_ url: URL) async throws -> (transfer: String, primaries: String, bits: Int, luma: Double) {
        let asset = AVURLAsset(url: url)
        let loadedTracks = try await asset.loadTracks(withMediaType: .video)
        let track = try XCTUnwrap(loadedTracks.first)
        let descriptions = try await track.load(.formatDescriptions)
        let description = try XCTUnwrap(descriptions.first)
        let extensions = (CMFormatDescriptionGetExtensions(description) as? [String: Any]) ?? [:]
        let transfer = extensions[kCMFormatDescriptionExtension_TransferFunction as String] as? String ?? ""
        let primaries = extensions[kCMFormatDescriptionExtension_ColorPrimaries as String] as? String ?? ""
        var bits = (extensions[kCMFormatDescriptionExtension_BitsPerComponent as String] as? NSNumber)?.intValue ?? 8
        // HEVC says it in its configuration record: profile 2 is Main 10.
        if let atoms = extensions[kCMFormatDescriptionExtension_SampleDescriptionExtensionAtoms as String] as? [String: Any],
           let record = atoms["hvcC"] as? Data, record.count > 1, record[1] & 0x1F == 2 { bits = 10 }
        // Decode one frame in 10-bit video range and read the luma signal at the centre.
        let reader = try AVAssetReader(asset: asset)
        let output = AVAssetReaderTrackOutput(track: track, outputSettings: [
            kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_420YpCbCr10BiPlanarVideoRange
        ])
        reader.add(output)
        XCTAssertTrue(reader.startReading())
        var luma = 0.0
        if let sample = output.copyNextSampleBuffer(), let buffer = CMSampleBufferGetImageBuffer(sample) {
            CVPixelBufferLockBaseAddress(buffer, .readOnly)
            let base = CVPixelBufferGetBaseAddressOfPlane(buffer, 0)!.assumingMemoryBound(to: UInt16.self)
            let row = CVPixelBufferGetBytesPerRowOfPlane(buffer, 0) / 2
            let value = Double(base[CVPixelBufferGetHeightOfPlane(buffer, 0) / 2 * row + CVPixelBufferGetWidthOfPlane(buffer, 0) / 2] >> 6)
            CVPixelBufferUnlockBaseAddress(buffer, .readOnly)
            luma = (value - 64) / (940 - 64)
        }
        return (transfer, primaries, bits, luma)
    }

    func testHDREditExportsTenBitWithWhiteAtReferenceLevel() async throws {
        for (range, transfer, reference) in [("hlg", AVVideoTransferFunction_ITU_R_2100_HLG, 0.75), ("pq", AVVideoTransferFunction_SMPTE_ST_2084_PQ, 0.58)] {
            let session = await makeSession([])
            try session.perform("timeline_set_settings", ["dynamicRange": .string(range)])
            try session.perform("clip_add_solid", ["color": "#FFFFFF", "duration": 1])
            let url = folder.appendingPathComponent("\(range).mov")
            _ = try await EditRenderer.export(session.document, to: url, preset: EditExportPreset.named("prores422")!,
                                              resources: resources, resolve: { session.url(for: $0) })
            let facts = try await exportedVideoFacts(url)
            XCTAssertEqual(facts.transfer, transfer, range)
            XCTAssertEqual(facts.primaries, AVVideoColorPrimaries_ITU_R_2020, range)
            XCTAssertEqual(facts.luma, reference, accuracy: 0.04, "\(range): SDR white should sit at HDR reference white")
            // The frame an agent looks at is an ordinary sRGB picture with white as white.
            let seen = centre(try await frame(session, at: 0.5))
            XCTAssertGreaterThan(seen.g, 215, "\(range) preview \(seen)")
        }
        // HEVC keeps ten bits.
        let session = await makeSession([])
        try session.perform("timeline_set_settings", ["dynamicRange": "hlg"])
        try session.perform("clip_add_solid", ["color": "#808080", "duration": 1])
        let url = folder.appendingPathComponent("hlg.mp4")
        _ = try await EditRenderer.export(session.document, to: url, preset: EditExportPreset.named("hevc")!,
                                          resources: resources, resolve: { session.url(for: $0) })
        let facts = try await exportedVideoFacts(url)
        XCTAssertEqual(facts.transfer, AVVideoTransferFunction_ITU_R_2100_HLG)
        XCTAssertEqual(facts.bits, 10)
    }

    func testHDRHighlightsAreCarriedAboveReferenceWhiteAndSurviveReuse() async throws {
        // White pushed two stops up in an HLG edit is brighter than reference white.
        let first = await makeSession([])
        try first.perform("timeline_set_settings", ["dynamicRange": "hlg"])
        try first.perform("clip_add_solid", ["color": "#FFFFFF", "duration": 1])
        let solid = first.document.videoTracks[0].clips[0].id
        try first.perform("color_grade", ["clipId": .string(solid), "exposure": 2])
        let bright = folder.appendingPathComponent("bright.mp4")
        _ = try await EditRenderer.export(first.document, to: bright, preset: EditExportPreset.named("hevc")!,
                                          resources: resources, resolve: { first.url(for: $0) })
        let made = try await exportedVideoFacts(bright)
        XCTAssertGreaterThan(made.luma, 0.85, "highlights above reference white must not clip at SDR white")
        // That HDR file, used as a source in another HLG edit, keeps its level.
        let second = await makeSession([bright])
        try second.perform("timeline_set_settings", ["dynamicRange": "hlg"])
        try second.perform("clip_insert", ["sourceId": "bright", "duration": 1])
        let again = folder.appendingPathComponent("again.mp4")
        _ = try await EditRenderer.export(second.document, to: again, preset: EditExportPreset.named("hevc")!,
                                          resources: resources, resolve: { second.url(for: $0) })
        let reused = try await exportedVideoFacts(again)
        XCTAssertEqual(reused.luma, made.luma, accuracy: 0.03)
        XCTAssertEqual(reused.bits, 10)
    }

    func testAnOrdinaryEditIsStillRec709() async throws {
        let session = await makeSession([])
        try session.perform("clip_add_solid", ["color": "#FFFFFF", "duration": 1])
        let url = folder.appendingPathComponent("sdr.mp4")
        _ = try await EditRenderer.export(session.document, to: url, preset: EditExportPreset.named("h264")!,
                                          resources: resources, resolve: { session.url(for: $0) })
        let facts = try await exportedVideoFacts(url)
        XCTAssertEqual(facts.transfer, AVVideoTransferFunction_ITU_R_709_2)
    }
}
