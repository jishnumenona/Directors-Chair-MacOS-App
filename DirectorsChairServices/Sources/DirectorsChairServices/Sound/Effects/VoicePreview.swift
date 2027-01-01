// DirectorsChairServices/Sound/Effects/VoicePreview.swift
//
// DC-0199: listening to a take through a `VoiceSound` while its settings
// are being changed. The same row of effects as the finished file
// (`VoiceChain`), on an engine that plays instead of writing.
//
// How it behaves:
//   • The take plays through the system's default output, looping or once.
//   • Two players run side by side from the same place: one through the
//     effects, one straight ("as recorded"). Comparing the two is a change
//     of volume, so the place in the take is kept and there is no gap. (At
//     a speed other than 1 the two drift apart, so the switch re-starts
//     both at the place just reached: a short gap.)
//   • "As recorded" is loudness-matched to the processed sound by default,
//     so the louder of the two does not win on loudness alone; never so far
//     that the take's own peaks would pass the ceiling. It can be switched
//     to the take's true level.
//   • Knobs, and switching tone, de-ess, compressor, character or echo on or
//     off, change while playing: those effects stay in the row and are
//     bypassed when off. Three changes rebuild the row, which drops out for
//     a moment: voice isolation on/off, pitch or speed leaving or returning
//     to normal, and the room on/off.
//   • The two gains that depend on the take (level and loudness make-up)
//     are worked out by running the take through the file renderer in the
//     background after each change, and set when that finishes.
//
// Everything here is called on the main thread.

import AVFAudio
import Foundation

public enum VoicePreviewSide: String, Codable, Sendable {
    case asRecorded, withEffects
}

public struct VoicePreviewState: Equatable, Sendable {
    public var isLoaded = false
    public var isPlaying = false
    /// The place in the take, in the take's own time.
    public var positionSeconds: Double = 0
    public var durationSeconds: Double = 0
    public var isLooping = false
    public var side: VoicePreviewSide = .withEffects
    public var matchesLoudness = true
    /// The gains worked out for the take; nil until the first measurement.
    public var gains: VoiceGains?
    /// A measurement is running; the loudness heard may still shift.
    public var isMeasuring = false
    /// Something the listener should be told, in a sentence.
    public var problem: String?

    public init() {}
}

/// What a screen needs from a preview. `VoicePreviewEngine` plays for real;
/// `ScriptedVoicePreview` stands in for it in tests.
public protocol VoicePreviewing: AnyObject {
    var state: VoicePreviewState { get }
    var onChange: ((VoicePreviewState) -> Void)? { get set }
    /// How hard the compressor is working right now, 0…20 dB. For a meter.
    var compressionDB: Float { get }

    func load(take: URL) throws
    func unload()
    func apply(_ sound: VoiceSound)
    func play()
    func pause()
    func seek(to seconds: Double)
    func setLooping(_ looping: Bool)
    func setSide(_ side: VoicePreviewSide)
    func setMatchesLoudness(_ matches: Bool)
}

public final class VoicePreviewEngine: VoicePreviewing {

    public enum Output: Sendable {
        /// The system's default output device.
        case speakers
        /// No device at all: the sound is computed only when `pull` asks
        /// for it. For tests and for checking a sound without playing it.
        case silent
    }

    public private(set) var state = VoicePreviewState() {
        didSet { if state != oldValue { onChange?(state) } }
    }
    public var onChange: ((VoicePreviewState) -> Void)?
    public var compressionDB: Float { state.side == .withEffects ? (chain?.compressionDB ?? 0) : 0 }

    /// How many times the row of effects has been rebuilt since loading.
    public private(set) var rebuilds = 0

    /// Turns the output right down without changing anything else, so the
    /// real output path can be exercised without a sound being heard.
    var isMuted = false {
        didSet { engine.mainMixerNode.outputVolume = isMuted ? 0 : 1 }
    }

    private let output: Output
    private let rate = VoiceChain.sampleRate
    private let engine = AVAudioEngine()
    private let straightPlayer = AVAudioPlayerNode()
    private let effectsPlayer = AVAudioPlayerNode()
    private let straightGain = AVAudioUnitEQ(numberOfBands: 1)
    private let straightOut = AVAudioMixerNode()
    private let effectsOut = AVAudioMixerNode()
    private var chain: VoiceChain?

