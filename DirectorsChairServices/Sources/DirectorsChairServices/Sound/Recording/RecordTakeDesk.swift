// DirectorsChairServices/Sound/Recording/RecordTakeDesk.swift
//
// DC-0199: everything the "Record a take" screen does, with no screen.
//
// The desk holds the microphone (through `TakeRecording`), the takes of
// this sitting, the player that lets a take be heard with and without its
// sound (`VoicePreviewing`), and the sound itself (`VoiceSound`). It
// publishes two plain values for a screen to draw, `state` and `live`, and
// answers the screen's buttons through `actions`.
//
// What it promises:
//   • The microphone is opened only after permission was given, and only
//     the one chosen here; the Mac's own choice of input is not changed.
//   • Every recording is a new file in a scratch folder. Nothing in the
//     project changes until "Use This Take"; closing removes the scratch.
//   • The take is kept as it was recorded. The sound is put on a copy.
//
// Everything is called on the main thread. The pieces it is built from can
// all be stood in for, so the tests run it with no microphone and no sound.

import AVFAudio
import Combine
import DirectorsChairCore
import Foundation

// MARK: - What the app tells the desk

public struct RecordTakeOpening {
    public var line: SoundDesk.Line
    public var projectTitle: String
    public var scene: RecordTakeState.SceneCard
    public var person: RecordTakeState.Person
    public var before: RecordTakeState.Neighbour?
    public var after: RecordTakeState.Neighbour?
    /// The sound of the line before this one, to be heard before recording.
    public var takeBefore: URL?
    /// The sound of the line after this one: with the one before, what
    /// "In the scene" plays around the take.
    public var takeAfter: URL?
    /// The take the line plays now; nil when it has none.
    public var guide: URL?
    /// Who made it, in a few words: "Gemini 3.8 Flash TTS". "" when not recorded.
    public var guideMaker: String
    /// The take as it was before any sound was put on it, when the line has
    /// a take: what "the sound" of this line goes on.
    public var original: URL?
    /// The sound the line's take has on it now; nil when none.
    public var soundInUse: VoiceSound?
    /// Opened to shape the take the line has, not to record: the
    /// microphone stays closed until record is pressed.
    public var startsShaping: Bool
    /// What kind of take the line plays now, in a word or two in capitals
    /// ("VOICED", "RECORDED", "VOICE CHANGED", "YOUR FILE"). "" when not known.
    public var guideBadge = ""
    /// Recordings kept with the line on another day without being used in
    /// the film (DC-0202), oldest first. They are listed as takes again.
    public var spares: [Spare] = []

    /// A recording kept with the line, never yet in the film.
    public struct Spare: Equatable, Sendable {
        /// Its id among the line's takes ("take-7").
        public var id: String
        public var file: URL
        public var microphone: String
        public var made: Date?
        public init(id: String, file: URL, microphone: String = "", made: Date? = nil) {
            self.id = id
            self.file = file
            self.microphone = microphone
            self.made = made
        }
    }

    public init(line: SoundDesk.Line, projectTitle: String = "", scene: RecordTakeState.SceneCard = .init(),
                person: RecordTakeState.Person = .init(), before: RecordTakeState.Neighbour? = nil,
                after: RecordTakeState.Neighbour? = nil, takeBefore: URL? = nil, takeAfter: URL? = nil, guide: URL? = nil,
                guideMaker: String = "", original: URL? = nil, soundInUse: VoiceSound? = nil, startsShaping: Bool = false) {
        self.line = line
        self.projectTitle = projectTitle
        self.scene = scene
        self.person = person
        self.before = before
        self.after = after
        self.takeBefore = takeBefore
        self.takeAfter = takeAfter
        self.guide = guide
        self.guideMaker = guideMaker
        self.original = original
        self.soundInUse = soundInUse
        self.startsShaping = startsShaping
    }
}

/// What "Use This Take" asks for.
public enum RecordTakeCommit: Equatable, Sendable {
    /// A recording of this sitting, with the sound to put on it.
    case recording(URL, microphone: String, sound: VoiceSound)
    /// A sound for the take the line already has.
    case sound(VoiceSound)
    /// A recording kept with the line on another day, by its id among the
    /// line's takes, with the sound to put on it.
    case kept(String, sound: VoiceSound)
}

/// What is left when the screen closes (DC-0202): the recordings that were
/// neither used nor rejected, which stay with the line, and the kept
/// recordings that were rejected, which are let go.
public struct RecordTakeLeftovers: Equatable, Sendable {
    public struct Recording: Equatable, Sendable {
        public var file: URL
        public var microphone: String
        public init(file: URL, microphone: String) {
            self.file = file
            self.microphone = microphone
        }
    }
    /// Recordings of this sitting to keep with the line, in the order they were made.
    public var keep: [Recording] = []
    /// Ids, among the line's takes, of kept recordings that were rejected.
    public var remove: [String] = []
    public init(keep: [Recording] = [], remove: [String] = []) {
        self.keep = keep
        self.remove = remove
    }
    public var isEmpty: Bool { keep.isEmpty && remove.isEmpty }
}

// MARK: - Small pieces that can be stood in for

/// "Do this in a moment": the count before a take.
public protocol RecordTakeTiming: AnyObject {
    /// Calls `work` on the main thread after `seconds`. The returned closure cancels it.
    func after(_ seconds: Double, _ work: @escaping () -> Void) -> () -> Void
}

public final class MainQueueTiming: RecordTakeTiming {
    public init() {}
    public func after(_ seconds: Double, _ work: @escaping () -> Void) -> () -> Void {
        let item = DispatchWorkItem(block: work)
        DispatchQueue.main.asyncAfter(deadline: .now() + seconds, execute: item)
        return { item.cancel() }
    }
}

/// Time a test moves by hand.
public final class ScriptedTiming: RecordTakeTiming {
    private var now: Double = 0
    private var waiting: [(id: Int, due: Double, work: () -> Void)] = []
    private var next = 0
    public init() {}

    public func after(_ seconds: Double, _ work: @escaping () -> Void) -> () -> Void {
        next += 1
        let id = next
        waiting.append((id, now + seconds, work))
        return { [weak self] in self?.waiting.removeAll { $0.id == id } }
    }

    public func advance(by seconds: Double) {
        now += seconds
        while let index = waiting.indices.filter({ waiting[$0].due <= now + 1e-9 }).min(by: { waiting[$0].due < waiting[$1].due }) {
            let work = waiting.remove(at: index).work
            work()
        }
    }
}

/// Plays one sound file to the end: the line before this one.
public protocol LinePlaying: AnyObject {
    var isPlaying: Bool { get }
    /// Plays `file`; `done` is called on the main thread when it ends by itself.
    func play(_ file: URL, done: @escaping () -> Void)
    func stop()
}

public final class FileLinePlayer: NSObject, LinePlaying, AVAudioPlayerDelegate {
    private var player: AVAudioPlayer?
    private var done: (() -> Void)?
    public override init() {}

    public var isPlaying: Bool { player?.isPlaying ?? false }

    public func play(_ file: URL, done: @escaping () -> Void) {
        stop()
        guard let made = try? AVAudioPlayer(contentsOf: file) else { done(); return }
        made.delegate = self
        self.done = done
        player = made
        if !made.play() { finish() }
    }

    public func stop() {
        player?.stop()
        player = nil
        done = nil
    }

    private func finish() {
        let done = self.done
        player = nil
        self.done = nil
        done?()
    }

