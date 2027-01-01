// DC-0199: takes through the real effects macOS ships with, file to file.
// No microphone, nothing played: every sound here is made in memory.

import AVFoundation
import XCTest
@testable import DirectorsChairServices

final class VoiceRendererTests: XCTestCase {

    private var folder: URL!

    override func setUp() {
        folder = VoiceFX.temporaryFolder()
    }

    override func tearDown() {
        try? FileManager.default.removeItem(at: folder)
    }

    private func take(_ samples: [Float], rate: Double, name: String = "take.wav") throws -> URL {
        try VoiceFX.write([samples], sampleRate: rate, to: folder.appendingPathComponent(name))
    }

    private func out(_ name: String = "result.wav") -> URL { folder.appendingPathComponent(name) }

    private let ceiling = pow(10, -1.0 / 20)

    // MARK: As recorded

    func testAsRecordedIsTheTakeItself() throws {
        let source = try take(VoiceFX.voiceLike(seconds: 2, sampleRate: 24_000), rate: 24_000)
        let report = try VoiceRenderer.render(take: source, sound: .asRecorded, to: out())
        XCTAssertTrue(report.copiedAsItIs)
        XCTAssertEqual(try Data(contentsOf: out()), try Data(contentsOf: source), "byte for byte")
        XCTAssertEqual(report.result, report.source)
        XCTAssertEqual(report.passes, 0)
        XCTAssertEqual(report.tailSeconds, 0)

        // A loud take is not limited either: "not even the limiter".
        let hot = try take(VoiceFX.normalised(VoiceFX.voiceLike(seconds: 1, sampleRate: 24_000), peakDB: -0.1), rate: 24_000, name: "hot.wav")
        let hotReport = try VoiceRenderer.render(take: hot, sound: .asRecorded, to: out("hot-out.wav"))
        XCTAssertEqual(hotReport.result.samplePeakDB, -0.1, accuracy: 0.01)

        // In memory the samples come back untouched.
        let samples = VoiceFX.voiceLike(seconds: 1, sampleRate: 24_000)
        XCTAssertEqual(try VoiceRenderer.process(samples, sampleRate: 24_000, sound: .asRecorded).samples, samples)
    }

    // MARK: The seven sounds

    func testEveryOneClickSoundLandsOnLoudnessUnderTheCeilingInTheTakesOwnFormat() throws {
        let voice = VoiceFX.voiceLike(seconds: 6, sampleRate: 24_000)
        let source = try take(voice, rate: 24_000)
        for sound in VoiceSound.oneClick {
            let file = out("\(sound.name).wav")
            let report = try VoiceRenderer.render(take: source, sound: sound, to: file)
            let format = try VoiceFX.format(of: file)
            XCTAssertEqual(format.channels, 1, sound.name)
            XCTAssertEqual(format.bits, 16, sound.name)
            XCTAssertEqual(format.sampleRate, 24_000, sound.name)
            XCTAssertFalse(format.isFloat, sound.name)
            let loudness = try XCTUnwrap(report.result.loudness, sound.name)
            XCTAssertEqual(loudness, -16, accuracy: VoiceRenderer.loudnessTolerance, sound.name)
            XCTAssertTrue(report.reachedTarget, sound.name)
            XCTAssertLessThanOrEqual(pow(10, report.result.samplePeakDB / 20), ceiling, sound.name)
            XCTAssertLessThanOrEqual(report.passes, VoiceRenderer.maximumPasses, sound.name)
            if sound.ringsOn {
                XCTAssertGreaterThan(report.tailSeconds, 0.1, "\(sound.name) rings on")
                XCTAssertLessThanOrEqual(report.tailSeconds, 12, sound.name)
            } else {
                XCTAssertEqual(report.tailSeconds, 0, sound.name)
                XCTAssertEqual(try VoiceFX.read(file).channels[0].count, voice.count, "\(sound.name) is exactly as long as the take")
            }
            print(String(format: "[one-click 24 kHz] %@: %.2f LUFS, peak %.2f dBFS, tail %.2f s, level %+.1f dB, make-up %+.1f dB, %d passes, %.3f s",
                         sound.name, loudness, report.result.samplePeakDB, report.tailSeconds,
                         report.gains.levelDB, report.gains.makeUpDB, report.passes, report.workSeconds))
        }
    }