    private var sound = VoiceSound()
    private var gains = VoiceGains()
    private var take: [Float] = []
    private var takeBuffer: AVAudioPCMBuffer?
    private var sourceLoudness: Double?
    private var sourcePeakDB = SoundMeasure.silenceDB
    private var processedLoudness: Double?

    private var anchorFrame = 0
    private var pausedFrame = 0
    private var straightDelay = 0
    private var timer: DispatchSourceTimer?
    private var measuring: CancelFlag?
    private let measureQueue = DispatchQueue(label: "app.directorschair.voice-preview.measure", qos: .userInitiated)

    public init(output: Output = .speakers) {
        self.output = output
        let format = VoiceAudio.format(sampleRate: rate)
        if output == .silent {
            try? engine.enableManualRenderingMode(.offline, format: format, maximumFrameCount: 4_096)
        }
        for node in [straightPlayer, effectsPlayer, straightGain, straightOut, effectsOut] as [AVAudioNode] {
            engine.attach(node)
        }
        engine.connect(straightPlayer, to: straightGain, format: format)
        engine.connect(straightGain, to: straightOut, format: format)
        engine.connect(straightOut, to: engine.mainMixerNode, format: format)
        engine.connect(effectsOut, to: engine.mainMixerNode, format: format)
    }

    deinit {
        measuring?.set()
        timer?.cancel()
        straightPlayer.stop()
        effectsPlayer.stop()
        engine.stop()
    }

    // MARK: Loading

    public func load(take url: URL) throws {
        let file = try VoiceAudio.read(url)
        let working = try VoiceAudio.resample([VoiceAudio.mono(file.channels)], from: file.sampleRate, to: rate)[0]
        try load(samples: working)
    }

    /// Loads one channel of sound at 48 kHz.
    func load(samples: [Float]) throws {
        guard !samples.isEmpty, let buffer = VoiceAudio.buffer([samples], sampleRate: rate) else {
            throw VoiceRenderError.empty("There is no sound in the take.")
        }
        stopPlayers()
        take = samples
        takeBuffer = buffer
        sourceLoudness = SoundMeasure.loudness(samples, sampleRate: rate)
        sourcePeakDB = SoundMeasure.decibels(Double(SoundMeasure.samplePeak([samples])))
        processedLoudness = nil
        gains = firstGuess()
        rebuilds = 0
        buildChain()
        pausedFrame = 0
        var next = state
        next.isLoaded = true
        next.isPlaying = false
        next.positionSeconds = 0
        next.durationSeconds = Double(samples.count) / rate
        next.gains = nil
        state = next
        measure()
    }

    public func unload() {
        measuring?.set()
        measuring = nil
        stopPlayers()
        engine.stop()
        chain?.remove(from: engine)
        chain = nil
        take = []
        takeBuffer = nil
        pausedFrame = 0
        var next = state
        next.isLoaded = false
        next.isPlaying = false
        next.isMeasuring = false
        next.positionSeconds = 0
        next.durationSeconds = 0
        next.gains = nil
        state = next
    }

    // MARK: The sound

    public func apply(_ new: VoiceSound) {
        let normal = new.normalised
        guard normal != sound else { return }
        sound = normal
        guard state.isLoaded else { return }
        if chain?.structure != VoiceChain.structure(for: sound, layout: .live) {
            rebuild()
        } else {
            chain?.apply(sound, gains: gains)
            applyVolumes()
        }
        measure()
    }

    private func firstGuess() -> VoiceGains {
        let s = sound
        guard !s.untouched else { return VoiceGains() }
        guard s.level.auto, let sourceLoudness else { return VoiceGains(levelDB: s.level.trimDB) }
        return VoiceGains(levelDB: VoiceSound.workingLoudness - sourceLoudness,
                          makeUpDB: s.targetLoudness + s.level.trimDB - VoiceSound.workingLoudness)
    }

