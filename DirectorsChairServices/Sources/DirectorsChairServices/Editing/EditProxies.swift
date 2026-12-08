// DirectorsChairServices/Editing/EditProxies.swift
//
// DC-0137 Editor: media AVFoundation cannot play as it is, made once and
// kept. A composition can only read a file forwards, and only pans sound
// that already has two channels — so a reversed clip plays from a reversed
// copy of the stretch it uses, and a mono sound that is panned plays from a
// two-channel copy. Copies live in the caches folder under a name made from
// the source file, its date and the stretch, so they are made once.

import AVFoundation
import CryptoKit
import DirectorsChairCore
import Foundation

public enum EditProxyError: Error, LocalizedError {
    case failed(String)

    public var errorDescription: String? {
        switch self {
        case .failed(let reason): return reason
        }
    }
}

public enum EditProxyStore {
    /// One at a time: two compiles asking for the same copy wait for one write.
    private actor Gate {
        private var running: [String: Task<URL, Error>] = [:]

        func make(_ key: String, _ work: @escaping @Sendable () async throws -> URL) async throws -> URL {
            if let existing = running[key] { return try await existing.value }
            let task = Task { try await work() }
            running[key] = task
            defer { running[key] = nil }
            return try await task.value
        }
    }

    private static let gate = Gate()

    public static var folder: URL {
        FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("DirectorsChairEditor/proxies", isDirectory: true)
    }

    static func key(_ url: URL, _ parts: [String]) -> String {
        let attributes = try? FileManager.default.attributesOfItem(atPath: url.path)
        let size = (attributes?[.size] as? NSNumber)?.int64Value ?? 0
        let date = (attributes?[.modificationDate] as? Date)?.timeIntervalSince1970 ?? 0
        let text = ([url.path, String(size), String(Int64(date * 1000))] + parts).joined(separator: "|")
        return SHA256.hash(data: Data(text.utf8)).prefix(12).map { String(format: "%02x", $0) }.joined()
    }

    private static func cached(_ name: String, _ write: @escaping @Sendable (URL) async throws -> Void) async throws -> URL {
        let target = folder.appendingPathComponent(name)
        if FileManager.default.fileExists(atPath: target.path) { return target }
        return try await gate.make(name) {
            if FileManager.default.fileExists(atPath: target.path) { return target }
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            let temporary = folder.appendingPathComponent("tmp-\(UUID().uuidString)-\(name)")
            do {
                try await write(temporary)
                try? FileManager.default.removeItem(at: target)
                try FileManager.default.moveItem(at: temporary, to: target)
            } catch {
                try? FileManager.default.removeItem(at: temporary)
                throw error
            }
            return target
        }
    }

    /// A stretch widened to whole seconds, so small trims reuse the same copy.
    public static func padded(_ start: EditTicks, _ end: EditTicks, limit: EditTicks) -> (start: EditTicks, end: EditTicks) {
        let second = EditClock.timescale
        let a = max(0, (start / second - 1) * second)
        var b = ((end + second - 1) / second + 1) * second
        if limit > 0 { b = min(b, limit) }
        return (min(a, max(0, b - 1)), b)
    }

    // MARK: Reversed picture

    /// A movie holding `[start, end)` of the file's picture, last frame first.
    public static func reversedVideo(of url: URL, start: EditTicks, end: EditTicks) async throws -> URL {
        let name = "rev-\(key(url, ["v", String(start), String(end)])).mov"
        return try await cached(name) { target in try await writeReversedVideo(from: url, start: start, end: end, to: target) }
    }

