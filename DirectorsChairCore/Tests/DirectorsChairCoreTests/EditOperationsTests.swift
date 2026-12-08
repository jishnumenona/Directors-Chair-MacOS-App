// DC-0137 Editor: the edit document and its tools — assembly, the four
// trims, speed, keyframes, effects, transitions, ducking, undo and saving.

import XCTest
@testable import DirectorsChairCore

@MainActor
final class EditOperationsTests: XCTestCase {
    private func ticks(_ seconds: Double) -> EditTicks { EditClock.ticks(seconds: seconds) }

    /// A session with two 10 s video sources (with sound), a 30 s music bed and a still.
    private func makeSession() -> EditSession {
        var doc = EditDocument(name: "Test")
        doc.sources = [
            EditSource(id: "a", kind: .video, name: "Shot A", path: "a.mov", duration: ticks(10), width: 1920, height: 1080, frameRate: 24, hasVideo: true, hasAudio: true, role: "footage"),
            EditSource(id: "b", kind: .video, name: "Shot B", path: "b.mov", duration: ticks(10), width: 1920, height: 1080, frameRate: 24, hasVideo: true, hasAudio: true, role: "footage"),
            EditSource(id: "m", kind: .audio, name: "Music", path: "m.m4a", duration: ticks(30), hasAudio: true, role: "music"),
            EditSource(id: "s", kind: .image, name: "Still", path: "s.png", width: 1000, height: 1000, hasVideo: true, role: "still"),
            EditSource(id: "t", kind: .text, name: "Scene 1", role: "script", text: "INT. KITCHEN - DAY")
        ]
        return EditSession(document: doc)
    }

    @discardableResult
    private func insert(_ session: EditSession, _ source: String, _ args: [String: EditValue] = [:]) throws -> EditValue {
        try session.perform("clip_insert", .object(["sourceId": .string(source)].merging(args) { _, new in new }))
    }

    private func video(_ session: EditSession) -> [EditClip] { session.document.videoTracks[0].clips }

    // MARK: Time

    func testFrameRatesDivideTheClockExactly() {
        XCTAssertEqual(EditFrameRate(fps: 23.976).ticksPerFrame, 10_010)
        XCTAssertEqual(EditFrameRate(fps: 29.97).ticksPerFrame, 8_008)
        XCTAssertEqual(EditFrameRate(fps: 24).ticksPerFrame, 10_000)
        XCTAssertEqual(EditFrameRate(fps: 25).ticksPerFrame, 9_600)
        XCTAssertEqual(EditFrameRate(fps: 59.94).ticksPerFrame, 4_004)
        let rate = EditFrameRate(fps: 24)
        XCTAssertEqual(rate.snap(ticks(1.02)), ticks(1) + 0, "1.02 s is nearer frame 24 than frame 25")
        XCTAssertEqual(EditFormat.timecode(ticks(61.5), rate: rate), "00:01:01:12")
    }

    // MARK: Assembly

    func testAppendPlacesPictureAndLinkedSound() throws {
        let session = makeSession()
        let result = try insert(session, "a", ["sourceIn": 2, "sourceOut": 6])
        let clip = video(session)[0]
        XCTAssertEqual(clip.start, 0)
        XCTAssertEqual(clip.duration, ticks(4))
        XCTAssertEqual(clip.sourceIn, ticks(2))
        let sound = session.document.audioTracks[0].clips[0]
        XCTAssertEqual(sound.linkId, clip.linkId)
        XCTAssertNotNil(clip.linkId)
        XCTAssertEqual(result["handles"]?["head"]?.doubleValue, 2)
        XCTAssertEqual(result["handles"]?["tail"]?.doubleValue, 4)
        try insert(session, "b", ["duration": 3])
        XCTAssertEqual(video(session)[1].start, ticks(4))
        XCTAssertEqual(session.document.duration, ticks(7))
    }

    func testInsertRipplesEveryUnlockedTrack() throws {
        let session = makeSession()
        try insert(session, "a", ["duration": 4])
        try session.perform("track_add", ["kind": "audio", "name": "Music"])
        try insert(session, "m", ["mode": "overwrite", "at": 0, "duration": 4,
                                  "trackId": .string(session.document.audioTracks[1].id)])
        try insert(session, "b", ["mode": "insert", "at": 2, "duration": 3])
        let clips = video(session)
        XCTAssertEqual(clips.map(\.start), [0, ticks(2), ticks(5)], "A is cut at 2 s, B sits in the gap, A's tail follows")
        XCTAssertEqual(clips[2].sourceIn, ticks(2), "the tail keeps playing from where it was cut")
        XCTAssertEqual(session.document.duration, ticks(7))
        for track in session.document.audioTracks {
            XCTAssertFalse(track.clips.contains { $0.start < ticks(5) && $0.end > ticks(2) && $0.sourceId != "b" },
                           "nothing but B's own sound occupies the inserted range")
        }
    }

