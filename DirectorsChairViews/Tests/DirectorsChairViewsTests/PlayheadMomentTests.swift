// PlayheadMomentTests.swift
//
// N-047: every view shows what the timeline's playhead is over, and
// choosing something in a view moves the playhead to it. These pin the one
// lookup both directions rest on.

import Combine
import XCTest
@testable import DirectorsChairViews
@testable import DirectorsChairCore

@MainActor
final class PlayheadMomentTests: XCTestCase {

    private var timeline: TimelineViewModel!

    override func setUp() {
        super.setUp()
        timeline = TimelineViewModel()
    }

    override func tearDown() {
        timeline = nil
        super.tearDown()
    }

    /// Two scenes with the SAME name (names can repeat), each with two
    /// lines, an action between them, and a shot linked to each line.
    private func film() -> Project {
        func scene(_ tag: String, firstShot: Int) -> Scene {
            let one = Dialogue(character: "Iris", text: "One two three four five six.", chronologyNumber: 1)
            let beat = Action(description: "She waits.", chronologyNumber: 2)
            let two = Dialogue(character: "Kav", text: "Seven eight nine ten eleven twelve.", chronologyNumber: 3)
            var wide = Shot(shotId: firstShot)
            wide.linkedDialogueIds = [one.id]
            var close = Shot(shotId: firstShot + 1)
            close.linkedDialogueIds = [two.id]
            var made = Scene(name: "The Room", description: tag, dialogues: [one, two], actions: [beat])
            made.shots = [wide, close]
            return made
        }
        return Project(name: "Follow", characters: [Character(name: "Iris"), Character(name: "Kav")],
                       sequences: [Sequence(name: "Act", scenes: [scene("first", firstShot: 1), scene("second", firstShot: 3)])])
    }

    private func show(_ project: Project) {
        timeline.setProject(project)
        timeline.showGlobal()
    }

    func testThePlayheadKnowsItsSceneShotAndLine() throws {
        let project = film()
        show(project)
        let scenes = project.sequences[0].scenes
        let second = try XCTUnwrap(timeline.startTime(ofScene: scenes[1].uuid))
        XCTAssertGreaterThan(second, 0)

        // The very start: the first scene, its first line, the shot linked to that line.
        let opening = timeline.moment(at: 0.1)
        XCTAssertEqual(opening.sceneId, scenes[0].uuid)
        XCTAssertEqual(opening.dialogueId, scenes[0].dialogues[0].id)
        XCTAssertEqual(opening.shotId, scenes[0].shots[0].id)
        XCTAssertEqual(opening.shotNumber, 1)

        // The action between the lines.
        let beat = try XCTUnwrap(timeline.startTime(ofItem: scenes[0].actions[0].id))
        let waiting = timeline.moment(at: beat + 0.1)
        XCTAssertEqual(waiting.itemId, scenes[0].actions[0].id)
        XCTAssertEqual(waiting.itemKind, .action)
        XCTAssertNil(waiting.dialogueId, "nobody is speaking")

        // The second line of the first scene: its own shot.
        let reply = try XCTUnwrap(timeline.startTime(ofItem: scenes[0].dialogues[1].id))
        let replying = timeline.moment(at: reply + 0.1)
        XCTAssertEqual(replying.dialogueId, scenes[0].dialogues[1].id)
        XCTAssertEqual(replying.shotId, scenes[0].shots[1].id)

        // The second scene has the same name; it is still told apart.
        let later = timeline.moment(at: second + 0.1)
        XCTAssertEqual(later.sceneId, scenes[1].uuid)
        XCTAssertEqual(later.dialogueId, scenes[1].dialogues[0].id)
        XCTAssertEqual(later.shotId, scenes[1].shots[0].id)
        XCTAssertEqual(later.shotNumber, 3)
    }

    func testAShotALineAndASceneCanBeFoundOnTheTimeline() throws {
        let project = film()
        show(project)
        let scenes = project.sequences[0].scenes
        for scene in scenes {
            for shot in scene.shots {
                let start = try XCTUnwrap(timeline.startTime(ofShot: shot.id), "shot \(shot.shotId)")
                XCTAssertEqual(timeline.moment(at: start + 0.05).shotId, shot.id,
                               "going to a shot puts the playhead over that shot")
            }
            for line in scene.dialogues {
                let start = try XCTUnwrap(timeline.startTime(ofItem: line.id))
                XCTAssertEqual(timeline.moment(at: start + 0.05).dialogueId, line.id)
            }
        }
        XCTAssertNil(timeline.startTime(ofShot: "no such shot"))
        XCTAssertNil(timeline.startTime(ofItem: "no such line"))
        XCTAssertNil(timeline.startTime(ofScene: "no such scene"))
    }

    func testChoosingSomethingMovesThePlayheadAndTellsWhoeverIsPlaying() throws {
        let project = film()
        show(project)
        let shot = project.sequences[0].scenes[1].shots[1]
        let start = try XCTUnwrap(timeline.startTime(ofShot: shot.id))

        var told: [CGFloat] = []
        timeline.onPlayheadSeeked = { told.append($0) }
        var heard: [CGFloat] = []
        let listening = timeline.playheadSeeks.sink { heard.append($0) }
        defer { listening.cancel() }

        XCTAssertNil(timeline.playheadTime, "no playhead yet")
        timeline.seekPlayhead(to: start)
        XCTAssertEqual(timeline.playheadTime ?? -1, start, accuracy: 0.001)
        XCTAssertTrue(timeline.playheadActive)
        XCTAssertEqual(told, [start])
        XCTAssertEqual(heard, [start], "more than one listener can follow a seek")

        timeline.seekPlayhead(to: 99_999)
        XCTAssertEqual(timeline.playheadTime ?? -1, timeline.totalDuration, accuracy: 0.001, "never past the end of the film")
    }