    /// Runs the take through the file renderer to learn the two gains that
    /// depend on it, then sets them.
    private func measure() {
        measuring?.set()
        measuring = nil
        guard state.isLoaded else { return }
        if sound.untouched {
            adopt(gains: VoiceGains(), loudness: sourceLoudness)
            return
        }
        let flag = CancelFlag()
        measuring = flag
        let (samples, sound, rate) = (take, self.sound, self.rate)
        let work: () -> ProcessedVoice? = {
            try? VoiceRenderer.process(samples, sampleRate: rate, sound: sound,
                                       options: VoiceRenderOptions(sampleRate: rate),
                                       isCancelled: { flag.isSet })
        }
        switch output {
        case .silent:
            let result = work()
            adopt(gains: result?.gains ?? gains, loudness: result?.loudness)
        case .speakers:
            state.isMeasuring = true
            measureQueue.async { [weak self] in
                let result = work()
                DispatchQueue.main.async {
                    guard let self, !flag.isSet else { return }
                    self.adopt(gains: result?.gains ?? self.gains, loudness: result?.loudness)
                }
            }
        }
    }

    private func adopt(gains new: VoiceGains, loudness: Double?) {
        gains = new
        processedLoudness = loudness
        chain?.apply(sound, gains: gains)
        applyVolumes()
        var next = state
        next.gains = new
        next.isMeasuring = false
        state = next
    }

    // MARK: The row of effects

    private func buildChain() {
        chain?.remove(from: engine)
        chain = nil
        var problem: String?
        var built: VoiceChain?
        do {
            built = try VoiceChain(sound: sound, layout: .live)
        } catch {
            // An effect this Mac lacks: say so, and play the take straight.
            problem = error.localizedDescription
            built = try? VoiceChain(sound: .asRecorded, layout: .live)
        }
        if let built {
            built.connect(in: engine, from: effectsPlayer, to: effectsOut, sound: sound, gains: gains)
            chain = built
        }
        applyVolumes()
        if state.problem != problem { state.problem = problem }
    }

    private func rebuild() {
        let wasPlaying = state.isPlaying
        let frame = currentFrame()
        stopPlayers()
        buildChain()
        rebuilds += 1
        pausedFrame = frame
        if wasPlaying { start(from: frame) }
    }

    private func applyVolumes() {
        let effects = state.side == .withEffects
        effectsOut.outputVolume = effects ? VoiceChain.ceilingGain(for: sound) : 0
        straightOut.outputVolume = effects ? 0 : 1
        straightGain.globalGain = Float(straightMatchDB)
    }

    /// The gain that brings "as recorded" to the loudness of the processed
    /// sound, held back so the take's own peaks stay under the ceiling.
    private var straightMatchDB: Double {
        guard state.matchesLoudness, !sound.untouched,
              let processedLoudness, let sourceLoudness else { return 0 }
        let wanted = processedLoudness - sourceLoudness
        let room = sound.ceilingDB - sourcePeakDB
        return max(-96, min(24, min(wanted, room)))
    }

    // MARK: Playing

    public func play() {
        guard state.isLoaded, !state.isPlaying else { return }
        do {
            if !engine.isRunning { try engine.start() }
        } catch {
            state.problem = "The sound could not be played: \(error.localizedDescription)"
            return
        }
        start(from: pausedFrame >= take.count ? 0 : pausedFrame)
    }

    public func pause() {
        guard state.isPlaying else { return }
        pausedFrame = currentFrame()
        stopPlayers()
        if output == .speakers { engine.pause() }
        var next = state
        next.isPlaying = false
        next.positionSeconds = Double(pausedFrame) / rate
        state = next
    }

    public func seek(to seconds: Double) {
        guard state.isLoaded else { return }
        let frame = max(0, min(take.count, Int((seconds * rate).rounded())))
        if state.isPlaying {
            stopPlayers()
            start(from: frame >= take.count ? 0 : frame)
        } else {
            pausedFrame = frame
        }
        state.positionSeconds = Double(frame >= take.count && state.isPlaying ? 0 : frame) / rate
    }

    public func setLooping(_ looping: Bool) {
        guard looping != state.isLooping else { return }
        let frame = currentFrame()
        state.isLooping = looping
        if state.isPlaying {
            stopPlayers()
            start(from: frame >= take.count ? 0 : frame)
        }
    }

    public func setSide(_ side: VoicePreviewSide) {
        guard side != state.side else { return }
        let frame = currentFrame()
        state.side = side
        applyVolumes()
        // At another speed the two players are at different places in the
        // take; bring both to the place just reached.
        if state.isPlaying, sound.character.speed != 1 {
            stopPlayers()
            start(from: frame >= take.count ? 0 : frame)
        }
    }

