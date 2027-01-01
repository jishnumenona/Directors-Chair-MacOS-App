// DirectorsChairServices/Sound/SoundBuffer.swift
//
// DC-0154: a sound held in memory as plain samples, and every edit the
// waveform editor and the agent's tools can make to it. Pure arithmetic on
// arrays (reading, writing and time-stretching aside), so each edit is
// pinned by tests and behaves the same on screen and over MCP.

import AVFoundation
import Foundation

public struct SoundBuffer: Equatable, Sendable {
    public var sampleRate: Double
    /// One array of samples per channel, −1…1, all the same length.
    public var channels: [[Float]]

    public init(sampleRate: Double, channels: [[Float]]) {
        self.sampleRate = sampleRate
        self.channels = channels
    }

    public var frames: Int { channels.first?.count ?? 0 }
    public var seconds: Double { sampleRate > 0 ? Double(frames) / sampleRate : 0 }

    public func frame(at seconds: Double) -> Int {
        min(frames, max(0, Int((seconds * sampleRate).rounded())))
    }

    public func time(of frame: Int) -> Double { sampleRate > 0 ? Double(frame) / sampleRate : 0 }

    /// A range kept inside the sound.
    public func clamped(_ range: Range<Int>) -> Range<Int> {
        let lower = min(frames, max(0, range.lowerBound))
        return lower..<min(frames, max(lower, range.upperBound))
    }

    // MARK: - Reading and writing

    public struct Failure: Error, LocalizedError, Equatable {
        public let message: String
        public init(_ message: String) { self.message = message }
        public var errorDescription: String? { message }
    }

