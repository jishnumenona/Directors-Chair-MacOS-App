//
//  SurfaceMergeTests.swift
//  DirectorsChairCoreTests
//
//  Audit 2026-08-28 P0: a surface's stale project copy must never revert
//  edits made elsewhere — only the fields it owns come back.
//

import XCTest
@testable import DirectorsChairCore

final class SurfaceMergeTests: XCTestCase {

    private func fixture() -> Project {
        var project = Project(name: "Film")
        let shot = Shot(uuid: "shot-1", shotId: 1, description: "Wide on the cottage", duration: 4)
        let line = Dialogue(uuid: "d-1", character: "Mara", text: "Run.", chronologyNumber: 1)
        let scene = Scene(uuid: "scene-1", name: "Cottage", description: "Dawn", dialogues: [line], shots: [shot])
        project.sequences = [Sequence(uuid: "seq-1", name: "Act 1", scenes: [scene])]
        return project
    }

    func testTimelineEditsComeBackAndNothingElseDoes() {
        let live0 = fixture()
        // The timeline took its copy here…
        var timelineCopy = live0
        // …then the user edited the schedule, the script and a shot description elsewhere.
        var live = live0
        live.budget = "$5,000"                                   // a production-side edit
        live.sequences[0].scenes[0].dialogues[0].text = "Run. Now."
        live.sequences[0].scenes[0].shots[0].description = "Wide on the cottage, storm coming"
        // Meanwhile the timeline moved the shot and the line and voiced it.
        timelineCopy.sequences[0].scenes[0].shots[0].timelinePosition = 12.5
        timelineCopy.sequences[0].scenes[0].shots[0].duration = 6
        timelineCopy.sequences[0].scenes[0].dialogues[0].manualStartTime = 3.25
        timelineCopy.sequences[0].scenes[0].dialogues[0].audioFilePath = "assets/audio/dialogues/d-1.wav"

        let merged = live.adoptingTimelineEdits(from: timelineCopy)
        XCTAssertEqual(merged.sequences[0].scenes[0].shots[0].timelinePosition, 12.5)
        XCTAssertEqual(merged.sequences[0].scenes[0].shots[0].duration, 6)
        XCTAssertEqual(merged.sequences[0].scenes[0].dialogues[0].manualStartTime, 3.25)
        XCTAssertEqual(merged.sequences[0].scenes[0].dialogues[0].audioFilePath, "assets/audio/dialogues/d-1.wav")
        XCTAssertEqual(merged.budget, "$5,000", "the production edit survives")
        XCTAssertEqual(merged.sequences[0].scenes[0].dialogues[0].text, "Run. Now.", "the script edit survives")
        XCTAssertEqual(merged.sequences[0].scenes[0].shots[0].description, "Wide on the cottage, storm coming")
    }

    /// Timeline trim (2026-08-29): the dragged size of every kind of block
    /// comes back with the timeline's other edits — and nothing else does.
    func testTimelineMergeCarriesTrimmedDurations() {
        var live = fixture()
        live.sequences[0].scenes[0].actions = [Action(uuid: "a-1", description: "She runs.", chronologyNumber: 2)]
        live.sequences[0].scenes[0].narrations = [Narration(uuid: "n-1", text: "Dawn breaks.", chronologyNumber: 3)]
        live.sequences[0].scenes[0].soundNotes = [SoundNote(uuid: "s-1", description: "Wind", chronologyNumber: 4)]
        var timelineCopy = live
        timelineCopy.sequences[0].scenes[0].dialogues[0].manualDuration = 4.2
        timelineCopy.sequences[0].scenes[0].actions[0].manualDuration = 1.5
        timelineCopy.sequences[0].scenes[0].actions[0].manualStartTime = 2.0
        timelineCopy.sequences[0].scenes[0].narrations[0].manualDuration = 6.0
        timelineCopy.sequences[0].scenes[0].soundNotes[0].manualDuration = 3.3
        live.sequences[0].scenes[0].actions[0].description = "She runs, fast."   // edited elsewhere meanwhile

        let scene = live.adoptingTimelineEdits(from: timelineCopy).sequences[0].scenes[0]
        XCTAssertEqual(scene.dialogues[0].manualDuration, 4.2)
        XCTAssertEqual(scene.actions[0].manualDuration, 1.5)
        XCTAssertEqual(scene.actions[0].manualStartTime, 2.0)
        XCTAssertEqual(scene.narrations[0].manualDuration, 6.0)
        XCTAssertEqual(scene.soundNotes[0].manualDuration, 3.3)
        XCTAssertEqual(scene.actions[0].description, "She runs, fast.", "the script edit survives")
    }