    func testOtherRatesAndTwoChannels() throws {
        for rate in [44_100.0, 48_000] {
            let voice = VoiceFX.voiceLike(seconds: 4, sampleRate: rate)
            let source = try take(voice, rate: rate, name: "take-\(Int(rate)).wav")
            let file = out("clean-\(Int(rate)).wav")
            let report = try VoiceRenderer.render(take: source, sound: .cleanVoice, to: file)
            let format = try VoiceFX.format(of: file)
            XCTAssertEqual(format.sampleRate, rate)
            XCTAssertEqual(format.channels, 1)
            XCTAssertEqual(try VoiceFX.read(file).channels[0].count, voice.count)
            XCTAssertEqual(try XCTUnwrap(report.result.loudness), -16, accuracy: VoiceRenderer.loudnessTolerance)
            XCTAssertLessThanOrEqual(pow(10, report.result.samplePeakDB / 20), ceiling)
        }

        // Two channels in (the voice in both): one channel out, same loudness as from one.
        let voice = VoiceFX.voiceLike(seconds: 4, sampleRate: 48_000)
        let stereo = try VoiceFX.write([voice, voice], sampleRate: 48_000, to: folder.appendingPathComponent("stereo.wav"))
        let report = try VoiceRenderer.render(take: stereo, sound: .smallRoom, to: out("stereo-out.wav"))
        XCTAssertEqual(report.source.channels, 2)
        XCTAssertEqual(report.result.channels, 1)
        XCTAssertEqual(try XCTUnwrap(report.result.loudness), -16, accuracy: VoiceRenderer.loudnessTolerance)

        // Asked for another rate and depth.
        let source = try take(VoiceFX.voiceLike(seconds: 2, sampleRate: 24_000), rate: 24_000)
        let asked = out("asked.wav")
        try VoiceRenderer.render(take: source, sound: .cleanVoice, to: asked,
                                 options: VoiceRenderOptions(sampleRate: 48_000, bitDepth: 24))
        let format = try VoiceFX.format(of: asked)
        XCTAssertEqual(format.sampleRate, 48_000)
        XCTAssertEqual(format.bits, 24)
        XCTAssertEqual(try VoiceFX.read(asked).channels[0].count, 96_000)
    }

    // MARK: Lining up

    func testResultLinesUpWithTheTakeWithinAMillisecond() throws {
        // Noise bursts: their place in time survives tone and compression.
        for rate in [24_000.0, 44_100, 48_000] {
            let bursts = VoiceFX.bursts(seconds: 4, sampleRate: rate)
            let millisecond = Int(rate / 1_000)
            for sound in [VoiceSound.cleanVoice, .warmNarrator, .smallRoom, .largeHall, .echo] {
                let result = try VoiceRenderer.process(bursts, sampleRate: rate, sound: sound)
                let lag = VoiceFX.lag(of: result.samples, behind: bursts, within: 40 * millisecond)
                XCTAssertLessThanOrEqual(abs(lag), millisecond, "\(sound.name) at \(Int(rate)) Hz is \(lag) frames out")
                XCTAssertGreaterThan(result.trimmedDelaySeconds, 0.005, "the effects' own delay was cut off")
                print("[line-up] \(sound.name) at \(Int(rate)) Hz: \(lag) frames (\(String(format: "%.3f", Double(lag) / rate * 1_000)) ms), cut \(String(format: "%.1f", result.trimmedDelaySeconds * 1_000)) ms")
            }
        }
    }

