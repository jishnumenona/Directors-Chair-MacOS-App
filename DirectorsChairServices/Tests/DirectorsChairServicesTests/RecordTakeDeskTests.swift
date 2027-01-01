// DC-0199: the "Record a take" screen's logic, run with no microphone and
// no sound. Every piece the desk is built from is a stand-in here: the list
// of microphones, the permission, the recorder (whose file writing and
// metering are the real ones), the player, the clock.

import XCTest
@testable import DirectorsChairServices

@MainActor
final class RecordTakeDeskTests: XCTestCase {

    private var folder: URL!
    private var devices: ScriptedInputDevices!
    private var permission: ScriptedMicrophonePermission!
    private var recorder: ScriptedTakeRecorder!
    private var preview: ScriptedVoicePreview!
    private var player: ScriptedLinePlayer!
    private var timing: ScriptedTiming!
    private var defaults: UserDefaults!
    private var suite = ""
    private var desk: RecordTakeDesk!
    private var committed: [RecordTakeCommit] = []

    private let studio = InputDevice(uid: "studio", name: "Studio Microphone", kind: .usb, inputChannels: 2,
                                     currentSampleRate: 48_000, hasSettableVolume: true)
    private let builtIn = InputDevice(uid: "built-in", name: "MacBook Pro Microphone", kind: .builtIn,
                                      currentSampleRate: 48_000, isSystemDefault: true)

    override func setUp() {
        folder = VoiceFX.temporaryFolder()
        suite = "record-take-tests-\(UUID().uuidString)"
        defaults = UserDefaults(suiteName: suite)
        devices = ScriptedInputDevices([builtIn, studio])
        permission = ScriptedMicrophonePermission(.allowed)
        recorder = ScriptedTakeRecorder(permission: permission, devices: devices)
        preview = ScriptedVoicePreview()
        player = ScriptedLinePlayer()
        timing = ScriptedTiming()
        committed = []
    }

    override func tearDown() {
        desk?.close()
        desk = nil
        defaults.removePersistentDomain(forName: suite)
        try? FileManager.default.removeItem(at: folder)
    }

    private var scratch: URL { folder.appendingPathComponent("sitting", isDirectory: true) }

    private func line(take: String = "") -> SoundDesk.Line {
        SoundDesk.Line(uuid: "line-1", sceneUUID: "scene-1", sceneName: "The darkroom", character: "Dana Okafor",
                       text: "There's film in it. He never finished a roll, at the end.", tags: [],
                       delivery: "quiet, holding something back", take: take)
    }

    /// A sound file on disk, for the guide and for the line before.
    private func soundFile(_ name: String, seconds: Double = 2) throws -> URL {
        try VoiceFX.write([VoiceFX.sine(220, seconds: seconds, sampleRate: 24_000, level: 0.4)], sampleRate: 24_000,
                          to: folder.appendingPathComponent(name))
    }

    @discardableResult
    private func open(_ opening: RecordTakeOpening? = nil, countsIn: Bool = false) -> RecordTakeDesk {
        defaults.set(countsIn, forKey: RecordTakeDesk.Key.countsIn)
        let parts = RecordTakeDesk.Parts(
            devices: devices, permission: permission, recorder: recorder, preview: preview, player: player,
            timing: timing, defaults: defaults, scratch: scratch,
            shaper: { _, sound in
                RecordTakeState.Shaped(seconds: 1, tailSeconds: sound.ringsOn ? 2 : 0,
                                       wave: WaveformSummary(secondsPerSlice: 0.01, low: [-0.5], high: [0.5]), peakDB: -1)
            },
            shapeDelay: 0)
        let made = RecordTakeDesk(opening: opening ?? RecordTakeOpening(line: line(), projectTitle: "Estate of Henry Okafor"),
                                  parts: parts)
        made.commit = { [weak self] what in
            self?.committed.append(what)
            return LineSound.Used(path: "assets/audio/dialogues/line-1.wav",
                                  take: try XCTUnwrap(Self.aTake), original: nil, kept: nil, seconds: 1, tailSeconds: 0,
                                  loudness: -16, sound: nil)
        }
        desk = made
        made.open()
        return made
    }

    private static let aTake: SoundTake? = {
        let json = #"{"id":"take-1","file":"a.wav","direction":"","note":"","kind":"recorded","made":0}"#
        return try? JSONDecoder().decode(SoundTake.self, from: Data(json.utf8))
    }()

    /// Records `seconds` of a tone at `level` and stops.
    private func recordATake(seconds: Double = 1, level: Double = 0.25) {
        desk.record()
        XCTAssertTrue(desk.state.isRecording, "recording did not start: \(desk.state.problem ?? "")")
        recorder.record([VoiceFX.sine(440, seconds: seconds, sampleRate: 48_000, level: level)])
        desk.record()
    }

    // MARK: Opening

    func testOpeningChoosesTheMacsOwnMicrophoneAndWatchesItsLevel() {
        open()
        XCTAssertEqual(desk.state.microphoneID, "built-in", "the system's default, when nothing was chosen before")
        XCTAssertEqual(desk.state.microphones.map(\.name), ["MacBook Pro Microphone", "Studio Microphone"])
        XCTAssertEqual(desk.state.microphones[1].detail, "USB · 2 inputs · 48 kHz")
        XCTAssertEqual(desk.state.microphones[0].detail, "Built in · 1 input · 48 kHz")
        XCTAssertTrue(recorder.isListening, "the level is watched before the first take")
        XCTAssertEqual(recorder.listeningTo?.uid, "built-in")
        XCTAssertFalse(recorder.isRecording)
        XCTAssertEqual(desk.state.face, .recording)
        XCTAssertEqual(desk.state.title, "Dana Okafor · “There's film in it. He never finished a roll…”")
        XCTAssertEqual(desk.state.subtitle, "Record a take · Estate of Henry Okafor")
        XCTAssertEqual(desk.state.inputs, [], "one input: no second menu")
        XCTAssertNil(desk.state.inputLevel, "the built-in stand-in does not let the Mac set its level")
        XCTAssertEqual(desk.state.format, "48 kHz · one channel · kept as it was recorded, effects are added after")
        XCTAssertEqual(desk.state.delivery, "quiet, holding something back")
        XCTAssertFalse(desk.state.canUseTake)
        XCTAssertEqual(desk.state.hints.first, "Press **R** or the red button to record")
    }

