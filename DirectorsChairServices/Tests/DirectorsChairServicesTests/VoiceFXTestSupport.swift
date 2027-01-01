// DC-0199: sounds and helpers for the voice-effects and recording tests.
// Everything is made in memory or in a temporary folder: no microphone is
// opened, nothing plays, and no file of the owner's is read.

import Accelerate
import AVFoundation
import XCTest
@testable import DirectorsChairServices

enum VoiceFX {

    // MARK: Sounds

    /// Speech-like sound with no speaker: a gliding pitch with the overtones
    /// of a vowel, in syllables with pauses, and hissing "s" bursts between
    /// some of them. Peaks at −6 dBFS.
    static func voiceLike(seconds: Double, sampleRate: Double, seed: UInt64 = 7) -> [Float] {
        let key = "\(seconds)-\(sampleRate)-\(seed)"
        cacheLock.lock()
        let kept = cache[key]
        cacheLock.unlock()
        if let kept { return kept }
        let made = makeVoiceLike(seconds: seconds, sampleRate: sampleRate, seed: seed)
        cacheLock.lock()
        cache[key] = made
        cacheLock.unlock()
        return made
    }

    private static var cache: [String: [Float]] = [:]
    private static let cacheLock = NSLock()

    private static func makeVoiceLike(seconds: Double, sampleRate: Double, seed: UInt64) -> [Float] {
        let count = Int(seconds * sampleRate)
        var out = [Float](repeating: 0, count: count)
        var state = seed
        func random() -> Float {
            state = state &* 6_364_136_223_846_793_005 &+ 1_442_695_040_888_963_407
            return Float(state >> 40) / Float(1 << 24) * 2 - 1
        }
        let formants: [(Double, Double)] = [(700, 1.0), (1_200, 0.6), (2_600, 0.35), (3_400, 0.15)]
        func weight(_ frequency: Double) -> Double {
            formants.reduce(0.02) { $0 + $1.1 * exp(-pow((frequency - $1.0) / 180, 2)) } / (1 + frequency / 1_500)
        }
        let syllable = 0.22, gap = 0.06
        var phase = [Double](repeating: 0, count: 24)
        var previousNoise: Float = 0
        for i in 0..<count {
            let t = Double(i) / sampleRate
            let position = t.truncatingRemainder(dividingBy: syllable + gap)
            let index = Int(t / (syllable + gap))
            let pause = index % 7 == 6                                  // a longer breath now and then
            let voiced = position < syllable && !pause
            let envelope = voiced ? pow(sin(.pi * position / syllable), 0.7) * (0.6 + 0.4 * sin(Double(index) * 1.7).magnitude) : 0
            let pitch = 120 + 25 * sin(2 * .pi * 0.31 * t) + 8 * sin(2 * .pi * 2.3 * t)
            var sample = 0.0
            if envelope > 0 {
                for harmonic in 1...24 {
                    let frequency = pitch * Double(harmonic)
                    guard frequency < sampleRate * 0.45 else { break }
                    phase[harmonic - 1] += 2 * .pi * frequency / sampleRate
                    sample += weight(frequency) * sin(phase[harmonic - 1])
                }
            }
            var value = Float(sample * envelope)
            if !voiced, index % 3 == 1, !pause {                        // an "s" in some gaps
                let noise = random()
                value += 0.25 * (noise - previousNoise)                 // differenced noise: mostly hiss
                previousNoise = noise
            }
            out[i] = value
        }
        return normalised(out, peakDB: -6)
    }

    /// Thirty-millisecond bursts of noise, four a second, each one different:
    /// a sound whose place in time is unmistakable.
    static func bursts(seconds: Double, sampleRate: Double, seed: UInt64 = 11) -> [Float] {
        let count = Int(seconds * sampleRate)
        var out = [Float](repeating: 0, count: count)
        var state = seed
        let every = Int(0.25 * sampleRate), length = Int(0.03 * sampleRate)
        for i in 0..<count where i % every < length {
            state = state &* 6_364_136_223_846_793_005 &+ 1_442_695_040_888_963_407
            let noise = Float(state >> 40) / Float(1 << 24) * 2 - 1
            let fade = sin(.pi * Float(i % every) / Float(length))
            out[i] = 0.4 * noise * fade
        }
        return out
    }

    static func sine(_ frequency: Double, seconds: Double, sampleRate: Double, level: Double = 0.5) -> [Float] {
        (0..<Int(seconds * sampleRate)).map { Float(level * sin(2 * .pi * frequency * Double($0) / sampleRate)) }
    }