    func testBandLimitedSoundsStayWithinTwoMilliseconds() throws {
        // Telephone and Radio pass a narrow band, and steep filters hold the
        // sound back a little; that is their sound, not a delay to cut.
        let bursts = VoiceFX.bursts(seconds: 4, sampleRate: 24_000)
        for sound in [VoiceSound.telephone, .radio] {
            let result = try VoiceRenderer.process(bursts, sampleRate: 24_000, sound: sound)
            let lag = VoiceFX.lag(of: result.samples, behind: bursts, within: 960)
            XCTAssertLessThanOrEqual(abs(lag), 48, "\(sound.name) is \(lag) frames out")
            print("[line-up] \(sound.name) at 24000 Hz: \(lag) frames (\(String(format: "%.3f", Double(lag) / 24.0)) ms)")
        }
    }

    func testVoiceIsolationsHiddenDelayIsCutOff() throws {
        guard let spoken = VoiceFX.spoken(in: folder) else {
            throw XCTSkip("the system's say tool is not here to make a voice")
        }
        var sound = VoiceSound(name: "Isolated")
        sound.cleanUp = .init(on: true, rumbleCutHz: 0, voiceIsolation: 1)
        sound.level.auto = false
        let started = Date()
        let result = try VoiceRenderer.process(spoken.samples, sampleRate: spoken.sampleRate, sound: sound)
        let seconds = Date().timeIntervalSince(started)
        let lag = VoiceFX.lag(of: result.samples, behind: spoken.samples, within: 6_000)
        XCTAssertLessThanOrEqual(abs(lag), 48, "the isolated voice is \(lag) frames out at 48 kHz")
        XCTAssertEqual(result.trimmedDelaySeconds, Double(VoiceChain.isolationHiddenDelay + 96) / 48_000, accuracy: 1e-6,
                       "the hidden delay and the limiter's own")
        XCTAssertEqual(result.samples.count, spoken.samples.count)
        XCTAssertGreaterThan(VoiceFX.likeness(result.samples, spoken.samples), 0.8, "a clean voice comes through much as it went in")
        print("[isolation] \(String(format: "%.1f", Double(spoken.samples.count) / 48_000)) s of speech: lag \(lag) frames, likeness \(VoiceFX.likeness(result.samples, spoken.samples)), \(String(format: "%.2f", seconds)) s")

        // The same voice at 24 kHz, the rate of the app's generated takes.
        let half = try VoiceAudio.resample([spoken.samples], from: 48_000, to: 24_000)[0]
        let low = try VoiceRenderer.process(half, sampleRate: 24_000, sound: sound)
        XCTAssertLessThanOrEqual(abs(VoiceFX.lag(of: low.samples, behind: half, within: 3_000)), 24)
        XCTAssertEqual(low.samples.count, half.count)
    }

    // MARK: Tails

    func testRoomAndEchoRingOnUntilQuietAndCleanVoiceDoesNot() throws {
        let rate = 24_000.0
        // A voice that stops dead at the end, so any sound after it is tail.
        let voice = Array(VoiceFX.voiceLike(seconds: 3, sampleRate: rate).prefix(Int(2.9 * rate)))

        let clean = try VoiceRenderer.process(voice, sampleRate: rate, sound: .cleanVoice)
        XCTAssertEqual(clean.samples.count, voice.count)
        XCTAssertEqual(clean.tailFrames, 0)

        let hall = try VoiceRenderer.process(voice, sampleRate: rate, sound: .largeHall)
        let hallTail = Double(hall.tailFrames) / rate
        XCTAssertEqual(hall.takeFrames, voice.count)
        XCTAssertGreaterThan(hallTail, 1.0, "a large hall rings for seconds")
        XCTAssertLessThan(hallTail, 6.0)
        // The last tenth of a second is below the floor, and the very end is silent.
        XCTAssertLessThan(VoiceFX.peakDB(Array(hall.samples.suffix(Int(0.1 * rate)))), -69.5)
        XCTAssertLessThan(abs(hall.samples.last ?? 1), 1e-4)
        // …and the tenth before that was not: the tail was kept to the floor, not cut early.
        let before = Array(hall.samples.suffix(Int(0.2 * rate)).prefix(Int(0.1 * rate)))
        XCTAssertGreaterThan(VoiceFX.peakDB(before), -70.5)

        let small = try VoiceRenderer.process(voice, sampleRate: rate, sound: .smallRoom)
        XCTAssertLessThan(Double(small.tailFrames) / rate, hallTail, "a small room dies sooner than a hall")

        let echo = try VoiceRenderer.process(voice, sampleRate: rate, sound: .echo)
        XCTAssertGreaterThan(Double(echo.tailFrames) / rate, 0.5)
        XCTAssertLessThan(Double(echo.tailFrames) / rate, 4.0)
        print(String(format: "[tails] small room %.2f s, large hall %.2f s, echo %.2f s", Double(small.tailFrames) / rate, hallTail, Double(echo.tailFrames) / rate))
    }

