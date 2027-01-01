// DirectorsChairServices/Sound/Recording/TakeRecorder.swift
//
// DC-0199: recording a take from a chosen microphone and channel.
//
// `EngineTakeRecorder` is the real one: an audio engine of its own, of
// which only the input side is ever touched. (An engine's input and output
// are one unit underneath; pointing an engine that also plays at an
// input-only microphone fails. So recording and listening are two engines.)
// The microphone is chosen for this engine alone; the system's default
// input is never changed. The take is written untouched; effects are
// applied afterwards, from the file.
//
// RUN FOR REAL on 31 Dec 2026, after the owner's first try closed the
// microphone by itself: opening, the sound arriving and the level, on a
// virtual input and on a display's microphone. What that showed is in
// `answer(toChange:)`. A device vanishing mid-take has still not been run
// on a real device. What sits behind the engine (writing, metering,
// slicing, pacing, the handling of a lost device) is `TakeCapture` and
// `TakeSession`, which the tests run for real through `ScriptedTakeRecorder`.
// `testARealInputStaysOpen` opens a real input when it is asked to by name.

import AVFAudio
import CoreAudio
import Foundation

public enum TakeRecorderError: Error, LocalizedError, Equatable {
    case notAllowed(MicrophoneAccess)
    case deviceMissing
    case noSuchChannel(asked: Int, has: Int)
    case alreadyRecording
    case cannotStart(String)
    case cannotWrite(String)

    public var errorDescription: String? {
        switch self {
        case .notAllowed(let access):
            return access == .notAsked
                ? "Directors Chair has not been allowed to use the microphone yet. Allow it when asked, then record again."
                : access.explanation
        case .deviceMissing:
            return "That microphone is no longer connected. Choose another."
        case .noSuchChannel(let asked, let has):
            return has == 1
                ? "That microphone has one channel, so channel \(asked + 1) cannot be recorded."
                : "That microphone has \(has) channels, so channel \(asked + 1) cannot be recorded."
        case .alreadyRecording:
            return "A take is already being recorded. Stop it first."
        case .cannotStart(let sentence), .cannotWrite(let sentence):
            return sentence
        }
    }
}

/// What a screen needs from a recorder. `EngineTakeRecorder` records for
/// real; `ScriptedTakeRecorder` stands in for it in tests.
public protocol TakeRecording: AnyObject {
    var isRecording: Bool { get }
    /// How much has been recorded so far (the length of the last take once
    /// it has ended).
    var elapsedSeconds: Double { get }
    /// Meter readings and waveform columns, a hundred a second, handed over
    /// at the pace they were recorded. Called on the main thread.
    var onReadings: (([TakeReading]) -> Void)? { get set }
    /// Called on the main thread when a take ends, however it ends.
    var onEnd: ((RecordedTake) -> Void)? { get set }

    /// The microphone is open for the level check and nothing is being recorded.
    var isListening: Bool { get }
    /// Meter readings while listening and not recording, at the same pace.
    /// Called on the main thread.
    var onLevel: (([TakeReading]) -> Void)? { get set }
    /// Called on the main thread when listening ends by itself (the
    /// microphone was unplugged or its settings changed), with a sentence.
    var onListeningEnded: ((String) -> Void)? { get set }

    /// Opens the microphone for the level check only: nothing is written.
    /// A take started from the same microphone and channel afterwards uses
    /// the microphone as it is, already open.
    func listen(deviceUID: String?, channel: Int) throws
    /// Closes the microphone, unless a take is being recorded from it.
    func stopListening()

    /// Starts recording channel `channel` (counted from 0) of the device
    /// with this identifier, or of the system's default when nil, into a
    /// new file. Never asks for permission itself and never records over an
    /// existing file.
    func start(deviceUID: String?, channel: Int, to file: URL) throws
    /// Ends the take and returns it. Nil when nothing was being recorded.
    @discardableResult func stop() -> RecordedTake?
}

/// The part every recorder shares: the checks before a take, the take in
/// progress, the hand-over of readings and the end.
final class TakeSession {

    var onReadings: (([TakeReading]) -> Void)?
    var onEnd: ((RecordedTake) -> Void)?
    private(set) var capture: TakeCapture?
    private(set) var last: RecordedTake?