    public func audioPlayerDidFinishPlaying(_ player: AVAudioPlayer, successfully flag: Bool) {
        DispatchQueue.main.async { [weak self] in self?.finish() }
    }
}

public final class ScriptedLinePlayer: LinePlaying {
    public private(set) var played: [URL] = []
    public private(set) var isPlaying = false
    private var done: (() -> Void)?
    public init() {}

    public func play(_ file: URL, done: @escaping () -> Void) {
        played.append(file)
        isPlaying = true
        self.done = done
    }

    public func stop() {
        isPlaying = false
        done = nil
    }

    /// The sound comes to its end.
    public func finish() {
        let done = self.done
        isPlaying = false
        self.done = nil
        done?()
    }
}

// MARK: - The desk

@MainActor
public final class RecordTakeDesk: ObservableObject {

    /// What the desk is built from.
    public struct Parts {
        public var devices: InputDeviceListing
        public var permission: MicrophonePermitting
        public var recorder: TakeRecording
        public var preview: VoicePreviewing
        public var player: LinePlaying
        public var timing: RecordTakeTiming
        public var defaults: UserDefaults
        /// Where this sitting's recordings go until one is used.
        public var scratch: URL
        /// Makes the picture of a take with a sound on it.
        public var shaper: @Sendable (URL, VoiceSound) throws -> RecordTakeState.Shaped
        /// Reads a sound file's length and waveform.
        public var reader: @Sendable (URL) throws -> (seconds: Double, wave: WaveformSummary, peakDB: Double)
        /// How long the sound is left alone before its picture is made again.
        public var shapeDelay: Double

        public init(devices: InputDeviceListing, permission: MicrophonePermitting, recorder: TakeRecording,
                    preview: VoicePreviewing, player: LinePlaying, timing: RecordTakeTiming,
                    defaults: UserDefaults, scratch: URL,
                    shaper: @escaping @Sendable (URL, VoiceSound) throws -> RecordTakeState.Shaped = { try RecordTakeDesk.shape($0, $1) },
                    reader: @escaping @Sendable (URL) throws -> (seconds: Double, wave: WaveformSummary, peakDB: Double) = { try RecordTakeDesk.read($0) },
                    shapeDelay: Double = 0.2) {
            self.devices = devices
            self.permission = permission
            self.recorder = recorder
            self.preview = preview
            self.player = player
            self.timing = timing
            self.defaults = defaults
            self.scratch = scratch
            self.shaper = shaper
            self.reader = reader
            self.shapeDelay = shapeDelay
        }

        /// The real microphone, the real player, the real clock.
        public static func real() -> Parts {
            let devices = SystemInputDevices()
            let permission = SystemMicrophonePermission()
            return Parts(devices: devices, permission: permission,
                         recorder: EngineTakeRecorder(permission: permission, devices: devices),
                         preview: VoicePreviewEngine(), player: FileLinePlayer(), timing: MainQueueTiming(),
                         defaults: .standard,
                         scratch: FileManager.default.temporaryDirectory
                            .appendingPathComponent("dc-record-\(UUID().uuidString)", isDirectory: true))
        }
    }

    enum Phase: Equatable {
        case idle
        case hearingBefore
        case counting(Int)
        case recording
    }

    struct Sitting: Equatable {
        var id: String
        var number: Int
        var file: URL
        var seconds: Double
        var wave: WaveformSummary
        var clipped: Bool
        var peakDB: Double
        var ended: String?
        var microphone: String
        /// The take the line already had, not a recording of this sitting.
        var isOriginal: Bool
        var verdict: RecordTakeState.Take.Verdict = .undecided
        /// For a recording kept with the line on another day: its id among the line's takes.
        var kept: String?
        var made: Date?
    }

    /// Where the screen's choices are remembered, in the app's settings.
    public enum Key {
        public static let microphone = "recordTake.microphone"
        public static let input = "recordTake.input"
        public static let countsIn = "recordTake.countsIn"
        public static let hearsLineBefore = "recordTake.hearsLineBefore"
        public static let showsGuide = "recordTake.showsGuide"
        public static let savedSounds = "recordTake.savedSounds"
        public static let wordsSize = "recordTake.wordsSize"
    }

    /// A take shorter than this is a slip of the finger, not a take.
    public static let shortestSeconds: Double = 0.3
    /// A take is stopped when it reaches this length: as long as a file
    /// used for a line may be. A recording left running does not fill the disk.
    public var longestSeconds: Double = LineFile.longestSeconds
    /// The id of the take the line already had, among this sitting's takes.
    public static let originalID = "in-use"

    @Published public private(set) var state = RecordTakeState()
    @Published public private(set) var live = RecordTakeLive()
    /// The sound on the chosen take. The screen's controls change it directly.
    @Published public var sound: VoiceSound = .cleanVoice {
        didSet { if sound != oldValue, !settingSound { soundWasSet() } }
    }

    /// Puts a take on the line; set by whoever opens the desk.
    public var commit: ((RecordTakeCommit) async throws -> LineSound.Used)?
    /// The take was put on the line. The desk closes itself after this.
    public var onUsed: ((LineSound.Used) -> Void)?
    public var onClose: (() -> Void)?
    /// Called once as the screen closes, before this sitting's files are
    /// removed, when there are recordings to keep with the line or kept
    /// ones to let go. Whoever opened the desk does the keeping.
    public var onLeftovers: ((RecordTakeLeftovers) -> Void)?
    /// "Open in the Editor": the take is used first, then this is called.
    public var onOpenInEditor: (() -> Void)?
    /// "Use for all of …'s lines…": handed the sound as it is set now.
    public var onUseForAllLines: ((VoiceSound) -> Void)? { didSet { refresh() } }
    /// Opens an address of the system's (the microphone's page in System Settings).
    public var openURL: ((URL) -> Void)?
    /// How loud the film's other lines are, worked out off the main thread
    /// after opening, so "matches the other lines" is true.
    public var loudnessOfOthers: (@Sendable () -> Double?)?

    public let opening: RecordTakeOpening
    private let parts: Parts

    private var phase: Phase = .idle
    private var access: MicrophoneAccess
    private var devices: [InputDevice] = []
    private var microphoneID: String?
    private var input = 0
    private var takes: [Sitting] = []
    private var takeID: String?
    private var guide: RecordTakeState.Guide?
    private var shaped: RecordTakeState.Shaped?
    private var isShaping = false
    private var soundName = ""
    private var saved: [VoiceSound] = []
    private var others: Double?
    private var countsIn: Bool
    private var hearsLineBefore: Bool
    private var showsGuide: Bool
    private var side: VoicePreviewSide = .withEffects
    private var problem: String?
    private var notice: String?
    private var level: RecordTakeState.Level = .waiting
    private var recent: [(peak: Double, clipped: Bool)] = []
    private var span: Double = 8
    private var loudest: Double?
    private var recordingNumber = 1
    private var recordingMicrophone = ""
    private var againWanted = false
    private var hearBeforeOnce = false
    private var committing = false
    private var closed = false
    /// The take being recorded was stopped because it reached the longest a take may be.
    private var reachedLongest = false
    /// What is heard when a take is played: the take, or the scene around it.
    private var scope: RecordTakeState.Scope = .lineAlone
    private enum SceneStage { case before, take, after }
    /// Where "In the scene" has got to; nil when the scene is not being heard.
    private var stage: SceneStage? { didSet { if stage != oldValue { takeHeard = false } } }
    /// The take has been heard playing since its turn came.
    private var takeHeard = false
    private var loaded: String?
    /// The take that was put on the line: it is not kept a second time on closing.
    private var usedID: String?
    private var wordsSize: Int
    private var settingSound = false
    private var editorWanted = false

