// DirectorsChairServices/Sound/Effects/VoiceRenderer.swift
//
// DC-0199: a take and a `VoiceSound` in, a finished WAV out. Nothing plays:
// the system's effects are run as fast as the Mac can compute them
// (AVAudioEngine's manual rendering).
//
// What the result promises, each pinned by a test:
//   • One channel, 16-bit, at the take's own sample rate unless asked
//     otherwise. A room's two channels are folded to one, because a line's
//     take is one channel everywhere else in the app.
//   • It lines up with the take: the delay the effects add (including the
//     one voice isolation does not own up to) is cut from the start.
//   • Echo and room ring on after the voice until 0.1 s of the result stays
//     below −70 dBFS, for 12 s at most, and the last 20 ms fade out. With
//     neither on, the result is exactly as long as the take.
//   • With level matching on, the loudness lands within 0.5 LU of the
//     target plus the trim (it aims for 0.1 and takes up to six passes).
//   • No sample is above the ceiling. The system's limiter holds peaks; the
//     file is then checked and, if a sample still stands above (changing
//     the sample rate can raise one slightly), the whole result is turned
//     down by that hair.
//   • "As recorded" is the take itself: a WAV is copied byte for byte.

import Accelerate
import AVFAudio
import Foundation

public struct VoiceRenderOptions: Equatable, Sendable {
    /// The sample rate of the result. Nil keeps the take's own.
    public var sampleRate: Double?
    /// 16 or 24 (whole numbers) or 32 (floating point).
    public var bitDepth: Int
    /// Echo and room are kept until the result stays below this, in dBFS.
    public var tailFloorDB: Double
    /// …but never for longer than this.
    public var maximumTailSeconds: Double

    public init(sampleRate: Double? = nil, bitDepth: Int = 16,
                tailFloorDB: Double = -70, maximumTailSeconds: Double = 12) {
        self.sampleRate = sampleRate
        self.bitDepth = bitDepth
        self.tailFloorDB = tailFloorDB
        self.maximumTailSeconds = maximumTailSeconds
    }
}

/// Why a sound could not be made, in a sentence that can be shown as it is.
public enum VoiceRenderError: Error, LocalizedError, Equatable {
    case unreadable(String)
    case empty(String)
    case unitMissing(String)
    case engine(String)
    case cannotWrite(String)
    case cancelled

    public var errorDescription: String? {
        switch self {
        case .unreadable(let sentence), .empty(let sentence), .unitMissing(let sentence),
             .engine(let sentence), .cannotWrite(let sentence):
            return sentence
        case .cancelled:
            return "The sound was not made because it was cancelled."
        }
    }
}

/// A take after the effects, still in memory.
public struct ProcessedVoice: Equatable, Sendable {
    /// One channel.
    public var samples: [Float]
    public var sampleRate: Double
    /// How many of the samples are the take itself…
    public var takeFrames: Int
    /// …and how many are echo and room ringing on after it.
    public var tailFrames: Int
    public var gains: VoiceGains
    public var sourceLoudness: Double?
    public var sourcePeakDB: Double
    public var loudness: Double?
    /// How many times the effects were run to land on the loudness.
    public var passes: Int
    /// True when the loudness is within tolerance of what was asked, or
    /// when nothing was asked (level matching off, or a silent take).
    public var reachedTarget: Bool
    /// The delay cut from the start, in seconds.
    public var trimmedDelaySeconds: Double
}

public struct VoiceRenderReport: Equatable, Sendable {
    public var file: URL
    /// The file as written, measured from disk.
    public var result: SoundMeasurement
    /// The take as given.
    public var source: SoundMeasurement
    public var takeSeconds: Double
    public var tailSeconds: Double
    public var gains: VoiceGains
    public var passes: Int
    public var reachedTarget: Bool
    public var trimmedDelaySeconds: Double
    /// True when the take was a WAV and "As recorded" copied it byte for byte.
    public var copiedAsItIs: Bool
    public var workSeconds: Double
}

