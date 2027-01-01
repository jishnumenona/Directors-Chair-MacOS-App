// DC-0199: the live preview, run on an engine with no output device: the
// real effects compute what would be heard and the tests read it as
// samples. Nothing plays. (One test can exercise the real output path,
// turned right down; it runs only when asked for by name.)

import XCTest
@testable import DirectorsChairServices

final class VoicePreviewTests: XCTestCase {

    private let rate = 48_000.0

    private func preview(_ samples: [Float], sound: VoiceSound = .cleanVoice) throws -> VoicePreviewEngine {
        let preview = VoicePreviewEngine(output: .silent)
        preview.apply(sound)
        try preview.load(samples: samples)
        return preview
    }

    private func largestStep(_ samples: [Float]) -> Float {
        var step: Float = 0
        for i in 1..<samples.count { step = max(step, abs(samples[i] - samples[i - 1])) }
        return step
    }

    // MARK: Playing

    func testPlaysOnceReportsThePlaceAndStopsAtTheEnd() throws {
        let voice = VoiceFX.voiceLike(seconds: 3, sampleRate: rate)
        let preview = try preview(voice)
        var changes = 0
        preview.onChange = { _ in changes += 1 }
        XCTAssertTrue(preview.state.isLoaded)
        XCTAssertEqual(preview.state.durationSeconds, 3, accuracy: 1e-6)
        XCTAssertFalse(preview.state.isPlaying)
        XCTAssertNotNil(preview.state.gains, "the take was measured on loading")

        XCTAssertLessThan(VoiceFX.peakDB(try preview.pull(frames: 4_800)), -100, "silent until asked to play")
        preview.play()
        XCTAssertTrue(preview.state.isPlaying)
        let first = try preview.pull(frames: 48_000)
        XCTAssertGreaterThan(VoiceFX.rmsDB(first), -40)
        XCTAssertEqual(preview.state.positionSeconds, 1, accuracy: 0.02)
        _ = try preview.pull(frames: 48_000)
        XCTAssertEqual(preview.state.positionSeconds, 2, accuracy: 0.02)
        _ = try preview.pull(frames: 60_000)
        XCTAssertFalse(preview.state.isPlaying, "played once, it stops at the end")
        XCTAssertEqual(preview.state.positionSeconds, 3, accuracy: 1e-6)
        XCTAssertGreaterThan(changes, 3)

        preview.play()
        XCTAssertEqual(preview.state.positionSeconds, 0, "play after the end starts again from the top")
        XCTAssertGreaterThan(VoiceFX.rmsDB(try preview.pull(frames: 24_000)), -40)
    }

    func testLoopingWrapsAndCarriesOn() throws {
        let voice = VoiceFX.voiceLike(seconds: 2, sampleRate: rate)
        let preview = try preview(voice)
        preview.setLooping(true)
        preview.play()
        _ = try preview.pull(frames: 96_000)
        let again = try preview.pull(frames: 24_000)
        XCTAssertTrue(preview.state.isPlaying)
        XCTAssertEqual(preview.state.positionSeconds, 0.5, accuracy: 0.02)
        XCTAssertGreaterThan(VoiceFX.rmsDB(again), -40, "the second time round is there")

        // Switching looping off mid-way finishes this pass and stops.
        preview.setLooping(false)
        XCTAssertEqual(preview.state.positionSeconds, 0.5, accuracy: 0.03)
        _ = try preview.pull(frames: 96_000)
        XCTAssertFalse(preview.state.isPlaying)
    }

    func testPauseSeekAndResume() throws {
        let voice = VoiceFX.voiceLike(seconds: 3, sampleRate: rate)
        let preview = try preview(voice)
        preview.play()
        _ = try preview.pull(frames: 24_000)
        preview.pause()
        XCTAssertFalse(preview.state.isPlaying)
        XCTAssertEqual(preview.state.positionSeconds, 0.5, accuracy: 0.02)
        _ = try preview.pull(frames: 48_000)
        XCTAssertEqual(preview.state.positionSeconds, 0.5, accuracy: 0.02, "time does not move while paused")

        preview.seek(to: 2)
        XCTAssertEqual(preview.state.positionSeconds, 2, accuracy: 1e-6)
        preview.play()
        _ = try preview.pull(frames: 24_000)
        XCTAssertEqual(preview.state.positionSeconds, 2.5, accuracy: 0.02)

        preview.seek(to: 1)
        XCTAssertTrue(preview.state.isPlaying, "seeking while playing carries on from the new place")
        _ = try preview.pull(frames: 24_000)
        XCTAssertEqual(preview.state.positionSeconds, 1.5, accuracy: 0.02)

        preview.seek(to: 99)
        XCTAssertLessThanOrEqual(preview.state.positionSeconds, 3)
    }