    public func setMatchesLoudness(_ matches: Bool) {
        guard matches != state.matchesLoudness else { return }
        state.matchesLoudness = matches
        applyVolumes()
    }

    private func start(from frame: Int) {
        guard takeBuffer != nil, let chain else { return }
        anchorFrame = frame
        // The straight player starts late by the effects' own delay, so
        // both sides say the same word at the same moment.
        straightDelay = sound.character.speed == 1 ? chain.latencyFrames : 0
        schedule(straightPlayer, from: frame, delay: straightDelay)
        schedule(effectsPlayer, from: frame, delay: 0)
        switch output {
        case .silent:
            straightPlayer.play()
            effectsPlayer.play()
        case .speakers:
            let when = AVAudioTime(hostTime: mach_absolute_time() + AVAudioTime.hostTime(forSeconds: 0.03))
            straightPlayer.play(at: when)
            effectsPlayer.play(at: when)
            startTimer()
        }
        var next = state
        next.isPlaying = true
        next.positionSeconds = Double(frame) / rate
        state = next
    }

    private func schedule(_ player: AVAudioPlayerNode, from frame: Int, delay: Int) {
        guard let whole = takeBuffer else { return }
        let when: AVAudioTime? = delay > 0 ? AVAudioTime(sampleTime: AVAudioFramePosition(delay), atRate: rate) : nil
        if frame > 0, frame < take.count, let rest = VoiceAudio.buffer([Array(take[frame...])], sampleRate: rate) {
            player.scheduleBuffer(rest, at: when, options: [], completionHandler: nil)
            if state.isLooping { player.scheduleBuffer(whole, at: nil, options: .loops, completionHandler: nil) }
        } else {
            player.scheduleBuffer(whole, at: when, options: state.isLooping ? .loops : [], completionHandler: nil)
        }
    }

    private func stopPlayers() {
        timer?.cancel()
        timer = nil
        straightPlayer.stop()
        effectsPlayer.stop()
    }

    /// The place in the take that is being heard now. Time is read from the
    /// straight player, which runs at the pace of listening; the effects
    /// player cannot be used, because pitch and speed draw sound from it
    /// ahead of what is heard (by 0.07 s of take, measured).
    private func currentFrame() -> Int {
        guard state.isPlaying, !take.isEmpty else { return pausedFrame }
        guard let nodeTime = straightPlayer.lastRenderTime, nodeTime.isSampleTimeValid,
              let time = straightPlayer.playerTime(forNodeTime: nodeTime) else { return anchorFrame }
        let listened = Int(time.sampleTime)
        let frame: Int
        if state.side == .withEffects {
            let heard = max(0, listened - (chain?.latencyFrames ?? 0))
            frame = anchorFrame + Int(Double(heard) * sound.character.speed)
        } else {
            frame = anchorFrame + max(0, listened - straightDelay)
        }
        return state.isLooping ? frame % take.count : min(frame, take.count)
    }

    private func tick() {
        guard state.isPlaying else { return }
        let frame = currentFrame()
        if !state.isLooping, frame >= take.count {
            // The end of the take. The players stop; echo and room ring out.
            pausedFrame = take.count
            stopPlayers()
            var next = state
            next.isPlaying = false
            next.positionSeconds = next.durationSeconds
            state = next
            return
        }
        state.positionSeconds = Double(frame) / rate
    }

    private func startTimer() {
        guard timer == nil else { return }
        let source = DispatchSource.makeTimerSource(queue: .main)
        source.schedule(deadline: .now() + 1.0 / 30, repeating: 1.0 / 30)
        source.setEventHandler { [weak self] in self?.tick() }
        source.resume()
        timer = source
    }

    // MARK: Without a device