    public init(contentsOf url: URL) throws {
        let file = try AVAudioFile(forReading: url)
        let format = file.processingFormat
        guard file.length > 0, let pcm = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: AVAudioFrameCount(file.length)) else {
            throw Failure("\(url.lastPathComponent) holds no sound.")
        }
        try file.read(into: pcm)
        guard let data = pcm.floatChannelData else { throw Failure("\(url.lastPathComponent) could not be read as sound.") }
        let count = Int(pcm.frameLength)
        sampleRate = format.sampleRate
        channels = (0..<Int(format.channelCount)).map { Array(UnsafeBufferPointer(start: data[$0], count: count)) }
    }

    func pcmBuffer() throws -> AVAudioPCMBuffer {
        guard let format = AVAudioFormat(commonFormat: .pcmFormatFloat32, sampleRate: sampleRate,
                                         channels: AVAudioChannelCount(max(1, channels.count)), interleaved: false),
              let pcm = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: AVAudioFrameCount(max(1, frames))),
              let data = pcm.floatChannelData else {
            throw Failure("The sound could not be prepared.")
        }
        pcm.frameLength = AVAudioFrameCount(frames)
        for (index, channel) in channels.enumerated() {
            channel.withUnsafeBufferPointer { source in
                if let base = source.baseAddress { data[index].update(from: base, count: frames) }
            }
        }
        return pcm
    }

    /// For playing: the same samples as an audio buffer.
    public func playable() throws -> AVAudioPCMBuffer { try pcmBuffer() }

    /// Writes a 16-bit WAV file.
    public func write(to url: URL) throws {
        let settings: [String: Any] = [
            AVFormatIDKey: kAudioFormatLinearPCM, AVSampleRateKey: sampleRate,
            AVNumberOfChannelsKey: max(1, channels.count), AVLinearPCMBitDepthKey: 16,
            AVLinearPCMIsFloatKey: false, AVLinearPCMIsBigEndianKey: false,
        ]
        try? FileManager.default.removeItem(at: url)
        let file = try AVAudioFile(forWriting: url, settings: settings, commonFormat: .pcmFormatFloat32, interleaved: false)
        try file.write(from: try pcmBuffer())
    }

    // MARK: - Measuring

    /// The loudest sample, 0…1.
    public func peak(in range: Range<Int>? = nil) -> Float {
        let part = clamped(range ?? 0..<frames)
        var top: Float = 0
        for channel in channels { for index in part { top = max(top, abs(channel[index])) } }
        return top
    }

    /// The average level (root mean square), 0…1.
    public func level(in range: Range<Int>? = nil) -> Float {
        let part = clamped(range ?? 0..<frames)
        guard !part.isEmpty, !channels.isEmpty else { return 0 }
        var sum: Double = 0
        for channel in channels { for index in part { sum += Double(channel[index] * channel[index]) } }
        return Float((sum / Double(part.count * channels.count)).squareRoot())
    }

    public static func decibels(_ amplitude: Float) -> Double {
        amplitude > 0 ? 20 * log10(Double(amplitude)) : -120
    }

    public static func amplitude(decibels: Double) -> Float { Float(pow(10, decibels / 20)) }

    /// The lowest and highest sample of each of `buckets` equal slices of a
    /// range, across the channels: what a waveform is drawn from.
    public func outline(_ range: Range<Int>? = nil, buckets: Int) -> [(low: Float, high: Float)] {
        let part = clamped(range ?? 0..<frames)
        guard buckets > 0, !part.isEmpty else { return [] }
        var result = [(low: Float, high: Float)](repeating: (0, 0), count: buckets)
        let width = Double(part.count) / Double(buckets)
        for bucket in 0..<buckets {
            let from = part.lowerBound + Int(Double(bucket) * width)
            let to = min(part.upperBound, max(from + 1, part.lowerBound + Int(Double(bucket + 1) * width)))
            // Long slices are sampled, not scanned: a waveform of a whole song stays quick to draw.
            let stride = max(1, (to - from) / 64)
            var low: Float = 0, high: Float = 0
            for channel in channels {
                var index = from
                while index < to {
                    let value = channel[index]
                    low = min(low, value)
                    high = max(high, value)
                    index += stride
                }
            }
            result[bucket] = (low, high)
        }
        return result
    }

    /// The stretches quieter than a level for at least a length: the pauses.
    public func quietStretches(below decibels: Double = -45, atLeast seconds: Double = 0.15) -> [Range<Int>] {
        guard frames > 0 else { return [] }
        let floor = Self.amplitude(decibels: decibels)
        let window = max(1, Int(sampleRate * 0.01))
        let needed = max(1, Int(seconds * sampleRate))
        var found: [Range<Int>] = []
        var start: Int?
        var position = 0
        while position < frames {
            let end = min(frames, position + window)
            let quiet = peak(in: position..<end) < floor
            if quiet, start == nil { start = position }
            if !quiet, let from = start {
                if position - from >= needed { found.append(from..<position) }
                start = nil
            }
            position = end
        }
        if let from = start, frames - from >= needed { found.append(from..<frames) }
        return found
    }

    // MARK: - Editing

    public func slice(_ range: Range<Int>) -> SoundBuffer {
        let part = clamped(range)
        return SoundBuffer(sampleRate: sampleRate, channels: channels.map { Array($0[part]) })
    }

    public mutating func delete(_ range: Range<Int>) {
        let part = clamped(range)
        for index in channels.indices { channels[index].removeSubrange(part) }
    }

    public mutating func keep(_ range: Range<Int>) { self = slice(range) }

    public mutating func silence(_ range: Range<Int>) {
        let part = clamped(range)
        for index in channels.indices { for frame in part { channels[index][frame] = 0 } }
    }

    public mutating func insertSilence(at frame: Int, seconds: Double) {
        let at = min(frames, max(0, frame))
        let quiet = [Float](repeating: 0, count: max(0, Int(seconds * sampleRate)))
        for index in channels.indices { channels[index].insert(contentsOf: quiet, at: at) }
    }

    /// Puts another sound in at a frame. A mono sound fills every channel;
    /// a sound at another rate is refused.
    public mutating func insert(_ other: SoundBuffer, at frame: Int) throws {
        guard other.sampleRate == sampleRate else {
            throw Failure("The two sounds were recorded at different rates (\(Int(other.sampleRate)) and \(Int(sampleRate)) Hz).")
        }
        guard !other.channels.isEmpty else { return }
        let at = min(frames, max(0, frame))
        for index in channels.indices {
            channels[index].insert(contentsOf: other.channels[min(index, other.channels.count - 1)], at: at)
        }
    }

    /// Louder or quieter by decibels, never past full scale.
    public mutating func gain(_ decibels: Double, in range: Range<Int>? = nil) {
        let part = clamped(range ?? 0..<frames)
        let factor = Self.amplitude(decibels: decibels)
        for index in channels.indices {
            for frame in part { channels[index][frame] = min(1, max(-1, channels[index][frame] * factor)) }
        }
    }

    /// Rises from silence across the range (or falls to it), on an even curve.
    public mutating func fade(in rising: Bool, _ range: Range<Int>) {
        let part = clamped(range)
        guard part.count > 1 else { return }
        for index in channels.indices {
            for frame in part {
                let along = Float(frame - part.lowerBound) / Float(part.count - 1)
                // Equal-power: the fade sounds even to the ear.
                let weight = sin((rising ? along : 1 - along) * .pi / 2)
                channels[index][frame] *= weight
            }
        }
    }

    /// Brings the loudest moment to a level (default −1 dB). A silent sound is left alone.
    public mutating func normalize(toPeak decibels: Double = -1, in range: Range<Int>? = nil) {
        let top = peak(in: range)
        guard top > 0.0001 else { return }
        gain(decibels - Self.decibels(top), in: range)
    }

    public mutating func reverse(_ range: Range<Int>? = nil) {
        let part = clamped(range ?? 0..<frames)
        for index in channels.indices { channels[index].replaceSubrange(part, with: channels[index][part].reversed()) }
    }

    /// Cuts the silence off both ends, leaving a short breath of it (30 ms).
    public mutating func trimSilentEnds(below decibels: Double = -50) {
        let floor = Self.amplitude(decibels: decibels)
        guard frames > 0 else { return }
        var first = 0
        while first < frames, !channels.contains(where: { abs($0[first]) >= floor }) { first += 1 }
        guard first < frames else { return }   // all silent: nothing to keep, leave it
        var last = frames - 1
        while last > first, !channels.contains(where: { abs($0[last]) >= floor }) { last -= 1 }
        let pad = Int(sampleRate * 0.03)
        keep(max(0, first - pad)..<min(frames, last + 1 + pad))
    }

    /// Cuts a voice take down to its words: the same rule a take made on
    /// this Mac is saved with (`LocalVoiceSound.trimmed`, N-044), for a take
    /// made before that or by an online service. "Trim the silent ends"
    /// stops at anything over -50 dB, and the hiss a copied voice leaves in
    /// its silences is that loud, so it left most of the wait in place.
    public mutating func trimToSpeech() {
        guard frames > 0, !channels.isEmpty else { return }
        var mono = [Float](repeating: 0, count: frames)
        for channel in channels {
            for index in 0..<frames { mono[index] = max(mono[index], abs(channel[index])) }
        }
        let rate = Int(sampleRate.rounded())
        let window = max(1, rate / 100)
        guard frames > window * 4 else { return }
        let floor = Self.amplitude(decibels: -42)
        func loud(_ start: Int) -> Bool {
            for index in start..<min(frames, start + window) where mono[index] >= floor { return true }
            return false
        }
        var first = 0
        while first < frames, !loud(first) { first += window }
        guard first < frames else { return }
        var last = ((frames - 1) / window) * window
        while last > first, !loud(last) { last -= window }
        let pad = rate * 50 / 1000
        let range = max(0, first - pad)..<min(frames, last + window + pad)
        guard range.count < frames else { return }
        keep(range)
        // A cut in the middle of a breath clicks: 5 ms of fade at each end,
        // the same as a take trimmed when it is made.
        let fade = min(frames / 2, max(1, rate * 5 / 1000))
        self.fade(in: true, 0..<fade)
        self.fade(in: false, (frames - fade)..<frames)
    }

    /// Blends another sound in over a range of this one: the new sound
    /// replaces the range, with a short crossfade at each join so there is
    /// no click.
    public mutating func replace(_ range: Range<Int>, with other: SoundBuffer, blend seconds: Double = 0.02) throws {
        guard other.sampleRate == sampleRate else {
            throw Failure("The two sounds were recorded at different rates (\(Int(other.sampleRate)) and \(Int(sampleRate)) Hz).")
        }
        let part = clamped(range)
        var piece = other
        let blend = min(Int(seconds * sampleRate), piece.frames / 2, part.lowerBound, frames - part.upperBound)
        if blend > 1 {
            piece.fade(in: true, 0..<blend)
            piece.fade(in: false, (piece.frames - blend)..<piece.frames)
        }
        var before = slice(0..<part.lowerBound)
        var after = slice(part.upperBound..<frames)
        if blend > 1 {
            // The old sound's edges ring out under the new one's fades.
            let tail = slice(part.lowerBound..<(part.lowerBound + blend)).faded(in: false)
            let head = slice((part.upperBound - blend)..<part.upperBound).faded(in: true)
            piece.mix(tail, at: 0)
            piece.mix(head, at: piece.frames - blend)
        }
        try before.insert(piece, at: before.frames)
        try before.insert(after, at: before.frames)
        after = before
        self = after
    }

    private func faded(in rising: Bool) -> SoundBuffer {
        var copy = self
        copy.fade(in: rising, 0..<copy.frames)
        return copy
    }

    /// Adds another sound's samples onto this one from a frame.
    mutating func mix(_ other: SoundBuffer, at frame: Int) {
        guard !other.channels.isEmpty else { return }
        for index in channels.indices {
            let source = other.channels[min(index, other.channels.count - 1)]
            for (offset, value) in source.enumerated() where frame + offset < frames && frame + offset >= 0 {
                channels[index][frame + offset] = min(1, max(-1, channels[index][frame + offset] + value))
            }
        }
    }

    // MARK: - Speed and pitch

    /// Faster or slower without changing pitch, and pitch up or down in
    /// semitones without changing speed. Rendered by the system's own
    /// time-and-pitch unit, off line.
    public func retimed(rate: Double, semitones: Double) throws -> SoundBuffer {
        let rate = min(4, max(0.25, rate))
        guard frames > 0, abs(rate - 1) > 0.001 || abs(semitones) > 0.001 else { return self }
        let source = try pcmBuffer()
        let engine = AVAudioEngine()
        let player = AVAudioPlayerNode()
        let unit = AVAudioUnitTimePitch()
        unit.rate = Float(rate)
        unit.pitch = Float(semitones * 100)
        engine.attach(player)
        engine.attach(unit)
        engine.connect(player, to: unit, format: source.format)
        engine.connect(unit, to: engine.mainMixerNode, format: source.format)
        try engine.enableManualRenderingMode(.offline, format: source.format, maximumFrameCount: 4096)
        try engine.start()
        player.scheduleBuffer(source, at: nil)
        player.play()
        defer { player.stop(); engine.stop() }

        let wanted = Int(Double(frames) / rate)
        var out = [[Float]](repeating: [], count: channels.count)
        for index in out.indices { out[index].reserveCapacity(wanted) }
        guard let block = AVAudioPCMBuffer(pcmFormat: engine.manualRenderingFormat,
                                           frameCapacity: engine.manualRenderingMaximumFrameCount) else {
            throw Failure("The sound could not be re-timed.")
        }
        while out[0].count < wanted {
            let ask = AVAudioFrameCount(min(4096, wanted - out[0].count))
            let status = try engine.renderOffline(ask, to: block)
            guard status == .success, let data = block.floatChannelData else { break }
            let got = Int(block.frameLength)
            if got == 0 { break }
            for index in out.indices {
                out[index].append(contentsOf: UnsafeBufferPointer(start: data[min(index, Int(block.format.channelCount) - 1)], count: got))
            }
        }
        guard !out[0].isEmpty else { throw Failure("The sound could not be re-timed.") }
        return SoundBuffer(sampleRate: sampleRate, channels: out)
    }
}