public enum VoiceRenderer {

    /// How far from the asked loudness a result may land, in LU.
    public static let loudnessTolerance = 0.5
    /// How close each run tries to get before it stops, in LU.
    static let loudnessAim = 0.1
    static let maximumPasses = 6
    static let blockFrames: AVAudioFrameCount = 4_096
    static let tailWindowSeconds = 0.1
    static let tailFadeSeconds = 0.02

    // MARK: File to file

    /// Makes `destination` from `take`. The take is never changed; a result
    /// is written beside its final place and moved in only when complete, so
    /// a failure or a cancel leaves no half-written file.
    @discardableResult
    public static func render(take: URL, sound: VoiceSound, to destination: URL,
                              options: VoiceRenderOptions = VoiceRenderOptions(),
                              isCancelled: () -> Bool = { false }) throws -> VoiceRenderReport {
        let started = Date()
        guard take.standardizedFileURL.path != destination.standardizedFileURL.path else {
            throw VoiceRenderError.cannotWrite("The result cannot be written over the take itself. Give it another name.")
        }
        let source = try VoiceAudio.read(take)
        if isCancelled() { throw VoiceRenderError.cancelled }
        let s = sound.normalised
        let depth = [16, 24, 32].contains(options.bitDepth) ? options.bitDepth : 16

        let folder = destination.deletingLastPathComponent()
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let temporary = folder.appendingPathComponent(".voice-\(UUID().uuidString).wav")
        defer { try? FileManager.default.removeItem(at: temporary) }

        var processed: ProcessedVoice?
        var copied = false
        if s.untouched {
            let sameRate = options.sampleRate == nil || options.sampleRate == source.sampleRate
            if source.isPlainSamples, sameRate, ["wav", "wave"].contains(take.pathExtension.lowercased()) {
                do { try FileManager.default.copyItem(at: take, to: temporary) } catch {
                    throw VoiceRenderError.cannotWrite("“\(destination.lastPathComponent)” could not be written: \(error.localizedDescription)")
                }
                copied = true
            } else {
                // Not a WAV: unpacked as it is, every channel, with room to spare.
                let rate = options.sampleRate ?? source.sampleRate
                let channels = try VoiceAudio.resample(source.channels, from: source.sampleRate, to: rate)
                try VoiceAudio.writeWAV(channels, sampleRate: rate, bitDepth: max(24, depth), to: temporary)
            }
        } else {
            var chosen = options
            chosen.bitDepth = depth
            let voice = try process(VoiceAudio.mono(source.channels), sampleRate: source.sampleRate,
                                    sound: s, options: chosen, isCancelled: isCancelled)
            try VoiceAudio.writeWAV([voice.samples], sampleRate: voice.sampleRate, bitDepth: depth, to: temporary)
            processed = voice
        }
        if isCancelled() { throw VoiceRenderError.cancelled }

        do {
            if FileManager.default.fileExists(atPath: destination.path) {
                _ = try FileManager.default.replaceItemAt(destination, withItemAt: temporary)
            } else {
                try FileManager.default.moveItem(at: temporary, to: destination)
            }
        } catch {
            throw VoiceRenderError.cannotWrite("“\(destination.lastPathComponent)” could not be written: \(error.localizedDescription)")
        }

        let result = try SoundMeasure.measure(file: destination)
        let sourceMeasure = SoundMeasure.measure(channels: source.channels, sampleRate: source.sampleRate)
        let rate = processed?.sampleRate ?? result.sampleRate
        return VoiceRenderReport(
            file: destination,
            result: result,
            source: sourceMeasure,
            takeSeconds: processed.map { Double($0.takeFrames) / rate } ?? result.seconds,
            tailSeconds: processed.map { Double($0.tailFrames) / rate } ?? 0,
            gains: processed?.gains ?? VoiceGains(),
            passes: processed?.passes ?? 0,
            reachedTarget: processed?.reachedTarget ?? true,
            trimmedDelaySeconds: processed?.trimmedDelaySeconds ?? 0,
            copiedAsItIs: copied,
            workSeconds: Date().timeIntervalSince(started))
    }