    func testTheFollowerSpeaksOnlyWhenWhatIsUnderThePlayheadChanges() throws {
        let project = film()
        show(project)
        let scenes = project.sequences[0].scenes
        let follower = PlayheadFollower()
        follower.attach(to: timeline)
        XCTAssertTrue(follower.moment.isEmpty, "no playhead: nothing to follow")

        var changes = 0
        let counting = follower.$moment.dropFirst().sink { _ in changes += 1 }
        defer { counting.cancel() }

        // Sixty steps inside the first line: one change, not sixty.
        for step in 1...60 {
            timeline.playheadTime = CGFloat(step) * 0.005
            follower.refresh()
        }
        XCTAssertEqual(changes, 1)
        XCTAssertEqual(follower.moment.dialogueId, scenes[0].dialogues[0].id)

        let reply = try XCTUnwrap(timeline.startTime(ofItem: scenes[0].dialogues[1].id))
        timeline.playheadTime = reply + 0.1
        follower.refresh()
        XCTAssertEqual(follower.moment.dialogueId, scenes[0].dialogues[1].id)
        XCTAssertEqual(follower.moment.shotId, scenes[0].shots[1].id)

        timeline.playheadTime = nil
        follower.refresh()
        XCTAssertTrue(follower.moment.isEmpty, "the playhead was taken away")
    }

    func testTheFollowerHearsTheTimelineByItself() throws {
        let project = film()
        show(project)
        let follower = PlayheadFollower()
        follower.attach(to: timeline)
        let changed = expectation(description: "the follower noticed the playhead")
        let waiting = follower.$moment.dropFirst().first().sink { _ in changed.fulfill() }
        defer { waiting.cancel() }
        timeline.playheadTime = 0.2
        wait(for: [changed], timeout: 2)
        XCTAssertEqual(follower.moment.sceneId, project.sequences[0].scenes[0].uuid)
    }

    /// Two shots that begin together share a moment, and the lookup can
    /// name only one of them. A click on the other must still end with the
    /// clicked shot selected; the playhead moving on ends that.
    func testWhatWasChosenStaysChosenWhileThePlayheadRestsThere() throws {
        let project = film()
        show(project)
        let scene = project.sequences[0].scenes[0]
        timeline.shotLabels = [
            TimelineShotLabel(time: 0, duration: 4, shotName: "Shot 1", shotId: 1, sceneName: scene.name),
            TimelineShotLabel(time: 0, duration: 4, shotName: "Shot 2", shotId: 2, sceneName: scene.name)
        ]
        let follower = PlayheadFollower()
        follower.attach(to: timeline)

        for shot in scene.shots {
            XCTAssertTrue(follower.seek(toShot: shot.id))
            XCTAssertEqual(follower.moment.shotId, shot.id, "the shot that was clicked is the one shown")
            XCTAssertEqual(follower.moment.shotNumber, shot.shotId)
        }

        // The playhead moves on (the film plays): the lookup decides again.
        let unpinned = timeline.moment(at: 1).shotId
        timeline.playheadTime = 1
        follower.refresh()
        XCTAssertEqual(follower.moment.shotId, unpinned)
        // And coming back to the same time by another road does not bring the old choice back.
        timeline.playheadTime = 0
        follower.refresh()
        XCTAssertEqual(follower.moment.shotId, timeline.moment(at: 0).shotId)

        // A line chosen while an action shares its moment is the line shown.
        let action = scene.actions[0]
        let start = try XCTUnwrap(timeline.startTime(ofItem: action.id))
        XCTAssertTrue(follower.seek(toItem: action.id))
        XCTAssertEqual(follower.moment.itemId, action.id)
        XCTAssertEqual(follower.moment.itemKind, .action)
        XCTAssertEqual(timeline.playheadTime ?? -1, start, accuracy: 0.001)

        XCTAssertFalse(follower.seek(toShot: "no such shot"), "a shot that is not on the timeline moves nothing")
        XCTAssertEqual(timeline.playheadTime ?? -1, start, accuracy: 0.001)
    }

    func testWhereShotsOverlapTheOneThatBeganLastIsOnScreen() {
        let scene = Scene(name: "S", description: "")
        var a = Shot(shotId: 1), b = Shot(shotId: 2)
        a.duration = 0; b.duration = 0
        var owner = scene
        owner.shots = [a, b]
        let labels = [TimelineShotLabel(time: 0, duration: 6, shotName: "Shot 1", shotId: 1, sceneName: "S"),
                      TimelineShotLabel(time: 4, duration: 4, shotName: "Shot 2", shotId: 2, sceneName: "S")]
        let boundaries = [TimelineBoundary(time: 0, name: "S")]
        func shot(_ time: CGFloat) -> Int? {
            PlayheadMoment.at(time, segments: [], shotLabels: labels, sceneBoundaries: boundaries, scenes: [owner]).shotNumber
        }
        XCTAssertEqual(shot(2), 1)
        XCTAssertEqual(shot(5), 2, "both spans hold 5 s; the later one is on screen")
        XCTAssertEqual(shot(9), 2, "after the last span, the last shot stays")
    }
}
