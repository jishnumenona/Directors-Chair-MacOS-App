// DirectorsChairServices/Sound/Effects/SoundMeasure.swift
//
// DC-0199: measuring a sound. Loudness the way broadcast and podcast
// specifications mean it (ITU-R BS.1770: two filters that imitate the ear,
// 0.4 s blocks, silent blocks thrown away), the highest sample, the average
// level, the length, and the low/high pairs a waveform is drawn from.
//
// macOS has no loudness meter an app can call, so this is our own
// arithmetic. It works at any sample rate: the two filters are designed for
// the rate in hand, and at 48 kHz they come out as the standard's own
// figures (pinned by a test). It is not a certified meter and has not been
// run against the EBU's official test signals.

import Accelerate
import AVFAudio
import Foundation

/// What a sound measures.
public struct SoundMeasurement: Equatable, Sendable {
    public var seconds: Double
    public var sampleRate: Double
    public var channels: Int
    /// Integrated loudness in LUFS. Nil when there is nothing to measure
    /// (silence, or no samples).
    public var loudness: Double?
    /// False when the sound is shorter than one 0.4 s block and was measured
    /// whole, without the standard's gating.
    public var loudnessIsGated: Bool
    /// The highest sample, in dBFS. −200 for silence.
    public var samplePeakDB: Double
    /// The average level (RMS over every sample), in dBFS. −200 for silence.
    public var rmsDB: Double

    public init(seconds: Double, sampleRate: Double, channels: Int, loudness: Double?,
                loudnessIsGated: Bool, samplePeakDB: Double, rmsDB: Double) {
        self.seconds = seconds
        self.sampleRate = sampleRate
        self.channels = channels
        self.loudness = loudness
        self.loudnessIsGated = loudnessIsGated
        self.samplePeakDB = samplePeakDB
        self.rmsDB = rmsDB
    }
}

/// The lowest and highest point of each slice of a sound: what a waveform is
/// drawn from.
public struct WaveformSummary: Equatable, Sendable {
    public var secondsPerSlice: Double
    public var low: [Float]
    public var high: [Float]

    public init(secondsPerSlice: Double, low: [Float], high: [Float]) {
        self.secondsPerSlice = secondsPerSlice
        self.low = low
        self.high = high
    }

    public var count: Int { low.count }
    public var seconds: Double { Double(count) * secondsPerSlice }

    /// The largest size reached in a slice, ignoring sign.
    public func peak(at index: Int) -> Float {
        guard low.indices.contains(index) else { return 0 }
        return max(abs(low[index]), abs(high[index]))
    }
}

public enum SoundMeasure {

    /// The quietest figure reported, standing in for "no sound at all".
    public static let silenceDB: Double = -200

    public static func decibels(_ linear: Double) -> Double {
        linear > 1e-10 ? 20 * log10(linear) : silenceDB
    }

    public static func linear(_ decibels: Double) -> Double { pow(10, decibels / 20) }

    // MARK: Whole sounds

    public static func measure(channels: [[Float]], sampleRate: Double) -> SoundMeasurement {
        let frames = channels.first?.count ?? 0
        let (loud, gated) = loudness(channels: channels, sampleRate: sampleRate)
        return SoundMeasurement(seconds: sampleRate > 0 ? Double(frames) / sampleRate : 0,
                                sampleRate: sampleRate,
                                channels: channels.count,
                                loudness: loud,
                                loudnessIsGated: gated,
                                samplePeakDB: decibels(Double(samplePeak(channels))),
                                rmsDB: decibels(Double(rms(channels))))
    }

    public static func measure(_ samples: [Float], sampleRate: Double) -> SoundMeasurement {
        measure(channels: [samples], sampleRate: sampleRate)
    }

    /// Measures a sound file as it is on disk (every channel, its own rate).
    public static func measure(file url: URL) throws -> SoundMeasurement {
        let sound = try VoiceAudio.read(url)
        return measure(channels: sound.channels, sampleRate: sound.sampleRate)
    }