    /// The same, off the caller's thread. Cancelling the task stops the work
    /// at the next block (a twelfth of a second of sound) and throws
    /// `VoiceRenderError.cancelled`.
    @discardableResult
    public static func renderInBackground(take: URL, sound: VoiceSound, to destination: URL,
                                          options: VoiceRenderOptions = VoiceRenderOptions()) async throws -> VoiceRenderReport {
        let flag = CancelFlag()
        return try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { continuation in
                DispatchQueue.global(qos: .userInitiated).async {
                    do {
                        let report = try render(take: take, sound: sound, to: destination, options: options,
                                                isCancelled: { flag.isSet })
                        continuation.resume(returning: report)
                    } catch {
                        continuation.resume(throwing: error)
                    }
                }
            }
        } onCancel: {
            flag.set()
        }
    }

    // MARK: In memory

    /// Runs one channel of sound through the effects.
    public static func process(_ take: [Float], sampleRate: Double, sound: VoiceSound,
                               options: VoiceRenderOptions = VoiceRenderOptions(),
                               isCancelled: () -> Bool = { false }) throws -> ProcessedVoice {
        guard !take.isEmpty, sampleRate > 0 else {
            throw VoiceRenderError.empty("There is no sound in the take.")
        }
        let s = sound.normalised
        let outRate = options.sampleRate ?? sampleRate
        let sourcePeak = SoundMeasure.decibels(Double(SoundMeasure.samplePeak([take])))

        if s.untouched {
            let same = try VoiceAudio.resample([take], from: sampleRate, to: outRate)[0]
            let loudness = SoundMeasure.loudness(same, sampleRate: outRate)
            return ProcessedVoice(samples: same, sampleRate: outRate, takeFrames: same.count, tailFrames: 0,
                                  gains: VoiceGains(), sourceLoudness: loudness, sourcePeakDB: sourcePeak,
                                  loudness: loudness, passes: 0, reachedTarget: true, trimmedDelaySeconds: 0)
        }

        let working = try VoiceAudio.resample([take], from: sampleRate, to: VoiceChain.sampleRate)[0]
        let sourceLoudness = SoundMeasure.loudness(working, sampleRate: VoiceChain.sampleRate)

        var gains = VoiceGains()
        var goal: Double?
        if s.level.auto, let sourceLoudness {
            gains.levelDB = VoiceSound.workingLoudness - sourceLoudness
            goal = s.targetLoudness + s.level.trimDB
            gains.makeUpDB = s.targetLoudness + s.level.trimDB - VoiceSound.workingLoudness
        } else {
            gains.levelDB = s.level.trimDB
        }

        var passes = 0
        var previous: (makeUp: Double, loudness: Double)?
        var outOfRange = false
        while true {
            let pass = try renderOnce(working, sound: s, gains: gains, options: options, isCancelled: isCancelled)
            passes += 1

            // Loudness is judged on the effects' own output first, which is
            // cheap; the result is only finished (sample rate, ceiling) once
            // that is close, and then judged again as the file will measure.
            var measured = SoundMeasure.loudness(pass.samples, sampleRate: VoiceChain.sampleRate)
            var stalled = passes >= maximumPasses || outOfRange
            if let previous, let measured, gains.makeUpDB - previous.makeUp > 0.2,
               measured - previous.loudness < 0.25 * (gains.makeUpDB - previous.makeUp) {
                // More gain no longer makes it louder: the limiter has
                // nothing left to give, and pushing harder would only distort.
                stalled = true
            }
            func close(_ loudness: Double?) -> Bool {
                guard let goal, let loudness else { return true }
                return abs(goal - loudness) <= loudnessAim
            }
            if close(measured) || stalled {
                let finished = try finish(pass.samples, sound: s, to: outRate, bitDepth: options.bitDepth)
                measured = SoundMeasure.loudness(finished, sampleRate: outRate)
                if close(measured) || stalled {
                    let takeFrames = min(finished.count, Int((Double(pass.takeFrames) * outRate / VoiceChain.sampleRate).rounded()))
                    return ProcessedVoice(
                        samples: finished, sampleRate: outRate,
                        takeFrames: takeFrames, tailFrames: finished.count - takeFrames,
                        gains: gains, sourceLoudness: sourceLoudness, sourcePeakDB: sourcePeak,
                        loudness: measured, passes: passes,
                        reachedTarget: {
                            guard let goal else { return true }
                            guard let measured else { return false }
                            return abs(goal - measured) <= loudnessTolerance
                        }(),
                        trimmedDelaySeconds: Double(pass.delayFrames) / VoiceChain.sampleRate)
                }
            }
            guard let goal, let measured else { continue }
            previous = (gains.makeUpDB, measured)
            let next = min(40 + s.ceilingDB, max(-40 + s.ceilingDB, gains.makeUpDB + (goal - measured)))
            if next == gains.makeUpDB { outOfRange = true }    // the end of the limiter's range: take what the next run gives
            gains.makeUpDB = next
        }
    }

    // MARK: One run of the effects

    private struct Pass {
        var samples: [Float]      // 48 kHz, delay already cut, tail faded
        var takeFrames: Int
        var tailFrames: Int
        var delayFrames: Int
    }

    private static func renderOnce(_ working: [Float], sound s: VoiceSound, gains: VoiceGains,
                                   options: VoiceRenderOptions, isCancelled: () -> Bool) throws -> Pass {
        let rate = VoiceChain.sampleRate
        let format = VoiceAudio.format(sampleRate: rate)
        guard let input = VoiceAudio.buffer([working], sampleRate: rate) else {
            throw VoiceRenderError.engine("The take is too long to run through the effects in one piece.")
        }
        let engine = AVAudioEngine()
        do {
            try engine.enableManualRenderingMode(.offline, format: format, maximumFrameCount: blockFrames)
        } catch {
            throw VoiceRenderError.engine("The effects could not be set up: \(error.localizedDescription)")
        }
        let player = AVAudioPlayerNode()
        engine.attach(player)
        let chain = try VoiceChain(sound: s, layout: .exact)
        chain.connect(in: engine, from: player, to: engine.mainMixerNode, sound: s, gains: gains)
        engine.mainMixerNode.outputVolume = VoiceChain.ceilingGain(for: s)
        let delay = chain.latencyFrames
        do { try engine.start() } catch {
            throw VoiceRenderError.engine("The effects could not be started: \(error.localizedDescription)")
        }
        defer {
            player.stop()
            engine.stop()
        }
        player.scheduleBuffer(input, at: nil, options: [], completionHandler: nil)
        player.play()

        // A change of speed changes the length of the take.
        let takeFrames = s.character.speed != 1
            ? max(1, Int((Double(working.count) / s.character.speed).rounded()))
            : working.count
        let takeEnd = delay + takeFrames
        let window = max(1, Int(tailWindowSeconds * rate))
        let floor = Float(SoundMeasure.linear(options.tailFloorDB))
        let maximumTail = s.ringsOn ? max(0, Int(options.maximumTailSeconds * rate)) : 0

        guard let block = AVAudioPCMBuffer(pcmFormat: engine.manualRenderingFormat, frameCapacity: blockFrames) else {
            throw VoiceRenderError.engine("The effects could not be set up: no room for a block of sound.")
        }
        var out = [Float]()
        out.reserveCapacity(takeEnd + min(maximumTail, Int(rate) * 4))
        var tailFrames = 0
        var windowEnd = takeEnd + window
        var stalls = 0

        rendering: while true {
            if isCancelled() { throw VoiceRenderError.cancelled }
            let wantedEnd: Int
            if out.count < takeEnd {
                wantedEnd = takeEnd
            } else if maximumTail == 0 {
                break rendering
            } else {
                // Keep going a tenth of a second at a time until one of
                // them is quiet from end to end, or the limit is reached.
                while out.count >= windowEnd {
                    var peak: Float = 0
                    out.withUnsafeBufferPointer {
                        vDSP_maxmgv($0.baseAddress! + (windowEnd - window), 1, &peak, vDSP_Length(window))
                    }
                    let ringing = windowEnd - window - takeEnd
                    if peak < floor {
                        tailFrames = ringing == 0 ? 0 : min(maximumTail, ringing + window)
                        break rendering
                    }
                    if ringing + window >= maximumTail {
                        tailFrames = maximumTail
                        break rendering
                    }
                    windowEnd += window
                }
                wantedEnd = windowEnd
            }
            let ask = AVAudioFrameCount(min(Int(blockFrames), wantedEnd - out.count))
            let status: AVAudioEngineManualRenderingStatus
            do { status = try engine.renderOffline(ask, to: block) } catch {
                throw VoiceRenderError.engine("The effects stopped part way: \(error.localizedDescription)")
            }
            switch status {
            case .success, .insufficientDataFromInputNode:
                let got = Int(block.frameLength)
                if got > 0, let data = block.floatChannelData {
                    out.append(contentsOf: UnsafeBufferPointer(start: data[0], count: got))
                    stalls = 0
                } else {
                    stalls += 1
                }
            case .cannotDoInCurrentContext:
                stalls += 1
            case .error:
                throw VoiceRenderError.engine("The effects stopped part way through the take.")
            @unknown default:
                stalls += 1
            }
            if stalls > 200 {
                throw VoiceRenderError.engine("The effects stopped giving sound part way through the take.")
            }
        }

        let end = min(out.count, takeEnd + tailFrames)
        var samples = Array(out[min(delay, end)..<end])
        if samples.count < takeFrames + tailFrames {
            samples.append(contentsOf: [Float](repeating: 0, count: takeFrames + tailFrames - samples.count))
        }
        if tailFrames > 0 {
            let fade = min(tailFrames, Int(tailFadeSeconds * rate))
            let start = samples.count - fade
            for index in 0..<fade {
                samples[start + index] *= Float(fade - 1 - index) / Float(max(1, fade))
            }
        }
        return Pass(samples: samples, takeFrames: takeFrames, tailFrames: tailFrames, delayFrames: delay)
    }

    /// To the asked sample rate, and under the ceiling whatever happened.
    private static func finish(_ samples: [Float], sound s: VoiceSound, to rate: Double, bitDepth: Int) throws -> [Float] {
        var result = try VoiceAudio.resample([samples], from: VoiceChain.sampleRate, to: rate)[0]
        // One step of the file's own resolution is left free, so rounding to
        // whole numbers cannot carry a sample over the ceiling.
        let step: Float = bitDepth == 16 ? 1 / 32_768 : (bitDepth == 24 ? 1 / 8_388_608 : 0)
        let limit = Float(SoundMeasure.linear(s.ceilingDB)) - step
        let peak = SoundMeasure.samplePeak([result])
        if peak > limit, peak > 0 {
            var scale = limit / peak
            vDSP_vsmul(result, 1, &scale, &result, 1, vDSP_Length(result.count))
        }
        return result
    }
}

/// A switch one thread sets and another reads.
final class CancelFlag: @unchecked Sendable {
    private let lock = NSLock()
    private var value = false

    var isSet: Bool {
        lock.lock(); defer { lock.unlock() }
        return value
    }

    func set() {
        lock.lock(); defer { lock.unlock() }
        value = true
    }
}
