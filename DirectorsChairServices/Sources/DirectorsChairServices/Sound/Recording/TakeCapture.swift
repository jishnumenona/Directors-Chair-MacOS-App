// DirectorsChairServices/Sound/Recording/TakeCapture.swift
//
// DC-0199: what happens to sound as it arrives from a microphone: the
// chosen channel is written to disk exactly as it came, and the same
// samples feed the meter and the live waveform. This part needs no
// microphone, so it is the part the tests run for real.
//
// The take on disk is one channel, 24-bit whole numbers, at the device's
// own sample rate, with nothing done to it. 24 bits hold more range than
// any microphone's converter gives, so a quiet take can be raised later
// without added noise; floating point would only add size (a microphone
// cannot deliver above full level, so there is nothing beyond it to keep).

import AVFAudio
import Foundation

/// How a take came to an end.
public enum TakeEnd: Equatable, Sendable {
    /// Stopped on purpose.
    case stopped
    /// The microphone was unplugged or switched off. What was recorded up
    /// to that moment is kept.
    case deviceLost
    /// Something else ended it; the sentence says what. What was recorded
    /// up to that moment is kept.
    case failed(String)

    public var sentence: String? {
        switch self {
        case .stopped: return nil
        case .deviceLost: return "The microphone was disconnected, so the take ended there. What was recorded is kept."
        case .failed(let sentence): return sentence
        }
    }
}

/// A finished recording.
public struct RecordedTake: Equatable, Sendable {
    public var file: URL
    public var seconds: Double
    public var sampleRate: Double
    /// The highest sample of the take, in dBFS.
    public var peakDB: Double
    /// True if any sample reached full level.
    public var clipped: Bool
    public var end: TakeEnd
    /// A hundred low/high pairs a second, for drawing the whole take.
    public var waveform: WaveformSummary

    public init(file: URL, seconds: Double, sampleRate: Double, peakDB: Double, clipped: Bool,
                end: TakeEnd, waveform: WaveformSummary) {
        self.file = file
        self.seconds = seconds
        self.sampleRate = sampleRate
        self.peakDB = peakDB
        self.clipped = clipped
        self.end = end
        self.waveform = waveform
    }
}

/// Writes one channel of sound to a WAV as it arrives.
final class TakeWriter {

    let url: URL
    let sampleRate: Double
    private(set) var frames = 0
    private var file: AVAudioFile?
    private let format: AVAudioFormat

    init(url: URL, sampleRate: Double, bitDepth: Int = 24) throws {
        self.url = url
        self.sampleRate = sampleRate
        guard sampleRate > 0, let format = AVAudioFormat(standardFormatWithSampleRate: sampleRate, channels: 1) else {
            throw TakeRecorderError.cannotWrite("The microphone gave no sample rate, so there is nothing to write.")
        }
        self.format = format
        let settings: [String: Any] = [
            AVFormatIDKey: kAudioFormatLinearPCM,
            AVSampleRateKey: sampleRate,
            AVNumberOfChannelsKey: 1,
            AVLinearPCMBitDepthKey: bitDepth,
            AVLinearPCMIsFloatKey: bitDepth == 32,
            AVLinearPCMIsBigEndianKey: false,
            AVLinearPCMIsNonInterleaved: false
        ]
        do {
            file = try AVAudioFile(forWriting: url, settings: settings, commonFormat: .pcmFormatFloat32, interleaved: false)
        } catch {
            throw TakeRecorderError.cannotWrite("“\(url.lastPathComponent)” could not be created: \(error.localizedDescription)")
        }
    }

    func append(_ samples: [Float]) throws {
        guard let file, !samples.isEmpty else { return }
        guard let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: AVAudioFrameCount(samples.count)),
              let data = buffer.floatChannelData else {
            throw TakeRecorderError.cannotWrite("There was no room in memory for the next part of the take.")
        }
        buffer.frameLength = AVAudioFrameCount(samples.count)
        samples.withUnsafeBufferPointer { data[0].update(from: $0.baseAddress!, count: samples.count) }
        do { try file.write(from: buffer) } catch {
            throw TakeRecorderError.cannotWrite("The take could not be written to disk: \(error.localizedDescription)")
        }
        frames += samples.count
    }

    /// Closes the file. Until this is called a reader may see a file with
    /// no length, because the length is written at the end.
    func finish() {
        guard let file else { return }
        if #available(macOS 15.0, *) { file.close() }
        self.file = nil
    }

    deinit { finish() }
}

/// One take being recorded: writes, meters and keeps the waveform. Sound
/// arrives on whatever thread the system uses; readings are collected on
/// the main one.
final class TakeCapture: @unchecked Sendable {

    let url: URL
    let sampleRate: Double
    let channel: Int

    private let lock = NSLock()
    private let writer: TakeWriter
    private var meter: TakeMeter
    private var feed = SmoothFeed()
    private var low: [Float] = []
    private var high: [Float] = []
    private var failure: String?
    private var finished: RecordedTake?

    init(url: URL, sampleRate: Double, channel: Int) throws {
        self.url = url
        self.sampleRate = sampleRate
        self.channel = max(0, channel)
        writer = try TakeWriter(url: url, sampleRate: sampleRate)
        meter = TakeMeter(sampleRate: sampleRate)
    }