    var isRecording: Bool { capture != nil }
    var elapsedSeconds: Double { capture?.elapsedSeconds ?? last?.seconds ?? 0 }

    /// The checks that need no microphone. Returns the device asked for, or
    /// nil for "the system's default".
    static func check(deviceUID: String?, channel: Int, permission: MicrophonePermitting,
                      devices: InputDeviceListing) throws -> InputDevice? {
        guard permission.access == .allowed else { throw TakeRecorderError.notAllowed(permission.access) }
        guard let deviceUID else {
            guard channel >= 0 else { throw TakeRecorderError.noSuchChannel(asked: channel, has: 1) }
            return nil
        }
        guard let device = devices.device(uid: deviceUID) else { throw TakeRecorderError.deviceMissing }
        guard channel >= 0, channel < device.inputChannels else {
            throw TakeRecorderError.noSuchChannel(asked: channel, has: device.inputChannels)
        }
        return device
    }

    func begin(file: URL, sampleRate: Double, channel: Int) throws -> TakeCapture {
        guard capture == nil else { throw TakeRecorderError.alreadyRecording }
        guard !FileManager.default.fileExists(atPath: file.path) else {
            throw TakeRecorderError.cannotWrite("There is already a file called “\(file.lastPathComponent)”. A take is never recorded over another.")
        }
        try? FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        let capture = try TakeCapture(url: file, sampleRate: sampleRate, channel: channel)
        self.capture = capture
        return capture
    }

    /// Hands over the readings that are due.
    func deliver(now: TimeInterval) {
        guard let capture else { return }
        let due = capture.readings(now: now)
        if !due.isEmpty { onReadings?(due) }
    }

    /// Ends the take: the file is closed, the readings not yet shown are
    /// handed over, and `onEnd` is told.
    @discardableResult
    func end(_ reason: TakeEnd) -> RecordedTake? {
        guard let capture else { return nil }
        self.capture = nil
        let (take, unseen) = capture.finish(reason)
        if !unseen.isEmpty { onReadings?(unseen) }
        last = take
        onEnd?(take)
        return take
    }

    /// Gives up a take that never got going, and removes its empty file.
    func abandon() {
        guard let capture else { return }
        self.capture = nil
        _ = capture.finish(.stopped)
        try? FileManager.default.removeItem(at: capture.url)
    }
}

// MARK: - The real recorder

public final class EngineTakeRecorder: TakeRecording {

    public var onReadings: (([TakeReading]) -> Void)? {
        get { session.onReadings }
        set { session.onReadings = newValue }
    }
    public var onEnd: ((RecordedTake) -> Void)? {
        get { session.onEnd }
        set { session.onEnd = newValue }
    }
    public var isRecording: Bool { session.isRecording }
    public var elapsedSeconds: Double { session.elapsedSeconds }

    public private(set) var isListening = false
    public var onLevel: (([TakeReading]) -> Void)?
    public var onListeningEnded: ((String) -> Void)?

    private let permission: MicrophonePermitting
    private let devices: InputDeviceListing
    private let session = TakeSession()
    private let router = TakeRouter()
    private var level: LevelWatch?
    private var engine: AVAudioEngine?
    /// The microphone the engine is open on, and the sound it gives.
    private var opened: (uid: String?, channel: Int, sampleRate: Double, channels: Int)?
    /// When the engine was last started again where it stood, so a
    /// microphone that never settles is given up.
    private var startedAgain: [TimeInterval] = []
    private var timer: DispatchSourceTimer?
    private var changeObserver: NSObjectProtocol?
    private var watchedDevice: AudioObjectID?
    private var aliveBlock: AudioObjectPropertyListenerBlock?

    public init(permission: MicrophonePermitting = SystemMicrophonePermission(),
                devices: InputDeviceListing = SystemInputDevices()) {
        self.permission = permission
        self.devices = devices
    }

    deinit { teardown() }