    public static func samplePeak(_ channels: [[Float]]) -> Float {
        var peak: Float = 0
        for channel in channels where !channel.isEmpty {
            var p: Float = 0
            vDSP_maxmgv(channel, 1, &p, vDSP_Length(channel.count))
            peak = max(peak, p)
        }
        return peak
    }

    public static func rms(_ channels: [[Float]]) -> Float {
        var sum = 0.0
        var count = 0
        for channel in channels where !channel.isEmpty {
            var meanSquare: Float = 0
            vDSP_measqv(channel, 1, &meanSquare, vDSP_Length(channel.count))
            sum += Double(meanSquare) * Double(channel.count)
            count += channel.count
        }
        return count > 0 ? Float((sum / Double(count)).squareRoot()) : 0
    }

    // MARK: Loudness

    /// The two ear-imitating filters of BS.1770 for one sample rate.
    struct KWeighting: Equatable {
        /// The shelf: b0, b1, b2, a1, a2.
        var shelf: [Double]
        /// The high-pass: b0, b1, b2, a1, a2.
        var highPass: [Double]

        init(sampleRate: Double) {
            // The standard gives figures for 48 kHz only. These are the
            // analogue filters behind those figures, re-made for any rate.
            let shelfFrequency = 1_681.974450955533
            let shelfGain = 3.999843853973347
            let shelfQ = 0.7071752369554196
            var k = tan(.pi * shelfFrequency / sampleRate)
            let vh = pow(10, shelfGain / 20)
            let vb = pow(vh, 0.4996667741545416)
            var a0 = 1 + k / shelfQ + k * k
            shelf = [(vh + vb * k / shelfQ + k * k) / a0,
                     2 * (k * k - vh) / a0,
                     (vh - vb * k / shelfQ + k * k) / a0,
                     2 * (k * k - 1) / a0,
                     (1 - k / shelfQ + k * k) / a0]
            let highFrequency = 38.13547087602444
            let highQ = 0.5003270373238773
            k = tan(.pi * highFrequency / sampleRate)
            a0 = 1 + k / highQ + k * k
            highPass = [1, -2, 1, 2 * (k * k - 1) / a0, (1 - k / highQ + k * k) / a0]
        }

        /// Running totals of the filtered signal's energy: entry i is the
        /// energy of the first i samples.
        func energyTotals(_ samples: [Float]) -> [Double] {
            var totals = [Double](repeating: 0, count: samples.count + 1)
            let (b0, b1, b2, a1, a2) = (shelf[0], shelf[1], shelf[2], shelf[3], shelf[4])
            let (c0, c1, c2, d1, d2) = (highPass[0], highPass[1], highPass[2], highPass[3], highPass[4])
            var x1 = 0.0, x2 = 0.0, y1 = 0.0, y2 = 0.0
            var u1 = 0.0, u2 = 0.0, v1 = 0.0, v2 = 0.0
            var running = 0.0
            samples.withUnsafeBufferPointer { input in
                totals.withUnsafeMutableBufferPointer { output in
                    for i in 0..<input.count {
                        let x = Double(input[i])
                        let y = b0 * x + b1 * x1 + b2 * x2 - a1 * y1 - a2 * y2
                        x2 = x1; x1 = x; y2 = y1; y1 = y
                        let v = c0 * y + c1 * u1 + c2 * u2 - d1 * v1 - d2 * v2
                        u2 = u1; u1 = y; v2 = v1; v1 = v
                        running += v * v
                        output[i + 1] = running
                    }
                }
            }
            return totals
        }
    }