    var elapsedSeconds: Double {
        lock.lock(); defer { lock.unlock() }
        return Double(writer.frames) / sampleRate
    }

    /// Sound from the system: the chosen channel is copied out.
    func accept(_ buffer: AVAudioPCMBuffer, now: TimeInterval = ProcessInfo.processInfo.systemUptime) {
        guard let data = buffer.floatChannelData, buffer.frameLength > 0, buffer.format.channelCount > 0 else { return }
        let index = min(channel, Int(buffer.format.channelCount) - 1)
        accept(Array(UnsafeBufferPointer(start: data[index], count: Int(buffer.frameLength))), now: now)
    }

    /// Sound as one array per channel.
    func accept(channels: [[Float]], now: TimeInterval) {
        guard !channels.isEmpty else { return }
        accept(channels[min(channel, channels.count - 1)], now: now)
    }

    /// Sound that is already the one channel wanted.
    func accept(_ samples: [Float], now: TimeInterval) {
        lock.lock(); defer { lock.unlock() }
        guard finished == nil, failure == nil, !samples.isEmpty else { return }
        do {
            try writer.append(samples)
        } catch {
            failure = error.localizedDescription
            return
        }
        keep(meter.take(samples), now: now)
    }

    private func keep(_ readings: [TakeReading], now: TimeInterval) {
        guard !readings.isEmpty else { return }
        low.append(contentsOf: readings.map(\.low))
        high.append(contentsOf: readings.map(\.high))
        feed.push(readings, now: now)
    }

    /// The readings that are due by now, for the meter and the waveform.
    func readings(now: TimeInterval = ProcessInfo.processInfo.systemUptime) -> [TakeReading] {
        lock.lock(); defer { lock.unlock() }
        return feed.pull(now: now)
    }

    /// What went wrong while writing, if anything did.
    var problem: String? {
        lock.lock(); defer { lock.unlock() }
        return failure
    }

    /// Ends the take and closes the file. Returns the take and the readings
    /// that had not yet been shown. Safe to call more than once.
    func finish(_ end: TakeEnd) -> (take: RecordedTake, unseen: [TakeReading]) {
        lock.lock(); defer { lock.unlock() }
        if let finished { return (finished, []) }
        keep(meter.finish(), now: 0)
        let unseen = feed.drain()
        writer.finish()
        let take = RecordedTake(
            file: url,
            seconds: Double(writer.frames) / sampleRate,
            sampleRate: sampleRate,
            peakDB: meter.peakDB,
            clipped: meter.clipped,
            end: failure.map { .failed($0) } ?? end,
            waveform: WaveformSummary(secondsPerSlice: meter.secondsPerSlice, low: low, high: high))
        finished = take
        return (take, unseen)
    }
}

/// The level of a microphone while nothing is being recorded: the same
/// meter a take uses, with no file behind it. It is what the screen shows
/// before the first take, so the level can be set by speaking the line once.
final class LevelWatch: @unchecked Sendable {

    let sampleRate: Double
    let channel: Int

    private let lock = NSLock()
    private var meter: TakeMeter
    private var feed = SmoothFeed()

    init(sampleRate: Double, channel: Int) {
        self.sampleRate = sampleRate
        self.channel = max(0, channel)
        meter = TakeMeter(sampleRate: sampleRate)
    }

    func accept(_ buffer: AVAudioPCMBuffer, now: TimeInterval = ProcessInfo.processInfo.systemUptime) {
        guard let data = buffer.floatChannelData, buffer.frameLength > 0, buffer.format.channelCount > 0 else { return }
        let index = min(channel, Int(buffer.format.channelCount) - 1)
        accept(Array(UnsafeBufferPointer(start: data[index], count: Int(buffer.frameLength))), now: now)
    }

    func accept(channels: [[Float]], now: TimeInterval) {
        guard !channels.isEmpty else { return }
        accept(channels[min(channel, channels.count - 1)], now: now)
    }

    func accept(_ samples: [Float], now: TimeInterval) {
        lock.lock(); defer { lock.unlock() }
        guard !samples.isEmpty else { return }
        feed.push(meter.take(samples), now: now)
    }

    func readings(now: TimeInterval = ProcessInfo.processInfo.systemUptime) -> [TakeReading] {
        lock.lock(); defer { lock.unlock() }
        return feed.pull(now: now)
    }
}

/// Where a microphone's sound goes as it arrives: into the take being
/// recorded, or, when there is none, to the level check. One engine serves
/// both, so pressing record does not have to open the microphone again.
final class TakeRouter: @unchecked Sendable {

    private let lock = NSLock()
    private var capture: TakeCapture?
    private var level: LevelWatch?

    func record(into capture: TakeCapture?) {
        lock.lock(); defer { lock.unlock() }
        self.capture = capture
    }

    func watch(_ level: LevelWatch?) {
        lock.lock(); defer { lock.unlock() }
        self.level = level
    }

    func accept(_ buffer: AVAudioPCMBuffer) {
        lock.lock()
        let capture = self.capture, level = self.level
        lock.unlock()
        if let capture { capture.accept(buffer) } else { level?.accept(buffer) }
    }
}