/// One edit, as the editor's history lists it and an agent names it.
public enum SoundEdit: Equatable, Sendable {
    case delete(Range<Int>)
    case keep(Range<Int>)
    case silence(Range<Int>)
    case insertSilence(at: Int, seconds: Double)
    case gain(decibels: Double, Range<Int>?)
    case fadeIn(Range<Int>)
    case fadeOut(Range<Int>)
    case normalize(peak: Double, Range<Int>?)
    case reverse(Range<Int>?)
    case trimSilentEnds
    /// A voice take cut down to its words (N-044).
    case trimToSpeech
    case paste(SoundBuffer, at: Int, replacing: Range<Int>?)
    case retime(rate: Double, semitones: Double)

    public func label(rate: Double) -> String {
        func length(_ range: Range<Int>) -> String { String(format: "%.2f s", Double(range.count) / max(rate, 1)) }
        switch self {
        case .delete(let range): return "Deleted \(length(range))"
        case .keep(let range): return "Kept only \(length(range))"
        case .silence(let range): return "Silenced \(length(range))"
        case .insertSilence(_, let seconds): return String(format: "Added a %.2f s pause", seconds)
        case .gain(let decibels, let range):
            return String(format: "%@ %.1f dB%@", decibels >= 0 ? "Louder," : "Quieter,", abs(decibels), range == nil ? "" : " on the selection")
        case .fadeIn(let range): return "Fade in, \(length(range))"
        case .fadeOut(let range): return "Fade out, \(length(range))"
        case .normalize(_, let range): return "Evened out the level" + (range == nil ? "" : " of the selection")
        case .reverse(let range): return "Reversed" + (range == nil ? "" : " the selection")
        case .trimSilentEnds: return "Trimmed the silent ends"
        case .trimToSpeech: return "Trimmed to the words"
        case .paste(let sound, _, _): return String(format: "Pasted %.2f s", sound.seconds)
        case .retime(let rate, let semitones):
            var parts: [String] = []
            if abs(rate - 1) > 0.001 { parts.append(String(format: "Speed %.2f×", rate)) }
            if abs(semitones) > 0.001 { parts.append(String(format: "Pitch %+.1f", semitones)) }
            return parts.isEmpty ? "No change" : parts.joined(separator: ", ")
        }
    }