    private var watch: InputDeviceWatch?
    private var cancelTimer: (() -> Void)?
    private var shapeTask: Task<Void, Never>?
    private var pending: [Task<Void, Never>] = []

    public init(opening: RecordTakeOpening, parts: Parts) {
        self.opening = opening
        self.parts = parts
        access = parts.permission.access
        countsIn = parts.defaults.object(forKey: Key.countsIn) as? Bool ?? true
        hearsLineBefore = parts.defaults.object(forKey: Key.hearsLineBefore) as? Bool ?? false
        showsGuide = parts.defaults.object(forKey: Key.showsGuide) as? Bool ?? true
        let sizes = RecordTakeState.wordsSizes
        wordsSize = min(sizes.upperBound, max(sizes.lowerBound, parts.defaults.integer(forKey: Key.wordsSize)))
        if let data = parts.defaults.data(forKey: Key.savedSounds),
           let kept = try? JSONDecoder().decode([VoiceSound].self, from: data) {
            saved = kept
        }
        settingSound = true
        sound = opening.soundInUse ?? .cleanVoice
        settingSound = false
        soundName = name(of: sound)
    }

    // MARK: Opening and closing

    /// Reads the microphones, opens the chosen one for the level check when
    /// that is allowed, and reads the take the line has now.
    public func open() {
        try? FileManager.default.createDirectory(at: parts.scratch, withIntermediateDirectories: true)
        wire()
        devices = parts.devices.devices()
        choose(device: parts.defaults.string(forKey: Key.microphone), input: parts.defaults.integer(forKey: Key.input))
        watch = parts.devices.watch { [weak self] list in
            Self.onMain { self?.devicesChanged(list) }
        }
        readGuide()
        readOriginal()
        readSpares()
        if let work = loudnessOfOthers {
            pending.append(Task { [weak self] in
                let found = await Task.detached(priority: .utility) { work() }.value
                guard let self, !self.closed, let found else { return }
                self.others = found
                self.settingSound = true
                self.sound = self.aimed(self.sound)
                self.settingSound = false
                self.parts.preview.apply(self.sound)
                self.reshape()
                self.refresh()
            })
        }
        if !opening.startsShaping { listen() }
        refresh()
    }

    /// Stops everything and removes this sitting's recordings. The line's
    /// take is not changed by closing. Recordings that were neither used
    /// nor rejected are handed to `onLeftovers` first, to be kept with the
    /// line, with the kept recordings that were rejected, to be let go.
    public func close() {
        guard !closed else { return }
        closed = true
        let leftovers = self.leftovers
        if !leftovers.isEmpty { onLeftovers?(leftovers) }
        cancelTimer?()
        cancelTimer = nil
        shapeTask?.cancel()
        parts.player.stop()
        parts.recorder.onEnd = nil
        parts.recorder.onReadings = nil
        parts.recorder.onLevel = nil
        parts.recorder.onListeningEnded = nil
        if parts.recorder.isRecording { parts.recorder.stop() }
        parts.recorder.stopListening()
        parts.preview.onChange = nil
        parts.preview.unload()
        watch?.cancel()
        watch = nil
        try? FileManager.default.removeItem(at: parts.scratch)
        onClose?()
    }

    /// What closing now would keep with the line, and let go.
    public var leftovers: RecordTakeLeftovers {
        RecordTakeLeftovers(
            keep: takes.filter { !$0.isOriginal && $0.kept == nil && $0.verdict != .rejected && $0.id != usedID }
                .map { .init(file: $0.file, microphone: $0.microphone) },
            remove: takes.filter { $0.verdict == .rejected && $0.id != usedID }.compactMap(\.kept))
    }

    /// Waits for work begun off the main thread (reading the guide, making
    /// the picture of the shaped take, putting a take on the line).
    public func settle() async {
        while !pending.isEmpty || shapeTask != nil {
            let waiting = pending
            pending.removeAll()
            for task in waiting { await task.value }
            if let shaping = shapeTask {
                await shaping.value
                if shapeTask == shaping { shapeTask = nil }
            }
        }
    }

    private nonisolated static func onMain(_ work: @escaping @MainActor () -> Void) {
        if Thread.isMainThread {
            MainActor.assumeIsolated { work() }
        } else {
            DispatchQueue.main.async { MainActor.assumeIsolated { work() } }
        }
    }

    private func wire() {
        parts.recorder.onReadings = { [weak self] readings in Self.onMain { self?.recorded(readings) } }
        parts.recorder.onLevel = { [weak self] readings in Self.onMain { self?.heard(readings) } }
        parts.recorder.onEnd = { [weak self] take in Self.onMain { self?.ended(take) } }
        parts.recorder.onListeningEnded = { [weak self] sentence in Self.onMain { self?.listeningEnded(sentence) } }
        parts.preview.onChange = { [weak self] _ in Self.onMain { self?.previewChanged() } }
    }

    // MARK: The microphone

    private var microphone: InputDevice? { devices.first { $0.uid == microphoneID } }

    private func choose(device uid: String?, input wanted: Int) {
        let chosen = devices.first { $0.uid == uid } ?? devices.first(where: \.isSystemDefault) ?? devices.first
        microphoneID = chosen?.uid
        input = min(max(0, wanted), max(0, (chosen?.inputChannels ?? 1) - 1))
    }

    private func devicesChanged(_ list: [InputDevice]) {
        guard !closed else { return }
        let had = microphoneID
        devices = list
        if microphone == nil {
            choose(device: parts.defaults.string(forKey: Key.microphone), input: input)
            if had != nil, microphoneID != had, phase == .idle {
                notice = microphone.map { "The microphone was unplugged. Now using \($0.name)." } ?? "The microphone was unplugged."
            }
        }
        if phase == .idle, wantsToListen { listen() }
        refresh()
    }

    /// The level check is wanted once the screen is for recording: always,
    /// except when it was opened only to shape a take and record was never pressed.
    private var wantsToListen: Bool { !opening.startsShaping || takes.contains { !$0.isOriginal } || listenedOnce }
    private var listenedOnce = false

    private func listen() {
        guard !closed, access == .allowed, phase == .idle, let uid = microphoneID else { return }
        do {
            try parts.recorder.listen(deviceUID: uid, channel: input)
            listenedOnce = true
        } catch {
            problem = error.localizedDescription
        }
    }

    /// Times in a row the microphone stopped by itself with nothing heard
    /// in between.
    private var stumbles = 0

    /// The microphone stopped under the level check: it went away, or its
    /// settings changed (a wireless headset does that as it switches to
    /// its microphone). It is opened again, on the Mac's own microphone
    /// when the chosen one has gone. One that keeps stopping is left closed
    /// and said so, rather than opened for ever.
    private func listeningEnded(_ sentence: String) {
        guard !closed else { return }
        devices = parts.devices.devices()
        if microphone == nil { choose(device: nil, input: 0) }
        stumbles += 1
        if stumbles > 3 {
            problem = sentence + " It stopped several times in a row, so it was left closed. Choose the microphone again to try once more."
        } else if phase == .idle {
            listen()
        }
        refresh()
    }

    public func allowMicrophone() {
        parts.permission.ask { [weak self] answer in
            Self.onMain {
                guard let self, !self.closed else { return }
                self.access = answer
                if answer == .allowed { self.listen() }
                self.refresh()
            }
        }
    }