    func testOverwriteReplacesWhatIsThere() throws {
        let session = makeSession()
        try insert(session, "a", ["duration": 6])
        try insert(session, "b", ["mode": "overwrite", "at": 2, "duration": 2, "withAudio": false])
        let clips = video(session)
        XCTAssertEqual(clips.map(\.sourceId), ["a", "b", "a"])
        XCTAssertEqual(clips.map(\.duration), [ticks(2), ticks(2), ticks(2)])
        XCTAssertEqual(session.document.duration, ticks(6), "an overwrite never changes the length")
    }

    func testInsertRefusesBadInputWithAUsefulMessage() throws {
        let session = makeSession()
        XCTAssertThrowsError(try insert(session, "zzz")) { error in
            XCTAssertTrue((error as? EditError)?.message.contains("sources_list") == true)
        }
        XCTAssertThrowsError(try insert(session, "a", ["sourceIn": 11])) { error in
            XCTAssertTrue((error as? EditError)?.message.contains("past the end") == true)
        }
        XCTAssertThrowsError(try insert(session, "a", ["mode": "overwrite"]))
        XCTAssertEqual(session.document.revision, 0, "a refused tool changes nothing")
    }

    func testStillsTitlesAndTextSources() throws {
        let session = makeSession()
        try insert(session, "a", ["duration": 5])
        try insert(session, "s")
        XCTAssertEqual(video(session)[1].duration, ticks(4), "a still defaults to four seconds")
        let title = try session.perform("clip_add_title", ["text": "CHAPTER ONE", "at": 1, "duration": 2, "y": 0.38])
        let place = try session.document.requireClip(title["clipId"]!.stringValue!)
        XCTAssertGreaterThan(place.track, 0, "a title lands on a track above the picture")
        XCTAssertEqual(session.document.tracks[place.track].clips[place.clip].transform.y, 0.38)
        let fromScript = try insert(session, "t", ["at": 3, "duration": 1])
        XCTAssertEqual(session.document.clip(fromScript["clipId"]!.stringValue!)?.title?.text, "INT. KITCHEN - DAY")
    }

    // MARK: Cut and delete

    func testCutSplitsPictureAndSoundAndRelinksTheRightHalves() throws {
        let session = makeSession()
        try insert(session, "a", ["duration": 6])
        let left = video(session)[0]
        let result = try session.perform("clip_split", ["at": 2.5, "clipId": .string(left.id)])
        XCTAssertEqual(result["cuts"]?.arrayValue?.count, 2)
        let clips = video(session)
        XCTAssertEqual(clips.count, 2)
        XCTAssertEqual(clips[1].sourceIn, ticks(2.5))
        let sounds = session.document.audioTracks[0].clips
        XCTAssertEqual(clips[1].linkId, sounds[1].linkId)
        XCTAssertNotEqual(clips[0].linkId, clips[1].linkId)
        XCTAssertThrowsError(try session.perform("clip_split", ["at": 99]))
    }

    func testLiftLeavesAGapAndExtractClosesIt() throws {
        let session = makeSession()
        try insert(session, "a", ["duration": 2])
        try insert(session, "b", ["duration": 2])
        try insert(session, "a", ["duration": 2, "sourceIn": 4])
        let middle = video(session)[1].id
        try session.perform("clip_delete", ["clipIds": [.string(middle)]])
        XCTAssertEqual(video(session).map(\.start), [0, ticks(4)], "lift leaves the gap")
        XCTAssertEqual(session.undo(), "Delete")
        XCTAssertEqual(video(session).count, 3)
        try session.perform("clip_delete", ["clipIds": [.string(middle)], "ripple": true])
        XCTAssertEqual(video(session).map(\.start), [0, ticks(2)], "extract closes it")
        XCTAssertEqual(session.document.audioTracks[0].clips.map(\.start), [0, ticks(2)], "sound stays in step")
    }

