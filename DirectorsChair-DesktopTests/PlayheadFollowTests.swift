// DirectorsChair-DesktopTests/PlayheadFollowTests.swift
//
// N-047: every view shows what the timeline's playhead is over, and a
// choice made in a view moves the playhead. The lookup itself is tested in
// the Views package (PlayheadMomentTests); these pin the app's side of it:
// a paused seek is silent, two players of the film never play at once, a
// player that has let go of the timeline cannot move its playhead, and the
// coordinator knows which views have the film on.

import XCTest
@testable import DirectorsChair_Desktop
@testable import DirectorsChairCore
@testable import DirectorsChairViews

/// Records what the player asks of the sound, in order; nothing is played.
@MainActor
private final class RecordingAudioEngine: PlaybackAudioEngine {
    private(set) var calls: [String] = []
    func forget() { calls.removeAll() }

    override func seek(to currentTime: CGFloat, speed: Double, volume: Double) { calls.append("seek") }
    override func seekSoundtracks(to currentTime: CGFloat, speed: Double, volume: Double) { calls.append("seekMusic") }
    override func pauseAll() { calls.append("pause") }
    override func pauseAllSoundtracks() { calls.append("pauseMusic") }
    override func resumeAll(speed: Double) { calls.append("resume") }
    override func resumeAllSoundtracks(speed: Double) { calls.append("resumeMusic") }
    override func syncAudio(to currentTime: CGFloat, speed: Double, volume: Double, mutedCharacters: Set<String>) {}
    override func syncSoundtracks(to currentTime: CGFloat, speed: Double, volume: Double) {}
}

@MainActor
final class PlayheadFollowTests: XCTestCase {

    private func film() -> Project {
        let one = Dialogue(character: "Iris", text: "One two three four five six seven eight.", chronologyNumber: 1)
        let two = Dialogue(character: "Kav", text: "Nine ten eleven twelve thirteen fourteen.", chronologyNumber: 2)
        var wide = Shot(shotId: 1)
        wide.linkedDialogueIds = [one.id]
        var close = Shot(shotId: 2)
        close.linkedDialogueIds = [two.id]
        var scene = Scene(name: "The Room", description: "", dialogues: [one, two])
        scene.shots = [wide, close]
        return Project(name: "Follow", characters: [Character(name: "Iris"), Character(name: "Kav")],
                       sequences: [Sequence(name: "Act", scenes: [scene])])
    }

    private func player() -> (PlaybackViewModel, RecordingAudioEngine) {
        let player = PlaybackViewModel()
        let engine = RecordingAudioEngine()
        player.audioEngine = engine
        player.buildPlaylist(from: film(), basePath: nil)
        engine.forget()
        return (player, engine)
    }

    func testMovingThePlayheadWhilePausedIsSilent() {
        let (film, sound) = player()
        XCTAssertFalse(film.playlistItems.isEmpty)
        XCTAssertGreaterThan(film.totalDuration, 2)

        film.seekTo(time: 1)
        XCTAssertEqual(sound.calls, ["seek", "seekMusic", "pause", "pauseMusic"],
                       "the players are placed and left paused: a click on a shot must not speak a line")
        XCTAssertEqual(film.currentTime, 1, accuracy: 0.001)

        sound.forget()
        film.play()
        XCTAssertEqual(sound.calls, ["resume", "resumeMusic"], "Play goes on from where the playhead was put")

        sound.forget()
        film.seekTo(time: 2)
        XCTAssertEqual(sound.calls, ["seek", "seekMusic"], "while the film plays, a seek goes straight on playing")
        film.pause()
    }

    func testPlayAtTheEndOfTheFilmStartsItAgain() {
        let (film, _) = player()
        film.seekTo(time: film.totalDuration)
        XCTAssertEqual(film.currentTime, film.totalDuration, accuracy: 0.001)

        film.play()
        XCTAssertTrue(film.isPlaying)
        XCTAssertEqual(film.currentTime, 0, accuracy: 0.001, "not stuck at the end")
        film.performTick()
        XCTAssertTrue(film.isPlaying, "the first tick no longer finds the end and pauses")
        film.pause()
    }

    func testTwoPlayersOfTheFilmNeverPlayAtOnce() {
        let (playback, _) = player()
        let (score, _) = player()

        playback.play()
        XCTAssertTrue(playback.isPlaying)
        XCTAssertFalse(playback.yielded)

        score.play()
        XCTAssertTrue(score.isPlaying)
        XCTAssertFalse(playback.isPlaying, "the first player stopped when the second began")
        XCTAssertTrue(playback.yielded)

        playback.play()
        XCTAssertTrue(playback.isPlaying)
        XCTAssertFalse(playback.yielded)
        XCTAssertFalse(score.isPlaying)
        XCTAssertTrue(score.yielded)
        playback.pause()
    }

    func testAPlayerThatLetGoOfTheTimelineCannotMoveItsPlayhead() {
        let (film, _) = player()
        let timeline = TimelineViewModel()
        film.timelineViewModel = timeline
        film.seekTo(time: 1.5)
        timeline.playheadTime = 1.5

        // Leaving a view: it lets go first, then stops. The playhead is
        // every view's pointer and stays where it was.
        film.timelineViewModel = nil
        film.stop()
        XCTAssertEqual(timeline.playheadTime ?? -1, 1.5, accuracy: 0.001)
        XCTAssertEqual(film.currentTime, 0, accuracy: 0.001)
    }

    func testTheCoordinatorKnowsWhichViewsHaveTheFilmOn() {
        let coordinator = AppCoordinator()
        XCTAssertFalse(coordinator.filmTransportEngaged)
        XCTAssertTrue(coordinator.transportViews.isEmpty)

        coordinator.setTransport(.playback, engaged: true)
        coordinator.setTransport(.playback, engaged: true)
        XCTAssertTrue(coordinator.filmTransportEngaged)
        coordinator.setTransport(.sound, engaged: true)
        XCTAssertEqual(coordinator.transportViews, [.playback, .sound])

        coordinator.setTransport(.playback, engaged: false)
        XCTAssertFalse(coordinator.filmTransportEngaged)
        XCTAssertEqual(coordinator.transportViews, [.sound])
        coordinator.setTransport(.sound, engaged: false)
        XCTAssertTrue(coordinator.transportViews.isEmpty)
    }

    func testABubbleUnderThePlayheadStaysLitUntilItIsPutOut() {
        let coordinator = AppCoordinator()
        coordinator.highlightBubbleItem(id: "line-1", type: "dialogue", sceneName: "The Room", hold: true)
        XCTAssertEqual(coordinator.highlightedBubbleItem?.id, "line-1")
        XCTAssertEqual(coordinator.heldBubbleHighlight, "line-1", "kept lit: whoever lit it puts it out")

        // An ordinary flash (a jump from the timeline or from Sound) takes over and is not held.
        coordinator.highlightBubbleItem(id: "line-2", type: "dialogue", sceneName: "The Room")
        XCTAssertEqual(coordinator.highlightedBubbleItem?.id, "line-2")
        XCTAssertNil(coordinator.heldBubbleHighlight)
    }
}