    public func chooseMicrophone(_ uid: String) {
        guard phase == .idle, devices.contains(where: { $0.uid == uid }) else { return }
        stumbles = 0
        microphoneID = uid
        input = 0
        parts.defaults.set(uid, forKey: Key.microphone)
        parts.defaults.set(0, forKey: Key.input)
        recent.removeAll()
        level = .waiting
        listen()
        refresh()
    }

    public func chooseInput(_ index: Int) {
        guard phase == .idle, let device = microphone, index >= 0, index < device.inputChannels else { return }
        input = index
        parts.defaults.set(index, forKey: Key.input)
        recent.removeAll()
        level = .waiting
        listen()
        refresh()
    }

    public func setInputLevel(_ value: Double) {
        guard let uid = microphoneID else { return }
        parts.devices.setInputLevel(value, uid: uid)
        refresh()
    }

    // MARK: The cue

    public func setCountsIn(_ on: Bool) {
        countsIn = on
        parts.defaults.set(on, forKey: Key.countsIn)
        refresh()
    }

    public func setHearsLineBefore(_ on: Bool) {
        hearsLineBefore = on && opening.takeBefore != nil
        parts.defaults.set(hearsLineBefore, forKey: Key.hearsLineBefore)
        refresh()
    }

    public func setShowsGuide(_ on: Bool) {
        showsGuide = on
        parts.defaults.set(on, forKey: Key.showsGuide)
        refresh()
    }

    // MARK: Recording

    /// Starts a take, or stops the one being recorded, or calls off the count.
    public func record() {
        switch phase {
        case .recording:
            againWanted = false
            parts.recorder.stop()
        case .counting, .hearingBefore:
            callOff()
        case .idle:
            begin()
        }
    }

    /// Stops the take and starts the next at once; starts one when none is being recorded.
    public func recordAgain() {
        if phase == .recording {
            againWanted = true
            parts.recorder.stop()
        } else if phase == .idle {
            begin()
        }
    }

    /// Plays the line before this one, then records, whatever the cue is set to.
    public func hearLineThenRecord() {
        guard phase == .idle else { return }
        hearBeforeOnce = true
        begin()
    }

    private func callOff() {
        cancelTimer?()
        cancelTimer = nil
        parts.player.stop()
        phase = .idle
        refresh()
    }

    private func begin() {
        guard !closed, phase == .idle, !committing else { return }
        problem = nil
        notice = nil
        guard access == .allowed else {
            if access == .notAsked { allowMicrophone() } else { problem = access.explanation }
            refresh()
            return
        }
        guard microphoneID != nil else {
            problem = "No microphone is connected."
            refresh()
            return
        }
        // The microphone is opened now if it is not open yet (the screen was
        // opened to shape a take), so the level shows during the count and
        // the take starts on a microphone that is already running.
        if !parts.recorder.isListening {
            listen()
            if problem != nil { refresh(); return }
        }
        stopScene()
        parts.preview.pause()
        recordingNumber = recordingNumberNext
        let hear = (hearsLineBefore || hearBeforeOnce) && opening.takeBefore != nil
        hearBeforeOnce = false
        if hear, let before = opening.takeBefore {
            phase = .hearingBefore
            parts.player.play(before) { [weak self] in
                Self.onMain {
                    guard let self, self.phase == .hearingBefore else { return }
                    self.startRecording()
                }
            }
            refresh()
        } else if countsIn {
            count(3)
        } else {
            startRecording()
        }
    }

    private func count(_ number: Int) {
        phase = .counting(number)
        refresh()
        cancelTimer = parts.timing.after(1) { [weak self] in
            Self.onMain {
                guard let self, self.phase == .counting(number) else { return }
                if number > 1 { self.count(number - 1) } else { self.startRecording() }
            }
        }
    }

    private func startRecording() {
        cancelTimer = nil
        guard let uid = microphoneID else { phase = .idle; refresh(); return }
        let file = parts.scratch.appendingPathComponent("take-\(recordingNumber).wav")
        try? FileManager.default.removeItem(at: file)
        do {
            try parts.recorder.start(deviceUID: uid, channel: input, to: file)
        } catch {
            phase = .idle
            problem = error.localizedDescription
            refresh()
            return
        }
        recordingMicrophone = microphone?.name ?? ""
        phase = .recording
        loudest = nil
        var next = RecordTakeLive()
        next.levelDB = live.levelDB
        next.averageDB = live.averageDB
        next.heldDB = live.heldDB
        live = next
        refresh()
    }

    /// Readings of the take being recorded: the waveform grows and the meter moves.
    private func recorded(_ readings: [TakeReading]) {
        guard !closed, !readings.isEmpty else { return }
        var next = live
        next.wave.low.append(contentsOf: readings.map(\.low))
        next.wave.high.append(contentsOf: readings.map(\.high))
        next.seconds = parts.recorder.elapsedSeconds
        next.playheadSeconds = Double(next.wave.count) * next.wave.secondsPerSlice
        meter(readings, into: &next)
        let top = readings.map(\.peakDB).max() ?? -120
        loudest = max(loudest ?? -120, top)
        next.loudestDB = loudest
        if readings.contains(where: \.clipped) { next.clipped = true }
        live = next
        if next.seconds >= longestSeconds, phase == .recording, !reachedLongest {
            reachedLongest = true
            againWanted = false
            parts.recorder.stop()
            return
        }
        if next.seconds > span - 1 {
            span = (next.seconds * 1.3).rounded(.up)
            refresh()
        }
    }

    /// Readings while only the level is watched.
    private func heard(_ readings: [TakeReading]) {
        if !readings.isEmpty { stumbles = 0 }
        guard !closed, phase != .recording, !readings.isEmpty, !parts.preview.state.isPlaying else { return }
        var next = live
        meter(readings, into: &next)
        recent.append(contentsOf: readings.map { ($0.peakDB, $0.clipped) })
        if recent.count > 300 { recent.removeFirst(recent.count - 300) }
        next.clipped = recent.suffix(150).contains { $0.clipped }
        live = next
        let now = judge()
        if now != level {
            level = now
            refresh()
        }
    }

    private func meter(_ readings: [TakeReading], into next: inout RecordTakeLive) {
        guard let last = readings.last else { return }
        next.levelDB = readings.map(\.peakDB).max() ?? last.peakDB
        next.averageDB = last.rmsDB
        next.heldDB = last.heldPeakDB
    }

    private func judge() -> RecordTakeState.Level {
        let top = recent.map(\.peak).max() ?? -120
        if recent.contains(where: { $0.clipped }) || top > -1.5 { return .tooLoud }
        if top >= RecordTakeState.targetLowDB { return .good }
        if top > -45 { return .tooQuiet }
        return .waiting
    }

    /// A take ended, however it ended.
    private func ended(_ take: RecordedTake) {
        guard !closed else { return }
        phase = .idle
        if take.seconds < Self.shortestSeconds {
            try? FileManager.default.removeItem(at: take.file)
            if take.end == .stopped { notice = "That take was too short to keep." }
        } else {
            let sitting = Sitting(id: "take-\(recordingNumber)", number: recordingNumber, file: take.file,
                                  seconds: take.seconds, wave: take.waveform, clipped: take.clipped, peakDB: take.peakDB,
                                  ended: take.end.sentence, microphone: recordingMicrophone, isOriginal: false)
            takes.append(sitting)
            inOrder()
            choose(take: sitting.id, play: false)
        }
        if let sentence = take.end.sentence { problem = sentence }
        if reachedLongest {
            reachedLongest = false
            problem = "A take can be at most \(LineFile.length(longestSeconds)) long, so this one ended there. What was recorded is kept."
        }
        var next = RecordTakeLive()
        next.levelDB = live.levelDB
        next.averageDB = live.averageDB
        next.heldDB = live.heldDB
        live = next
        span = max(8, ((takes.map(\.seconds).max() ?? 0) + 1).rounded(.up), ((guide?.seconds ?? 0) + 1).rounded(.up))
        if !parts.recorder.isListening {
            devices = parts.devices.devices()
            if microphone == nil { choose(device: nil, input: 0) }
            listen()
        }
        refresh()
        if againWanted {
            againWanted = false
            begin()
        }
    }