    public func listen(deviceUID: String?, channel: Int) throws {
        guard !session.isRecording else { throw TakeRecorderError.alreadyRecording }
        if isListening, let opened, opened.uid == deviceUID, opened.channel == channel { return }
        teardown()
        let rate = try open(deviceUID: deviceUID, channel: channel)
        let level = LevelWatch(sampleRate: rate, channel: channel)
        self.level = level
        router.watch(level)
        isListening = true
    }

    public func stopListening() {
        isListening = false
        level = nil
        router.watch(nil)
        if !session.isRecording { teardown() }
    }

    public func start(deviceUID: String?, channel: Int, to file: URL) throws {
        guard !session.isRecording else { throw TakeRecorderError.alreadyRecording }
        let rate: Double
        if engine != nil, let opened, opened.uid == deviceUID, opened.channel == channel {
            // The microphone is open for the level check already. The
            // checks that need no microphone are still made, so a device
            // pulled out a moment ago is refused by name.
            _ = try TakeSession.check(deviceUID: deviceUID, channel: channel, permission: permission, devices: devices)
            rate = opened.sampleRate
        } else {
            teardown()
            isListening = false
            level = nil
            router.watch(nil)
            rate = try open(deviceUID: deviceUID, channel: channel)
        }
        do {
            let capture = try session.begin(file: file, sampleRate: rate, channel: channel)
            router.record(into: capture)
        } catch {
            if !isListening { teardown() }
            throw error
        }
    }

    /// Opens an engine on the microphone and starts it. Returns the rate
    /// the microphone gives. Every check that needs no microphone comes
    /// first, so a refusal never opens one.
    private func open(deviceUID: String?, channel: Int) throws -> Double {
        let chosen = try TakeSession.check(deviceUID: deviceUID, channel: channel, permission: permission, devices: devices)

        let engine = AVAudioEngine()
        let input = engine.inputNode                    // the output side is never touched
        // A new engine is on the system's own microphone already, so a
        // device is only chosen when it is another one. (Choosing makes the
        // engine announce a change of settings a moment after it starts,
        // even for the device it was on: see `answer(toChange:)`.)
        if let chosen, input.auAudioUnit.deviceID != chosen.deviceID {
            do { try input.auAudioUnit.setDeviceID(chosen.deviceID) } catch {
                throw TakeRecorderError.cannotStart("“\(chosen.name)” could not be chosen: \(error.localizedDescription)")
            }
        }
        let format = try run(engine, channel: channel)
        self.engine = engine
        opened = (deviceUID, channel, format.sampleRate, Int(format.channelCount))
        startedAgain = []
        watch(engine: engine, device: chosen?.deviceID ?? devices.systemDefault?.deviceID)
        startTimer()
        return format.sampleRate
    }

    /// Puts the tap on the engine's microphone and starts the engine.
    /// Returns the sound the microphone gives.
    private func run(_ engine: AVAudioEngine, channel: Int) throws -> AVAudioFormat {
        let input = engine.inputNode
        // The device's own format. The node goes on offering its old rate
        // after a change of device, so the tap is given the real one.
        let format = input.inputFormat(forBus: 0)
        guard format.sampleRate > 0, format.channelCount > 0 else {
            throw TakeRecorderError.cannotStart("That microphone is not giving any sound.")
        }
        guard channel < Int(format.channelCount) else {
            throw TakeRecorderError.noSuchChannel(asked: channel, has: Int(format.channelCount))
        }
        // The system hands over at least a tenth of a second at a time
        // whatever is asked for; `TakeCapture` cuts it finer.
        let router = self.router
        input.installTap(onBus: 0, bufferSize: AVAudioFrameCount(format.sampleRate / 10), format: format) { buffer, _ in
            router.accept(buffer)
        }
        do {
            try engine.start()
        } catch {
            input.removeTap(onBus: 0)
            throw TakeRecorderError.cannotStart("The microphone could not be opened: \(error.localizedDescription)")
        }
        return format
    }

    // MARK: When the engine says its settings changed

    /// What the engine's announcement of a change is answered with.
    enum ChangeAnswer: Equatable {
        /// Nothing is different: carry on.
        case carryOn
        /// The engine stopped, or the microphone gives another sound now:
        /// it is started again where it stands.
        case startAgain
        /// Whatever was going on ends, and the screen is told.
        case end
    }