    func testRangeDeleteCutsAtTheEdges() throws {
        let session = makeSession()
        try insert(session, "a", ["duration": 4])
        try insert(session, "b", ["duration": 4])
        try session.perform("range_delete", ["from": 3, "to": 5])
        XCTAssertEqual(video(session).map(\.duration), [ticks(3), ticks(3)])
        XCTAssertEqual(session.document.duration, ticks(6))
        XCTAssertEqual(video(session)[1].sourceIn, ticks(1))
    }

    // MARK: Trims

    func testRippleTrimMovesWhatFollows() throws {
        let session = makeSession()
        try insert(session, "a", ["duration": 4])
        try insert(session, "b", ["duration": 4])
        let first = video(session)[0].id
        let result = try session.perform("clip_trim", ["clipId": .string(first), "edge": "end", "delta": -1, "mode": "ripple"])
        XCTAssertEqual(video(session)[0].duration, ticks(3))
        XCTAssertEqual(video(session)[1].start, ticks(3))
        XCTAssertEqual(session.document.audioTracks[0].clips[1].start, ticks(3))
        XCTAssertEqual(result["timelineDuration"]?.doubleValue, 7)
        XCTAssertEqual(result["handles"]?["tail"]?.doubleValue, 7)
    }

    func testRollMovesTheCutWithoutChangingLength() throws {
        let session = makeSession()
        try insert(session, "a", ["duration": 4])
        try insert(session, "b", ["sourceIn": 2, "duration": 4])
        let first = video(session)[0].id
        try session.perform("clip_trim", ["clipId": .string(first), "edge": "end", "delta": 1, "mode": "roll"])
        let clips = video(session)
        XCTAssertEqual(clips[0].duration, ticks(5))
        XCTAssertEqual(clips[1].start, ticks(5))
        XCTAssertEqual(clips[1].sourceIn, ticks(3))
        XCTAssertEqual(session.document.duration, ticks(8))
    }

    func testTrimStopsAtTheEndOfTheSourceAndSaysSo() throws {
        let session = makeSession()
        try insert(session, "a", ["sourceIn": 6, "duration": 3])
        let clip = video(session)[0].id
        let result = try session.perform("clip_trim", ["clipId": .string(clip), "edge": "end", "delta": 5])
        XCTAssertEqual(video(session)[0].duration, ticks(4), "only one more second of source exists")
        XCTAssertTrue(result["note"]?.stringValue?.contains("stopped it") == true)
    }

    func testSlipChangesTheFootageNotThePlace() throws {
        let session = makeSession()
        try insert(session, "a", ["sourceIn": 2, "duration": 3])
        let clip = video(session)[0]
        try session.perform("clip_slip", ["clipId": .string(clip.id), "delta": 1.5])
        XCTAssertEqual(video(session)[0].sourceIn, ticks(3.5))
        XCTAssertEqual(video(session)[0].start, clip.start)
        XCTAssertEqual(session.document.audioTracks[0].clips[0].sourceIn, ticks(3.5), "linked sound slips with it")
        try session.perform("clip_slip", ["clipId": .string(clip.id), "delta": 100])
        XCTAssertEqual(video(session)[0].sourceOut, ticks(10), "clamped to the end of the source")
    }

    func testSlideMovesAClipBetweenItsNeighbours() throws {
        let session = makeSession()
        try insert(session, "a", ["duration": 3, "withAudio": false])
        try insert(session, "s", ["duration": 2])
        try insert(session, "b", ["sourceIn": 3, "duration": 3, "withAudio": false])
        let middle = video(session)[1].id
        try session.perform("clip_slide", ["clipId": .string(middle), "delta": 1])
        let clips = video(session)
        XCTAssertEqual(clips.map(\.start), [0, ticks(4), ticks(6)])
        XCTAssertEqual(clips[0].duration, ticks(4))
        XCTAssertEqual(clips[2].sourceIn, ticks(4))
        XCTAssertEqual(session.document.duration, ticks(8))
    }

    func testSpeedChangesLengthAndRipples() throws {
        let session = makeSession()
        try insert(session, "a", ["duration": 4])
        try insert(session, "b", ["duration": 2])
        let first = video(session)[0].id
        try session.perform("clip_set_speed", ["clipId": .string(first), "speed": 2])
        XCTAssertEqual(video(session)[0].duration, ticks(2))
        XCTAssertEqual(video(session)[0].sourceDuration, ticks(4))
        XCTAssertEqual(video(session)[1].start, ticks(2))
        XCTAssertEqual(session.document.audioTracks[0].clips[0].speed, 2, accuracy: 0.0001)
        XCTAssertThrowsError(try session.perform("clip_set_speed", ["clipId": .string(first), "speed": 0]))
    }