    func testTheMicrophoneChosenLastTimeIsChosenAgainWithItsInputs() {
        defaults.set("studio", forKey: RecordTakeDesk.Key.microphone)
        defaults.set(1, forKey: RecordTakeDesk.Key.input)
        open()
        XCTAssertEqual(desk.state.microphoneID, "studio")
        XCTAssertEqual(desk.state.inputs, ["Input 1", "Input 2"])
        XCTAssertEqual(desk.state.input, 1)
        XCTAssertEqual(recorder.listeningTo?.channel, 1)
        XCTAssertEqual(desk.state.inputLevel, 0.5)
        desk.setInputLevel(0.8)
        XCTAssertEqual(devices.levels["studio"], 0.8)
        XCTAssertEqual(desk.state.inputLevel, 0.8)
    }

    func testNothingIsOpenedUntilTheMicrophoneIsAllowed() {
        permission = ScriptedMicrophonePermission(.notAsked, answer: .allowed)
        recorder = ScriptedTakeRecorder(permission: permission, devices: devices)
        open()
        XCTAssertEqual(desk.state.access, .notAsked)
        XCTAssertFalse(recorder.isListening)
        XCTAssertEqual(recorder.timesOpened, 0)
        desk.actions.allowMicrophone()
        XCTAssertEqual(permission.timesAsked, 1)
        XCTAssertEqual(desk.state.access, .allowed)
        XCTAssertTrue(recorder.isListening)
    }

    func testARefusedMicrophoneIsSaidPlainlyAndNothingIsRecorded() {
        permission = ScriptedMicrophonePermission(.denied)
        recorder = ScriptedTakeRecorder(permission: permission, devices: devices)
        open()
        XCTAssertEqual(desk.state.access, .denied)
        desk.record()
        XCTAssertFalse(desk.state.isRecording)
        XCTAssertEqual(desk.state.problem, MicrophoneAccess.denied.explanation)
        XCTAssertEqual(recorder.timesOpened, 0)
        var opened: URL?
        desk.openURL = { opened = $0 }
        desk.actions.openMicrophoneSettings()
        XCTAssertEqual(opened, SystemMicrophonePermission.settingsAddress)
    }

    // MARK: The level check

    func testTheLevelCheckSaysQuietGoodAndLoud() {
        open()
        XCTAssertEqual(desk.state.level, .waiting)
        XCTAssertEqual(desk.state.levelSentence, "")
        recorder.hear([VoiceFX.sine(440, seconds: 0.5, sampleRate: 48_000, level: 0.02)])      // about −34 dB
        XCTAssertEqual(desk.state.level, .tooQuiet)
        XCTAssertEqual(desk.live.levelDB, -34, accuracy: 1)
        recorder.hear([VoiceFX.sine(440, seconds: 0.5, sampleRate: 48_000, level: 0.25)])      // about −12 dB
        XCTAssertEqual(desk.state.level, .good)
        XCTAssertEqual(desk.state.levelSentence, "The level is good")
        XCTAssertFalse(desk.live.clipped)
        recorder.hear([VoiceFX.sine(440, seconds: 0.5, sampleRate: 48_000, level: 1.0)])
        XCTAssertEqual(desk.state.level, .tooLoud)
        XCTAssertTrue(desk.live.clipped)
        XCTAssertTrue(desk.live.wave.low.isEmpty, "watching the level draws no take")
    }

    // MARK: Recording

    func testATakeIsRecordedDrawnAndChosen() async {
        open()
        desk.record()
        XCTAssertTrue(desk.state.isRecording)
        XCTAssertEqual(desk.state.status, "Recording take 1")
        XCTAssertTrue(desk.state.statusIsLive)
        XCTAssertEqual(desk.state.takeNumber, 1)
        XCTAssertEqual(desk.state.hints.first, "Press **R** or the red button to stop")
        XCTAssertEqual(recorder.timesOpened, 1, "the microphone the level check had open is used as it is")

        recorder.record([VoiceFX.sine(440, seconds: 1.2, sampleRate: 48_000, level: 0.25)])
        XCTAssertEqual(desk.live.seconds, 1.2, accuracy: 0.02)
        XCTAssertGreaterThan(desk.live.wave.count, 100, "the waveform grows as the take is recorded")
        XCTAssertEqual(desk.live.loudestDB ?? 0, -12, accuracy: 0.5)
        XCTAssertEqual(desk.live.playheadSeconds ?? 0, desk.live.wave.seconds, accuracy: 1e-6)

        desk.record()
        XCTAssertFalse(desk.state.isRecording)
        XCTAssertEqual(desk.state.takes.count, 1)
        let take = desk.state.takes[0]
        XCTAssertEqual(take.title, "Take 1")
        XCTAssertEqual(take.seconds, 1.2, accuracy: 0.01)
        XCTAssertEqual(take.peakDB, -12, accuracy: 0.5)
        XCTAssertFalse(take.clipped)
        XCTAssertEqual(desk.state.takeID, take.id)
        XCTAssertEqual(desk.state.face, .shaping, "with a take chosen the sound can be shaped")
        XCTAssertEqual(desk.state.status, "Take 1 · with effects")
        XCTAssertTrue(desk.state.canUseTake)
        XCTAssertTrue(FileManager.default.fileExists(atPath: scratch.appendingPathComponent("take-1.wav").path))
        XCTAssertTrue(desk.live.wave.low.isEmpty, "the growing waveform is put away when the take ends")
        XCTAssertTrue(recorder.isListening, "the level is watched again after the take")
        XCTAssertEqual(recorder.timesOpened, 1)
        XCTAssertTrue(preview.log.contains("load take-1.wav"))

        await desk.settle()
        XCTAssertEqual(desk.state.shaped?.seconds, 1, "the picture of the take with its sound arrives")
        XCTAssertFalse(desk.state.isShaping)
        XCTAssertEqual(desk.state.lengthNote, "This take is **0:01.0**. The line has no take yet, so this will be its length in the film.")
    }