    func testAnEchoThatWouldNeverEndIsCutAtTheLimit() throws {
        let rate = 24_000.0
        let voice = VoiceFX.voiceLike(seconds: 2, sampleRate: rate)
        var endless = VoiceSound.cleanVoice
        endless.echo = .init(on: true, timeSeconds: 1.5, repeats: 0.9, lowPassHz: 15_000, amount: 0.5)
        let capped = try VoiceRenderer.process(voice, sampleRate: rate, sound: endless)
        XCTAssertEqual(Double(capped.tailFrames) / rate, 12, accuracy: 0.001)
        XCTAssertGreaterThan(VoiceFX.peakDB(Array(capped.samples.suffix(Int(0.5 * rate)).prefix(Int(0.4 * rate)))), -40, "it was still ringing")
        XCTAssertLessThan(abs(capped.samples.last ?? 1), 0.002, "the cut end is faded, not chopped")

        let short = try VoiceRenderer.process(voice, sampleRate: rate, sound: endless,
                                              options: VoiceRenderOptions(maximumTailSeconds: 1.25))
        XCTAssertEqual(Double(short.tailFrames) / rate, 1.25, accuracy: 0.001)
    }

    // MARK: Level

    func testTrimMovesTheLoudnessAndMatchingOffLeavesTheTakesLevelAlone() throws {
        let rate = 24_000.0
        let voice = VoiceFX.normalised(VoiceFX.voiceLike(seconds: 5, sampleRate: rate), peakDB: -14)

        var louder = VoiceSound.cleanVoice
        louder.targetLoudness = -20
        louder.level.trimDB = 3
        XCTAssertEqual(try XCTUnwrap(VoiceRenderer.process(voice, sampleRate: rate, sound: louder).loudness), -17, accuracy: 0.5)

        // Asked for more than the limiter can give under the ceiling: it
        // stops pushing, says so, and still keeps every sample under.
        var tooLoud = VoiceSound.cleanVoice
        tooLoud.targetLoudness = -6
        let pushed = try VoiceRenderer.process(voice, sampleRate: rate, sound: tooLoud)
        XCTAssertFalse(pushed.reachedTarget)
        XCTAssertLessThan(try XCTUnwrap(pushed.loudness), -8)
        XCTAssertLessThanOrEqual(Double(SoundMeasure.samplePeak([pushed.samples])), ceiling)
        XCTAssertLessThanOrEqual(pushed.passes, VoiceRenderer.maximumPasses)
        print(String(format: "[limit] asked for -6 LUFS, got %.2f after %d passes with %+.1f dB make-up", pushed.loudness ?? 0, pushed.passes, pushed.gains.makeUpDB))

        var quieter = VoiceSound.cleanVoice
        quieter.targetLoudness = -23
        XCTAssertEqual(try XCTUnwrap(VoiceRenderer.process(voice, sampleRate: rate, sound: quieter).loudness), -23, accuracy: 0.5)

        // Everything off, level matching off: the take passes at its own level.
        var plain = VoiceSound(name: "Plain")
        plain.level.auto = false
        let passed = try VoiceRenderer.process(voice, sampleRate: rate, sound: plain)
        XCTAssertEqual(passed.gains, VoiceGains(levelDB: 0, makeUpDB: 0))
        XCTAssertEqual(passed.passes, 1)
        XCTAssertEqual(VoiceFX.rmsDB(passed.samples), VoiceFX.rmsDB(voice), accuracy: 0.1)
        // Alike, not identical: the hiss in this test sound sits at the very
        // top of a 24 kHz take's range, where the two changes of sample
        // rate around the effects take a little off.
        XCTAssertGreaterThan(VoiceFX.likeness(passed.samples, voice), 0.995)

        plain.level.trimDB = 6
        let raised = try VoiceRenderer.process(voice, sampleRate: rate, sound: plain)
        XCTAssertEqual(VoiceFX.rmsDB(raised.samples), VoiceFX.rmsDB(voice) + 6, accuracy: 0.2)
    }