    private static func writeReversedVideo(from url: URL, start: EditTicks, end: EditTicks, to target: URL) async throws {
        let asset = AVURLAsset(url: url, options: [AVURLAssetPreferPreciseDurationAndTimingKey: true])
        guard let track = try await asset.loadTracks(withMediaType: .video).first else {
            throw EditProxyError.failed("\(url.lastPathComponent) has no picture to reverse.")
        }
        let size = try await track.load(.naturalSize)
        let transform = try await track.load(.preferredTransform)
        let rate = try await track.load(.nominalFrameRate)
        let frameDuration = CMTime(value: 1000, timescale: CMTimeScale(max(1, (rate > 0 ? rate : 24) * 1000)))
        let pixelFormat = kCVPixelFormatType_422YpCbCr10
        let writer = try AVAssetWriter(outputURL: target, fileType: .mov)
        let input = AVAssetWriterInput(mediaType: .video, outputSettings: [
            AVVideoCodecKey: AVVideoCodecType.proRes422,
            AVVideoWidthKey: Int(abs(size.width)), AVVideoHeightKey: Int(abs(size.height))
        ])
        input.expectsMediaDataInRealTime = false
        input.transform = transform
        let adaptor = AVAssetWriterInputPixelBufferAdaptor(assetWriterInput: input, sourcePixelBufferAttributes: [
            kCVPixelBufferPixelFormatTypeKey as String: pixelFormat
        ])
        writer.add(input)
        guard writer.startWriting() else { throw writer.error ?? EditProxyError.failed("Could not start the reversed copy.") }
        writer.startSession(atSourceTime: .zero)

        let rangeStart = CMTime(ticks: start), rangeEnd = CMTime(ticks: end)
        // Half-second windows from the end backwards keep memory small.
        let window = CMTime(value: 1, timescale: 2)
        var windowEnd = rangeEnd
        var lastWritten = CMTime.invalid
        while CMTimeCompare(windowEnd, rangeStart) > 0 {
            let windowStart = CMTimeMaximum(rangeStart, CMTimeSubtract(windowEnd, window))
            let reader = try AVAssetReader(asset: asset)
            let output = AVAssetReaderTrackOutput(track: track, outputSettings: [
                kCVPixelBufferPixelFormatTypeKey as String: pixelFormat
            ])
            output.alwaysCopiesSampleData = false
            reader.add(output)
            reader.timeRange = CMTimeRange(start: windowStart, end: windowEnd)
            guard reader.startReading() else {
                throw reader.error ?? EditProxyError.failed("Could not read \(url.lastPathComponent) to reverse it.")
            }
            var frames: [(CMTime, CVPixelBuffer)] = []
            while let sample = output.copyNextSampleBuffer() {
                let time = CMSampleBufferGetPresentationTimeStamp(sample)
                guard CMTimeCompare(time, windowStart) >= 0, CMTimeCompare(time, windowEnd) < 0,
                      let buffer = CMSampleBufferGetImageBuffer(sample) else { continue }
                frames.append((time, buffer))
            }
            reader.cancelReading()
            for (time, buffer) in frames.reversed() {
                // A frame shown from `time` for one frame ends the reversed copy that much earlier.
                var stamp = CMTimeSubtract(CMTimeSubtract(rangeEnd, time), frameDuration)
                if CMTimeCompare(stamp, .zero) < 0 { stamp = .zero }
                if lastWritten.isValid, CMTimeCompare(stamp, lastWritten) <= 0 {
                    stamp = CMTimeAdd(lastWritten, CMTime(value: 1, timescale: 240_000))
                }
                while !input.isReadyForMoreMediaData { try await Task.sleep(nanoseconds: 2_000_000) }
                guard adaptor.append(buffer, withPresentationTime: stamp) else {
                    throw writer.error ?? EditProxyError.failed("Could not write the reversed copy.")
                }
                lastWritten = stamp
            }
            windowEnd = windowStart
        }
        input.markAsFinished()
        writer.endSession(atSourceTime: CMTimeSubtract(rangeEnd, rangeStart))
        await writer.finishWriting()
        guard writer.status == .completed else {
            throw writer.error ?? EditProxyError.failed("Could not finish the reversed copy.")
        }
    }

    // MARK: Sound

    /// A two-channel sound file holding `[start, end)` of the file's sound
    /// (the whole of it when `end` is 0), backwards when `reversed`.
    public static func stereoAudio(of url: URL, start: EditTicks = 0, end: EditTicks = 0, reversed: Bool = false) async throws -> URL {
        let name = "snd-\(key(url, ["a", String(start), String(end), reversed ? "r" : "f"])).caf"
        return try await cached(name) { target in
            try await writeStereoAudio(from: url, start: start, end: end, reversed: reversed, to: target)
        }
    }