    // MARK: Framing, motion, keyframes

    func testFramingToolsAndReset() throws {
        let session = makeSession()
        try insert(session, "a", ["duration": 4])
        let id = EditValue.string(video(session)[0].id)
        try session.perform("transform_resize", ["clipId": id, "scale": 1.5])
        try session.perform("transform_position", ["clipId": id, "x": 0.2, "y": -0.1])
        try session.perform("transform_rotate", ["clipId": id, "degrees": 12])
        try session.perform("transform_crop", ["clipId": id, "left": 0.1, "right": 0.1])
        try session.perform("transform_flip", ["clipId": id, "horizontal": true])
        try session.perform("transform_fit", ["clipId": id, "mode": "fill"])
        var transform = video(session)[0].transform
        XCTAssertEqual(transform.scale, 1.5)
        XCTAssertEqual(transform.x, 0.2)
        XCTAssertEqual(transform.rotation, 12)
        XCTAssertEqual(transform.cropLeft, 0.1)
        XCTAssertTrue(transform.flipHorizontal)
        XCTAssertEqual(transform.fit, .fill)
        XCTAssertThrowsError(try session.perform("transform_crop", ["clipId": id, "left": 0.6, "right": 0.6]))
        try session.perform("transform_reset", ["clipId": id])
        transform = video(session)[0].transform
        XCTAssertTrue(transform.isIdentity)
    }

    func testZoomTowardAFocusPointHoldsThatPointStill() throws {
        let session = makeSession()
        try insert(session, "a", ["duration": 4])
        let id = video(session)[0].id
        try session.perform("motion_zoom", ["clipId": .string(id), "from": 1, "to": 2, "focusX": 0.25, "ease": "linear"])
        let clip = video(session)[0]
        // The focus point sits at x + focus × scale; it must not move.
        for time in [ticks(0), ticks(2), ticks(4)] {
            let transform = clip.transform(at: time)
            XCTAssertEqual(transform.x + 0.25 * transform.scale, 0.25, accuracy: 1e-9)
        }
        XCTAssertEqual(clip.transform(at: ticks(2)).scale, 1.5, accuracy: 1e-9)
    }

    func testKeyframesInterpolateHoldAndEase() throws {
        let session = makeSession()
        try insert(session, "a", ["duration": 4])
        let id = EditValue.string(video(session)[0].id)
        try session.perform("keyframe_set", ["clipId": id, "property": "opacity", "time": 0, "value": 0])
        try session.perform("keyframe_set", ["clipId": id, "property": "opacity", "time": 2, "value": 1, "interpolation": "hold"])
        try session.perform("keyframe_set", ["clipId": id, "property": "opacity", "time": 3, "value": 0.2])
        let clip = video(session)[0]
        XCTAssertEqual(clip.value("opacity", at: ticks(1)), 0.5, accuracy: 1e-9)
        XCTAssertEqual(clip.value("opacity", at: ticks(2.5)), 1, accuracy: 1e-9, "hold keeps the value until the next keyframe")
        XCTAssertEqual(clip.value("opacity", at: ticks(3.5)), 0.2, accuracy: 1e-9)
        XCTAssertEqual(EditCurve.ease(0.5, .easeInOut), 0.5, accuracy: 1e-3)
        XCTAssertLessThan(EditCurve.ease(0.25, .easeIn), 0.25)
        XCTAssertGreaterThan(EditCurve.ease(0.25, .easeOut), 0.25)
        XCTAssertThrowsError(try session.perform("keyframe_set", ["clipId": id, "property": "nonsense", "time": 0, "value": 1])) { error in
            XCTAssertTrue((error as? EditError)?.message.contains("transform.scale") == true)
        }
        try session.perform("keyframe_remove", ["clipId": id, "property": "opacity"])
        XCTAssertFalse(video(session)[0].isAnimated)
    }

    // MARK: Effects and transitions