    func testTheCountComesBeforeTheTakeAndCanBeCalledOff() {
        open(countsIn: true)
        desk.record()
        XCTAssertEqual(desk.state.countdown, 3)
        XCTAssertFalse(recorder.isRecording)
        XCTAssertEqual(desk.state.face, .recording)
        timing.advance(by: 1)
        XCTAssertEqual(desk.state.countdown, 2)
        timing.advance(by: 1)
        XCTAssertEqual(desk.state.countdown, 1)
        XCTAssertFalse(recorder.isRecording)
        timing.advance(by: 1)
        XCTAssertNil(desk.state.countdown)
        XCTAssertTrue(recorder.isRecording)
        recorder.record([VoiceFX.sine(440, seconds: 0.6, sampleRate: 48_000, level: 0.25)])
        desk.record()
        XCTAssertEqual(desk.state.takes.count, 1)

        // Called off: R during the count.
        desk.record()
        XCTAssertEqual(desk.state.countdown, 3)
        desk.record()
        XCTAssertNil(desk.state.countdown)
        timing.advance(by: 5)
        XCTAssertFalse(recorder.isRecording, "a count that was called off records nothing")
        XCTAssertEqual(desk.state.takes.count, 1)
    }

    func testASlipOfTheFingerIsNotATake() {
        open()
        desk.record()
        recorder.record([VoiceFX.sine(440, seconds: 0.1, sampleRate: 48_000, level: 0.25)])
        desk.record()
        XCTAssertTrue(desk.state.takes.isEmpty)
        XCTAssertEqual(desk.state.notice, "That take was too short to keep.")
        XCTAssertFalse(FileManager.default.fileExists(atPath: scratch.appendingPathComponent("take-1.wav").path))
        XCTAssertEqual(desk.state.face, .recording)
    }

    func testStopAndRecordAgainStartsTheNextTakeAtOnce() {
        open()
        desk.record()
        recorder.record([VoiceFX.sine(440, seconds: 0.8, sampleRate: 48_000, level: 0.25)])
        desk.recordAgain()
        XCTAssertTrue(desk.state.isRecording, "the next take is already being recorded")
        XCTAssertEqual(desk.state.status, "Recording take 2")
        XCTAssertEqual(desk.state.takes.map(\.number), [1])
        recorder.record([VoiceFX.sine(440, seconds: 0.5, sampleRate: 48_000, level: 0.25)])
        desk.record()
        XCTAssertEqual(desk.state.takes.map(\.title), ["Take 1", "Take 2"])
        XCTAssertEqual(desk.state.status, "Take 2 of 2 · with effects")
        XCTAssertEqual(desk.state.takeNumber, 2)
    }

    func testTheLineBeforeIsHeardAndThenTheTakeStarts() throws {
        let before = try soundFile("before.wav")
        open(RecordTakeOpening(line: line(), before: .init(speaker: "MARCUS", text: "You kept the camera all this time?"),
                               takeBefore: before))
        XCTAssertTrue(desk.state.canHearLineBefore)
        desk.hearLineThenRecord()
        XCTAssertEqual(player.played, [before])
        XCTAssertFalse(recorder.isRecording, "nothing is recorded while the line before plays")
        XCTAssertEqual(desk.state.status, "Take 1 starts when the line before ends")
        player.finish()
        XCTAssertTrue(recorder.isRecording)
        desk.record()

        // Without a line before there is nothing to hear: the cue cannot be switched on.
        desk.close()
        open()
        XCTAssertFalse(desk.state.canHearLineBefore)
        desk.setHearsLineBefore(true)
        XCTAssertFalse(desk.state.hearsLineBefore)
    }

    func testAMicrophonePulledOutMidTakeKeepsWhatWasRecorded() {
        defaults.set("studio", forKey: RecordTakeDesk.Key.microphone)
        open()
        desk.record()
        recorder.record([VoiceFX.sine(440, seconds: 0.9, sampleRate: 48_000, level: 0.25)])
        recorder.loseDevice()
        XCTAssertFalse(desk.state.isRecording)
        XCTAssertEqual(desk.state.takes.count, 1, "what was recorded is kept")
        XCTAssertEqual(desk.state.takes[0].endedBecause, TakeEnd.deviceLost.sentence)
        XCTAssertEqual(desk.state.problem, TakeEnd.deviceLost.sentence)
        XCTAssertEqual(desk.state.microphoneID, "built-in", "the Mac's own microphone takes over")
        XCTAssertEqual(desk.state.microphones.map(\.id), ["built-in"])
        XCTAssertTrue(recorder.isListening)
        XCTAssertEqual(recorder.listeningTo?.uid, "built-in")
    }