    // MARK: Comparing

    func testComparingKeepsThePlaceAndTheStraightSideIsTheTake() throws {
        let bursts = VoiceFX.bursts(seconds: 4, sampleRate: rate)
        let preview = try preview(bursts)
        preview.setMatchesLoudness(false)
        preview.setLooping(true)
        preview.play()
        _ = try preview.pull(frames: 48_000)
        let before = preview.state.positionSeconds
        preview.setSide(.asRecorded)
        XCTAssertEqual(preview.state.positionSeconds, before, accuracy: 0.001, "the place does not jump")
        XCTAssertEqual(preview.rebuilds, 0)
        _ = try preview.pull(frames: 4_800)                       // the short cross-fade
        let straight = try preview.pull(frames: 96_000)           // heard from 1.1 s to 3.1 s
        // What is heard now is the take itself, at the place the effects side had reached.
        let expected = Array(bursts[52_800..<148_800])
        let lag = VoiceFX.lag(of: straight, behind: expected, within: 2_000)
        XCTAssertEqual(lag, 608, accuracy: 4, "late by exactly the effects' own delay, so both sides say the same thing at the same moment")
        let aligned = Array(straight[lag...])
        XCTAssertGreaterThan(VoiceFX.likeness(aligned, Array(expected.prefix(aligned.count))), 0.9999)
        XCTAssertEqual(VoiceFX.rmsDB(aligned), VoiceFX.rmsDB(Array(expected.prefix(aligned.count))), accuracy: 0.05, "at the take's true level")

        // Back to the effects: the same moment again, in the processed sound.
        preview.setSide(.withEffects)
        _ = try preview.pull(frames: 4_800)
        let processed = try preview.pull(frames: 38_400)          // 3.2 s to 4.0 s
        let lagBack = VoiceFX.lag(of: processed, behind: Array(bursts[153_600..<192_000]), within: 2_000)
        XCTAssertEqual(lagBack, 608, accuracy: 60)
    }

    func testTheSwitchIsACrossFadeNotAClick() throws {
        let tone = VoiceFX.sine(220, seconds: 4, sampleRate: rate, level: 0.25)
        var plain = VoiceSound(name: "Plain")
        plain.level.auto = false
        let preview = try preview(tone, sound: plain)
        preview.setMatchesLoudness(false)
        preview.setLooping(true)
        preview.play()
        let steady = try preview.pull(frames: 24_000)
        preview.setSide(.asRecorded)
        let across = try preview.pull(frames: 4_800)
        // A step of the tone itself is the largest step a clean signal makes;
        // a click would be far larger.
        XCTAssertLessThanOrEqual(largestStep(across), largestStep(steady) * 2.5)
        XCTAssertGreaterThan(VoiceFX.rmsDB(across), VoiceFX.rmsDB(steady) - 6, "no hole in the sound either")
    }

    func testStraightSideCanBeLoudnessMatched() throws {
        // Two tones that swell and fade: quiet, and not peaky, so it can be
        // raised all the way to the processed loudness.
        let even = (0..<192_000).map { i -> Float in
            let t = Double(i) / rate
            return Float(0.02 * (0.7 + 0.3 * sin(2 * .pi * 1.5 * t)) * (sin(2 * .pi * 220 * t) + sin(2 * .pi * 330 * t)))
        }
        let preview = try preview(even)
        preview.setLooping(true)
        preview.play()
        _ = try preview.pull(frames: 9_600)
        let effects = try XCTUnwrap(SoundMeasure.loudness(try preview.pull(frames: 192_000), sampleRate: rate))
        XCTAssertEqual(effects, -16, accuracy: 0.7, "the preview sits at the target like the file")

        preview.setSide(.asRecorded)
        XCTAssertTrue(preview.state.matchesLoudness, "matched unless switched off")
        _ = try preview.pull(frames: 9_600)
        let matched = try XCTUnwrap(SoundMeasure.loudness(try preview.pull(frames: 192_000), sampleRate: rate))
        XCTAssertEqual(matched, effects, accuracy: 0.7)

        preview.setMatchesLoudness(false)
        _ = try preview.pull(frames: 9_600)
        let own = try XCTUnwrap(SoundMeasure.loudness(try preview.pull(frames: 192_000), sampleRate: rate))
        XCTAssertEqual(own, try XCTUnwrap(SoundMeasure.loudness(even, sampleRate: rate)), accuracy: 0.2)
        XCTAssertLessThan(own, matched - 5)
    }

