// DirectorsChairServices/Speech/VoiceChanger/VoiceChanging.swift
//
// DC-0196: a voice changer on this Mac. A voice changer takes a recording
// of someone speaking (a take) and a short recording of another voice (the
// reference) and gives the take back in the reference's voice: the same
// words, the same timing, another person. It reads no text, so it works on
// a line in any language, whatever voiced the line.
//
// The first changer is Seed-VC, a GPL-3.0 program. It is never linked into
// the app: it runs as a separate program the app starts (SeedVCWorker), and
// everything else talks to this protocol, so tests put a scripted changer
// in and another engine can take its place later.

import Foundation

/// How a take is changed. The defaults are the settings the owner heard and
/// accepted on Malayalam narration (30 Dec 2026).
public struct VoiceChangeOptions: Equatable, Sendable {
    /// More steps: a little cleaner, slower.
    public var diffusionSteps = 30
    /// 1 keeps the take's length. Below 1 is faster speech, above 1 slower.
    public var lengthAdjust = 1.0
    /// How strongly the reference is followed, 0 to 1.
    public var guidance = 0.7
    /// Raises or lowers the changed voice, in semitones.
    public var semitones = 0
    /// Moves the take's pitch to the reference's range (a man's take towards a woman's reference, and back).
    public var matchPitch = true

    public init() {}
}

/// Where the voice changer stands.
public enum VoiceChangerState: Equatable, Sendable {
    /// It cannot run yet; the sentence says exactly what is missing.
    case notSetUp(String)
    /// It can run. Its program starts when the first take is changed.
    case ready
    /// A take is being changed now.
    case running
    /// The last attempt failed; the sentence says why. The next attempt starts afresh.
    case failed(String)
}

public struct VoiceChangerStatus: Equatable, Sendable {
    public var state: VoiceChangerState
    /// The folder of the program, "" when none is chosen.
    public var folder: String
    /// Whether the program is started (and holds its models in memory).
    public var loaded: Bool
    /// What it computes on ("mps" is the Mac's graphics processor), once started.
    public var device: String?
    /// Seconds of work for a second of sound in the last take changed.
    public var lastSpeed: Double?

    public init(state: VoiceChangerState, folder: String = "", loaded: Bool = false, device: String? = nil, lastSpeed: Double? = nil) {
        self.state = state
        self.folder = folder
        self.loaded = loaded
        self.device = device
        self.lastSpeed = lastSpeed
    }

    public var isSetUp: Bool {
        if case .notSetUp = state { return false }
        return true
    }
}

/// A take as the changer made it, before its level is set.
public struct VoiceChangeOutput: Sendable {
    public var audio: LocalVoiceAudio
    /// How long the change took, loading included.
    public var workSeconds: Double
    /// Whether the models had to be loaded for this take.
    public var loadedModels: Bool

    public init(audio: LocalVoiceAudio, workSeconds: Double, loadedModels: Bool = false) {
        self.audio = audio
        self.workSeconds = workSeconds
        self.loadedModels = loadedModels
    }
}

public enum VoiceChangerError: LocalizedError, Equatable {
    case notSetUp(String)
    case failed(String)
    case tookTooLong(seconds: Int)

    public var errorDescription: String? {
        switch self {
        case .notSetUp(let why): return why
        case .failed(let why): return why
        case .tookTooLong(let seconds):
            return "The voice changer did not finish within \(seconds) seconds and was stopped."
        }
    }
}

/// Something that changes the voice of a recording.
public protocol VoiceChanging: Sendable {
    func status() async -> VoiceChangerStatus
    /// `source` in the voice of `reference`. Both are sound files.
    func change(source: URL, reference: URL, options: VoiceChangeOptions) async throws -> VoiceChangeOutput
    /// Lets go of the program and its memory. It starts again when needed.
    func stop() async
}

/// A take changed and set to the level of the take it was made from.
public struct ChangedVoice: Sendable {
    /// Samples between -1 and 1.
    public var samples: [Float]
    public var sampleRate: Int
    /// The length of the take it was made from.
    public var sourceSeconds: Double
    public var workSeconds: Double
    public var loadedModels: Bool

    public var seconds: Double { Double(samples.count) / Double(max(1, sampleRate)) }
    /// Seconds of work for a second of sound.
    public var speed: Double { sourceSeconds > 0 ? workSeconds / sourceSeconds : 0 }
    /// A 16-bit mono WAV file.
    public var wav: Data { LocalVoiceSound.wav(samples: samples, sampleRate: sampleRate) }
}

public enum VoiceChanger {

    /// The changer the app uses (tests put a scripted one in).
    nonisolated(unsafe) public static var shared: any VoiceChanging = SeedVCWorker.shared