    func testATakeHeardInTheSceneHasTheLineBeforeAndTheLineAfterAroundIt() throws {
        let before = try soundFile("before.wav"), after = try soundFile("after.wav")
        open(RecordTakeOpening(line: line(), takeBefore: before, takeAfter: after))
        XCTAssertTrue(desk.state.canPlayInScene)
        XCTAssertEqual(desk.state.scope, .lineAlone, "a take is heard by itself until asked otherwise")
        recordATake()
        preview.pause()
        preview.seek(to: 0)

        // By itself: only the take.
        desk.play()
        XCTAssertTrue(preview.state.isPlaying)
        XCTAssertEqual(player.played, [])
        desk.play()
        XCTAssertFalse(desk.state.isPlaying)
        desk.toStart()

        // In the scene, from the top: the line before, the take, the line after.
        desk.setScope(.inTheScene)
        XCTAssertEqual(desk.state.scope, .inTheScene)
        desk.play()
        XCTAssertEqual(player.played, [before])
        XCTAssertFalse(preview.state.isPlaying, "the take waits for the line before")
        XCTAssertTrue(desk.state.isPlaying, "the scene is playing")
        player.finish()
        XCTAssertTrue(preview.state.isPlaying)
        XCTAssertEqual(player.played, [before])
        preview.advance(by: 10)
        XCTAssertFalse(preview.state.isPlaying)
        XCTAssertEqual(player.played, [before, after], "the line after follows the take")
        XCTAssertTrue(desk.state.isPlaying)
        player.finish()
        XCTAssertFalse(desk.state.isPlaying)

        // The same button stops whichever part is playing.
        desk.play()
        XCTAssertEqual(player.played.count, 3)
        desk.play()
        XCTAssertFalse(player.isPlaying)
        XCTAssertFalse(desk.state.isPlaying)
        XCTAssertFalse(preview.state.isPlaying)

        // Paused in the middle of the take, it goes on from there, and the line after still follows.
        desk.play()
        player.finish()
        preview.advance(by: 0.4)
        desk.play()
        XCTAssertFalse(desk.state.isPlaying)
        XCTAssertEqual(player.played.count, 4)
        desk.play()
        XCTAssertTrue(preview.state.isPlaying)
        XCTAssertEqual(player.played.count, 4, "not from the top: the line before is not heard again")
        preview.advance(by: 10)
        XCTAssertEqual(player.played.last, after)
        XCTAssertEqual(player.played.count, 5)

        // Recording stops the scene.
        desk.record()
        XCTAssertFalse(player.isPlaying)
        XCTAssertTrue(desk.state.isRecording)
        desk.record()

        // Back to the take alone.
        desk.setScope(.lineAlone)
        let heard = player.played.count
        preview.pause()
        desk.toStart()
        desk.play()
        preview.advance(by: 10)
        XCTAssertEqual(player.played.count, heard)
        XCTAssertFalse(desk.state.isPlaying)
    }

    func testATakeLeftRunningIsStoppedAtTheLongestATakeMayBe() {
        open()
        desk.longestSeconds = 1
        desk.record()
        recorder.record([VoiceFX.sine(440, seconds: 3, sampleRate: 48_000, level: 0.25)])
        XCTAssertFalse(desk.state.isRecording, "it was stopped, not left to run")
        XCTAssertEqual(desk.state.takes.count, 1)
        XCTAssertEqual(desk.state.takes[0].seconds, 1, accuracy: 0.2)
        XCTAssertEqual(desk.state.problem, "A take can be at most 1 second long, so this one ended there. What was recorded is kept.")
        XCTAssertTrue(recorder.isListening, "the microphone is still open for the next take")
    }

    func testInTheSceneIsNotOfferedWhenNoLineAroundItHasATake() {
        open()
        XCTAssertFalse(desk.state.canPlayInScene)
        desk.setScope(.inTheScene)
        XCTAssertEqual(desk.state.scope, .lineAlone)
    }

    func testAMicrophoneWhoseSettingsChangeIsOpenedAgainButNotForEver() {
        defaults.set("studio", forKey: RecordTakeDesk.Key.microphone)
        open()
        XCTAssertEqual(recorder.timesOpened, 1)

        // A headset switching to its microphone: opened again, nothing said.
        recorder.changeSettings()
        XCTAssertTrue(recorder.isListening)
        XCTAssertEqual(recorder.listeningTo?.uid, "studio", "the same microphone: it has not gone")
        XCTAssertEqual(recorder.timesOpened, 2)
        XCTAssertNil(desk.state.problem)

        // Sound arrives, so it is working: the count starts again.
        recorder.hear([VoiceFX.sine(440, seconds: 0.3, sampleRate: 48_000, level: 0.2)])
        recorder.advance(by: 0.3)
        for _ in 0..<3 { recorder.changeSettings() }
        XCTAssertTrue(recorder.isListening)
        XCTAssertNil(desk.state.problem)

        // One that stops every time it is opened is left closed, and said so.
        recorder.changeSettings()
        XCTAssertFalse(recorder.isListening)
        XCTAssertEqual(desk.state.problem, "The microphone's settings changed. It stopped several times in a row, so it was left closed. Choose the microphone again to try once more.")
        let opened = recorder.timesOpened

        // Choosing it again tries once more.
        desk.chooseMicrophone("studio")
        XCTAssertTrue(recorder.isListening)
        XCTAssertEqual(recorder.timesOpened, opened + 1)
    }

    func testAnotherMicrophoneOrInputIsOpenedForTheLevelCheck() {
        open()
        desk.chooseMicrophone("studio")
        XCTAssertEqual(desk.state.microphoneID, "studio")
        XCTAssertEqual(recorder.listeningTo?.uid, "studio")
        XCTAssertEqual(defaults.string(forKey: RecordTakeDesk.Key.microphone), "studio")
        desk.chooseInput(1)
        XCTAssertEqual(recorder.listeningTo?.channel, 1)
        desk.chooseInput(5)
        XCTAssertEqual(desk.state.input, 1, "an input the device does not have is not chosen")
        desk.chooseMicrophone("no-such-device")
        XCTAssertEqual(desk.state.microphoneID, "studio")

        // A device plugged in appears; nothing changes by itself.
        devices.plugIn(InputDevice(uid: "phone", name: "iPhone Microphone", kind: .iPhone))
        XCTAssertEqual(desk.state.microphones.map(\.id), ["built-in", "studio", "phone"])
        XCTAssertEqual(desk.state.microphoneID, "studio")
    }

    // MARK: Listening and the sound