    func testNoSampleIsAboveTheCeilingHoweverHardItIsPushed() throws {
        let rate = 24_000.0
        let voice = VoiceFX.normalised(VoiceFX.voiceLike(seconds: 4, sampleRate: rate), peakDB: -0.2)
        var hot = VoiceSound(name: "Hot")
        hot.level = .init(auto: false, trimDB: 12)
        let file = out("hot.wav")
        let report = try VoiceRenderer.render(take: try take(voice, rate: rate), sound: hot, to: file)
        XCTAssertLessThanOrEqual(pow(10, report.result.samplePeakDB / 20), ceiling)
        XCTAssertGreaterThan(report.result.samplePeakDB, -1.5, "held at the ceiling, not turned down wholesale")

        var lower = VoiceSound.radio
        lower.ceilingDB = -6
        lower.targetLoudness = -14
        let lowered = try VoiceRenderer.render(take: try take(voice, rate: rate, name: "again.wav"), sound: lower, to: out("lower.wav"))
        XCTAssertLessThanOrEqual(pow(10, lowered.result.samplePeakDB / 20), pow(10, -6.0 / 20))
    }

    // MARK: Pitch and speed

    func testSpeedChangesTheLengthAndPitchChangesTheNote() throws {
        let rate = 48_000.0
        var fast = VoiceSound(name: "Fast")
        fast.level.auto = false
        fast.character.speed = 1.25
        let voice = VoiceFX.voiceLike(seconds: 4, sampleRate: rate)
        let quick = try VoiceRenderer.process(voice, sampleRate: rate, sound: fast)
        XCTAssertEqual(Double(quick.samples.count) / rate, 4 / 1.25, accuracy: 0.001)
        XCTAssertGreaterThan(VoiceFX.rmsDB(Array(quick.samples.suffix(Int(0.5 * rate)))), -60, "the end of the take is there, not silence")

        var high = VoiceSound(name: "High")
        high.level.auto = false
        high.character.pitchCents = 300
        let tone = VoiceFX.sine(220, seconds: 3, sampleRate: rate, level: 0.3)
        let raised = try VoiceRenderer.process(tone, sampleRate: rate, sound: high)
        XCTAssertEqual(raised.samples.count, tone.count, "pitch alone keeps the length")
        let middle = Array(raised.samples[Int(rate)..<Int(2 * rate)])
        XCTAssertEqual(VoiceFX.pitch(of: middle, sampleRate: rate), 220 * pow(2, 300.0 / 1_200), accuracy: 2)
    }

    // MARK: Odd takes