    func testEffectsValidateAgainstTheCatalogueAndCanBeKeyframed() throws {
        let session = makeSession()
        try insert(session, "a", ["duration": 4])
        let id = EditValue.string(video(session)[0].id)
        let added = try session.perform("effect_add", ["clipId": id, "type": "blur.gaussian", "params": ["radius": 0.02]])
        let effectId = added["effectId"]!.stringValue!
        XCTAssertThrowsError(try session.perform("effect_add", ["clipId": id, "type": "blur.gaussian", "params": ["radius": 9]])) { error in
            XCTAssertTrue((error as? EditError)?.message.contains("maximum") == true)
        }
        XCTAssertThrowsError(try session.perform("effect_add", ["clipId": id, "type": "nope"]))
        XCTAssertThrowsError(try session.perform("effect_add", ["clipId": id, "type": "color.lut"]), "a LUT effect needs its lut")
        try session.perform("keyframe_set", ["clipId": id, "property": .string("effect.\(effectId).radius"), "time": 0, "value": 0])
        try session.perform("keyframe_set", ["clipId": id, "property": .string("effect.\(effectId).radius"), "time": 4, "value": 0.04])
        let clip = video(session)[0]
        XCTAssertEqual(clip.params(of: clip.effects[0], at: ticks(2))["radius"]?.doubleValue ?? 0, 0.02, accuracy: 1e-9)
        try session.perform("color_grade", ["clipId": id, "exposure": 0.5, "saturation": 1.2])
        try session.perform("color_grade", ["clipId": id, "contrast": 1.1])
        let grade = video(session)[0].effects.first { $0.type == "color.grade" }
        XCTAssertEqual(grade?.params["exposure"]?.doubleValue, 0.5)
        XCTAssertEqual(grade?.params["contrast"]?.doubleValue, 1.1)
        XCTAssertEqual(video(session)[0].effects.filter { $0.type == "color.grade" }.count, 1, "grading twice updates the one grade")
        try session.perform("effect_remove", ["clipId": id, "effectId": .string(effectId)])
        XCTAssertNil(video(session)[0].keyframes["effect.\(effectId).radius"], "an effect's keyframes go with it")
    }

    func testTransitionNeedsHandlesAndShortensToFit() throws {
        let session = makeSession()
        try insert(session, "a", ["sourceIn": 0, "sourceOut": 10])        // no tail handle
        try insert(session, "b", ["sourceIn": 0, "duration": 4])
        let first = video(session)[0].id
        XCTAssertThrowsError(try session.perform("transition_add", ["clipId": .string(first), "edge": "end"])) { error in
            XCTAssertTrue((error as? EditError)?.message.contains("spare footage") == true)
        }
        // Give both sides a quarter-second of handle.
        try session.perform("clip_trim", ["clipId": .string(first), "edge": "end", "delta": -0.25, "mode": "ripple"])
        let second = video(session)[1].id
        try session.perform("clip_trim", ["clipId": .string(second), "edge": "start", "delta": 0.25, "mode": "ripple"])
        let added = try session.perform("transition_add", ["clipId": .string(first), "edge": "end", "type": "dissolve", "duration": 2])
        XCTAssertEqual(added["duration"]?.doubleValue, 0.5, "shortened to the half-second the handles allow")
        XCTAssertNotNil(added["note"])
        let track = session.document.videoTracks[0]
        let window = session.document.window(of: track.transitions[0], on: track)
        XCTAssertEqual(window?.start, track.clips[0].end - ticks(0.25))
        // Fades need no handles.
        let fade = try session.perform("transition_add", ["clipId": .string(first), "edge": "start", "duration": 1])
        XCTAssertEqual(fade["between"]?.stringValue, "fade in")
        // Moving a clip away drops the transition that joined it.
        try session.perform("clip_delete", ["clipIds": [.string(second)]])
        XCTAssertEqual(session.document.videoTracks[0].transitions.count, 1)
    }

    func testDuckingWritesVolumeKeyframesUnderTheVoice() throws {
        let session = makeSession()
        try session.perform("track_add", ["kind": "audio", "name": "Music"])
        let music = session.document.audioTracks[1].id, voice = session.document.audioTracks[0].id
        try insert(session, "m", ["trackId": .string(music), "duration": 20])
        try insert(session, "a", ["mode": "overwrite", "at": 5, "duration": 4, "audioTrackId": .string(voice)])
        let result = try session.perform("audio_duck", ["musicTrackId": .string(music), "voiceTrackId": .string(voice), "amountDb": -15])
        XCTAssertEqual(result["duckedClips"]?.intValue, 1)
        let clip = session.document.audioTracks[1].clips[0]
        XCTAssertEqual(clip.value("gainDb", at: ticks(1)), 0, accuracy: 1e-9)
        XCTAssertEqual(clip.value("gainDb", at: ticks(7)), -15, accuracy: 1e-9)
        XCTAssertEqual(clip.value("gainDb", at: ticks(15)), 0, accuracy: 1e-9)
        XCTAssertLessThan(clip.audioGain(at: ticks(7)), 0.2)
    }