    func testTakesAreHeardWithAndWithoutTheSound() async {
        open()
        recordATake()
        recordATake(seconds: 0.7)
        XCTAssertEqual(desk.state.takes.count, 2)
        desk.chooseTake("take-1")
        XCTAssertEqual(desk.state.takeID, "take-1")
        XCTAssertTrue(desk.state.isPlaying, "clicking a take plays it")
        preview.advance(by: 0.5)
        XCTAssertEqual(desk.live.playheadSeconds ?? 0, 0.5, accuracy: 0.01)
        XCTAssertEqual(desk.live.seconds, 0.5, accuracy: 0.01)
        desk.play()
        XCTAssertFalse(desk.state.isPlaying)
        desk.setSide(.asRecorded)
        XCTAssertEqual(preview.state.side, .asRecorded)
        XCTAssertEqual(desk.state.status, "Take 1 of 2 · as recorded")
        desk.toStart()
        XCTAssertEqual(desk.live.playheadSeconds, 0)
        desk.seek(1.5)
        XCTAssertEqual(preview.state.positionSeconds, 1.5, accuracy: 1e-9)

        // Recording pauses whatever was playing, and nothing can be chosen while it records.
        desk.play()
        desk.record()
        XCTAssertFalse(preview.state.isPlaying)
        desk.chooseTake("take-2")
        XCTAssertEqual(desk.state.takeNumber, 3)
        desk.record()
        await desk.settle()
    }

    func testAOneClickSoundAndSettingsOfYourOwn() async {
        open()
        recordATake()
        XCTAssertEqual(desk.state.sounds, ["Clean voice", "Warm narrator", "Small room", "Large hall", "Telephone", "Radio", "Echo"])
        XCTAssertEqual(desk.state.soundName, "Clean voice", "a recording starts with the clean voice")
        desk.chooseSound("Large hall")
        XCTAssertEqual(desk.sound.room.kind, .largeHall)
        XCTAssertEqual(desk.state.soundName, "Large hall")
        XCTAssertEqual(preview.sound.name, "Large hall")
        await desk.settle()
        XCTAssertEqual(desk.state.shaped?.tailSeconds, 2, "the room rings on after the take")
        XCTAssertEqual(desk.state.lengthNote, "This take is **0:03.0**. The line has no take yet, so this will be its length in the film.")

        // The rack's controls change the sound directly: it is nobody's preset any more.
        desk.sound.room.amount = 0.5
        XCTAssertEqual(desk.state.soundName, "")
        XCTAssertEqual(desk.sound.name, "Custom")
        XCTAssertTrue(desk.state.isShaping)
        await desk.settle()
        XCTAssertFalse(desk.state.isShaping)
        XCTAssertEqual(preview.sound.room.amount, 0.5)

        // Set back to exactly a one-click sound, it is that sound again.
        desk.sound.room.amount = VoiceSound.largeHall.room.amount
        XCTAssertEqual(desk.state.soundName, "Large hall")
        desk.chooseSound("No such sound")
        XCTAssertEqual(desk.state.soundName, "Large hall")
        await desk.settle()
    }

    func testASoundOfYourOwnIsSavedAndOfferedAgain() async {
        open()
        recordATake()
        desk.chooseSound("Echo")
        desk.sound.echo.timeSeconds = 0.5
        desk.saveSound("  Canyon ")
        XCTAssertEqual(desk.state.savedSounds, ["Canyon"])
        XCTAssertEqual(desk.state.soundName, "Canyon")
        desk.saveSound("warm narrator")
        XCTAssertEqual(desk.state.savedSounds, ["Canyon"], "a built-in sound's name is not taken")
        XCTAssertEqual(desk.state.problem, "“warm narrator” is the name of a sound that comes with the app. Give yours another name.")
        desk.saveSound("   ")
        XCTAssertEqual(desk.state.savedSounds, ["Canyon"])
        await desk.settle()

        // Another sitting finds it.
        desk.close()
        open()
        XCTAssertEqual(desk.state.savedSounds, ["Canyon"])
        recordATake()
        desk.chooseSound("Canyon")
        XCTAssertEqual(desk.sound.echo.timeSeconds, 0.5)
        await desk.settle()
    }

    func testTheAmplifierAimsAtTheFilmsOtherLines() async {
        let made = open()
        XCTAssertEqual(made.state.levelNote, "set to a level for speech")
        made.close()

        defaults.set(false, forKey: RecordTakeDesk.Key.countsIn)
        let parts = RecordTakeDesk.Parts(devices: devices, permission: permission, recorder: recorder, preview: preview,
                                         player: player, timing: timing, defaults: defaults, scratch: scratch,
                                         shaper: { _, _ in .init(seconds: 1, tailSeconds: 0, wave: .init(secondsPerSlice: 0.01, low: [], high: [])) },
                                         shapeDelay: 0)
        desk = RecordTakeDesk(opening: RecordTakeOpening(line: line()), parts: parts)
        desk.loudnessOfOthers = { -21.34 }
        desk.open()
        await desk.settle()
        XCTAssertEqual(desk.sound.targetLoudness, -21.3, accuracy: 1e-9)
        XCTAssertEqual(desk.state.levelNote, "matches the other lines")
        desk.chooseSound("Radio")
        XCTAssertEqual(desk.sound.targetLoudness, -21.3, accuracy: 1e-9, "every sound chosen aims at the same loudness")
        XCTAssertEqual(desk.state.soundName, "Radio", "the aim does not make it somebody's own settings")
        desk.sound.level.auto = false
        XCTAssertEqual(desk.state.levelNote, "")
    }

    // MARK: Using the take

    func testUseThisTakePutsTheRecordingAndItsSoundOnTheLine() async {
        open()
        recordATake()
        desk.chooseSound("Warm narrator")
        var used: LineSound.Used?
        var closedTimes = 0
        desk.onUsed = { used = $0 }
        desk.onClose = { closedTimes += 1 }
        desk.useThisTake()
        XCTAssertFalse(desk.state.canUseTake, "it cannot be pressed twice")
        XCTAssertEqual(desk.state.notice, "Putting the take on the line…")
        await desk.settle()
        guard case .recording(let file, let microphone, let sound) = committed.first else {
            return XCTFail("the recording was not handed over: \(committed)")
        }
        XCTAssertEqual(file.lastPathComponent, "take-1.wav")
        XCTAssertEqual(microphone, "MacBook Pro Microphone")
        XCTAssertEqual(sound.name, "Warm narrator")
        XCTAssertEqual(used?.path, "assets/audio/dialogues/line-1.wav")
        XCTAssertEqual(closedTimes, 1, "the screen closes once the take is on the line")
        XCTAssertFalse(recorder.isListening, "the microphone is closed")
        XCTAssertFalse(FileManager.default.fileExists(atPath: scratch.path), "the other takes of the sitting are let go")
    }

