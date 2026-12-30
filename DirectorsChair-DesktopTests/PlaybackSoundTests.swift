// DirectorsChair-DesktopTests/PlaybackSoundTests.swift
//
// DC-0190: Playback plays the film's music tracks and the sound notes that
// have a file, where FilmSound places them (which is where the Timeline
// draws them). The placing itself is tested in the Services package
// (FilmSoundTests); these pin the player's side: what it does with one
// sound at each moment, which sounds it takes on, and that it starts and
// stops real players at the right moments. Every real player runs at a
// master volume of 0, so the tests make no sound.
//
// The fixture film, every length set by hand:
//   "Opening"  0…9    d1 0…4 · a1 action 4…6 · d2 6…9
//   "Later"    9…15   d3 9…15

import XCTest
@testable import DirectorsChair_Desktop
@testable import DirectorsChairCore
import DirectorsChairServices

@MainActor
final class PlaybackSoundTests: XCTestCase {

    private var folder: URL!

    override func setUp() async throws {
        folder = FileManager.default.temporaryDirectory.appendingPathComponent("dc-playback-sound-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder.appendingPathComponent("assets/audio/sound"), withIntermediateDirectories: true)
    }

    override func tearDown() async throws {
        try? FileManager.default.removeItem(at: folder)
    }

    @discardableResult
    private func tone(_ name: String, seconds: Double) throws -> String {
        let rate = 8_000.0
        let samples = (0..<Int(seconds * rate)).map { sin(Float($0) * 0.05) * 0.4 }
        let path = "assets/audio/sound/\(name).wav"
        try SoundBuffer(sampleRate: rate, channels: [samples]).write(to: folder.appendingPathComponent(path))
        return path
    }

    /// A slam 0.5 s before the action ends (5.5…7), rain looping under
    /// "Later" (9…15), a written cue with no file, and a score from 2 s
    /// for 10 s with fades.
    private func film() throws -> Project {
        var slam = SoundNote(uuid: "slam", description: "Door slams", soundType: "effects", chronologyNumber: 9, volume: 80)
        slam.audioFilePath = try tone("slam", seconds: 1.5)
        (slam.anchorId, slam.anchorEdge, slam.anchorOffset) = ("a1", "end", -0.5)
        var rain = SoundNote(uuid: "rain", description: "Rain", soundType: "ambient", chronologyNumber: 5, volume: 30, loop: true)
        rain.audioFilePath = try tone("rain", seconds: 2)
        let written = SoundNote(uuid: "written", description: "Strings swell", soundType: "music", chronologyNumber: 1)

        let opening = Scene(uuid: "s1", name: "Opening", description: "",
                            dialogues: [Dialogue(uuid: "d1", character: "Mara", text: "Who is at the door?", chronologyNumber: 1, manualDuration: 4),
                                        Dialogue(uuid: "d2", character: "Ilya", text: "Nobody you know.", chronologyNumber: 3, manualDuration: 3)],
                            actions: [Action(uuid: "a1", description: "The door opens.", chronologyNumber: 2, manualDuration: 2)],
                            soundNotes: [slam, written])
        let later = Scene(uuid: "s2", name: "Later", description: "",
                          dialogues: [Dialogue(uuid: "d3", character: "Mara", text: "It is done.", chronologyNumber: 1, manualDuration: 6)],
                          soundNotes: [rain])
        var project = Project(name: "Sound", characters: [Character(name: "Mara"), Character(name: "Ilya")],
                              sequences: [Sequence(name: "Act", scenes: [opening, later])])
        project.soundtracks = [SoundtrackTrack(id: "score", name: "Theme", audioFilePath: try tone("theme", seconds: 10),
                                               startTimeOffset: 2, duration: 10, volume: 0.5, fadeIn: 2, fadeOut: 4)]
        return project
    }

    private func effect(start: Double = 10, length: Double = 2, level: Double = 0.8, fadeIn: Double = 0,
                        muted: Bool = false) -> FilmSound.Sound {
        FilmSound.Sound(id: "x", kind: .effect, name: "", scene: "s", sceneName: "S", file: "x.wav", fileSeconds: length,
                        span: .init(start: start, duration: length), level: level, loop: false, fadeIn: fadeIn, fadeOut: 0,
                        muted: muted, placed: .anchor, anchor: "", anchorEdge: "", anchorOffset: 0)
    }

    private func step(_ sound: FilmSound.Sound, at time: Double, speed: Double = 1, volume: Double = 1,
                      playing: Bool = false, waiting: Bool = false, sounding: Bool = true) -> PlaybackAudioEngine.Step {
        PlaybackAudioEngine.step(for: sound, at: time, speed: speed, volume: volume, playing: playing, waiting: waiting,
                                 sounding: sounding)
    }

    private func assertStep(_ step: PlaybackAudioEngine.Step, _ expected: PlaybackAudioEngine.Step,
                            file: StaticString = #filePath, line: UInt = #line) {
        switch (step, expected) {
        case let (.hold(a), .hold(b)):
            XCTAssertEqual(a, b, accuracy: 0.0001, file: file, line: line)
        case let (.start(a, la), .start(b, lb)), let (.schedule(a, la), .schedule(b, lb)):
            XCTAssertEqual(a, b, accuracy: 0.0001, file: file, line: line)
            XCTAssertEqual(la, lb, accuracy: 0.0001, file: file, line: line)
        default:
            XCTAssertEqual(step, expected, file: file, line: line)
        }
    }

    // MARK: - What the player does with one sound at each moment

    func testASoundIsHandedOverJustAheadOfItsMomentSoItStartsOnIt() {
        let slam = effect()
        assertStep(step(slam, at: 5), .leave)
        assertStep(step(slam, at: 9.5), .leave)   // 0.5 s away: not yet
        assertStep(step(slam, at: 9.7), .schedule(in: 0.3, level: 0.8))
        assertStep(step(slam, at: 9.9), .schedule(in: 0.1, level: 0.8))
        assertStep(step(slam, at: 9.9, volume: 0.5), .schedule(in: 0.1, level: 0.4))
        // At double speed the film reaches the moment in half the time.
        assertStep(step(slam, at: 9.8, speed: 2), .schedule(in: 0.1, level: 0.8))
        assertStep(step(slam, at: 9.1, speed: 2), .leave)
        // Handed over and waiting: it is left alone until its moment.
        assertStep(step(slam, at: 9.95, playing: true, waiting: true), .leave)
    }

    func testASoundNoticedLateKeepsItsAttackAndOneJoinedMidwayStartsMidway() {
        let slam = effect()
        assertStep(step(slam, at: 10.05), .start(at: 0, level: 0.8))   // Play pressed a breath before it
        assertStep(step(slam, at: 11), .start(at: 1, level: 0.8))      // Play pressed in the middle of it
    }

    func testASoundIsHeldAtItsLevelThenStoppedAtItsEnd() {
        let slam = effect()
        assertStep(step(slam, at: 11, volume: 0.5, playing: true), .hold(level: 0.4))
        assertStep(step(slam, at: 12.1, playing: true), .stop)
        assertStep(step(slam, at: 12.1), .leave)
        // A fade in starts from silence and rises with the film.
        let swell = effect(length: 6, fadeIn: 2)
        assertStep(step(swell, at: 9.9), .schedule(in: 0.1, level: 0))
        assertStep(step(swell, at: 11, playing: true), .hold(level: 0.4))
        assertStep(step(swell, at: 13, playing: true), .hold(level: 0.8))
    }

    func testAMutedSoundIsNeverStartedAndIsStoppedIfItIsSounding() {
        let muted = effect(muted: true)
        assertStep(step(muted, at: 9.9), .leave)
        assertStep(step(muted, at: 11), .leave)
        assertStep(step(muted, at: 11, playing: true), .stop)
    }

    // MARK: - A sound whose player has stopped (N-055)

    func testASoundWhosePlayerHasStoppedIsStartedAgainWhereTheFilmIs() {
        // A score of 60 s from 10 s. Its player has stopped with the film 20 s into it.
        let score = effect(length: 60)
        assertStep(step(score, at: 30, playing: true, sounding: false), .start(at: 20, level: 0.8))
        assertStep(step(score, at: 30, volume: 0.5, playing: true, sounding: false), .start(at: 20, level: 0.4))
        // Running as it should: held, as before.
        assertStep(step(score, at: 30, playing: true, sounding: true), .hold(level: 0.8))
        // Only the last moments of its file are left: not worth a click.
        assertStep(step(score, at: 69.9, playing: true, sounding: false), .hold(level: 0.8))
        assertStep(step(score, at: 69.7, playing: true, sounding: false), .start(at: 59.7, level: 0.8))
        // Handed over and not begun yet: it is not "stopped".
        assertStep(step(score, at: 10.01, playing: true, waiting: true, sounding: false), .hold(level: 0.8))
        // Muted wins.
        assertStep(step(effect(length: 60, muted: true), at: 30, playing: true, sounding: false), .stop)
    }

    func testALoopingSoundThatStoppedIsStartedAgainAtItsPlaceInTheLoop() {
        var rain = effect(length: 2)
        rain.loop = true
        rain.span = .init(start: 10, duration: 30)
        // 13.9 s in, a 2 s file: 1.9 s into its eighth turn. A loop has no tail to spare.
        assertStep(step(rain, at: 23.9, playing: true, sounding: false), .start(at: 1.9, level: 0.8))
    }

    func testASoundHandedOverIsNotCutOffWhenTheFilmIsABreathShortOfItsMoment() {
        // The sound device's clock says its moment has come (it is no longer
        // "waiting"); the film's clock is 2 ms short of it.
        let slam = effect()
        assertStep(step(slam, at: 9.998, playing: true, waiting: false), .leave)
        // Far short of it (the playhead was taken back): stopped.
        assertStep(step(slam, at: 9.9, playing: true, waiting: false), .stop)
        assertStep(step(slam, at: 9, playing: true, waiting: false), .stop)
        // Past its end: stopped.
        assertStep(step(slam, at: 12.1, playing: true, waiting: false), .stop)
    }

    func testAScoreThatRanOutAheadOfTheFilmIsHeardAgainWithoutAClick() throws {
        let project = try film()
        let engine = PlaybackAudioEngine()
        engine.preloadSounds(FilmSound.sounds(of: project, folder: folder), basePath: folder)
        defer { engine.stopAllSoundtracks() }

        // The film is 2 s into the score (2…12).
        engine.seekSoundtracks(to: 4, speed: 1, volume: 0)
        let score = try XCTUnwrap(engine.soundPlayer("score"))
        XCTAssertTrue(score.isPlaying)

        // Its player stops while the film is still inside it, as when its
        // file runs out ahead of a film that ran slow.
        score.stop()
        XCTAssertEqual(engine.soundsPlaying, ["score"], "the engine still counts it as sounding")
        engine.syncSoundtracks(to: 7, speed: 1, volume: 0)
        XCTAssertTrue(score.isPlaying, "started again, with no click on the timeline")
        XCTAssertEqual(score.currentTime, 5, accuracy: 0.3, "where the film is: 5 s into the score")
        XCTAssertEqual(engine.restartCount, 1)

        // One that will not stay started is not tried at every sync.
        score.stop()
        engine.syncSoundtracks(to: 7.1, speed: 1, volume: 0)
        XCTAssertFalse(score.isPlaying)
        XCTAssertEqual(engine.restartCount, 1)

        // A click on the timeline places everything afresh, as it always did.
        engine.seekSoundtracks(to: 8, speed: 1, volume: 0)
        XCTAssertTrue(score.isPlaying)
        XCTAssertEqual(score.currentTime, 6, accuracy: 0.3)
    }

    // MARK: - The film's clock is real time (N-055)

    /// The film with a shot on every line: Playback plays shots.
    private func shotFilm() throws -> Project {
        var project = try film()
        for index in project.sequences[0].scenes.indices {
            project.sequences[0].scenes[index].shots = project.sequences[0].scenes[index].dialogues.enumerated().map { number, line in
                var shot = Shot(shotId: index * 10 + number + 1)
                shot.linkedDialogueIds = [line.id]
                return shot
            }
        }
        return project
    }

    func testTheFilmMovesByRealTimeHoweverLateTheClocksTimerFires() throws {
        let project = try shotFilm()
        let player = PlaybackViewModel()
        player.isMuted = true   // the test makes no sound
        var clock = 100.0
        player.now = { clock }
        player.buildPlaylist(from: project, basePath: folder)
        defer { player.stop() }

        player.play()
        XCTAssertTrue(player.isPlaying)
        // A busy screen: the timer fires on time, late, very late, on time.
        // A repeating timer does not make up the firings it missed.
        for gap in [1.0 / 60, 0.05, 0.4, 1.0 / 60, 0.12, 1.0 / 60] {
            clock += gap
            player.timerFired()
        }
        let real = 3.0 / 60 + 0.05 + 0.4 + 0.12
        player.pause()
        XCTAssertEqual(Double(player.filmTime), real, accuracy: 0.0001,
                       "six firings; counted as six sixtieths the film would be at 0.1 s")

        // Paused time is not film time.
        clock += 30
        player.play()
        clock += 0.25
        player.timerFired()
        player.pause()
        XCTAssertEqual(Double(player.filmTime), real + 0.25, accuracy: 0.0001)

        // At double speed the film covers twice the real time.
        player.playbackSpeed = 2
        player.play()
        clock += 0.5
        player.timerFired()
        player.pause()
        XCTAssertEqual(Double(player.filmTime), real + 0.25 + 1, accuracy: 0.0001)
    }

    func testAFrameOfTheClockIsASixtiethOfASecondWhenDrivenByHand() throws {
        let player = PlaybackViewModel()
        player.isMuted = true
        player.buildPlaylist(from: try shotFilm(), basePath: folder)
        defer { player.stop() }
        player.play()
        XCTAssertTrue(player.isPlaying)
        for _ in 0..<30 { player.performTick() }
        player.pause()
        XCTAssertEqual(Double(player.filmTime), 0.5, accuracy: 0.0001)
    }

    // MARK: - Real players

    func testThePlayerTakesOnTheSoundsThatHaveAFile() throws {
        let project = try film()
        let engine = PlaybackAudioEngine()
        engine.preloadSounds(FilmSound.sounds(of: project, folder: folder), basePath: folder)
        XCTAssertEqual(engine.soundsLaid.map(\.id), ["score", "slam", "rain"],
                       "in the order they start; no voices, and not the cue that is only written")
        XCTAssertTrue(engine.soundsPlaying.isEmpty)
    }

    func testSoundsStartAndStopWithTheFilm() throws {
        let project = try film()
        let engine = PlaybackAudioEngine()
        engine.preloadSounds(FilmSound.sounds(of: project, folder: folder), basePath: folder)
        defer { engine.stopAllSoundtracks() }

        // Put the playhead in the middle of the slam: the score is under it too.
        engine.seekSoundtracks(to: 6, speed: 1, volume: 0)
        XCTAssertEqual(engine.soundsPlaying, ["score", "slam"])

        // The film runs on past the slam's end (7): it stops; the score goes on.
        engine.syncSoundtracks(to: 7.2, speed: 1, volume: 0)
        XCTAssertEqual(engine.soundsPlaying, ["score"])

        // A breath before "Later" (9): the rain is handed over to start on its moment.
        engine.syncSoundtracks(to: 8.9, speed: 1, volume: 0)
        XCTAssertEqual(engine.soundsPlaying, ["score", "rain"])
        XCTAssertEqual(engine.soundsWaiting, ["rain"])

        // Paused before it began: it is taken back, so it cannot start during the pause.
        engine.pauseAllSoundtracks()
        XCTAssertEqual(engine.soundsPlaying, ["score"])
        XCTAssertTrue(engine.soundsWaiting.isEmpty)

        // Played again from inside the scene: the rain is started where the film is.
        engine.resumeAllSoundtracks(speed: 1)
        engine.syncSoundtracks(to: 11, speed: 1, volume: 0)
        XCTAssertEqual(engine.soundsPlaying, ["score", "rain"])

        // The score ends at 12; the rain loops to the end of its scene (15).
        engine.syncSoundtracks(to: 12.5, speed: 1, volume: 0)
        XCTAssertEqual(engine.soundsPlaying, ["rain"])
        engine.syncSoundtracks(to: 14.9, speed: 1, volume: 0)
        XCTAssertEqual(engine.soundsPlaying, ["rain"], "a 2 s file, looping for 6 s")
        engine.syncSoundtracks(to: 15.1, speed: 1, volume: 0)
        XCTAssertTrue(engine.soundsPlaying.isEmpty)

        engine.seekSoundtracks(to: 3, speed: 1, volume: 0)
        XCTAssertEqual(engine.soundsPlaying, ["score"])
        engine.stopAllSoundtracks()
        XCTAssertTrue(engine.soundsPlaying.isEmpty)
    }

    func testThePlaybackViewLaysTheFilmsSoundsWhenItReadsTheProject() throws {
        let project = try film()
        let player = PlaybackViewModel()
        player.isMuted = true   // the test makes no sound
        player.buildPlaylist(from: project, basePath: folder)
        defer { player.stop() }

        XCTAssertEqual(player.totalDuration, 15, accuracy: 0.01, "the same clock FilmSound places sounds on")
        let laid = player.audioEngine.soundsLaid
        XCTAssertEqual(laid.map(\.id), ["score", "slam", "rain"])
        let slam = try XCTUnwrap(laid.first { $0.id == "slam" })
        XCTAssertEqual(slam.span.start, 5.5, accuracy: 0.001, "0.5 s before the action ends at 6")
        XCTAssertEqual(slam.level, 0.8, accuracy: 0.001)
        let rain = try XCTUnwrap(laid.first { $0.id == "rain" })
        XCTAssertEqual(rain.span.start, 9, accuracy: 0.001)
        XCTAssertEqual(rain.heard, 6, accuracy: 0.001)

        // Moving the playhead while paused places the sounds and leaves them silent.
        player.seekTo(time: 6)
        XCTAssertEqual(player.audioEngine.soundsPlaying, ["score", "slam"])
        XCTAssertFalse(player.isPlaying)
    }

    func testASoundPlacedWhileTheFilmIsOpenIsTakenInWithoutMovingTheFilm() throws {
        var project = try film()
        let player = PlaybackViewModel()
        player.isMuted = true   // the test makes no sound
        player.buildPlaylist(from: project, basePath: folder)
        defer { player.stop() }
        player.seekTo(time: 10)
        XCTAssertEqual(player.audioEngine.soundsPlaying, ["score", "rain"])

        XCTAssertFalse(player.refreshSounds(from: project, basePath: folder), "nothing changed: nothing is laid again")

        // An agent pins a bell at 9.5 s (1 s long) and moves the slam to the end of the first line.
        var bell = SoundNote(uuid: "bell", description: "Bell", soundType: "effects", chronologyNumber: 3)
        bell.audioFilePath = try tone("bell", seconds: 1)
        bell.manualStartTime = 9.5
        project.sequences[0].scenes[1].soundNotes.append(bell)
        try SoundDesk.place(note: "slam", .init(anchor: .init(scene: "s1", id: "d1", edge: "end", offset: 0)), in: &project)

        XCTAssertTrue(player.refreshSounds(from: project, basePath: folder))
        XCTAssertEqual(player.currentTime, 10, accuracy: 0.001, "the film stays where it is")
        XCTAssertEqual(player.audioEngine.soundsLaid.map(\.id), ["score", "slam", "rain", "bell"])
        XCTAssertEqual(try XCTUnwrap(player.audioEngine.soundsLaid.first { $0.id == "slam" }).span.start, 4, accuracy: 0.001)
        XCTAssertEqual(player.audioEngine.soundsPlaying, ["score", "rain", "bell"], "what sounds at 10 s is placed, paused, ready for Play")
        XCTAssertFalse(player.isPlaying)
    }
}