    // MARK: Session

    func testBatchIsAtomicAndOneUndoStep() throws {
        let session = makeSession()
        try insert(session, "a", ["duration": 4])
        let id = EditValue.string(video(session)[0].id)
        let revision = session.document.revision
        XCTAssertThrowsError(try session.batch([
            ("transform_resize", ["clipId": id, "scale": 2]),
            ("clip_trim", ["clipId": "missing", "edge": "end", "delta": 1])
        ])) { error in
            XCTAssertTrue((error as? EditError)?.message.contains("Edit 2 of 2") == true)
        }
        XCTAssertEqual(video(session)[0].transform.scale, 1, "the first edit of a failed batch is not kept")
        XCTAssertEqual(session.document.revision, revision)
        let result = try session.batch([
            ("transform_resize", ["clipId": id, "scale": 2]),
            ("clip_update", ["clipId": id, "opacity": 0.5])
        ], label: "Punch in")
        XCTAssertEqual(result["results"]?.arrayValue?.count, 2)
        XCTAssertEqual(session.document.revision, revision + 1)
        XCTAssertEqual(session.undo(), "Punch in")
        XCTAssertEqual(video(session)[0].transform.scale, 1)
        XCTAssertEqual(video(session)[0].opacity, 1)
        XCTAssertEqual(session.redo(), "Punch in")
        XCTAssertEqual(video(session)[0].opacity, 0.5)
    }

    func testStaleRevisionAndRepeatedRequestAreHandled() throws {
        let session = makeSession()
        try insert(session, "a", ["duration": 4, "requestId": "r1"])
        try insert(session, "a", ["duration": 4, "requestId": "r1"])
        XCTAssertEqual(video(session).count, 1, "a retried request is applied once")
        XCTAssertThrowsError(try insert(session, "b", ["expectedRevision": 0])) { error in
            XCTAssertTrue((error as? EditError)?.message.contains("revision") == true)
        }
    }

    func testReadToolsDoNotChangeTheRevision() throws {
        let session = makeSession()
        try insert(session, "a", ["duration": 4])
        let revision = session.document.revision
        let state = try session.perform("timeline_get_state")
        XCTAssertEqual(state["tracks"]?.arrayValue?.count, 2)
        XCTAssertEqual(state["duration"]?.doubleValue, 4)
        let sources = try session.perform("sources_list", ["role": "footage"])
        XCTAssertEqual(sources["total"]?.intValue, 2)
        let tools = try session.perform("tools_list", ["kind": "transition"])
        XCTAssertTrue((tools["tools"]?.arrayValue?.count ?? 0) >= 15)
        XCTAssertEqual(session.document.revision, revision)
        XCTAssertFalse(session.changes.contains { $0.tools == ["timeline_get_state"] })
    }

    func testQualityCheckFindsGapsFlashFramesAndMissingMedia() throws {
        let session = makeSession()
        var empty = try session.perform("timeline_check")
        XCTAssertEqual(empty["ok"]?.boolValue, false)
        try insert(session, "a", ["duration": 2, "withAudio": false])
        try insert(session, "b", ["mode": "overwrite", "at": 3, "duration": 0.125, "withAudio": false])
        session.upsertSources([EditSource(id: "b", kind: .video, name: "Shot B", path: "b.mov", duration: ticks(10), hasVideo: true, missing: true)])
        empty = try session.perform("timeline_check")
        let kinds = Set(empty["issues"]?.arrayValue?.compactMap { $0["kind"]?.stringValue } ?? [])
        XCTAssertTrue(kinds.isSuperset(of: ["pictureGap", "flashFrame", "missingMedia"]), "\(kinds)")
        XCTAssertEqual(empty["shots"]?["count"]?.intValue, 2)
    }

    func testEveryCatalogueOperationIsImplementedAndSchemaIsValidJSON() throws {
        for spec in EditCatalog.operations {
            XCTAssertTrue(EditOperations.handled.contains(spec.id))
            var doc = EditDocument()
            do { _ = try EditOperations.perform(spec.id, .object([:]), on: &doc) }
            catch let error as EditError {
                XCTAssertFalse(error.message.contains("no edit tool called"), "\(spec.id) is in the catalogue but not implemented")
            }
            let schema = spec.inputSchema
            XCTAssertEqual(schema["type"]?.stringValue, "object")
            XCTAssertNoThrow(try JSONSerialization.jsonObject(with: schema.data()))
            XCTAssertFalse(spec.summary.isEmpty)
        }
        let ids = EditCatalog.all.map(\.id)
        XCTAssertEqual(ids.count, Set(ids).count, "tool ids are unique")
    }