    /// An engine announces "my settings changed" for more than a changed
    /// microphone. Seen on 31 Dec 2026, on a virtual input and on a
    /// display's microphone: choosing the device for a new engine makes it
    /// announce a change a few hundredths of a second after it starts, while
    /// it goes on running and the sound goes on arriving. Taking that for a
    /// fault closed the microphone, which was then opened again, announced
    /// the same thing, and was closed again, until it was left closed.
    ///
    /// So the announcement is weighed against what is actually so. Still
    /// running on the same sound: nothing happened. Stopped, or another
    /// rate or channel count: a take being recorded cannot go on across the
    /// gap and ends there; a microphone open only for its level is started
    /// again where it stands, which announces nothing. One that has had to
    /// be started again several times in a few seconds is given up.
    static func answer(toChange change: (running: Bool, sameSound: Bool, recording: Bool, startedAgainLately: Int)) -> ChangeAnswer {
        if change.running, change.sameSound { return .carryOn }
        if change.recording { return .end }
        return change.startedAgainLately < 4 ? .startAgain : .end
    }

    private func settingsChanged(on engine: AVAudioEngine, device: AudioObjectID?) {
        guard engine === self.engine, let opened else { return }
        if let device, !SystemInputDevices.isAlive(device) { lost(.deviceLost); return }
        let format = engine.inputNode.inputFormat(forBus: 0)
        let now = ProcessInfo.processInfo.systemUptime
        startedAgain.removeAll { now - $0 > 5 }
        let answer = Self.answer(toChange: (running: engine.isRunning,
                                            sameSound: format.sampleRate == opened.sampleRate && Int(format.channelCount) == opened.channels,
                                            recording: session.isRecording,
                                            startedAgainLately: startedAgain.count))
        switch answer {
        case .carryOn:
            return
        case .startAgain:
            do {
                engine.inputNode.removeTap(onBus: 0)
                engine.stop()
                let format = try run(engine, channel: opened.channel)
                startedAgain.append(now)
                self.opened = (opened.uid, opened.channel, format.sampleRate, Int(format.channelCount))
                if isListening, format.sampleRate != opened.sampleRate {
                    let level = LevelWatch(sampleRate: format.sampleRate, channel: opened.channel)
                    self.level = level
                    router.watch(level)
                }
            } catch {
                lost(.failed("The microphone's settings changed, and it could not be opened again."))
            }
        case .end:
            lost(.failed(session.isRecording
                ? "The microphone's settings changed while recording, so the take ended there. What was recorded is kept."
                : "The microphone's settings changed."))
        }
    }

    @discardableResult
    public func stop() -> RecordedTake? {
        finish(.stopped)
    }

    /// Ends the take. The microphone stays open when it was open for the
    /// level check before the take began.
    private func finish(_ reason: TakeEnd) -> RecordedTake? {
        guard session.isRecording else { return nil }
        router.record(into: nil)
        if !isListening || reason != .stopped { closeAll() }
        return session.end(reason)
    }

    /// The microphone went away or changed: whatever was going on ends.
    private func lost(_ reason: TakeEnd) {
        let wasListening = isListening
        if session.isRecording {
            _ = finish(reason)
        } else {
            closeAll()
        }
        if wasListening { onListeningEnded?(reason.sentence ?? "The microphone stopped.") }
    }

    private func closeAll() {
        isListening = false
        level = nil
        router.watch(nil)
        teardown()
    }

    private func teardown() {
        timer?.cancel()
        timer = nil
        if let changeObserver { NotificationCenter.default.removeObserver(changeObserver) }
        changeObserver = nil
        if let watchedDevice, let aliveBlock {
            var address = SystemInputDevices.address(kAudioDevicePropertyDeviceIsAlive)
            AudioObjectRemovePropertyListenerBlock(watchedDevice, &address, DispatchQueue.main, aliveBlock)
        }
        watchedDevice = nil
        aliveBlock = nil
        if let engine {
            engine.inputNode.removeTap(onBus: 0)
            engine.stop()
        }
        engine = nil
        opened = nil
    }