    func testMatchingNeverPushesTheTakesOwnPeaksPastTheCeiling() throws {
        // A peaky take 19 LU below the processed sound, with only 17 dB of
        // room under the ceiling: it is raised by the 17 and no further.
        let voice = VoiceFX.normalised(VoiceFX.voiceLike(seconds: 4, sampleRate: rate), peakDB: -18)
        let own = try XCTUnwrap(SoundMeasure.loudness(voice, sampleRate: rate))
        let preview = try preview(voice)
        preview.setSide(.asRecorded)
        preview.setLooping(true)
        preview.play()
        _ = try preview.pull(frames: 9_600)
        let heard = try preview.pull(frames: 192_000)
        XCTAssertEqual(VoiceFX.peakDB(heard), -1, accuracy: 0.05, "raised until its highest sample reaches the ceiling")
        XCTAssertEqual(try XCTUnwrap(SoundMeasure.loudness(heard, sampleRate: rate)), own + 17, accuracy: 0.2)

        // A processed sound quieter than the take turns the take down to match.
        let hot = VoiceFX.normalised(VoiceFX.voiceLike(seconds: 4, sampleRate: rate), peakDB: -0.5)
        var quiet = VoiceSound.cleanVoice
        quiet.targetLoudness = -30
        let second = try self.preview(hot, sound: quiet)
        second.setSide(.asRecorded)
        second.setLooping(true)
        second.play()
        _ = try second.pull(frames: 9_600)
        XCTAssertEqual(try XCTUnwrap(SoundMeasure.loudness(try second.pull(frames: 192_000), sampleRate: rate)), -30, accuracy: 0.7)
    }

    // MARK: Changing settings while playing

    func testKnobsAndSwitchesChangeTheSoundWithoutRebuildingOrClicking() throws {
        let tone = VoiceFX.sine(1_000, seconds: 6, sampleRate: rate, level: 0.1)
        var sound = VoiceSound(name: "Mine")
        sound.level.auto = false
        sound.tone = .init(on: true, presence: .init(frequencyHz: 1_000, gainDB: 0, widthOctaves: 1))
        let preview = try preview(tone, sound: sound)
        preview.setLooping(true)
        preview.play()
        _ = try preview.pull(frames: 24_000)
        let before = try preview.pull(frames: 24_000)

        sound.tone.presence.gainDB = 6
        preview.apply(sound)
        let across = try preview.pull(frames: 4_800)
        let after = try preview.pull(frames: 24_000)
        XCTAssertEqual(VoiceFX.rmsDB(after), VoiceFX.rmsDB(before) + 6, accuracy: 0.4, "the knob is heard")
        XCTAssertLessThanOrEqual(largestStep(across), largestStep(after) * 1.5, "and it does not click")

        sound.level.trimDB = -6
        preview.apply(sound)
        _ = try preview.pull(frames: 4_800)
        XCTAssertEqual(VoiceFX.rmsDB(try preview.pull(frames: 24_000)), VoiceFX.rmsDB(after) - 6, accuracy: 0.4)

        // Stages switched on and off while playing.
        sound.compressor = .init(on: true, amount: 1)
        sound.level.trimDB = 12
        preview.apply(sound)
        _ = try preview.pull(frames: 24_000)
        let squeezed = VoiceFX.rmsDB(try preview.pull(frames: 24_000))
        XCTAssertGreaterThan(preview.compressionDB, 1, "the compressor's own meter moves")
        sound.compressor.on = false
        preview.apply(sound)
        _ = try preview.pull(frames: 24_000)
        XCTAssertGreaterThan(VoiceFX.rmsDB(try preview.pull(frames: 24_000)), squeezed + 3, "compressor off: the tone is no longer held down")
        XCTAssertEqual(preview.compressionDB, 0)

        sound.character.kind = .telephone
        sound.echo = .init(on: true, timeSeconds: 0.2, repeats: 0.3, lowPassHz: 5_000, amount: 0.3)
        sound.deEss.on = true
        sound.cleanUp = .init(on: true, rumbleCutHz: 100)
        preview.apply(sound)
        XCTAssertGreaterThan(VoiceFX.rmsDB(try preview.pull(frames: 24_000)), -60)
        sound.character.kind = .radio
        preview.apply(sound)
        XCTAssertGreaterThan(VoiceFX.rmsDB(try preview.pull(frames: 24_000)), -60)
        sound.character.kind = .off
        sound.echo.on = false
        preview.apply(sound)
        XCTAssertGreaterThan(VoiceFX.rmsDB(try preview.pull(frames: 24_000)), -60)

        XCTAssertEqual(preview.rebuilds, 0, "none of that rebuilt the row of effects")
        XCTAssertTrue(preview.state.isPlaying)
        XCTAssertNil(preview.state.problem)
    }