    func testHeardAsRecordedItIsUsedAsRecorded() async {
        open()
        recordATake()
        desk.setSide(.asRecorded)
        desk.useThisTake()
        await desk.settle()
        guard case .recording(_, _, let sound) = committed.first else { return XCTFail("\(committed)") }
        XCTAssertTrue(sound.untouched)
    }

    func testATakeThatCannotBePutOnTheLineLeavesTheScreenOpen() async {
        open()
        recordATake()
        desk.commit = { _ in throw SoundDesk.Problem("Save the project first, so the sound file has somewhere to go.") }
        var closedTimes = 0
        desk.onClose = { closedTimes += 1 }
        desk.useThisTake()
        await desk.settle()
        XCTAssertEqual(desk.state.problem, "Save the project first, so the sound file has somewhere to go.")
        XCTAssertNil(desk.state.notice)
        XCTAssertTrue(desk.state.canUseTake)
        XCTAssertEqual(closedTimes, 0)
        XCTAssertTrue(FileManager.default.fileExists(atPath: scratch.appendingPathComponent("take-1.wav").path))
        desk.dismissProblem()
        XCTAssertNil(desk.state.problem)
    }

    func testOpenInTheEditorUsesTheTakeFirst() async {
        open()
        var edited = 0
        desk.onOpenInEditor = { edited += 1 }
        XCTAssertFalse(desk.state.canOpenInEditor, "there is no take yet")
        recordATake()
        XCTAssertTrue(desk.state.canOpenInEditor)
        desk.openInEditor()
        await desk.settle()
        XCTAssertEqual(committed.count, 1)
        XCTAssertEqual(edited, 1)
    }

    // MARK: Shaping the take the line already has

    func testOpenedToShapeTheMicrophoneStaysClosed() async throws {
        let inUse = try soundFile("line-1.wav", seconds: 3)
        open(RecordTakeOpening(line: line(take: "line-1.wav"), projectTitle: "Estate of Henry Okafor", guide: inUse,
                               guideMaker: "Gemini 3.8 Flash TTS", original: inUse, startsShaping: true))
        await desk.settle()
        XCTAssertEqual(recorder.timesOpened, 0, "no microphone is opened to put a sound on a take")
        XCTAssertFalse(recorder.isListening)
        XCTAssertEqual(desk.state.subtitle, "Shape the sound · Estate of Henry Okafor")
        XCTAssertEqual(desk.state.guide?.label, "The take in the film")
        XCTAssertEqual(desk.state.guide?.seconds ?? 0, 3, accuracy: 0.01)
        XCTAssertEqual(desk.state.takes.map(\.title), ["In the film now"])
        XCTAssertEqual(desk.state.takes.first?.caption, "Gemini 3.8 Flash TTS · the take the film plays")
        XCTAssertEqual(desk.state.takes.first?.isInFilm, true)
        XCTAssertEqual(desk.state.takeID, RecordTakeDesk.originalID)
        XCTAssertEqual(desk.state.face, .shaping)
        XCTAssertEqual(desk.state.status, "The take in the film · with effects")
        XCTAssertEqual(desk.state.takesNote, "This is the take the film plays now. Record one, or shape this one.")
        XCTAssertEqual(desk.state.spanSeconds, 8)

        desk.chooseSound("Telephone")
        desk.useThisTake()
        await desk.settle()
        guard case .sound(let sound) = committed.first else { return XCTFail("\(committed)") }
        XCTAssertEqual(sound.name, "Telephone")
    }

    func testThereIsNothingToUseWhenTheTakeIsLeftAsItIs() async throws {
        let inUse = try soundFile("line-1.wav")
        open(RecordTakeOpening(line: line(take: "line-1.wav"), guide: inUse, original: inUse, startsShaping: true))
        await desk.settle()
        desk.setSide(.asRecorded)
        desk.useThisTake()
        await desk.settle()
        XCTAssertTrue(committed.isEmpty)
        XCTAssertEqual(desk.state.problem, "The line already plays this take as it is. Choose a sound for it, or record a take.")

        // With a sound on it already, "as recorded" takes the sound off.
        desk.close()
        open(RecordTakeOpening(line: line(take: "line-1.wav"), guide: inUse, original: inUse,
                               soundInUse: .largeHall, startsShaping: true))
        await desk.settle()
        XCTAssertEqual(desk.state.soundName, "Large hall", "the sound the take has is the one shown")
        desk.setSide(.asRecorded)
        desk.useThisTake()
        await desk.settle()
        guard case .sound(let sound) = committed.first else { return XCTFail("\(committed)") }
        XCTAssertTrue(sound.untouched)
    }

    func testRecordingFromTheShapingScreenOpensTheMicrophoneThen() async throws {
        let inUse = try soundFile("line-1.wav")
        open(RecordTakeOpening(line: line(take: "line-1.wav"), guide: inUse, original: inUse, startsShaping: true))
        await desk.settle()
        recordATake()
        XCTAssertEqual(recorder.timesOpened, 1)
        XCTAssertEqual(desk.state.takes.map(\.title), ["In the film now", "Take 1"])
        XCTAssertEqual(desk.state.takeID, "take-1")
        XCTAssertEqual(desk.state.status, "Take 1 · with effects")
        XCTAssertEqual(desk.state.subtitle, "Record a take")
        XCTAssertTrue(recorder.isListening, "once a take was recorded the level is watched")
        XCTAssertEqual(desk.state.lengthNote, "This take is **0:01.0**, 1.0 s shorter than the take in the film. The lines after it move by that much.")
        await desk.settle()
    }

    // MARK: Approving and rejecting (DC-0202)

    private var verdicts: [RecordTakeState.Take.Verdict] { desk.state.takes.map(\.verdict) }