    func testSilenceVeryShortAndAMinuteLong() throws {
        let rate = 24_000.0
        let silent = try VoiceRenderer.process([Float](repeating: 0, count: Int(rate)), sampleRate: rate, sound: .largeHall)
        XCTAssertEqual(VoiceFX.peakDB(silent.samples), SoundMeasure.silenceDB)
        XCTAssertNil(silent.loudness)
        XCTAssertEqual(silent.gains, VoiceGains())
        XCTAssertEqual(silent.tailFrames, 0)

        // A twentieth of a second: too short for the loudness blocks, still rendered.
        let blip = Array(VoiceFX.voiceLike(seconds: 1, sampleRate: rate)[2_400..<3_600])
        for sound in [VoiceSound.cleanVoice, .telephone, .echo] {
            let result = try VoiceRenderer.process(blip, sampleRate: rate, sound: sound)
            XCTAssertEqual(result.takeFrames, blip.count, sound.name)
            XCTAssertLessThanOrEqual(Double(SoundMeasure.samplePeak([result.samples])), ceiling, sound.name)
            XCTAssertGreaterThan(VoiceFX.peakDB(result.samples), -60, sound.name)
        }
        let one = try VoiceRenderer.process([0.5], sampleRate: rate, sound: .cleanVoice)
        XCTAssertEqual(one.samples.count, 1)

        // A minute of speech-like sound through every stage but isolation.
        let five = VoiceFX.voiceLike(seconds: 5, sampleRate: rate)
        let minute = Array((0..<12).map { _ in five }.joined())
        let started = Date()
        let long = try VoiceRenderer.process(minute, sampleRate: rate, sound: .largeHall)
        let seconds = Date().timeIntervalSince(started)
        XCTAssertEqual(long.takeFrames, minute.count)
        XCTAssertEqual(try XCTUnwrap(long.loudness), -16, accuracy: VoiceRenderer.loudnessTolerance)
        XCTAssertLessThanOrEqual(Double(SoundMeasure.samplePeak([long.samples])), ceiling)
        XCTAssertLessThan(seconds, 30, "a minute of sound takes seconds, not minutes")
        print(String(format: "[minute] 60 s through Large hall: %.2f s of work, %d passes, %.2f LUFS", seconds, long.passes, long.loudness ?? 0))
    }

    // MARK: Stopping and failing

    func testCancellingLeavesNoFile() throws {
        let source = try take(VoiceFX.voiceLike(seconds: 3, sampleRate: 24_000), rate: 24_000)
        var asked = 0
        XCTAssertThrowsError(try VoiceRenderer.render(take: source, sound: .largeHall, to: out()) {
            asked += 1
            return asked > 5
        }) { error in
            XCTAssertEqual(error as? VoiceRenderError, .cancelled)
            XCTAssertEqual(error.localizedDescription, "The sound was not made because it was cancelled.")
        }
        XCTAssertFalse(FileManager.default.fileExists(atPath: out().path))
        XCTAssertEqual(try FileManager.default.contentsOfDirectory(atPath: folder.path), ["take.wav"], "no half-written file is left behind")
    }

    func testCancellingTheBackgroundTask() async throws {
        let five = VoiceFX.voiceLike(seconds: 5, sampleRate: 24_000)
        let source = try take(Array((0..<12).map { _ in five }.joined()), rate: 24_000)
        let destination = out()
        let work = Task { try await VoiceRenderer.renderInBackground(take: source, sound: .largeHall, to: destination) }
        try await Task.sleep(nanoseconds: 20_000_000)
        work.cancel()
        do {
            _ = try await work.value
            XCTFail("the work should have stopped")
        } catch {
            XCTAssertEqual(error as? VoiceRenderError, .cancelled)
        }
        XCTAssertFalse(FileManager.default.fileExists(atPath: destination.path))

        let done = try await VoiceRenderer.renderInBackground(take: try take(VoiceFX.voiceLike(seconds: 1, sampleRate: 24_000), rate: 24_000, name: "short.wav"),
                                                              sound: .cleanVoice, to: destination)
        XCTAssertTrue(FileManager.default.fileExists(atPath: done.file.path))
    }