    private static func writeStereoAudio(from url: URL, start: EditTicks, end: EditTicks, reversed: Bool, to target: URL) async throws {
        let asset = AVURLAsset(url: url, options: [AVURLAssetPreferPreciseDurationAndTimingKey: true])
        guard let track = try await asset.loadTracks(withMediaType: .audio).first else {
            throw EditProxyError.failed("\(url.lastPathComponent) has no sound.")
        }
        let reader = try AVAssetReader(asset: asset)
        let output = AVAssetReaderTrackOutput(track: track, outputSettings: [
            AVFormatIDKey: kAudioFormatLinearPCM, AVSampleRateKey: 48_000, AVNumberOfChannelsKey: 2,
            AVLinearPCMBitDepthKey: 32, AVLinearPCMIsFloatKey: true, AVLinearPCMIsNonInterleaved: false,
            AVLinearPCMIsBigEndianKey: false
        ])
        reader.add(output)
        if end > start { reader.timeRange = CMTimeRange(start: CMTime(ticks: start), end: CMTime(ticks: end)) }
        guard reader.startReading() else {
            throw reader.error ?? EditProxyError.failed("Could not read the sound of \(url.lastPathComponent).")
        }
        var samples: [Float] = []
        while let sample = output.copyNextSampleBuffer(), let block = CMSampleBufferGetDataBuffer(sample) {
            var length = 0
            var pointer: UnsafeMutablePointer<Int8>?
            guard CMBlockBufferGetDataPointer(block, atOffset: 0, lengthAtOffsetOut: nil, totalLengthOut: &length, dataPointerOut: &pointer) == noErr,
                  let pointer else { continue }
            pointer.withMemoryRebound(to: Float.self, capacity: length / 4) { floats in
                samples.append(contentsOf: UnsafeBufferPointer(start: floats, count: length / 4))
            }
        }
        // The copy is exactly as long as the stretch, so times map one to one.
        if end > start {
            let wanted = Int((Double(end - start) / Double(EditClock.timescale) * 48_000).rounded()) * 2
            if samples.count < wanted { samples.append(contentsOf: [Float](repeating: 0, count: wanted - samples.count)) }
            if samples.count > wanted { samples.removeLast(samples.count - wanted) }
        }
        let frames = samples.count / 2
        guard frames > 0 else { throw EditProxyError.failed("\(url.lastPathComponent) has no sound in that stretch.") }
        let format = AVAudioFormat(commonFormat: .pcmFormatFloat32, sampleRate: 48_000, channels: 2, interleaved: false)!
        guard let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: AVAudioFrameCount(frames)),
              let channels = buffer.floatChannelData else {
            throw EditProxyError.failed("Could not allocate the sound copy.")
        }
        buffer.frameLength = AVAudioFrameCount(frames)
        for frame in 0..<frames {
            let from = reversed ? frames - 1 - frame : frame
            channels[0][frame] = samples[from * 2]
            channels[1][frame] = samples[from * 2 + 1]
        }
        let file = try AVAudioFile(forWriting: target, settings: [
            AVFormatIDKey: kAudioFormatLinearPCM, AVSampleRateKey: 48_000, AVNumberOfChannelsKey: 2,
            AVLinearPCMBitDepthKey: 24, AVLinearPCMIsFloatKey: false, AVLinearPCMIsBigEndianKey: false
        ], commonFormat: .pcmFormatFloat32, interleaved: false)
        try file.write(from: buffer)
    }

    /// Removes copies not opened for `days` days. Called when the app starts.
    public static func prune(olderThan days: Double = 30) {
        let cutoff = Date().addingTimeInterval(-days * 86_400)
        let files = (try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: [.contentAccessDateKey])) ?? []
        for file in files {
            let accessed = (try? file.resourceValues(forKeys: [.contentAccessDateKey]))?.contentAccessDate ?? Date()
            if accessed < cutoff { try? FileManager.default.removeItem(at: file) }
        }
    }
}
