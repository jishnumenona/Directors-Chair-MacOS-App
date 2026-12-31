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
// NOT RUN: no microphone was opened while this was written, by instruction.
// Everything up to and including the tap being installed was shown to work
// in the research for the report; starting the engine, the sound that then
// arrives, and a device vanishing mid-take have not been run. What sits
// behind the engine (writing, metering, slicing, pacing, the handling of a
// lost device) is `TakeCapture` and `TakeSession`, which the tests run for
// real through `ScriptedTakeRecorder`.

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

    private let permission: MicrophonePermitting
    private let devices: InputDeviceListing
    private let session = TakeSession()
    private var engine: AVAudioEngine?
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

    public func start(deviceUID: String?, channel: Int, to file: URL) throws {
        guard !session.isRecording else { throw TakeRecorderError.alreadyRecording }
        // Every check that needs no microphone comes first, so a refusal
        // never opens one.
        let chosen = try TakeSession.check(deviceUID: deviceUID, channel: channel, permission: permission, devices: devices)

        let engine = AVAudioEngine()
        let input = engine.inputNode                    // the output side is never touched
        if let chosen {
            do { try input.auAudioUnit.setDeviceID(chosen.deviceID) } catch {
                throw TakeRecorderError.cannotStart("“\(chosen.name)” could not be chosen: \(error.localizedDescription)")
            }
        }
        // The device's own format. The node goes on offering its old rate
        // after a change of device, so the tap is given the real one.
        let format = input.inputFormat(forBus: 0)
        guard format.sampleRate > 0, format.channelCount > 0 else {
            throw TakeRecorderError.cannotStart("That microphone is not giving any sound.")
        }
        guard channel < Int(format.channelCount) else {
            throw TakeRecorderError.noSuchChannel(asked: channel, has: Int(format.channelCount))
        }

        let capture = try session.begin(file: file, sampleRate: format.sampleRate, channel: channel)
        // The system hands over at least a tenth of a second at a time
        // whatever is asked for; `TakeCapture` cuts it finer.
        input.installTap(onBus: 0, bufferSize: AVAudioFrameCount(format.sampleRate / 10), format: format) { buffer, _ in
            capture.accept(buffer)
        }
        do {
            try engine.start()
        } catch {
            input.removeTap(onBus: 0)
            session.abandon()
            throw TakeRecorderError.cannotStart("Recording could not start: \(error.localizedDescription)")
        }
        self.engine = engine
        watch(engine: engine, device: chosen?.deviceID ?? devices.systemDefault?.deviceID)
        startTimer()
    }

    @discardableResult
    public func stop() -> RecordedTake? {
        finish(.stopped)
    }

    private func finish(_ reason: TakeEnd) -> RecordedTake? {
        guard session.isRecording else { return nil }
        teardown()
        return session.end(reason)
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
    }

    /// Two signs that the microphone has gone or changed under the take:
    /// the device says it is no longer alive, or the engine reports that its
    /// hardware changed (it stops itself when that happens).
    private func watch(engine: AVAudioEngine, device: AudioObjectID?) {
        changeObserver = NotificationCenter.default.addObserver(
            forName: .AVAudioEngineConfigurationChange, object: engine, queue: .main
        ) { [weak self] _ in
            guard let self else { return }
            let gone = device.map { !SystemInputDevices.isAlive($0) } ?? false
            _ = self.finish(gone ? .deviceLost
                                 : .failed("The microphone's settings changed while recording, so the take ended there. What was recorded is kept."))
        }
        guard let device else { return }
        let block: AudioObjectPropertyListenerBlock = { [weak self] _, _ in
            guard let self, !SystemInputDevices.isAlive(device) else { return }
            _ = self.finish(.deviceLost)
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
            self.session.deliver(now: ProcessInfo.processInfo.systemUptime)
            if let problem = self.session.capture?.problem { _ = self.finish(.failed(problem)) }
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

    private let session = TakeSession()
    private var watch: InputDeviceWatch?

    public init(permission: MicrophonePermitting = ScriptedMicrophonePermission(.allowed),
                devices: InputDeviceListing = ScriptedInputDevices([
                    InputDevice(uid: "scripted-microphone", name: "Scripted microphone", kind: .builtIn, isSystemDefault: true)
                ])) {
        self.permission = permission
        self.devices = devices
    }

    public func start(deviceUID: String?, channel: Int, to file: URL) throws {
        guard !session.isRecording else { throw TakeRecorderError.alreadyRecording }
        let chosen = try TakeSession.check(deviceUID: deviceUID, channel: channel, permission: permission, devices: devices)
        let device = chosen ?? devices.systemDefault
        if chosen == nil, let device, channel >= device.inputChannels {
            throw TakeRecorderError.noSuchChannel(asked: channel, has: device.inputChannels)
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
        return session.end(reason)
    }

    /// One hand-over of sound from the "device", one array per channel, the
    /// way the system would deliver it.
    public func feed(_ channels: [[Float]]) {
        session.capture?.accept(channels: channels, now: now)
    }

    /// Lets time pass; the readings that fall due are handed over.
    public func advance(by seconds: TimeInterval) {
        now += seconds
        session.deliver(now: now)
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
    public func loseDevice() {
        if let uid = recordingUID, let scripted = devices as? ScriptedInputDevices {
            scripted.unplug(uid: uid)
        }
        if session.isRecording { end(.deviceLost) }
    }
}