    /// Two signs that the microphone has gone or changed under the take:
    /// the device says it is no longer alive, or the engine reports that its
    /// hardware changed (it stops itself when that really happens; it also
    /// says so when nothing has, which `answer(toChange:)` tells apart).
    private func watch(engine: AVAudioEngine, device: AudioObjectID?) {
        changeObserver = NotificationCenter.default.addObserver(
            forName: .AVAudioEngineConfigurationChange, object: engine, queue: .main
        ) { [weak self, weak engine] _ in
            guard let self, let engine else { return }
            self.settingsChanged(on: engine, device: device)
        }
        guard let device else { return }
        let block: AudioObjectPropertyListenerBlock = { [weak self] _, _ in
            guard let self, !SystemInputDevices.isAlive(device) else { return }
            self.lost(.deviceLost)
        }
        var address = SystemInputDevices.address(kAudioDevicePropertyDeviceIsAlive)
        if AudioObjectAddPropertyListenerBlock(device, &address, DispatchQueue.main, block) == noErr {
            watchedDevice = device
            aliveBlock = block
        }
    }

    private func startTimer() {
        let source = DispatchSource.makeTimerSource(queue: .main)
        source.schedule(deadline: .now() + 1.0 / 60, repeating: 1.0 / 60)
        source.setEventHandler { [weak self] in
            guard let self else { return }
            let now = ProcessInfo.processInfo.systemUptime
            self.session.deliver(now: now)
            if let problem = self.session.capture?.problem { _ = self.finish(.failed(problem)) }
            if !self.session.isRecording, let due = self.level?.readings(now: now), !due.isEmpty { self.onLevel?(due) }
        }
        source.resume()
        timer = source
    }
}

// MARK: - A stand-in for tests

/// A recorder with no microphone. A test decides what sound "arrives" and
/// when, moves the clock by hand, and can pull the device out mid-take. The
/// file writing, metering and pacing behind it are the real ones.
public final class ScriptedTakeRecorder: TakeRecording {

    public var onReadings: (([TakeReading]) -> Void)? {
        get { session.onReadings }
        set { session.onReadings = newValue }
    }
    public var onEnd: ((RecordedTake) -> Void)? {
        get { session.onEnd }
        set { session.onEnd = newValue }
    }
    public var isRecording: Bool { session.isRecording }
    public var elapsedSeconds: Double { session.elapsedSeconds }

    public let permission: MicrophonePermitting
    public let devices: InputDeviceListing
    /// The rate used when recording "the system's default" and there is none.
    public var fallbackSampleRate: Double = 48_000
    /// The stand-in's clock, in seconds.
    public private(set) var now: TimeInterval = 0
    /// The device being recorded from, when one was named.
    public private(set) var recordingUID: String?

    public private(set) var isListening = false
    public var onLevel: (([TakeReading]) -> Void)?
    public var onListeningEnded: ((String) -> Void)?
    /// The device and channel the level check is open on.
    public private(set) var listeningTo: (uid: String?, channel: Int)?
    /// How many times the "microphone" was opened: a take started on the
    /// microphone the level check already has open does not open it again.
    public private(set) var timesOpened = 0

    private let session = TakeSession()
    private var watch: InputDeviceWatch?
    private var level: LevelWatch?

    public init(permission: MicrophonePermitting = ScriptedMicrophonePermission(.allowed),
                devices: InputDeviceListing = ScriptedInputDevices([
                    InputDevice(uid: "scripted-microphone", name: "Scripted microphone", kind: .builtIn, isSystemDefault: true)
                ])) {
        self.permission = permission
        self.devices = devices
    }

    public func listen(deviceUID: String?, channel: Int) throws {
        guard !session.isRecording else { throw TakeRecorderError.alreadyRecording }
        let device = try device(deviceUID, channel: channel)
        if isListening, let listeningTo, listeningTo.uid == deviceUID, listeningTo.channel == channel { return }
        level = LevelWatch(sampleRate: device?.currentSampleRate ?? fallbackSampleRate, channel: channel)
        listeningTo = (deviceUID, channel)
        isListening = true
        timesOpened += 1
    }

    public func stopListening() {
        isListening = false
        level = nil
        listeningTo = nil
    }