    func testRoomIsolationAndPitchRebuildTheRowAndKeepThePlace() throws {
        let voice = VoiceFX.voiceLike(seconds: 4, sampleRate: rate)
        var sound = VoiceSound.cleanVoice
        let preview = try preview(voice, sound: sound)
        preview.setLooping(true)
        preview.play()
        _ = try preview.pull(frames: 48_000)

        sound.room = .init(on: true, kind: .largeHall, amount: 0.3)
        preview.apply(sound)
        XCTAssertEqual(preview.rebuilds, 1, "room on")
        XCTAssertEqual(preview.state.positionSeconds, 1, accuracy: 0.03, "the place is kept")
        XCTAssertTrue(preview.state.isPlaying)
        XCTAssertGreaterThan(VoiceFX.rmsDB(try preview.pull(frames: 48_000)), -40)
        XCTAssertEqual(preview.state.positionSeconds, 2, accuracy: 0.05)

        sound.room.kind = .cathedral
        sound.room.amount = 0.5
        preview.apply(sound)
        XCTAssertEqual(preview.rebuilds, 1, "another room, another amount: no rebuild")

        sound.cleanUp.voiceIsolation = 0.6
        preview.apply(sound)
        XCTAssertEqual(preview.rebuilds, 2, "voice isolation on")
        sound.cleanUp.voiceIsolation = 0.9
        preview.apply(sound)
        XCTAssertEqual(preview.rebuilds, 2, "more isolation: no rebuild")
        _ = try preview.pull(frames: 24_000)

        sound.character.pitchCents = 200
        preview.apply(sound)
        XCTAssertEqual(preview.rebuilds, 3, "pitch away from normal")
        sound.character.pitchCents = -150
        preview.apply(sound)
        XCTAssertEqual(preview.rebuilds, 3)
        XCTAssertGreaterThan(VoiceFX.rmsDB(try preview.pull(frames: 48_000)), -45)

        sound.room.on = false
        sound.cleanUp.voiceIsolation = 0
        sound.character.pitchCents = 0
        preview.apply(sound)
        XCTAssertEqual(preview.rebuilds, 4, "all three off at once is one rebuild")
        XCTAssertGreaterThan(VoiceFX.rmsDB(try preview.pull(frames: 48_000)), -40)
        XCTAssertNil(preview.state.problem)
    }

    func testAtAnotherSpeedTheSwitchReturnsToThePlaceReached() throws {
        let voice = VoiceFX.voiceLike(seconds: 4, sampleRate: rate)
        var fast = VoiceSound.cleanVoice
        fast.character.speed = 1.25
        let preview = try preview(voice, sound: fast)
        preview.play()
        _ = try preview.pull(frames: 48_000)
        XCTAssertEqual(preview.state.positionSeconds, 1.25, accuracy: 0.05, "a second of listening covers 1.25 s of the take")
        preview.setSide(.asRecorded)
        XCTAssertEqual(preview.state.positionSeconds, 1.25, accuracy: 0.05)
        _ = try preview.pull(frames: 48_000)
        XCTAssertEqual(preview.state.positionSeconds, 2.25, accuracy: 0.05, "the take itself plays at its own speed")
        preview.setSide(.withEffects)
        _ = try preview.pull(frames: 48_000)
        XCTAssertEqual(preview.state.positionSeconds, 3.5, accuracy: 0.06)
    }