    /// Integrated loudness in LUFS, and whether the standard's gating was
    /// applied. A single channel is measured as it stands (a full-level
    /// 997 Hz tone reads −3.01); several channels add their energies.
    public static func loudness(channels: [[Float]], sampleRate: Double) -> (lufs: Double?, gated: Bool) {
        let frames = channels.map(\.count).min() ?? 0
        guard frames > 0, sampleRate > 0 else { return (nil, false) }
        let filter = KWeighting(sampleRate: sampleRate)
        let totals = channels.map { filter.energyTotals(Array($0.prefix(frames))) }
        func level(_ meanSquare: Double) -> Double { -0.691 + 10 * log10(max(meanSquare, 1e-30)) }
        func meanSquare(_ range: Range<Int>) -> Double {
            totals.reduce(0) { $0 + ($1[range.upperBound] - $1[range.lowerBound]) } / Double(range.count)
        }

        let block = Int((0.4 * sampleRate).rounded())
        let hop = max(1, Int((0.1 * sampleRate).rounded()))
        guard frames >= block, block > 0 else {
            // Shorter than one block: the whole sound is the block.
            let whole = meanSquare(0..<frames)
            return (whole > 1e-12 ? level(whole) : nil, false)
        }
        var blocks: [Double] = []
        blocks.reserveCapacity((frames - block) / hop + 1)
        var start = 0
        while start + block <= frames {
            blocks.append(meanSquare(start..<(start + block)))
            start += hop
        }
        let heard = blocks.filter { level($0) > -70 }
        guard !heard.isEmpty else { return (nil, true) }
        let relative = level(heard.reduce(0, +) / Double(heard.count)) - 10
        let kept = heard.filter { level($0) > relative }
        guard !kept.isEmpty else { return (nil, true) }
        return (level(kept.reduce(0, +) / Double(kept.count)), true)
    }

    public static func loudness(_ samples: [Float], sampleRate: Double) -> Double? {
        loudness(channels: [samples], sampleRate: sampleRate).lufs
    }

    // MARK: Waveform

    /// One low/high pair for every `secondsPerSlice` of the sound (a hundred
    /// a second by default). A last, shorter slice is kept.
    public static func waveform(_ samples: [Float], sampleRate: Double, secondsPerSlice: Double = 0.01) -> WaveformSummary {
        let size = max(1, Int((sampleRate * secondsPerSlice).rounded()))
        let pairs = slices(samples, framesPerSlice: size)
        return WaveformSummary(secondsPerSlice: sampleRate > 0 ? Double(size) / sampleRate : secondsPerSlice,
                               low: pairs.low, high: pairs.high)
    }

    /// Exactly `columns` low/high pairs across the whole sound, for a
    /// drawing of a known width.
    public static func waveform(_ samples: [Float], sampleRate: Double, columns: Int) -> WaveformSummary {
        guard columns > 0, !samples.isEmpty else {
            return WaveformSummary(secondsPerSlice: 0, low: [], high: [])
        }
        var low = [Float](repeating: 0, count: columns)
        var high = [Float](repeating: 0, count: columns)
        samples.withUnsafeBufferPointer { p in
            for column in 0..<columns {
                let from = column * samples.count / columns
                let to = max(from + 1, (column + 1) * samples.count / columns)
                let count = min(to, samples.count) - from
                guard count > 0 else { continue }
                vDSP_minv(p.baseAddress! + from, 1, &low[column], vDSP_Length(count))
                vDSP_maxv(p.baseAddress! + from, 1, &high[column], vDSP_Length(count))
            }
        }
        let seconds = sampleRate > 0 ? Double(samples.count) / sampleRate : 0
        return WaveformSummary(secondsPerSlice: seconds / Double(columns), low: low, high: high)
    }

    static func slices(_ samples: [Float], framesPerSlice: Int) -> (low: [Float], high: [Float]) {
        guard framesPerSlice > 0, !samples.isEmpty else { return ([], []) }
        let count = (samples.count + framesPerSlice - 1) / framesPerSlice
        var low = [Float](repeating: 0, count: count)
        var high = [Float](repeating: 0, count: count)
        samples.withUnsafeBufferPointer { p in
            for slice in 0..<count {
                let from = slice * framesPerSlice
                let length = min(framesPerSlice, samples.count - from)
                vDSP_minv(p.baseAddress! + from, 1, &low[slice], vDSP_Length(length))
                vDSP_maxv(p.baseAddress! + from, 1, &high[slice], vDSP_Length(length))
            }
        }
        return (low, high)
    }
}