    func testFailuresArePlainSentences() throws {
        let missing = folder.appendingPathComponent("nowhere.wav")
        XCTAssertThrowsError(try VoiceRenderer.render(take: missing, sound: .cleanVoice, to: out())) { error in
            XCTAssertEqual(error.localizedDescription, "There is no file called “nowhere.wav” to read.")
        }
        let notSound = folder.appendingPathComponent("notes.wav")
        try Data("this is not sound".utf8).write(to: notSound)
        XCTAssertThrowsError(try VoiceRenderer.render(take: notSound, sound: .cleanVoice, to: out())) { error in
            XCTAssertEqual(error.localizedDescription, "“notes.wav” could not be read as sound.")
        }
        let source = try take(VoiceFX.voiceLike(seconds: 1, sampleRate: 24_000), rate: 24_000)
        let before = try Data(contentsOf: source)
        XCTAssertThrowsError(try VoiceRenderer.render(take: source, sound: .cleanVoice, to: source)) { error in
            XCTAssertEqual(error.localizedDescription, "The result cannot be written over the take itself. Give it another name.")
        }
        XCTAssertEqual(try Data(contentsOf: source), before, "the take is never changed")
        XCTAssertThrowsError(try VoiceRenderer.process([], sampleRate: 24_000, sound: .cleanVoice)) { error in
            XCTAssertEqual(error.localizedDescription, "There is no sound in the take.")
        }
    }

    func testAResultReplacesAnOlderOneAndTheTakeIsLeftAlone() throws {
        let source = try take(VoiceFX.voiceLike(seconds: 2, sampleRate: 24_000), rate: 24_000)
        let before = try Data(contentsOf: source)
        try VoiceRenderer.render(take: source, sound: .cleanVoice, to: out())
        let first = try Data(contentsOf: out())
        try VoiceRenderer.render(take: source, sound: .telephone, to: out())
        XCTAssertNotEqual(try Data(contentsOf: out()), first)
        XCTAssertEqual(try Data(contentsOf: source), before)
        XCTAssertEqual(try FileManager.default.contentsOfDirectory(atPath: folder.path).sorted(), ["result.wav", "take.wav"])
    }

    // MARK: The effects do what they are for