    func testDocumentSavesAndReopens() throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("edit-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: folder) }
        let session = EditSession.open(projectFolder: folder, projectName: "Keeper")
        XCTAssertEqual(session.document.name, "Keeper")
        session.upsertSources([EditSource(id: "a", kind: .video, name: "A", path: "assets/a.mov", duration: ticks(10), hasVideo: true)])
        try session.perform("clip_insert", ["sourceId": "a", "duration": 3])
        try session.perform("motion_ken_burns", ["clipId": .string(session.document.videoTracks[0].clips[0].id)])
        let reopened = EditSession.open(projectFolder: folder, projectName: "ignored")
        XCTAssertEqual(reopened.document, session.document)
        XCTAssertEqual(reopened.url(for: reopened.document.sources[0])?.path, folder.appendingPathComponent("assets/a.mov").path)
    }
    // MARK: Speed ramps, reverse, pan, HDR setting

    func testSpeedRampKeepsTheClipInPlaceAndRedistributesItsSource() throws {
        let session = makeSession()
        try insert(session, "a", ["sourceIn": 0, "duration": 4])
        let id = video(session)[0].id
        // Normal for a second, then down to quarter speed.
        let result = try session.perform("clip_speed_ramp", ["clipId": .string(id), "points": [
            ["time": 0, "speed": 1, "interpolation": "linear"], ["time": 1, "speed": 1, "interpolation": "linear"],
            ["time": 2, "speed": 0.25, "interpolation": "linear"], ["time": 4, "speed": 0.25]
        ]])
        let clip = video(session)[0]
        XCTAssertEqual(clip.start, 0)
        XCTAssertEqual(clip.duration, ticks(4))
        XCTAssertTrue(clip.isRamped)
        // 1 s at 1x + 1 s from 1x to 0.25x (0.625) + 2 s at 0.25x (0.5) = 2.125 s of source.
        XCTAssertEqual(EditClock.seconds(clip.sourceDuration), 2.125, accuracy: 0.01)
        XCTAssertEqual(result["averageSpeed"]?.doubleValue ?? 0, 2.125 / 4, accuracy: 0.005)
        XCTAssertEqual(EditClock.seconds(clip.sourceOffset(at: ticks(1))), 1.0, accuracy: 0.01)
        XCTAssertEqual(EditClock.seconds(clip.sourceOffset(at: ticks(2))), 1.625, accuracy: 0.01)
        XCTAssertEqual(clip.speed(at: ticks(0.5)), 1, accuracy: 0.02)
        XCTAssertEqual(clip.speed(at: ticks(3)), 0.25, accuracy: 0.02)
        // The linked sound follows.
        XCTAssertTrue(session.document.audioTracks[0].clips[0].isRamped)
        // The table is monotonic and ends exactly on the source range.
        let table = clip.speedTable(step: ticks(0.1))
        XCTAssertEqual(table.first?.offset, 0)
        XCTAssertEqual(table.last?.local, clip.duration)
        XCTAssertEqual(table.last?.offset, clip.sourceDuration)
        XCTAssertTrue(zip(table, table.dropFirst()).allSatisfy { $0.offset <= $1.offset && $0.local < $1.local })
    }

    func testSplittingARampedClipDoesNotJump() throws {
        let session = makeSession()
        try insert(session, "a", ["sourceIn": 0, "duration": 4])
        let id = video(session)[0].id
        try session.perform("clip_speed_ramp", ["clipId": .string(id), "points": [
            ["time": 0, "speed": 2, "interpolation": "linear"], ["time": 4, "speed": 0.5]
        ]])
        let whole = video(session)[0]
        let at = whole.sourceOffset(at: ticks(1.5))
        let later = whole.sourceOffset(at: ticks(3))
        try session.perform("clip_split", ["clipId": .string(id), "at": 1.5])
        let left = video(session)[0], right = video(session)[1]
        XCTAssertEqual(left.sourceOut, right.sourceIn)
        XCTAssertEqual(right.sourceIn - whole.sourceIn, at)
        XCTAssertEqual(right.sourceOut, whole.sourceOut)
        // A moment inside the right half still shows the same source frame.
        let drift = abs((right.sourceIn + right.sourceOffset(at: ticks(1.5))) - (whole.sourceIn + later))
        XCTAssertLessThan(EditClock.seconds(drift), 0.02)
    }