    private func device(_ deviceUID: String?, channel: Int) throws -> InputDevice? {
        let chosen = try TakeSession.check(deviceUID: deviceUID, channel: channel, permission: permission, devices: devices)
        let device = chosen ?? devices.systemDefault
        if chosen == nil, let device, channel >= device.inputChannels {
            throw TakeRecorderError.noSuchChannel(asked: channel, has: device.inputChannels)
        }
        return device
    }

    public func start(deviceUID: String?, channel: Int, to file: URL) throws {
        guard !session.isRecording else { throw TakeRecorderError.alreadyRecording }
        let device = try device(deviceUID, channel: channel)
        // As the real recorder does: the microphone the level check has open is used as it is.
        if !(isListening && listeningTo?.uid == deviceUID && listeningTo?.channel == channel) {
            stopListening()
            timesOpened += 1
        }
        _ = try session.begin(file: file, sampleRate: device?.currentSampleRate ?? fallbackSampleRate, channel: channel)
        recordingUID = device?.uid
        // As the real recorder does: the take ends if its device goes away.
        watch = devices.watch { [weak self] list in
            guard let self, let uid = self.recordingUID, !list.contains(where: { $0.uid == uid }) else { return }
            self.end(.deviceLost)
        }
    }

    @discardableResult
    public func stop() -> RecordedTake? { end(.stopped) }

    @discardableResult
    private func end(_ reason: TakeEnd) -> RecordedTake? {
        watch?.cancel()
        watch = nil
        recordingUID = nil
        // A take that ended by itself closes the microphone, as the real one does.
        let wasListening = isListening
        if reason != .stopped { stopListening() }
        let take = session.end(reason)
        if wasListening, !isListening { onListeningEnded?(reason.sentence ?? "The microphone stopped.") }
        return take
    }

    /// One hand-over of sound from the "device", one array per channel, the
    /// way the system would deliver it.
    public func feed(_ channels: [[Float]]) {
        if let capture = session.capture {
            capture.accept(channels: channels, now: now)
        } else {
            level?.accept(channels: channels, now: now)
        }
    }

    /// Lets time pass; the readings that fall due are handed over.
    public func advance(by seconds: TimeInterval) {
        now += seconds
        session.deliver(now: now)
        if !session.isRecording, let due = level?.readings(now: now), !due.isEmpty { onLevel?(due) }
    }

    /// Sound arriving while only the level is being watched, a tenth of a
    /// second at a time, with the display asking sixty times a second.
    public func hear(_ channels: [[Float]]) {
        guard let level, !session.isRecording else { return }
        let frames = channels.map(\.count).min() ?? 0
        let chunk = max(1, Int(level.sampleRate / 10))
        var start = 0
        while start < frames, isListening {
            let end = min(frames, start + chunk)
            feed(channels.map { Array($0[start..<end]) })
            for _ in 0..<6 { advance(by: 1.0 / 60) }
            start = end
        }
    }

    /// Records `channels` the way a microphone would give it: a tenth of a
    /// second at a time, with the display asking sixty times a second.
    public func record(_ channels: [[Float]]) {
        guard let capture = session.capture else { return }
        let frames = channels.map(\.count).min() ?? 0
        let chunk = max(1, Int(capture.sampleRate / 10))
        var start = 0
        while start < frames, session.isRecording {
            let end = min(frames, start + chunk)
            feed(channels.map { Array($0[start..<end]) })
            for _ in 0..<6 { advance(by: 1.0 / 60) }
            start = end
        }
    }

    /// The device is unplugged mid-take.
    /// The microphone's settings change under the level check, as a
    /// wireless headset's do when it switches to its microphone: listening
    /// ends, the device is still there.
    public func changeSettings() {
        guard isListening, !session.isRecording else { return }
        stopListening()
        onListeningEnded?("The microphone's settings changed.")
    }

    public func loseDevice() {
        if let uid = recordingUID, let scripted = devices as? ScriptedInputDevices {
            scripted.unplug(uid: uid)
        }
        if session.isRecording {
            end(.deviceLost)
        } else if isListening {
            stopListening()
            onListeningEnded?(TakeEnd.deviceLost.sentence ?? "The microphone stopped.")
        }
    }
}