    public func apply(to sound: inout SoundBuffer) throws {
        switch self {
        case .delete(let range): sound.delete(range)
        case .keep(let range): sound.keep(range)
        case .silence(let range): sound.silence(range)
        case .insertSilence(let frame, let seconds): sound.insertSilence(at: frame, seconds: seconds)
        case .gain(let decibels, let range): sound.gain(decibels, in: range)
        case .fadeIn(let range): sound.fade(in: true, range)
        case .fadeOut(let range): sound.fade(in: false, range)
        case .normalize(let peak, let range): sound.normalize(toPeak: peak, in: range)
        case .reverse(let range): sound.reverse(range)
        case .trimSilentEnds: sound.trimSilentEnds()
        case .trimToSpeech: sound.trimToSpeech()
        case .paste(let other, let frame, let replacing):
            if let replacing { sound.delete(replacing) }
            try sound.insert(other, at: replacing?.lowerBound ?? frame)
        case .retime(let rate, let semitones): sound = try sound.retimed(rate: rate, semitones: semitones)
        }
    }
}

/// A sound being edited: the samples, what is selected, and every step so
/// far, each of which can be taken back.
public struct SoundEditing: Equatable, Sendable {
    public private(set) var sound: SoundBuffer
    public private(set) var original: SoundBuffer
    public var selection: Range<Int>?
    public private(set) var done: [String] = []
    private var before: [SoundBuffer] = []
    private var undone: [(label: String, sound: SoundBuffer)] = []
    /// Roughly how many samples of history are kept (about 120 MB).
    static let historyBudget = 30_000_000