    // MARK: What is heard is what is written

    func testThePreviewAndTheFileAreTheSameSound() throws {
        let voice = VoiceFX.voiceLike(seconds: 3, sampleRate: rate)
        for sound in [VoiceSound.cleanVoice, .warmNarrator, .telephone, .radio, .echo, .smallRoom] {
            let written = try VoiceRenderer.process(voice, sampleRate: rate, sound: sound, options: VoiceRenderOptions(sampleRate: rate))
            let preview = try preview(voice, sound: sound)
            XCTAssertEqual(preview.state.gains, written.gains, "\(sound.name): the same two gains")
            preview.play()
            let heard = try preview.pull(frames: voice.count + 4_800)
            let lag = VoiceFX.lag(of: heard, behind: written.samples, within: 2_400)
            let aligned = Array(heard[max(0, lag)...].prefix(voice.count - 4_800))
            let file = Array(written.samples.prefix(aligned.count))
            let likeness = VoiceFX.likeness(aligned, file)
            // A room is never twice the same (the reverb moves inside), so it is held to less.
            XCTAssertGreaterThan(likeness, sound.usesRoom ? 0.97 : 0.999, sound.name)
            XCTAssertEqual(VoiceFX.rmsDB(aligned), VoiceFX.rmsDB(file), accuracy: 0.1, sound.name)
            print(String(format: "[same sound] %@: likeness %.5f, level difference %+.3f dB, preview behind by %d frames", sound.name, likeness, VoiceFX.rmsDB(aligned) - VoiceFX.rmsDB(file), lag))
        }
    }

    func testAsRecordedPassesTheTakeThroughUntouched() throws {
        let voice = VoiceFX.normalised(VoiceFX.voiceLike(seconds: 2, sampleRate: rate), peakDB: -0.1)
        let preview = try preview(voice, sound: .asRecorded)
        XCTAssertEqual(preview.state.gains, VoiceGains())
        preview.play()
        let heard = try preview.pull(frames: voice.count)
        var worst: Float = 0
        for i in 0..<voice.count { worst = max(worst, abs(heard[i] - voice[i])) }
        XCTAssertLessThan(worst, 1e-5, "not even the limiter")
        XCTAssertEqual(preview.compressionDB, 0)
    }

    // MARK: Loading

    func testLoadingFromAFileAtTheAppsOwnRates() throws {
        let folder = VoiceFX.temporaryFolder()
        defer { try? FileManager.default.removeItem(at: folder) }
        for takeRate in [24_000.0, 44_100] {
            let file = try VoiceFX.write([VoiceFX.voiceLike(seconds: 2, sampleRate: takeRate)], sampleRate: takeRate,
                                         to: folder.appendingPathComponent("take-\(Int(takeRate)).wav"))
            let preview = VoicePreviewEngine(output: .silent)
            preview.apply(.warmNarrator)
            try preview.load(take: file)
            XCTAssertEqual(preview.state.durationSeconds, 2, accuracy: 0.001)
            preview.play()
            XCTAssertGreaterThan(VoiceFX.rmsDB(try preview.pull(frames: 48_000)), -40)
            preview.unload()
            XCTAssertFalse(preview.state.isLoaded)
            XCTAssertFalse(preview.state.isPlaying)
        }
        let preview = VoicePreviewEngine(output: .silent)
        XCTAssertThrowsError(try preview.load(take: folder.appendingPathComponent("gone.wav"))) { error in
            XCTAssertEqual(error.localizedDescription, "There is no file called “gone.wav” to read.")
        }
        XCTAssertFalse(preview.state.isLoaded)
        preview.play()                                              // nothing loaded: nothing happens
        preview.seek(to: 1)
        XCTAssertFalse(preview.state.isPlaying)
        XCTAssertThrowsError(try VoicePreviewEngine(output: .speakers).pull(frames: 10))
    }