    /// Called before the changer's program is started: other models on this
    /// Mac let go of their memory first, as the heavy models run one at a time.
    nonisolated(unsafe) public static var makeRoom: @Sendable () async -> Void = {
        await LocalVoiceEngine.shared.release()
    }

    // What is known about Seed-VC on this Mac (measured 30 Dec 2026, M3 Max, macOS 15.0).
    public static let modelName = "Seed-VC"
    /// Seconds of work for a second of sound.
    public static let measuredSpeed = 3.7
    /// Loading the models, once, when the program starts.
    public static let loadingSeconds = 19.0
    public static let licence = "GPL-3.0"

    /// About how long changing takes of this total length takes, in seconds.
    public static func estimate(seconds: Double, loaded: Bool) -> Double {
        seconds * measuredSpeed + (loaded ? 0 : loadingSeconds)
    }

    /// "about 4 minutes", "about 40 seconds".
    public static func roughly(_ seconds: Double) -> String {
        if seconds < 90 { return "about \(max(10, Int((seconds / 10).rounded()) * 10)) seconds" }
        let minutes = Int((seconds / 60).rounded())
        return "about \(minutes) minute\(minutes == 1 ? "" : "s")"
    }

    /// One sentence for a state.
    public static func words(for status: VoiceChangerStatus) -> String {
        switch status.state {
        case .notSetUp(let why): return why
        case .ready:
            return status.loaded ? "Ready. Its program is started and holds its models in memory; it stops by itself after a few idle minutes."
                                 : "Ready. Its program starts with the first take, which takes about \(Int(loadingSeconds)) seconds longer."
        case .running: return "Changing a take now."
        case .failed(let why): return "The last attempt failed: \(why)"
        }
    }

    /// The changer's answer set to the level of the take it was made from.
    /// Seed-VC's takes come out 3 to 4 dB louder than what they were given;
    /// left like that, a changed line would jump out of its scene.
    public static func matched(_ changed: [Float], to source: [Float]) -> [Float] {
        func level(_ samples: [Float]) -> (average: Float, peak: Float) {
            var sum: Double = 0
            var peak: Float = 0
            for sample in samples where sample.isFinite {
                sum += Double(sample) * Double(sample)
                peak = max(peak, abs(sample))
            }
            return (samples.isEmpty ? 0 : Float((sum / Double(samples.count)).squareRoot()), peak)
        }
        let was = level(source), now = level(changed)
        guard was.average > 0.0005, now.average > 0.0005, now.peak > 0 else { return changed.map { $0.isFinite ? $0 : 0 } }
        // Never so far up that the loudest moment clips.
        let gain = min(was.average / now.average, 0.98 / now.peak)
        return changed.map { $0.isFinite ? $0 * gain : 0 }
    }

    /// Changes a sound file into the voice of another and sets the result
    /// to the level of the file it was made from.
    public static func changed(source: URL, reference: URL, options: VoiceChangeOptions = VoiceChangeOptions(),
                               using changer: (any VoiceChanging)? = nil) async throws -> ChangedVoice {
        let changer = changer ?? shared
        let fileManager = FileManager.default
        guard fileManager.fileExists(atPath: source.path) else {
            throw VoiceChangerError.failed("There is no sound file at \(source.path).")
        }
        guard fileManager.fileExists(atPath: reference.path) else {
            throw VoiceChangerError.failed("There is no reference recording at \(reference.path).")
        }
        let original: LocalVoiceAudio
        do { original = try LocalVoiceSound.read(source) } catch {
            throw VoiceChangerError.failed("“\(source.lastPathComponent)” cannot be read as sound.")
        }
        guard original.sampleRate > 0, original.samples.contains(where: { abs($0) > 0.003 }) else {
            throw VoiceChangerError.failed("“\(source.lastPathComponent)” is silent, so there is no voice in it to change.")
        }
        let status = await changer.status()
        if case .notSetUp(let why) = status.state { throw VoiceChangerError.notSetUp(why) }
        if !status.loaded { await makeRoom() }
        let made = try await changer.change(source: source, reference: reference, options: options)
        guard made.audio.sampleRate > 0, made.audio.samples.contains(where: { abs($0) > 0.001 }) else {
            throw VoiceChangerError.failed("The voice changer gave back silence for “\(source.lastPathComponent)”.")
        }
        return ChangedVoice(samples: matched(made.audio.samples, to: original.samples),
                            sampleRate: made.audio.sampleRate,
                            sourceSeconds: Double(original.samples.count) / Double(original.sampleRate),
                            workSeconds: made.workSeconds, loadedModels: made.loadedModels)
    }
}