    // MARK: Takes and listening

    public func chooseTake(_ id: String) {
        guard phase == .idle, takes.first(where: { $0.id == id })?.verdict != .rejected else { return }
        choose(take: id, play: true)
        refresh()
    }

    // MARK: Approving and rejecting (DC-0202)

    /// Approves a take, or takes the mark off when it is the approved one.
    /// One take at most is approved: another that was goes back to
    /// undecided, and no take is rejected by this. The take the film plays
    /// now is not approved: it is already in the film.
    public func approveTake(_ id: String) {
        guard phase == .idle, !committing, let index = takes.firstIndex(where: { $0.id == id }),
              !takes[index].isOriginal else { return }
        let was = takes[index].verdict
        for other in takes.indices where takes[other].verdict == .approved { takes[other].verdict = .undecided }
        takes[index].verdict = was == .approved ? .undecided : .approved
        problem = nil
        refresh()
    }

    /// Rejects a take. It stays in the list, struck out, until the screen
    /// closes, and can be put back until then. When it was the one being
    /// listened to, the nearest take that is not rejected takes its place.
    public func rejectTake(_ id: String) {
        guard phase == .idle, !committing, let index = takes.firstIndex(where: { $0.id == id }),
              !takes[index].isOriginal, takes[index].verdict != .rejected else { return }
        takes[index].verdict = .rejected
        if takeID == id {
            let below = takes[(index + 1)...].first { $0.verdict != .rejected }
            let above = takes[..<index].last { $0.verdict != .rejected }
            if let next = below ?? above {
                choose(take: next.id, play: false)
            } else {
                stopScene()
                parts.preview.pause()
                parts.preview.unload()
                loaded = nil
                takeID = nil
                shaped = nil
            }
        }
        refresh()
    }

    /// A rejected take is undecided again.
    public func putBackTake(_ id: String) {
        guard !committing, let index = takes.firstIndex(where: { $0.id == id }), takes[index].verdict == .rejected else { return }
        takes[index].verdict = .undecided
        if takeID == nil, phase == .idle { choose(take: id, play: false) }
        refresh()
    }

    public func approveChosen() {
        if let id = takeID { approveTake(id) }
    }

    public func rejectChosen() {
        if let id = takeID { rejectTake(id) }
    }

    /// The take above (-1) or below (+1) the one being listened to, passing
    /// over rejected ones. It is drawn large and not played.
    public func chooseNeighbour(_ step: Int) {
        guard phase == .idle, step != 0 else { return }
        let open = takes.filter { $0.verdict != .rejected }
        guard !open.isEmpty else { return }
        guard let now = open.firstIndex(where: { $0.id == takeID }) else {
            choose(take: (step > 0 ? open.first : open.last)?.id ?? open[0].id, play: false)
            refresh()
            return
        }
        let wanted = min(open.count - 1, max(0, now + (step > 0 ? 1 : -1)))
        guard wanted != now else { return }
        choose(take: open[wanted].id, play: false)
        refresh()
    }

    // MARK: The size of the words

    /// Larger or smaller words for the line to say. Remembered.
    public func resizeWords(_ step: Int) {
        let sizes = RecordTakeState.wordsSizes
        let wanted = min(sizes.upperBound, max(sizes.lowerBound, wordsSize + (step > 0 ? 1 : step < 0 ? -1 : 0)))
        guard wanted != wordsSize else { return }
        wordsSize = wanted
        parts.defaults.set(wanted, forKey: Key.wordsSize)
        refresh()
    }

    private func choose(take id: String, play: Bool) {
        guard let take = takes.first(where: { $0.id == id }) else { return }
        stopScene()
        takeID = id
        shaped = nil
        if loaded != id {
            do {
                try parts.preview.load(take: take.file)
                loaded = id
                parts.preview.apply(sound)
                parts.preview.setSide(side)
            } catch {
                loaded = nil
                problem = "That take could not be opened to listen to: \(error.localizedDescription)"
            }
        } else {
            parts.preview.seek(to: 0)
        }
        reshape()
        if play, loaded == id {
            parts.preview.seek(to: 0)
            parts.preview.play()
        }
    }

    /// Plays the chosen take, or pauses it. From its end it starts again.
    public func play() {
        guard phase == .idle, takeID != nil, loaded == takeID else { return }
        let preview = parts.preview
        if stage == .before || stage == .after {
            // A line around the take is playing: the same button stops it.
            stopScene()
            refresh()
            return
        }
        if preview.state.isPlaying {
            stage = nil
            preview.pause()
            return
        }
        let length = preview.state.durationSeconds
        let atEnd = length > 0 && preview.state.positionSeconds >= length - 0.02
        if atEnd { preview.seek(to: 0) }
        guard scope == .inTheScene else {
            preview.play()
            return
        }
        if preview.state.positionSeconds < 0.02, let before = opening.takeBefore {
            // From the top, in the scene: the line before is heard first.
            stage = .before
            parts.player.play(before) { [weak self] in Self.onMain { self?.lineBeforeEnded() } }
            refresh()
        } else {
            stage = .take
            preview.play()
        }
    }

    public func toStart() {
        guard phase == .idle else { return }
        stopScene()
        parts.preview.seek(to: 0)
        previewChanged()
        refresh()
    }

    public func seek(_ seconds: Double) {
        guard phase == .idle, loaded != nil else { return }
        if stage == .before || stage == .after { stopScene() }
        parts.preview.seek(to: max(0, min(seconds, parts.preview.state.durationSeconds)))
        previewChanged()
        refresh()
    }

    // MARK: In the scene

    /// The take heard by itself, or with the line before it and the line
    /// after it, each as the film plays it now. The scene's music and
    /// ambience are not part of it.
    public func setScope(_ wanted: RecordTakeState.Scope) {
        guard wanted != scope, wanted == .lineAlone || canPlayInScene else { return }
        stopScene()
        if parts.preview.state.isPlaying { parts.preview.pause() }
        scope = wanted
        refresh()
    }

    private var canPlayInScene: Bool { opening.takeBefore != nil || opening.takeAfter != nil }

    /// Stops a line around the take, and forgets where in the scene it was.
    private func stopScene() {
        if stage == .before || stage == .after { parts.player.stop() }
        stage = nil
    }

    private func lineBeforeEnded() {
        guard !closed, stage == .before, phase == .idle else { return }
        parts.preview.seek(to: 0)
        stage = .take
        parts.preview.play()
        refresh()
    }

    /// The take came to its end by itself while the scene was being heard.
    private func takeEndedInScene() {
        guard let after = opening.takeAfter else {
            stage = nil
            return
        }
        stage = .after
        parts.player.play(after) { [weak self] in Self.onMain { self?.lineAfterEnded() } }
    }

    private func lineAfterEnded() {
        guard !closed, stage == .after else { return }
        stage = nil
        refresh()
    }