    func testOneTakeIsApprovedAtATimeAndApprovingRejectsNone() {
        open()
        recordATake()
        recordATake()
        recordATake()
        XCTAssertEqual(desk.state.takes.map(\.title), ["Take 1", "Take 2", "Take 3"])
        XCTAssertEqual(verdicts, [.undecided, .undecided, .undecided])
        XCTAssertTrue(desk.state.takes[0].caption.hasPrefix("loudest −12"), desk.state.takes[0].caption)
        XCTAssertEqual(desk.state.takesNote, "**Approve** the take you want: **Use This Take** puts it in the film, and the take the film had is kept. **Rejected** takes are let go when you close. The others stay with the line, for another day.")

        desk.actions.approveTake("take-1")
        XCTAssertEqual(verdicts, [.approved, .undecided, .undecided], "the others stay until they are rejected")
        XCTAssertEqual(desk.state.takeID, "take-3", "approving a take does not stop what is being listened to")
        XCTAssertEqual(desk.state.status, "Take 1 approved · listening to take 3")
        XCTAssertEqual(desk.state.takes[0].caption, "goes into the film")
        XCTAssertEqual(desk.state.hints.last, "**Use This Take** puts take 1 in the film; the earlier take is kept")
        XCTAssertEqual(desk.state.toUse?.id, "take-1")

        desk.actions.approveTake("take-2")
        XCTAssertEqual(verdicts, [.undecided, .approved, .undecided], "one take at most is approved")

        desk.actions.chooseNeighbour(-1)
        XCTAssertEqual(desk.state.takeID, "take-2")
        XCTAssertEqual(desk.state.status, "Take 2 approved · with effects")
        desk.actions.approveChosen()
        XCTAssertEqual(verdicts, [.undecided, .undecided, .undecided], "approving the approved take takes the mark off")
        XCTAssertEqual(desk.state.status, "Take 2 of 3 · with effects")
        XCTAssertEqual(desk.state.hints.last, "**Use This Take** puts it in the film; the earlier take is kept")
    }

    func testUseThisTakePutsTheApprovedTakeOnTheLineNotTheOneBeingHeard() async {
        open()
        recordATake()
        recordATake()
        XCTAssertEqual(desk.state.takeID, "take-2")
        desk.actions.approveTake("take-1")
        var kept: RecordTakeLeftovers?
        desk.onLeftovers = { kept = $0 }
        desk.useThisTake()
        await desk.settle()
        guard case .recording(let file, _, _) = committed.first else { return XCTFail("\(committed)") }
        XCTAssertEqual(file.lastPathComponent, "take-1.wav")
        XCTAssertEqual(kept?.keep.map(\.file.lastPathComponent), ["take-2.wav"], "the take that was used is not kept a second time")
        XCTAssertEqual(kept?.keep.first?.microphone, "MacBook Pro Microphone")
        XCTAssertEqual(kept?.remove, [])
    }

    func testARejectedTakeIsPassedOverAndCanBePutBack() {
        open()
        recordATake()
        recordATake()
        recordATake()
        desk.actions.approveTake("take-3")
        desk.actions.rejectChosen()
        XCTAssertEqual(verdicts, [.undecided, .undecided, .rejected], "a rejected take is no longer the approved one")
        XCTAssertEqual(desk.state.takeID, "take-2", "the nearest take that is not rejected is listened to instead")

        desk.actions.rejectTake("take-1")
        desk.actions.chooseNeighbour(-1)
        XCTAssertEqual(desk.state.takeID, "take-2", "a rejected take is passed over")
        desk.actions.chooseTake("take-1")
        XCTAssertEqual(desk.state.takeID, "take-2", "and cannot be listened to until it is put back")

        desk.actions.putBackTake("take-1")
        XCTAssertEqual(verdicts, [.undecided, .undecided, .rejected])
        desk.actions.chooseNeighbour(-1)
        XCTAssertEqual(desk.state.takeID, "take-1")
        desk.actions.chooseNeighbour(1)
        XCTAssertEqual(desk.state.takeID, "take-2")
        desk.actions.chooseNeighbour(1)
        XCTAssertEqual(desk.state.takeID, "take-2", "there is no take below that is not rejected")

        desk.actions.rejectTake("take-1")
        desk.actions.rejectTake("take-2")
        XCTAssertNil(desk.state.takeID)
        XCTAssertEqual(desk.state.face, .recording, "with every take rejected the screen is ready to record again")
        XCTAssertFalse(desk.state.canUseTake)
        XCTAssertEqual(preview.log.last, "unload")

        desk.actions.putBackTake("take-2")
        XCTAssertEqual(desk.state.takeID, "take-2", "the take put back is listened to when there was none")
        XCTAssertTrue(desk.state.canUseTake)
    }

    func testClosingKeepsTheUndecidedTakesAndLetsTheRejectedGo() {
        open()
        recordATake()
        recordATake()
        recordATake()
        desk.actions.rejectTake("take-2")
        desk.actions.approveTake("take-3")
        var kept: RecordTakeLeftovers?
        var there: [Bool] = []
        desk.onLeftovers = { leftovers in
            kept = leftovers
            there = leftovers.keep.map { FileManager.default.fileExists(atPath: $0.file.path) }
        }
        XCTAssertEqual(desk.leftovers.keep.count, 2)
        desk.close()
        XCTAssertEqual(kept?.keep.map(\.file.lastPathComponent), ["take-1.wav", "take-3.wav"],
                       "a take approved but never used stays with the line too")
        XCTAssertEqual(there, [true, true], "they are handed over before the sitting's files are removed")
        XCTAssertEqual(kept?.remove, [])
        XCTAssertTrue(committed.isEmpty, "closing puts nothing in the film")
        XCTAssertFalse(FileManager.default.fileExists(atPath: scratch.path))
    }

    func testNothingIsHandedOverWhenThereIsNothingToKeep() {
        open()
        recordATake()
        desk.actions.rejectTake("take-1")
        var called = false
        desk.onLeftovers = { _ in called = true }
        desk.close()
        XCTAssertFalse(called)
    }