    public init(_ sound: SoundBuffer) {
        self.sound = sound
        self.original = sound
    }

    public static func == (lhs: SoundEditing, rhs: SoundEditing) -> Bool {
        lhs.sound == rhs.sound && lhs.selection == rhs.selection && lhs.done == rhs.done
    }

    public var isChanged: Bool { sound != original }
    public var canUndo: Bool { !before.isEmpty }
    public var canRedo: Bool { !undone.isEmpty }

    public mutating func apply(_ edit: SoundEdit) throws {
        var changed = sound
        try edit.apply(to: &changed)
        guard changed != sound else { return }
        before.append(sound)
        done.append(edit.label(rate: sound.sampleRate))
        undone = []
        sound = changed
        // Old steps of a long sound are let go before they fill the memory.
        while before.count > 1, before.reduce(0, { $0 + $1.frames * max(1, $1.channels.count) }) > Self.historyBudget {
            before.removeFirst()
        }
        if let chosen = selection { selection = sound.clamped(chosen).isEmpty ? nil : sound.clamped(chosen) }
    }

    @discardableResult
    public mutating func undo() -> String? {
        guard let previous = before.popLast(), let label = done.popLast() else { return nil }
        undone.append((label, sound))
        sound = previous
        selection = nil
        return label
    }

    @discardableResult
    public mutating func redo() -> String? {
        guard let next = undone.popLast() else { return nil }
        before.append(sound)
        done.append(next.label)
        sound = next.sound
        selection = nil
        return next.label
    }

    /// After saving: what is here now is the sound as it stands.
    public mutating func markSaved() { original = sound }
}