    static func normalised(_ samples: [Float], peakDB: Double) -> [Float] {
        let peak = SoundMeasure.samplePeak([samples])
        guard peak > 0 else { return samples }
        let scale = Float(SoundMeasure.linear(peakDB)) / peak
        return samples.map { $0 * scale }
    }

    /// A real synthetic voice from the system's `say` tool (written to a
    /// file, never played). Nil when the tool is missing.
    static func spoken(in folder: URL) -> (samples: [Float], sampleRate: Double)? {
        let say = URL(fileURLWithPath: "/usr/bin/say")
        guard FileManager.default.isExecutableFile(atPath: say.path) else { return nil }
        let file = folder.appendingPathComponent("spoken.wav")
        let process = Process()
        process.executableURL = say
        process.arguments = ["-o", file.path, "--data-format=LEI16@48000",
                             "The lighthouse keeper counted the ships, and waited for the storm to pass."]
        process.standardOutput = FileHandle.nullDevice
        process.standardError = FileHandle.nullDevice
        do { try process.run() } catch { return nil }
        process.waitUntilExit()
        guard process.terminationStatus == 0, let sound = try? VoiceAudio.read(file), sound.frames > 48_000 else { return nil }
        return (VoiceAudio.mono(sound.channels), sound.sampleRate)
    }

    // MARK: Files

    static func temporaryFolder() -> URL {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("voicefx-\(UUID().uuidString)")
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        return folder
    }

    @discardableResult
    static func write(_ channels: [[Float]], sampleRate: Double, bitDepth: Int = 16, to url: URL) throws -> URL {
        try VoiceAudio.writeWAV(channels, sampleRate: sampleRate, bitDepth: bitDepth, to: url)
        return url
    }

    static func read(_ url: URL) throws -> (channels: [[Float]], sampleRate: Double) {
        let sound = try VoiceAudio.read(url)
        return (sound.channels, sound.sampleRate)
    }

    /// What the file says about itself: channels, bits, rate.
    static func format(of url: URL) throws -> (channels: Int, bits: Int, sampleRate: Double, isFloat: Bool) {
        let file = try AVAudioFile(forReading: url)
        let description = file.fileFormat.streamDescription.pointee
        return (Int(description.mChannelsPerFrame), Int(description.mBitsPerChannel), description.mSampleRate,
                description.mFormatFlags & kAudioFormatFlagIsFloat != 0)
    }

    // MARK: Comparing

    /// By how many frames `result` runs behind `source` (negative: ahead),
    /// found where the two match best.
    static func lag(of result: [Float], behind source: [Float], within maximum: Int) -> Int {
        let length = min(source.count, result.count) - 2 * maximum
        guard length > 0 else { return 0 }
        var best = 0
        var bestValue: Float = -.infinity
        source.withUnsafeBufferPointer { s in
            result.withUnsafeBufferPointer { r in
                for lag in -maximum...maximum {
                    var value: Float = 0
                    vDSP_dotpr(s.baseAddress! + maximum, 1, r.baseAddress! + maximum + lag, 1, &value, vDSP_Length(length))
                    if abs(value) > bestValue { bestValue = abs(value); best = lag }
                }
            }
        }
        return best
    }

    /// How alike two sounds are once lined up: 1 is identical in shape.
    static func likeness(_ a: [Float], _ b: [Float]) -> Float {
        let count = min(a.count, b.count)
        guard count > 0 else { return 0 }
        var ab: Float = 0, aa: Float = 0, bb: Float = 0
        vDSP_dotpr(a, 1, b, 1, &ab, vDSP_Length(count))
        vDSP_dotpr(a, 1, a, 1, &aa, vDSP_Length(count))
        vDSP_dotpr(b, 1, b, 1, &bb, vDSP_Length(count))
        return aa > 0 && bb > 0 ? ab / (aa * bb).squareRoot() : 0
    }

    /// The strongest pitch in a steady tone, from the gaps between upward
    /// zero crossings.
    static func pitch(of samples: [Float], sampleRate: Double) -> Double {
        var crossings: [Double] = []
        for i in 1..<samples.count where samples[i - 1] <= 0 && samples[i] > 0 {
            let fraction = Double(-samples[i - 1]) / Double(samples[i] - samples[i - 1])
            crossings.append(Double(i - 1) + fraction)
        }
        guard crossings.count > 2 else { return 0 }
        return sampleRate * Double(crossings.count - 1) / (crossings.last! - crossings.first!)
    }

    static func peakDB(_ samples: [Float]) -> Double {
        SoundMeasure.decibels(Double(SoundMeasure.samplePeak([samples])))
    }

    static func rmsDB(_ samples: [Float]) -> Double {
        SoundMeasure.decibels(Double(SoundMeasure.rms([samples])))
    }
}