    func testSpeedRampIsRefusedWhenTheSourceRunsOut() throws {
        let session = makeSession()
        try insert(session, "a", ["sourceIn": 6, "duration": 4])
        let id = video(session)[0].id
        XCTAssertThrowsError(try session.perform("clip_speed_ramp", ["clipId": .string(id), "points": [
            ["time": 0, "speed": 1], ["time": 4, "speed": 4]
        ]])) { error in
            XCTAssertTrue((error as? EditError)?.message.contains("only 4.00 s is left") ?? false, "\(error)")
        }
        XCTAssertFalse(video(session)[0].isRamped)
        // An empty list removes a ramp.
        try session.perform("clip_speed_ramp", ["clipId": .string(id), "points": [["time": 0, "speed": 1], ["time": 4, "speed": 0.5]]])
        try session.perform("clip_speed_ramp", ["clipId": .string(id), "points": []])
        XCTAssertFalse(video(session)[0].isRamped)
    }

    func testReverseShowsTheSameStretchFromTheOtherEnd() throws {
        let session = makeSession()
        try insert(session, "a", ["sourceIn": 2, "sourceOut": 5])
        let id = video(session)[0].id
        let result = try session.perform("clip_reverse", ["clipId": .string(id)])
        XCTAssertEqual(result["reversed"]?.boolValue, true)
        var clip = video(session)[0]
        XCTAssertTrue(clip.isReversed)
        // Source is 10 s: [2, 5] forwards is [5, 8] counted from the end.
        XCTAssertEqual(clip.sourceIn, ticks(5))
        XCTAssertEqual(clip.sourceOut, ticks(8))
        XCTAssertTrue(session.document.audioTracks[0].clips[0].isReversed)
        // Handles follow the reversed reading: 5 s before, 2 s after.
        let detail = try session.perform("clip_get", ["clipId": .string(id)])
        XCTAssertEqual(detail["handles"]?["tail"]?.doubleValue, 2)
        XCTAssertEqual(detail["reversed"]?.boolValue, true)
        try session.perform("clip_reverse", ["clipId": .string(id)])
        clip = video(session)[0]
        XCTAssertFalse(clip.isReversed)
        XCTAssertEqual(clip.sourceIn, ticks(2))
        XCTAssertThrowsError(try { () throws -> Void in
            try self.insert(session, "s", ["duration": 2])
            try session.perform("clip_reverse", ["clipId": .string(self.video(session)[1].id)])
        }())
    }

    func testPanIsSetClampedAndKeyframable() throws {
        let session = makeSession()
        try insert(session, "a", ["duration": 4])
        let sound = session.document.audioTracks[0].clips[0].id
        try session.perform("audio_pan", ["clipId": .string(sound), "pan": -3])
        XCTAssertEqual(session.document.clip(sound)?.pan, -1)
        try session.perform("keyframe_set", ["clipId": .string(sound), "property": "pan", "time": 0, "value": -1])
        try session.perform("keyframe_set", ["clipId": .string(sound), "property": "pan", "time": 4, "value": 1])
        XCTAssertEqual(session.document.clip(sound)?.value("pan", at: ticks(2)) ?? 9, 0, accuracy: 0.001)
    }

    func testDynamicRangeSettingAndOldDocumentsStillOpen() throws {
        let session = makeSession()
        XCTAssertFalse(session.document.settings.isHDR)
        let result = try session.perform("timeline_set_settings", ["dynamicRange": "hlg"])
        XCTAssertEqual(result["settings"]?["dynamicRange"]?.stringValue, "hlg")
        XCTAssertTrue(session.document.settings.isHDR)
        XCTAssertThrowsError(try session.perform("timeline_set_settings", ["dynamicRange": "dolby"]))
        // A document written before these fields existed decodes with the defaults.
        try insert(session, "a", ["duration": 2])
        var value = try EditValue.parse(JSONEncoder().encode(session.document))
        if case .object(var root) = value, case .object(var settings)? = root["settings"] {
            settings["dynamicRange"] = nil
            root["settings"] = .object(settings)
            value = .object(root)
        }
        let old = try JSONDecoder().decode(EditDocument.self, from: value.data())
        XCTAssertEqual(old.settings.range, "sdr")
        XCTAssertFalse(old.allClips[0].isReversed)
        XCTAssertNil(old.allClips[0].stabilization)
    }
}