    /// With `.silent` only: computes the next `frames` of what would be
    /// heard, one channel at 48 kHz, and moves the position on.
    public func pull(frames: Int) throws -> [Float] {
        guard output == .silent else {
            throw VoiceRenderError.engine("This preview plays through the speakers; its sound cannot be pulled.")
        }
        if !engine.isRunning { try engine.start() }
        guard let block = AVAudioPCMBuffer(pcmFormat: engine.manualRenderingFormat, frameCapacity: 4_096) else {
            throw VoiceRenderError.engine("The effects could not be set up: no room for a block of sound.")
        }
        var out = [Float]()
        out.reserveCapacity(frames)
        var stalls = 0
        while out.count < frames, stalls < 200 {
            let status = try engine.renderOffline(AVAudioFrameCount(min(4_096, frames - out.count)), to: block)
            let got = Int(block.frameLength)
            if status == .success, got > 0, let data = block.floatChannelData {
                out.append(contentsOf: UnsafeBufferPointer(start: data[0], count: got))
            } else {
                stalls += 1
            }
        }
        tick()
        return out
    }
}

// MARK: - A stand-in for tests

/// A preview with no sound and no clock of its own: a test loads a take of
/// a scripted length, moves time on by hand, and reads the state a screen
/// would show.
public final class ScriptedVoicePreview: VoicePreviewing {

    public private(set) var state = VoicePreviewState() {
        didSet { if state != oldValue { onChange?(state) } }
    }
    public var onChange: ((VoicePreviewState) -> Void)?
    public var compressionDB: Float = 0

    /// How long each take claims to be; nil makes loading fail.
    public var lengthOfTake: (URL) -> Double? = { _ in 3 }
    /// The gains "measured" for every sound applied.
    public var scriptedGains = VoiceGains(levelDB: 2, makeUpDB: 8)
    /// The last sound applied.
    public private(set) var sound = VoiceSound()
    /// Every call, in order, in a few words.
    public private(set) var log: [String] = []

    public init() {}

    public func load(take: URL) throws {
        guard let seconds = lengthOfTake(take), seconds > 0 else {
            log.append("load failed")
            throw VoiceRenderError.unreadable("“\(take.lastPathComponent)” could not be read as sound.")
        }
        log.append("load \(take.lastPathComponent)")
        var next = state
        next.isLoaded = true
        next.isPlaying = false
        next.positionSeconds = 0
        next.durationSeconds = seconds
        next.gains = sound.untouched ? VoiceGains() : scriptedGains
        state = next
    }

    public func unload() {
        log.append("unload")
        var next = state
        next.isLoaded = false
        next.isPlaying = false
        next.positionSeconds = 0
        next.durationSeconds = 0
        next.gains = nil
        state = next
    }

    public func apply(_ new: VoiceSound) {
        sound = new.normalised
        log.append("apply \(new.name)")
        if state.isLoaded { state.gains = sound.untouched ? VoiceGains() : scriptedGains }
    }

    public func play() {
        guard state.isLoaded, !state.isPlaying else { return }
        log.append("play")
        var next = state
        if next.positionSeconds >= next.durationSeconds { next.positionSeconds = 0 }
        next.isPlaying = true
        state = next
    }

    public func pause() {
        guard state.isPlaying else { return }
        log.append("pause")
        state.isPlaying = false
    }

    public func seek(to seconds: Double) {
        guard state.isLoaded else { return }
        log.append("seek \(seconds)")
        state.positionSeconds = max(0, min(state.durationSeconds, seconds))
    }

    public func setLooping(_ looping: Bool) {
        log.append("looping \(looping)")
        state.isLooping = looping
    }

    public func setSide(_ side: VoicePreviewSide) {
        log.append("side \(side.rawValue)")
        state.side = side
    }

    public func setMatchesLoudness(_ matches: Bool) {
        log.append("matches loudness \(matches)")
        state.matchesLoudness = matches
    }

    /// Lets `seconds` of listening go by. The place in the take moves at the
    /// sound's speed on the effects side, wraps when looping and stops at
    /// the end when not.
    public func advance(by seconds: Double) {
        guard state.isPlaying, state.durationSeconds > 0 else { return }
        let speed = state.side == .withEffects ? sound.character.speed : 1
        var next = state
        let place = next.positionSeconds + seconds * speed
        if next.isLooping {
            next.positionSeconds = place.truncatingRemainder(dividingBy: next.durationSeconds)
        } else if place >= next.durationSeconds {
            next.positionSeconds = next.durationSeconds
            next.isPlaying = false
        } else {
            next.positionSeconds = place
        }
        state = next
    }
}