    public func setSide(_ wanted: VoicePreviewSide) {
        side = wanted
        parts.preview.setSide(wanted)
        refresh()
    }

    private func previewChanged() {
        guard !closed, phase != .recording else { return }
        let preview = parts.preview.state
        var next = live
        next.seconds = preview.positionSeconds
        next.playheadSeconds = loaded == nil ? nil : preview.positionSeconds
        next.holdingDownDB = Double(parts.preview.compressionDB)
        if preview.isPlaying, let wave = side == .withEffects ? (shaped?.wave ?? chosen?.wave) : chosen?.wave, wave.count > 0 {
            // While a take plays, the meter shows the take, read from its picture.
            let index = min(wave.count - 1, max(0, Int(preview.positionSeconds / wave.secondsPerSlice)))
            let now = SoundMeasure.decibels(Double(wave.peak(at: index)))
            next.levelDB = max(now, -120)
            next.averageDB = max(now - 9, -120)
            next.heldDB = side == .withEffects ? (shaped?.peakDB ?? chosen?.peakDB ?? -120) : (chosen?.peakDB ?? -120)
            next.clipped = false
        }
        live = next
        if stage == .take {
            if preview.isPlaying {
                takeHeard = true
            } else if takeHeard {
                // It stopped by itself (a pause clears the stage first): at
                // its end the line after follows.
                if preview.durationSeconds > 0, preview.positionSeconds >= preview.durationSeconds - 0.05 {
                    takeEndedInScene()
                } else {
                    stage = nil
                }
                refresh()
            }
        }
        if (preview.isPlaying || stage != nil) != state.isPlaying || preview.problem != nil {
            if let said = preview.problem { problem = said }
            refresh()
        }
    }

    private var chosen: Sitting? { takes.first { $0.id == takeID } }
    private var approved: Sitting? { takes.first { $0.verdict == .approved } }
    /// The take "Use This Take" puts on the line.
    private var toUse: Sitting? { approved ?? chosen }

    // MARK: The sound

    /// A one-click sound, or one the owner saved, by name.
    public func chooseSound(_ name: String) {
        guard let found = (VoiceSound.oneClick + saved).first(where: { $0.name.caseInsensitiveCompare(name) == .orderedSame }) else { return }
        settingSound = true
        sound = aimed(found)
        settingSound = false
        soundName = found.name
        side = .withEffects
        parts.preview.setSide(side)
        parts.preview.apply(sound)
        reshape()
        refresh()
    }

    /// Keeps the sound as it is set now under a name.
    public func saveSound(_ name: String) {
        let wanted = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !wanted.isEmpty else { return }
        if VoiceSound.all.contains(where: { $0.name.caseInsensitiveCompare(wanted) == .orderedSame }) {
            problem = "“\(wanted)” is the name of a sound that comes with the app. Give yours another name."
            refresh()
            return
        }
        var kept = sound
        kept.name = wanted
        saved.removeAll { $0.name.caseInsensitiveCompare(wanted) == .orderedSame }
        saved.append(kept)
        if let data = try? JSONEncoder().encode(saved) { parts.defaults.set(data, forKey: Key.savedSounds) }
        settingSound = true
        sound = kept
        settingSound = false
        soundName = wanted
        notice = "Saved as “\(wanted)”. It is offered beside the others from now on."
        refresh()
    }

    /// The screen's controls changed the sound.
    private func soundWasSet() {
        soundName = name(of: sound)
        if soundName.isEmpty, sound.name != "Custom" {
            settingSound = true
            sound.name = "Custom"
            settingSound = false
        }
        parts.preview.apply(sound)
        reshape()
        refresh()
    }

    /// The name of the sound these settings are, "" when they are the owner's own.
    private func name(of sound: VoiceSound) -> String {
        (VoiceSound.oneClick + saved).first { same($0, sound) }?.name ?? ""
    }

    private func same(_ first: VoiceSound, _ second: VoiceSound) -> Bool {
        var a = first, b = second
        a.name = ""
        b.name = ""
        a.targetLoudness = 0
        b.targetLoudness = 0
        return a == b
    }

    /// The sound with its loudness aimed at the film's other lines, when
    /// its level is automatic and their loudness is known.
    private func aimed(_ sound: VoiceSound) -> VoiceSound {
        guard sound.level.auto, let others else { return sound }
        var next = sound
        next.targetLoudness = min(-10, max(-30, (others * 10).rounded() / 10))
        return next
    }

    private func reshape() {
        shapeTask?.cancel()
        shapeTask = nil
        guard let take = chosen, !sound.untouched else {
            shaped = nil
            isShaping = false
            return
        }
        isShaping = true
        let file = take.file, wanted = sound, id = take.id
        let shaper = parts.shaper, delay = parts.shapeDelay
        shapeTask = Task { [weak self] in
            if delay > 0 { try? await Task.sleep(nanoseconds: UInt64(delay * 1_000_000_000)) }
            guard !Task.isCancelled else { return }
            let made = await Task.detached(priority: .userInitiated) { try? shaper(file, wanted) }.value
            guard let self, !Task.isCancelled, !self.closed, self.takeID == id, self.sound == wanted else { return }
            self.shaped = made
            self.isShaping = false
            self.refresh()
        }
    }

    /// Hands the sound being heard to whoever puts it on the character's
    /// other lines. As recorded is handed over as it is: it takes a sound off.
    public func useForAllLines() {
        stopScene()
        parts.preview.pause()
        onUseForAllLines?(side == .asRecorded ? VoiceSound.asRecorded : sound)
    }

    /// Words from outside the screen, shown where the screen's own are:
    /// how putting a sound on a character's other lines is going.
    public func say(notice: String?, problem: String? = nil) {
        guard !closed else { return }
        self.notice = notice
        if let problem { self.problem = problem }
        refresh()
    }

    // MARK: Using the take

    /// Puts a take on the line: the approved one, or, when none is
    /// approved, the one being listened to. With the sound when "with
    /// effects" is what is being heard, as it was recorded otherwise.
    public func useThisTake() {
        use(thenEdit: false)
    }

    public func openInEditor() {
        use(thenEdit: true)
    }

    private func use(thenEdit: Bool) {
        guard let take = toUse, phase == .idle, !committing else { return }
        stopScene()
        parts.preview.pause()
        let wanted = side == .asRecorded ? VoiceSound.asRecorded : sound
        if take.isOriginal, wanted.untouched, opening.soundInUse == nil {
            problem = "The line already plays this take as it is. Choose a sound for it, or record a take."
            refresh()
            return
        }
        guard let commit else {
            problem = "This take cannot be put on the line from here."
            refresh()
            return
        }
        let what: RecordTakeCommit = take.isOriginal ? .sound(wanted)
            : take.kept.map { .kept($0, sound: wanted) } ?? .recording(take.file, microphone: take.microphone, sound: wanted)
        let id = take.id
        committing = true
        problem = nil
        notice = "Putting the take on the line…"
        editorWanted = thenEdit
        refresh()
        pending.append(Task { [weak self] in
            do {
                let used = try await commit(what)
                guard let self else { return }
                self.committing = false
                self.usedID = id
                self.onUsed?(used)
                let edit = self.editorWanted
                self.close()
                if edit { self.onOpenInEditor?() }
            } catch {
                guard let self else { return }
                self.committing = false
                self.notice = nil
                self.problem = (error as? LocalizedError)?.errorDescription ?? error.localizedDescription
                self.refresh()
            }
        })
    }

    public func dismissProblem() {
        problem = nil
        notice = nil
        refresh()
    }

