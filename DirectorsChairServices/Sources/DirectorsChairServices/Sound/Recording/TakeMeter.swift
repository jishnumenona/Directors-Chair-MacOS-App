// DirectorsChairServices/Sound/Recording/TakeMeter.swift
//
// DC-0199: the level meter and the live waveform of a recording. The
// system hands sound over a tenth of a second at a time, which would make a
// meter jump ten times a second. Each hand-over is cut into hundredths of a
// second here, giving a hundred readings a second, and `SmoothFeed` lets
// them out one after another at the pace they were recorded.

import Accelerate
import Foundation

/// One hundredth of a second of a recording: a column of the waveform and a
/// reading of the meter.
public struct TakeReading: Equatable, Sendable {
    /// Where this slice starts in the take.
    public var timeSeconds: Double
    /// The lowest and highest point of the slice (−1…1): the waveform column.
    public var low: Float
    public var high: Float
    /// The highest sample of the slice, in dBFS.
    public var peakDB: Double
    /// The average level of the slice, in dBFS: the meter's bar.
    public var rmsDB: Double
    /// The highest peak of the last moments, falling back slowly: the
    /// meter's line.
    public var heldPeakDB: Double
    /// True from the first sample that reached full level until cleared: the
    /// take was too loud for the microphone and cannot be repaired.
    public var clipped: Bool

    public init(timeSeconds: Double, low: Float, high: Float, peakDB: Double, rmsDB: Double,
                heldPeakDB: Double, clipped: Bool) {
        self.timeSeconds = timeSeconds
        self.low = low
        self.high = high
        self.peakDB = peakDB
        self.rmsDB = rmsDB
        self.heldPeakDB = heldPeakDB
        self.clipped = clipped
    }
}

public struct TakeMeter: Sendable {

    /// The bottom of the meter: anything quieter reads as this.
    public static let floorDB: Double = -120

    public let sampleRate: Double
    public let framesPerSlice: Int
    /// How long the held peak stays put before it starts to fall.
    public var holdSeconds: Double = 1.5
    /// How fast it falls after that.
    public var fallDBPerSecond: Double = 20
    /// A sample this large or larger counts as clipped.
    public var clipLevel: Float = 0.999

    public private(set) var clipped = false
    /// The highest sample of the whole take, in dBFS.
    public private(set) var peakDB: Double = TakeMeter.floorDB
    /// How many frames have been cut into slices so far.
    public private(set) var framesRead = 0

    private var waiting: [Float] = []
    private var heldPeakDB: Double = TakeMeter.floorDB
    private var heldUntil: Double = 0

    public init(sampleRate: Double, secondsPerSlice: Double = 0.01) {
        self.sampleRate = sampleRate
        framesPerSlice = max(1, Int((sampleRate * secondsPerSlice).rounded()))
    }

    public var secondsPerSlice: Double { Double(framesPerSlice) / sampleRate }

    /// Takes the next stretch of sound and returns a reading for every whole
    /// slice in it. What is left over waits for the next stretch.
    public mutating func take(_ samples: [Float]) -> [TakeReading] {
        waiting.append(contentsOf: samples)
        let whole = waiting.count / framesPerSlice
        guard whole > 0 else { return [] }
        var readings: [TakeReading] = []
        readings.reserveCapacity(whole)
        waiting.withUnsafeBufferPointer { pointer in
            for slice in 0..<whole {
                readings.append(read(pointer.baseAddress! + slice * framesPerSlice, count: framesPerSlice))
            }
        }
        waiting.removeFirst(whole * framesPerSlice)
        return readings
    }

    /// The last, shorter slice at the end of a take, if there is one.
    public mutating func finish() -> [TakeReading] {
        guard !waiting.isEmpty else { return [] }
        let reading = waiting.withUnsafeBufferPointer { read($0.baseAddress!, count: $0.count) }
        waiting.removeAll()
        return [reading]
    }

    public mutating func clearClipped() { clipped = false }

    private mutating func read(_ samples: UnsafePointer<Float>, count: Int) -> TakeReading {
        var low: Float = 0, high: Float = 0, peak: Float = 0, rms: Float = 0
        vDSP_minv(samples, 1, &low, vDSP_Length(count))
        vDSP_maxv(samples, 1, &high, vDSP_Length(count))
        vDSP_maxmgv(samples, 1, &peak, vDSP_Length(count))
        vDSP_rmsqv(samples, 1, &rms, vDSP_Length(count))
        let start = Double(framesRead) / sampleRate
        let end = Double(framesRead + count) / sampleRate
        framesRead += count

        let slicePeakDB = Self.decibels(peak)
        if peak >= clipLevel { clipped = true }
        peakDB = max(peakDB, slicePeakDB)
        if slicePeakDB >= heldPeakDB {
            heldPeakDB = slicePeakDB
            heldUntil = end + holdSeconds
        } else if end > heldUntil {
            heldPeakDB = max(slicePeakDB, heldPeakDB - fallDBPerSecond * (end - start))
        }
        return TakeReading(timeSeconds: start, low: low, high: high, peakDB: slicePeakDB,
                           rmsDB: Self.decibels(rms), heldPeakDB: heldPeakDB, clipped: clipped)
    }

    static func decibels(_ linear: Float) -> Double {
        linear > 1e-6 ? 20 * log10(Double(linear)) : floorDB
    }
}

/// Lets readings out at the pace they were recorded. They arrive ten at a
/// time, every tenth of a second; a display that asks sixty times a second
/// gets one or two each time instead of ten at once and then nothing.
public struct SmoothFeed: Sendable {

    /// How far behind the sound the display runs, on top of the tenth of a
    /// second the system itself holds the sound back. Covers hand-overs that
    /// arrive a little late.
    public var cushionSeconds: Double = 0.03
    /// If the display has fallen further behind (or got further ahead) than
    /// this, it jumps to where the sound is instead of catching up slowly.
    public var resyncSeconds: Double = 0.25

    private var queue: [TakeReading] = []
    /// Added to a reading's time in the take to get the clock time it is due.
    private var offset: Double?

    public init() {}

    public var waiting: Int { queue.count }

    public mutating func push(_ readings: [TakeReading], now: TimeInterval) {
        guard let first = readings.first else { return }
        let wanted = now - first.timeSeconds + cushionSeconds
        if let current = offset, abs(current - wanted) <= resyncSeconds {
            // In step: keep the pace already set.
        } else {
            offset = wanted
        }
        queue.append(contentsOf: readings)
    }

    /// The readings that are due by `now`, oldest first.
    public mutating func pull(now: TimeInterval) -> [TakeReading] {
        guard let offset else { return [] }
        var due = 0
        while due < queue.count, queue[due].timeSeconds + offset <= now { due += 1 }
        guard due > 0 else { return [] }
        let out = Array(queue[0..<due])
        queue.removeFirst(due)
        return out
    }

    /// Everything still waiting, at once: for the end of a take.
    public mutating func drain() -> [TakeReading] {
        let out = queue
        queue.removeAll()
        offset = nil
        return out
    }
}