    func testEachStageChangesTheSoundTheWayItSays() throws {
        let rate = 48_000.0
        func through(_ change: (inout VoiceSound) -> Void, _ input: [Float]) throws -> [Float] {
            var sound = VoiceSound(name: "One stage")
            sound.level.auto = false
            change(&sound)
            return try VoiceRenderer.process(input, sampleRate: rate, sound: sound).samples
        }
        func steady(_ samples: [Float]) -> Double { VoiceFX.rmsDB(Array(samples[Int(rate)..<Int(2 * rate)])) }

        // Rumble cut at 80 Hz: a 40 Hz hum all but goes (24 dB an octave), a 1 kHz tone stays.
        let hum = VoiceFX.sine(40, seconds: 3, sampleRate: rate, level: 0.1)
        let tone = VoiceFX.sine(1_000, seconds: 3, sampleRate: rate, level: 0.1)
        XCTAssertLessThan(steady(try through({ $0.cleanUp = .init(on: true, rumbleCutHz: 80) }, hum)), steady(hum) - 20)
        XCTAssertEqual(steady(try through({ $0.cleanUp = .init(on: true, rumbleCutHz: 80) }, tone)), steady(tone), accuracy: 0.2)

        // Presence +6 dB at 4 kHz raises a 4 kHz tone by 6 and leaves 200 Hz alone.
        let high = VoiceFX.sine(4_000, seconds: 3, sampleRate: rate, level: 0.05)
        let low = VoiceFX.sine(200, seconds: 3, sampleRate: rate, level: 0.05)
        let lift: (inout VoiceSound) -> Void = { $0.tone = .init(on: true, presence: .init(frequencyHz: 4_000, gainDB: 6, widthOctaves: 1)) }
        XCTAssertEqual(steady(try through(lift, high)), steady(high) + 6, accuracy: 0.3)
        XCTAssertEqual(steady(try through(lift, low)), steady(low), accuracy: 0.3)

        // The compressor holds a loud tone down and leaves a quiet one alone.
        let loud = VoiceFX.sine(1_000, seconds: 3, sampleRate: rate, level: 0.5)          // −6 dBFS peak
        let soft = VoiceFX.sine(1_000, seconds: 3, sampleRate: rate, level: 0.01)         // −40 dBFS peak
        let squeeze: (inout VoiceSound) -> Void = { $0.compressor = .init(on: true, amount: 1) }
        XCTAssertLessThan(steady(try through(squeeze, loud)), steady(loud) - 10)
        XCTAssertEqual(steady(try through(squeeze, soft)), steady(soft), accuracy: 0.3)

        // De-ess turns down loud hiss above 6 kHz and leaves a loud low tone alone.
        let hiss = VoiceFX.sine(9_000, seconds: 3, sampleRate: rate, level: 0.3)
        let body = VoiceFX.sine(500, seconds: 3, sampleRate: rate, level: 0.3)
        XCTAssertLessThan(steady(try through({ $0.deEss.on = true }, hiss)), steady(hiss) - 6)
        XCTAssertEqual(steady(try through({ $0.deEss.on = true }, body)), steady(body), accuracy: 0.3)

        // Telephone passes 1 kHz and all but removes 100 Hz and 8 kHz.
        let phone: (inout VoiceSound) -> Void = { $0.character.kind = .telephone }
        let quiet100 = VoiceFX.sine(100, seconds: 3, sampleRate: rate, level: 0.05)
        let quiet8k = VoiceFX.sine(8_000, seconds: 3, sampleRate: rate, level: 0.05)
        let quiet1k = VoiceFX.sine(1_000, seconds: 3, sampleRate: rate, level: 0.05)
        XCTAssertLessThan(steady(try through(phone, quiet100)), steady(quiet100) - 20)
        XCTAssertLessThan(steady(try through(phone, quiet8k)), steady(quiet8k) - 20)
        XCTAssertGreaterThan(steady(try through(phone, quiet1k)), steady(quiet1k) - 6)

        // An echo puts a copy of a single burst 0.28 s later, quieter.
        var burst = [Float](repeating: 0, count: Int(2 * rate))
        for i in 0..<480 { burst[4_800 + i] = 0.5 * sin(Float(i) * 0.3) }
        let echoed = try through({ $0.echo = .init(on: true, timeSeconds: 0.28, repeats: 0, lowPassHz: 15_000, amount: 0.5) }, burst)
        let copy = Array(echoed[(4_800 + 13_440)..<(4_800 + 13_440 + 480)])
        XCTAssertGreaterThan(VoiceFX.peakDB(copy), -20)
        XCTAssertLessThan(VoiceFX.peakDB(Array(echoed[(4_800 + 6_000)..<(4_800 + 12_000)])), -50, "nothing between the burst and its echo")

        // A cathedral rings far longer than a small room.
        let click = Array(burst.prefix(Int(rate)))
        var sound = VoiceSound(name: "Room")
        sound.level.auto = false
        sound.room = .init(on: true, kind: .smallRoom, amount: 0.5)
        let small = try VoiceRenderer.process(click, sampleRate: rate, sound: sound)
        sound.room.kind = .cathedral
        let cathedral = try VoiceRenderer.process(click, sampleRate: rate, sound: sound)
        XCTAssertGreaterThan(cathedral.tailFrames, small.tailFrames + Int(rate), "the room chosen is the room heard")
        print(String(format: "[rooms] click through small room rings %.2f s, cathedral %.2f s", Double(small.tailFrames) / rate, Double(cathedral.tailFrames) / rate))
    }
}