    // MARK: Reading what is there

    private func readGuide() {
        guard let file = opening.guide else { return }
        let reader = parts.reader
        // Who made it is said in the list of takes, beside "In the film now".
        let label = "The take in the film"
        pending.append(Task { [weak self] in
            let read = await Task.detached(priority: .utility) { try? reader(file) }.value
            guard let self, !self.closed, let read else { return }
            self.guide = RecordTakeState.Guide(label: label, seconds: read.seconds, wave: read.wave)
            self.span = max(self.span, (read.seconds + 1).rounded(.up))
            self.refresh()
        })
    }

    /// The take the line has, as it was before any sound: it can be shaped
    /// here without recording anything.
    private func readOriginal() {
        guard let file = opening.original else { return }
        let reader = parts.reader
        pending.append(Task { [weak self] in
            let read = await Task.detached(priority: .utility) { try? reader(file) }.value
            guard let self, !self.closed, let read else { return }
            let sitting = Sitting(id: Self.originalID, number: 0, file: file, seconds: read.seconds, wave: read.wave,
                                  clipped: false, peakDB: read.peakDB, ended: nil, microphone: "", isOriginal: true)
            self.takes.insert(sitting, at: 0)
            self.inOrder()
            self.span = max(self.span, (read.seconds + 1).rounded(.up))
            if self.opening.startsShaping, self.takeID == nil, self.phase == .idle {
                self.choose(take: sitting.id, play: false)
            }
            self.refresh()
        })
    }

    /// The recordings kept with the line on another day: each is listed as
    /// a take again, numbered before this sitting's.
    private func readSpares() {
        let reader = parts.reader
        for (index, spare) in opening.spares.enumerated() {
            pending.append(Task { [weak self] in
                let read = await Task.detached(priority: .utility) { try? reader(spare.file) }.value
                guard let self, !self.closed, let read else { return }
                let sitting = Sitting(id: "kept-\(spare.id)", number: index + 1, file: spare.file, seconds: read.seconds,
                                      wave: read.wave, clipped: false, peakDB: read.peakDB, ended: nil,
                                      microphone: spare.microphone, isOriginal: false, kept: spare.id, made: spare.made)
                self.takes.append(sitting)
                self.inOrder()
                self.span = max(self.span, (read.seconds + 1).rounded(.up))
                self.refresh()
            })
        }
    }

    /// "30 Dec": the day a recording was kept, for its line in the list.
    static func day(_ date: Date, timeZone: TimeZone = .current) -> String {
        let format = DateFormatter()
        format.locale = Locale(identifier: "en_GB")
        format.timeZone = timeZone
        format.dateFormat = "d MMM"
        return format.string(from: date)
    }

    /// The line under a take's waveform in the list.
    private func caption(of take: Sitting) -> String {
        if take.isOriginal {
            return [opening.guideMaker, "the take the film plays"].filter { !$0.isEmpty }.joined(separator: " · ")
        }
        if take.verdict == .approved { return "goes into the film" }
        var parts: [String] = []
        if take.kept != nil { parts.append(take.made.map { "kept \(Self.day($0))" } ?? "kept earlier") }
        parts.append("loudest \(RecordTakeWords.decibels(take.peakDB)) dB")
        if take.clipped { parts.append("distorted") }
        return parts.joined(separator: " · ")
    }

    /// A take by the name it has in the middle of a sentence: "take 2",
    /// "the take in the film".
    private func spoken(_ take: Sitting) -> String {
        take.isOriginal ? "the take in the film" : "take \(take.number)"
    }

    /// A file's length, waveform (a hundred slices a second) and loudest moment.
    public nonisolated static func read(_ file: URL) throws -> (seconds: Double, wave: WaveformSummary, peakDB: Double) {
        let sound = try VoiceAudio.read(file)
        let mono = VoiceAudio.mono(sound.channels)
        let wave = SoundMeasure.waveform(mono, sampleRate: sound.sampleRate, secondsPerSlice: 0.01)
        let peak = SoundMeasure.decibels(Double(SoundMeasure.samplePeak([mono])))
        return (sound.sampleRate > 0 ? Double(mono.count) / sound.sampleRate : 0, wave, peak)
    }

    /// The picture of a take with a sound on it: what the finished file would hold.
    public nonisolated static func shape(_ file: URL, _ sound: VoiceSound) throws -> RecordTakeState.Shaped {
        let take = try VoiceAudio.read(file)
        let made = try VoiceRenderer.process(VoiceAudio.mono(take.channels), sampleRate: take.sampleRate, sound: sound)
        let wave = SoundMeasure.waveform(made.samples, sampleRate: made.sampleRate, secondsPerSlice: 0.01)
        let rate = made.sampleRate > 0 ? made.sampleRate : 1
        return RecordTakeState.Shaped(seconds: Double(made.takeFrames) / rate, tailSeconds: Double(made.tailFrames) / rate,
                                      wave: wave, peakDB: SoundMeasure.decibels(Double(SoundMeasure.samplePeak([made.samples]))))
    }

    // MARK: What the screen is told