    /// The real output path, turned right down, for half a second. Runs only
    /// when asked for: VOICEFX_REAL_OUTPUT=1 swift test --filter testRealOutputPathMuted
    func testRealOutputPathMuted() throws {
        guard ProcessInfo.processInfo.environment["VOICEFX_REAL_OUTPUT"] == "1" else {
            throw XCTSkip("starts the real output device (muted); run by hand")
        }
        let preview = VoicePreviewEngine(output: .speakers)
        preview.isMuted = true
        preview.apply(.cleanVoice)
        try preview.load(samples: VoiceFX.voiceLike(seconds: 2, sampleRate: rate))
        preview.setLooping(true)
        let started = Date()
        preview.play()
        XCTAssertNil(preview.state.problem)
        XCTAssertTrue(preview.state.isPlaying)
        RunLoop.main.run(until: Date().addingTimeInterval(0.5))
        let place = preview.state.positionSeconds
        print(String(format: "[real output, muted] after %.2f s the place is %.3f s; gains %@; measuring %@",
                     Date().timeIntervalSince(started), place, String(describing: preview.state.gains), String(describing: preview.state.isMeasuring)))
        XCTAssertGreaterThan(place, 0.3)
        XCTAssertLessThan(place, 0.6)
        preview.setSide(.asRecorded)
        var changed = VoiceSound.cleanVoice
        changed.room = .init(on: true, kind: .smallRoom, amount: 0.2)
        let rebuildStarted = Date()
        preview.apply(changed)
        let rebuildSeconds = Date().timeIntervalSince(rebuildStarted)
        RunLoop.main.run(until: Date().addingTimeInterval(0.3))
        print(String(format: "[real output, muted] rebuild took %.1f ms; place now %.3f s; rebuilds %d", rebuildSeconds * 1_000, preview.state.positionSeconds, preview.rebuilds))
        XCTAssertEqual(preview.rebuilds, 1)
        XCTAssertGreaterThan(preview.state.positionSeconds, place)
        preview.pause()
        XCTAssertFalse(preview.state.isPlaying)
        preview.unload()
    }

    // MARK: The stand-in

    func testScriptedPreviewBehavesLikeAPreviewWithNoSound() throws {
        let preview = ScriptedVoicePreview()
        var seen: [VoicePreviewState] = []
        preview.onChange = { seen.append($0) }
        preview.play()
        XCTAssertFalse(preview.state.isPlaying, "nothing loaded")

        preview.lengthOfTake = { $0.lastPathComponent == "bad.wav" ? nil : 4 }
        XCTAssertThrowsError(try preview.load(take: URL(fileURLWithPath: "/tmp/bad.wav")))
        try preview.load(take: URL(fileURLWithPath: "/tmp/line-012.wav"))
        XCTAssertEqual(preview.state.durationSeconds, 4)
        preview.apply(.largeHall)
        XCTAssertEqual(preview.state.gains, preview.scriptedGains)
        preview.play()
        preview.advance(by: 1.5)
        XCTAssertEqual(preview.state.positionSeconds, 1.5)
        preview.setSide(.asRecorded)
        XCTAssertEqual(preview.state.positionSeconds, 1.5, "comparing keeps the place")
        preview.advance(by: 3)
        XCTAssertFalse(preview.state.isPlaying, "once through, it stops at the end")
        XCTAssertEqual(preview.state.positionSeconds, 4)
        preview.setLooping(true)
        preview.play()
        preview.advance(by: 5)
        XCTAssertTrue(preview.state.isPlaying)
        XCTAssertEqual(preview.state.positionSeconds, 1)
        preview.pause()
        preview.seek(to: 2)
        preview.setMatchesLoudness(false)
        preview.apply(.asRecorded)
        XCTAssertEqual(preview.state.gains, VoiceGains())
        preview.unload()
        XCTAssertEqual(preview.log, ["load failed", "load line-012.wav", "apply Large hall", "play", "side asRecorded",
                                     "looping true", "play", "pause", "seek 2.0", "matches loudness false",
                                     "apply As recorded", "unload"])
        XCTAssertEqual(seen.last, preview.state)
        XCTAssertGreaterThan(seen.count, 8, "every change is announced")

        var fast = VoiceSound.cleanVoice
        fast.character.speed = 2
        let second = ScriptedVoicePreview()
        try second.load(take: URL(fileURLWithPath: "/tmp/a.wav"))
        second.apply(fast)
        second.play()
        second.advance(by: 1)
        XCTAssertEqual(second.state.positionSeconds, 2, "twice the speed covers twice the take")
    }
}