    /// DC-0190: a sound note moved on the Timeline is held against a line,
    /// and that comes back with the timeline's other edits.
    func testTimelineMergeCarriesWhereASoundNoteIsHeld() {
        var live = fixture()
        var pinned = SoundNote(uuid: "s-1", description: "Wind", chronologyNumber: 4)
        pinned.manualStartTime = 7
        live.sequences[0].scenes[0].soundNotes = [pinned]
        var timelineCopy = live
        timelineCopy.sequences[0].scenes[0].soundNotes[0].manualStartTime = nil
        timelineCopy.sequences[0].scenes[0].soundNotes[0].anchorId = "line-1"
        timelineCopy.sequences[0].scenes[0].soundNotes[0].anchorEdge = "start"
        timelineCopy.sequences[0].scenes[0].soundNotes[0].anchorOffset = 1.25
        live.sequences[0].scenes[0].soundNotes[0].description = "Wind, rising"   // edited elsewhere meanwhile

        let note = live.adoptingTimelineEdits(from: timelineCopy).sequences[0].scenes[0].soundNotes[0]
        XCTAssertEqual(note.anchorId, "line-1")
        XCTAssertEqual(note.anchorEdge, "start")
        XCTAssertEqual(note.anchorOffset, 1.25)
        XCTAssertNil(note.manualStartTime, "the pin it replaced is gone")
        XCTAssertEqual(note.description, "Wind, rising", "the edit made elsewhere survives")
    }

    func testTimelineMergeIgnoresScenesAndRowsThatNoLongerExist() {
        let live0 = fixture()
        var timelineCopy = live0
        timelineCopy.sequences[0].scenes[0].shots[0].timelinePosition = 1
        var live = live0
        live.sequences[0].scenes[0].shots = []               // the shot was deleted meanwhile
        live.sequences[0].scenes.append(Scene(uuid: "scene-2", name: "Later"))
        let merged = live.adoptingTimelineEdits(from: timelineCopy)
        XCTAssertTrue(merged.sequences[0].scenes[0].shots.isEmpty, "a deleted shot is not resurrected")
        XCTAssertEqual(merged.sequences[0].scenes.count, 2, "a scene added meanwhile stays")
    }

    func testShotsMergeReplacesOnlyTheScenesShots() {
        let live0 = fixture()
        var adapterCopy = live0
        var live = live0
        live.projectBudget = ProjectBudget(currency: "USD")
        live.sequences[0].scenes[0].description = "Dawn, storm coming"
        adapterCopy.sequences[0].scenes[0].shots.append(Shot(uuid: "shot-2", shotId: 2, description: "Insert"))
        adapterCopy.sequences[0].scenes[0].description = "stale"   // the adapter's copy predates the edit

        let merged = live.adoptingShots(from: adapterCopy)
        XCTAssertEqual(merged.sequences[0].scenes[0].shots.map(\.uuid), ["shot-1", "shot-2"])
        XCTAssertEqual(merged.sequences[0].scenes[0].description, "Dawn, storm coming", "not the adapter's stale copy")
        XCTAssertNotNil(merged.projectBudget, "the budget edit survives")
    }

    func testShotsMergeNeverResurrectsADeletedSceneButSeedsAnEmptyProject() {
        let live0 = fixture()
        var adapterCopy = live0
        adapterCopy.sequences[0].scenes.append(Scene(uuid: "scene-ghost", name: "Deleted meanwhile"))
        var live = live0
        let merged = live.adoptingShots(from: adapterCopy)
        XCTAssertEqual(merged.sequences[0].scenes.map(\.uuid), ["scene-1"])

        live.sequences = []
        let seeded = live.adoptingShots(from: adapterCopy)
        XCTAssertEqual(seeded.sequences.count, 1, "an empty project takes the shot list's structure")
    }
}