    private func refresh() {
        guard !closed else { return }
        var next = RecordTakeState()
        let line = opening.line
        let recordingNow = phase == .recording
        let busy = phase != .idle
        next.face = busy || chosen == nil ? .recording : .shaping

        let words = line.text.count > 44 ? String(line.text.prefix(44)).trimmingCharacters(in: .whitespaces) + "…" : line.text
        next.title = "\(line.character) · “\(words)”"
        next.subtitle = [opening.startsShaping && !takes.contains { !$0.isOriginal } ? "Shape the sound" : "Record a take",
                         opening.projectTitle].filter { !$0.isEmpty }.joined(separator: " · ")
        let recordings = takes.filter { !$0.isOriginal }
        switch phase {
        case .recording:
            next.status = "Recording take \(recordingNumber)"
            next.statusIsLive = true
        case .counting:
            next.status = "Take \(recordingNumber) starts after the count"
        case .hearingBefore:
            next.status = "Take \(recordingNumber) starts when the line before ends"
        case .idle:
            let heard = side == .asRecorded || sound.untouched ? "as recorded" : "with effects"
            if let approved, let take = chosen, take.id != approved.id {
                next.status = "Take \(approved.number) approved · listening to \(spoken(take))"
            } else if let approved {
                next.status = "Take \(approved.number) approved · \(heard)"
            } else if let take = chosen {
                let which = take.isOriginal ? "The take in the film"
                    : recordings.count > 1 ? "Take \(take.number) of \(recordings.count)" : "Take \(take.number)"
                next.status = "\(which) · \(heard)"
            }
        }
        next.canUseTake = toUse != nil && !busy && !committing

        next.access = access
        next.microphones = devices.map { .init(id: $0.uid, name: $0.name, detail: RecordTakeWords.detail(of: $0)) }
        next.microphoneID = microphoneID
        if let device = microphone {
            next.inputs = device.inputChannels > 1 ? (1...device.inputChannels).map { "Input \($0)" } : []
            next.inputLevel = device.hasSettableVolume ? parts.devices.inputLevel(uid: device.uid) : nil
            let rate = device.currentSampleRate > 0 ? RecordTakeWords.rate(device.currentSampleRate) + " · " : ""
            next.format = rate + "one channel · kept as it was recorded, effects are added after"
        }
        next.input = input

        next.countsIn = countsIn
        next.canHearLineBefore = opening.takeBefore != nil
        next.hearsLineBefore = hearsLineBefore && opening.takeBefore != nil
        next.showsGuide = showsGuide

        next.scene = opening.scene
        next.person = opening.person
        next.before = opening.before
        next.after = opening.after
        next.text = line.text
        next.delivery = line.emotion
        next.lengthNote = lengthNote()

        next.guide = guide
        next.takes = takes.map {
            var take = RecordTakeState.Take(id: $0.id, number: $0.number, seconds: $0.seconds, wave: $0.wave,
                                            clipped: $0.clipped, peakDB: $0.peakDB, endedBecause: $0.ended,
                                            verdict: $0.verdict, isInFilm: $0.isOriginal, caption: caption(of: $0))
            if $0.isOriginal {
                take.name = "In the film now"
                take.badge = opening.guideBadge
            }
            return take
        }
        next.takeID = takeID
        next.shaped = sound.untouched ? nil : shaped
        next.isShaping = isShaping
        if recordings.isEmpty {
            next.takesNote = takes.contains(where: \.isOriginal)
                ? "This is the take the film plays now. Record one, or shape this one."
                : "Every recording becomes a take here. Nothing in the film changes until you click **Use This Take**."
        } else {
            next.takesNote = "**Approve** the take you want: **Use This Take** puts it in the film, and the take the film had is kept. **Rejected** takes are let go when you close. The others stay with the line, for another day."
        }
        next.wordsSize = wordsSize
        next.spanSeconds = span

        next.level = level
        switch level {
        case .waiting: next.levelSentence = ""
        case .tooQuiet: next.levelSentence = "Too quiet. Come closer, or turn the level up."
        case .good: next.levelSentence = "The level is good"
        case .tooLoud: next.levelSentence = "Too loud: the loudest moments would distort. Move back a little, or turn the level down."
        }

        next.sounds = VoiceSound.oneClick.map(\.name)
        next.savedSounds = saved.map(\.name)
        next.soundName = soundName
        next.allLinesTitle = onUseForAllLines == nil || line.character.isEmpty ? "" : "Use for all of \(line.character)’s lines…"
        next.canOpenInEditor = onOpenInEditor != nil && chosen != nil
        next.side = side
        next.scope = canPlayInScene ? scope : .lineAlone
        next.canPlayInScene = canPlayInScene
        next.levelNote = sound.level.auto ? (others == nil ? "set to a level for speech" : "matches the other lines") : ""

        next.isRecording = recordingNow
        next.isPlaying = parts.preview.state.isPlaying || stage != nil
        if case .counting(let number) = phase { next.countdown = number }
        next.takeNumber = busy ? recordingNumber : (chosen.map { $0.isOriginal ? 0 : $0.number } ?? recordingNumberNext)
        switch (phase, next.face) {
        case (.recording, _):
            next.hints = ["Press **R** or the red button to stop", "Nothing in the film changes until you use a take"]
        case (.counting, _), (.hearingBefore, _):
            next.hints = ["Press **R** to call it off", "Nothing in the film changes until you use a take"]
        case (_, .shaping):
            let which = approved.map { "take \($0.number)" } ?? "it"
            next.hints = ["Turn a control while it plays to hear the change",
                          "**Use This Take** puts \(which) in the film; the earlier take is kept"]
        default:
            next.hints = access == .allowed
                ? ["Press **R** or the red button to record", "Nothing in the film changes until you use a take"]
                : ["Directors Chair needs the microphone to record a take", "Nothing in the film changes until you use a take"]
        }
        next.problem = problem
        next.notice = notice
        if next != state { state = next }
    }

    /// The number of the next recording: after every take listed, and
    /// after the kept ones still being read.
    private var recordingNumberNext: Int {
        max(takes.filter { !$0.isOriginal }.map(\.number).max() ?? 0, opening.spares.count) + 1
    }

    /// The take the film plays first, then the recordings in the order they were made.
    private func inOrder() {
        takes.sort { ($0.isOriginal ? -1 : $0.number) < ($1.isOriginal ? -1 : $1.number) }
    }

    private func lengthNote() -> String {
        let inFilm = guide?.seconds
        guard phase == .idle, let take = chosen, !take.isOriginal else {
            if let inFilm {
                return "The line has **\(RecordTakeWords.length(inFilm))** in the film. A longer or shorter take moves the lines after it, as any new take does."
            }
            return "This line has no take yet. Its length in the film will be the length of the take you use."
        }
        let length = (side == .withEffects && !sound.untouched ? shaped.map { $0.seconds + $0.tailSeconds } : nil) ?? take.seconds
        guard let inFilm else {
            return "This take is **\(RecordTakeWords.length(length))**. The line has no take yet, so this will be its length in the film."
        }
        let difference = length - inFilm
        if abs(difference) < 0.05 {
            return "This take is **\(RecordTakeWords.length(length))**, the same length as the take in the film."
        }
        let by = String(format: "%.1f s", abs(difference))
        return "This take is **\(RecordTakeWords.length(length))**, \(by) \(difference > 0 ? "longer" : "shorter") than the take in the film. The lines after it move by that much."
    }

    // MARK: The screen's buttons

    /// Every action of the screen, answered here.
    public var actions: RecordTakeActions {
        var actions = RecordTakeActions()
        actions.close = { [weak self] in self?.close() }
        actions.useThisTake = { [weak self] in self?.useThisTake() }
        actions.allowMicrophone = { [weak self] in self?.allowMicrophone() }
        actions.openMicrophoneSettings = { [weak self] in
            if let address = SystemMicrophonePermission.settingsAddress { self?.openURL?(address) }
        }
        actions.chooseMicrophone = { [weak self] in self?.chooseMicrophone($0) }
        actions.chooseInput = { [weak self] in self?.chooseInput($0) }
        actions.setInputLevel = { [weak self] in self?.setInputLevel($0) }
        actions.setCountsIn = { [weak self] in self?.setCountsIn($0) }
        actions.setHearsLineBefore = { [weak self] in self?.setHearsLineBefore($0) }
        actions.setShowsGuide = { [weak self] in self?.setShowsGuide($0) }
        actions.record = { [weak self] in self?.record() }
        actions.recordAgain = { [weak self] in self?.recordAgain() }
        actions.hearLineThenRecord = { [weak self] in self?.hearLineThenRecord() }
        actions.play = { [weak self] in self?.play() }
        actions.toStart = { [weak self] in self?.toStart() }
        actions.seek = { [weak self] in self?.seek($0) }
        actions.chooseTake = { [weak self] in self?.chooseTake($0) }
        actions.approveTake = { [weak self] in self?.approveTake($0) }
        actions.rejectTake = { [weak self] in self?.rejectTake($0) }
        actions.putBackTake = { [weak self] in self?.putBackTake($0) }
        actions.approveChosen = { [weak self] in self?.approveChosen() }
        actions.rejectChosen = { [weak self] in self?.rejectChosen() }
        actions.chooseNeighbour = { [weak self] in self?.chooseNeighbour($0) }
        actions.resizeWords = { [weak self] in self?.resizeWords($0) }
        actions.chooseSound = { [weak self] in self?.chooseSound($0) }
        actions.saveSound = { [weak self] in self?.saveSound($0) }
        actions.useForAllLines = { [weak self] in self?.useForAllLines() }
        actions.openInEditor = { [weak self] in self?.openInEditor() }
        actions.setSide = { [weak self] in self?.setSide($0) }
        actions.setScope = { [weak self] in self?.setScope($0) }
        actions.dismissProblem = { [weak self] in self?.dismissProblem() }
        return actions
    }
}