    func testRecordingsKeptOnAnotherDayAreTakesAgain() async throws {
        let inUse = try soundFile("line-1.wav", seconds: 3)
        let first = try soundFile("kept-a.wav", seconds: 2)
        let second = try soundFile("kept-b.wav", seconds: 1)
        var day = DateComponents()
        (day.year, day.month, day.day, day.hour) = (2026, 12, 30, 12)
        let made = try XCTUnwrap(Calendar.current.date(from: day))
        var opening = RecordTakeOpening(line: line(take: "line-1.wav"), guide: inUse, guideMaker: "Gemini 3.8 Flash TTS",
                                        original: inUse)
        opening.guideBadge = "VOICED"
        opening.spares = [.init(id: "take-4", file: first, microphone: "Studio Microphone", made: made),
                          .init(id: "take-6", file: second)]
        open(opening)
        desk.record()
        XCTAssertEqual(desk.state.status, "Recording take 3", "the kept takes have their numbers before they are read")
        recorder.record([VoiceFX.sine(440, seconds: 1, sampleRate: 48_000, level: 0.25)])
        desk.record()
        await desk.settle()

        XCTAssertEqual(desk.state.takes.map(\.title), ["In the film now", "Take 1", "Take 2", "Take 3"])
        XCTAssertEqual(desk.state.takes.map(\.id), [RecordTakeDesk.originalID, "kept-take-4", "kept-take-6", "take-3"])
        XCTAssertEqual(desk.state.takes[0].badge, "VOICED")
        XCTAssertEqual(desk.state.takes[1].caption, "kept 30 Dec · loudest −8.0 dB")
        XCTAssertEqual(desk.state.takes[2].caption, "kept earlier · loudest −8.0 dB")

        desk.actions.approveTake(RecordTakeDesk.originalID)
        XCTAssertEqual(verdicts, [.undecided, .undecided, .undecided, .undecided], "the take the film plays is not approved: it is there already")
        desk.actions.rejectTake(RecordTakeDesk.originalID)
        XCTAssertEqual(verdicts, [.undecided, .undecided, .undecided, .undecided], "nor rejected")

        desk.actions.approveTake("kept-take-4")
        desk.actions.rejectTake("kept-take-6")
        var kept: RecordTakeLeftovers?
        desk.onLeftovers = { kept = $0 }
        desk.chooseSound("Warm narrator")
        desk.useThisTake()
        await desk.settle()
        guard case .kept(let id, let sound) = committed.first else { return XCTFail("\(committed)") }
        XCTAssertEqual(id, "take-4")
        XCTAssertEqual(sound.name, "Warm narrator")
        XCTAssertEqual(kept?.keep.map(\.file.lastPathComponent), ["take-3.wav"], "a take kept before is not kept again")
        XCTAssertEqual(kept?.remove, ["take-6"], "a kept take that was rejected is let go")
        XCTAssertTrue(FileManager.default.fileExists(atPath: second.path), "the desk removes nothing of the line's itself")
    }

    func testTheWordsCanBeMadeLargerAndSmallerAndTheSizeIsRemembered() {
        open()
        XCTAssertEqual(desk.state.wordsSize, 0)
        desk.actions.resizeWords(1)
        desk.actions.resizeWords(1)
        XCTAssertEqual(desk.state.wordsSize, 2)
        for _ in 0..<10 { desk.actions.resizeWords(1) }
        XCTAssertEqual(desk.state.wordsSize, RecordTakeState.wordsSizes.upperBound)
        for _ in 0..<10 { desk.actions.resizeWords(-1) }
        XCTAssertEqual(desk.state.wordsSize, RecordTakeState.wordsSizes.lowerBound)
        desk.actions.resizeWords(1)
        desk.close()
        open()
        XCTAssertEqual(desk.state.wordsSize, RecordTakeState.wordsSizes.lowerBound + 1, "the size is remembered")
    }

    // MARK: Closing

    func testClosingRemovesTheSittingAndChangesNothingElse() {
        open()
        recordATake()
        var closedTimes = 0
        desk.onClose = { closedTimes += 1 }
        desk.actions.close()
        XCTAssertEqual(closedTimes, 1)
        XCTAssertTrue(committed.isEmpty, "closing puts nothing on the line")
        XCTAssertFalse(FileManager.default.fileExists(atPath: scratch.path))
        XCTAssertFalse(recorder.isListening)
        XCTAssertFalse(recorder.isRecording)
        XCTAssertTrue(preview.log.contains("unload"))
        desk.close()
        XCTAssertEqual(closedTimes, 1)
    }

    func testClosingMidTakeStopsTheRecording() {
        open()
        desk.record()
        recorder.record([VoiceFX.sine(440, seconds: 0.5, sampleRate: 48_000, level: 0.25)])
        desk.close()
        XCTAssertFalse(recorder.isRecording)
        XCTAssertFalse(FileManager.default.fileExists(atPath: scratch.path))
    }

    // MARK: Words

    func testClockLengthAndLevelWords() {
        XCTAssertEqual(RecordTakeWords.clock(4.31), "0:04.310")
        XCTAssertEqual(RecordTakeWords.clock(75.0049), "1:15.005")
        XCTAssertEqual(RecordTakeWords.clock(-1), "0:00.000")
        XCTAssertEqual(RecordTakeWords.length(6.94), "0:06.9")
        XCTAssertEqual(RecordTakeWords.length(59.96), "1:00.0")
        XCTAssertEqual(RecordTakeWords.decibels(-7.44), "−7.4")
        XCTAssertEqual(RecordTakeWords.decibels(0), "0.0")
        XCTAssertEqual(RecordTakeWords.decibels(4), "+4.0")
        XCTAssertEqual(RecordTakeWords.decibels(-120), "−∞")
        XCTAssertEqual(RecordTakeWords.rate(44_100), "44.1 kHz")
        XCTAssertEqual(RecordTakeWords.rate(48_000), "48 kHz")
    }
}
