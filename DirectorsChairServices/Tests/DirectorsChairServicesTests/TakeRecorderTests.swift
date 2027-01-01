// DC-0199: recording, as far as it can be proved without a microphone. No
// input device is opened and no permission is asked for anywhere in this
// file: sound is handed to the same code a microphone would feed. The one
// exception is `testARealInputStaysOpen`, which is skipped unless a person
// names an input for it.

import AVFoundation
import XCTest
@testable import DirectorsChairServices

final class TakeRecorderTests: XCTestCase {

    private var folder: URL!

    override func setUp() {
        folder = VoiceFX.temporaryFolder()
    }

    override func tearDown() {
        try? FileManager.default.removeItem(at: folder)
    }

    private func file(_ name: String = "take.wav") -> URL { folder.appendingPathComponent(name) }

    // MARK: Meter arithmetic

    func testAHandOverIsCutIntoHundredthsOfASecond() {
        var meter = TakeMeter(sampleRate: 48_000)
        XCTAssertEqual(meter.framesPerSlice, 480)
        // A tenth of a second, as the system hands it over: ten readings.
        let tone = VoiceFX.sine(1_000, seconds: 0.1, sampleRate: 48_000, level: 0.5)
        let readings = meter.take(tone)
        XCTAssertEqual(readings.count, 10)
        for (index, reading) in readings.enumerated() {
            XCTAssertEqual(reading.timeSeconds, Double(index) * 0.01, accuracy: 1e-9)
            XCTAssertEqual(reading.peakDB, -6.02, accuracy: 0.05)
            XCTAssertEqual(reading.rmsDB, -9.03, accuracy: 0.05)
            XCTAssertEqual(reading.high, 0.5, accuracy: 0.01)
            XCTAssertEqual(reading.low, -0.5, accuracy: 0.01)
            XCTAssertFalse(reading.clipped)
        }
        XCTAssertEqual(meter.framesRead, 4_800)
        XCTAssertEqual(meter.peakDB, -6.02, accuracy: 0.05)

        // Other rates: 44.1 kHz slices are 441 frames, 24 kHz slices 240.
        XCTAssertEqual(TakeMeter(sampleRate: 44_100).framesPerSlice, 441)
        XCTAssertEqual(TakeMeter(sampleRate: 24_000).framesPerSlice, 240)
        XCTAssertEqual(TakeMeter(sampleRate: 96_000).framesPerSlice, 960)
    }

    func testPartSlicesWaitForTheNextHandOver() {
        var meter = TakeMeter(sampleRate: 1_000)                     // 10 frames a slice
        XCTAssertEqual(meter.take([Float](repeating: 0.1, count: 7)).count, 0)
        let two = meter.take([Float](repeating: 0.2, count: 15))     // 22 so far: two slices, 2 left
        XCTAssertEqual(two.count, 2)
        XCTAssertEqual(two[0].high, 0.2, "the first slice holds the 0.1s and three 0.2s")
        XCTAssertEqual(two[0].low, 0.1)
        XCTAssertEqual(two[1].timeSeconds, 0.01, accuracy: 1e-9)
        let last = meter.finish()
        XCTAssertEqual(last.count, 1, "the two frames left over make a last, short slice")
        XCTAssertEqual(last[0].timeSeconds, 0.02, accuracy: 1e-9)
        XCTAssertEqual(meter.finish().count, 0)
        XCTAssertEqual(meter.framesRead, 22)
        XCTAssertEqual(meter.take([]).count, 0)
    }

    func testSilenceReadsAsTheFloor() {
        var meter = TakeMeter(sampleRate: 48_000)
        let reading = meter.take([Float](repeating: 0, count: 480))[0]
        XCTAssertEqual(reading.peakDB, TakeMeter.floorDB)
        XCTAssertEqual(reading.rmsDB, TakeMeter.floorDB)
        XCTAssertEqual(reading.heldPeakDB, TakeMeter.floorDB)
        XCTAssertEqual(reading.low, 0)
        XCTAssertEqual(reading.high, 0)
    }

    func testHeldPeakStaysThenFalls() {
        var meter = TakeMeter(sampleRate: 1_000)                     // 10 ms slices
        meter.holdSeconds = 0.05
        meter.fallDBPerSecond = 100                                  // 1 dB a slice
        let loud = meter.take([Float](repeating: 0.5, count: 10))[0]
        XCTAssertEqual(loud.heldPeakDB, -6.02, accuracy: 0.01)
        // Quiet from here: the line stays for 50 ms, then falls 1 dB a slice.
        let quiet = meter.take([Float](repeating: 0.001, count: 120))
        XCTAssertEqual(quiet.count, 12)
        for reading in quiet.prefix(5) { XCTAssertEqual(reading.heldPeakDB, -6.02, accuracy: 0.01) }
        XCTAssertEqual(quiet[5].heldPeakDB, -7.02, accuracy: 0.01)
        XCTAssertEqual(quiet[11].heldPeakDB, -13.02, accuracy: 0.01)
        XCTAssertEqual(quiet[11].peakDB, -60, accuracy: 0.01, "the bar itself follows the sound at once")
        // A louder moment takes the line straight up again, and it never falls below the sound.
        let louder = meter.take([Float](repeating: 0.9, count: 10))[0]
        XCTAssertEqual(louder.heldPeakDB, 20 * log10(0.9), accuracy: 0.01)
        var long = TakeMeter(sampleRate: 1_000)
        long.holdSeconds = 0
        long.fallDBPerSecond = 1_000
        _ = long.take([Float](repeating: 0.5, count: 10))
        let steady = long.take([Float](repeating: 0.25, count: 100)).last!
        XCTAssertEqual(steady.heldPeakDB, -12.04, accuracy: 0.01)
    }

    func testClippingLatchesUntilCleared() {
        var meter = TakeMeter(sampleRate: 1_000)
        XCTAssertFalse(meter.take([Float](repeating: 0.99, count: 10))[0].clipped)
        var spike = [Float](repeating: 0.1, count: 10)
        spike[4] = -1.0
        XCTAssertTrue(meter.take(spike)[0].clipped, "one sample at full level is enough, either way up")
        XCTAssertTrue(meter.take([Float](repeating: 0.1, count: 10))[0].clipped, "and it stays lit")
        XCTAssertTrue(meter.clipped)
        meter.clearClipped()
        XCTAssertFalse(meter.take([Float](repeating: 0.1, count: 10))[0].clipped)
        XCTAssertEqual(meter.peakDB, 0, accuracy: 0.001, "the take's highest sample is remembered all the same")
    }

    // MARK: Pacing

    func testReadingsComeOutAtThePaceTheyWereRecorded() {
        var meter = TakeMeter(sampleRate: 48_000)
        var feed = SmoothFeed()
        let tenth = [Float](repeating: 0.1, count: 4_800)
        var shown: [Int] = []
        var total = 0
        // Three hand-overs a tenth of a second apart; the display asks sixty times a second.
        for handOver in 0..<3 {
            let arrives = Double(handOver) * 0.1
            feed.push(meter.take(tenth), now: arrives)
            for frame in 0..<6 {
                let out = feed.pull(now: arrives + Double(frame) / 60)
                shown.append(out.count)
                total += out.count
            }
        }
        XCTAssertLessThanOrEqual(shown.max() ?? 99, 3, "never ten at once: \(shown)")
        XCTAssertGreaterThanOrEqual(total, 22, "and it keeps up: \(shown)")
        XCTAssertLessThanOrEqual(feed.waiting, 8)
        // In order, nothing lost, nothing twice.
        var again = SmoothFeed()
        var times: [Double] = []
        var second = TakeMeter(sampleRate: 48_000)
        for handOver in 0..<5 {
            again.push(second.take(tenth), now: Double(handOver) * 0.1)
            for frame in 0..<6 { times += again.pull(now: Double(handOver) * 0.1 + Double(frame) / 60).map(\.timeSeconds) }
        }
        times += again.pull(now: 10).map(\.timeSeconds)
        XCTAssertEqual(times.count, 50)
        XCTAssertEqual(times, times.sorted())
        XCTAssertEqual(Set(times).count, 50)
    }

    func testTheFeedRunsAFewHundredthsBehindAndJumpsWhenFarOut() {
        var feed = SmoothFeed()
        func readings(from start: Double, count: Int) -> [TakeReading] {
            (0..<count).map { TakeReading(timeSeconds: start + Double($0) * 0.01, low: 0, high: 0, peakDB: -20, rmsDB: -30, heldPeakDB: -20, clipped: false) }
        }
        XCTAssertEqual(feed.pull(now: 5).count, 0, "nothing in, nothing out")
        feed.push(readings(from: 0, count: 10), now: 100)
        XCTAssertEqual(feed.pull(now: 100).count, 0, "the first reading is due a cushion later")
        XCTAssertEqual(feed.pull(now: 100.031).count, 1)
        XCTAssertEqual(feed.pull(now: 100.0851).count, 5)
        // The next hand-over is on time: the pace is kept, not reset.
        feed.push(readings(from: 0.1, count: 10), now: 100.1)
        XCTAssertEqual(feed.pull(now: 100.131).count, 5)
        // A long stall (the app was busy): everything overdue comes out together…
        feed.push(readings(from: 0.2, count: 10), now: 100.2)
        XCTAssertEqual(feed.pull(now: 103).count, 19)
        // …and the next hand-over, far from the old pace, sets a new one.
        feed.push(readings(from: 0.3, count: 10), now: 103.5)
        XCTAssertEqual(feed.pull(now: 103.5).count, 0)
        XCTAssertEqual(feed.pull(now: 103.5311).count, 1)
        XCTAssertEqual(feed.drain().count, 9)
        XCTAssertEqual(feed.waiting, 0)
        XCTAssertEqual(feed.pull(now: 999).count, 0)
    }

    // MARK: Writing

    func testTheTakeOnDiskIsOneChannel24BitAtTheDevicesRateAndUntouched() throws {
        for rate in [44_100.0, 48_000, 96_000] {
            let url = file("take-\(Int(rate)).wav")
            let voice = VoiceFX.voiceLike(seconds: 1, sampleRate: rate)
            let writer = try TakeWriter(url: url, sampleRate: rate)
            // In uneven pieces, as a device might give it.
            var start = 0
            for size in [4_800, 1, 4_799, 512, voice.count] where start < voice.count {
                let end = min(voice.count, start + size)
                try writer.append(Array(voice[start..<end]))
                start = end
            }
            try writer.append([])
            XCTAssertEqual(writer.frames, voice.count)
            writer.finish()
            writer.finish()

            let format = try VoiceFX.format(of: url)
            XCTAssertEqual(format.channels, 1)
            XCTAssertEqual(format.bits, 24)
            XCTAssertFalse(format.isFloat)
            XCTAssertEqual(format.sampleRate, rate)
            let back = try VoiceFX.read(url).channels[0]
            XCTAssertEqual(back.count, voice.count)
            var worst: Float = 0
            for i in 0..<voice.count { worst = max(worst, abs(back[i] - voice[i])) }
            XCTAssertLessThanOrEqual(worst, 1.0 / 8_388_608, "the samples are the ones that arrived, to the last of 24 bits")
        }
        XCTAssertThrowsError(try TakeWriter(url: folder.appendingPathComponent("no/such/folder/take.wav"), sampleRate: 48_000)) { error in
            XCTAssertTrue(error.localizedDescription.hasPrefix("“take.wav” could not be created"), error.localizedDescription)
        }
        XCTAssertThrowsError(try TakeWriter(url: file("zero.wav"), sampleRate: 0))
    }

    func testCaptureTakesTheChosenChannelWritesMetersAndKeepsTheWaveform() throws {
        let rate = 48_000.0
        let left = VoiceFX.sine(440, seconds: 1, sampleRate: rate, level: 0.25)
        let right = VoiceFX.sine(880, seconds: 1, sampleRate: rate, level: 0.5)
        let capture = try TakeCapture(url: file(), sampleRate: rate, channel: 1)

        // As the system delivers it: buffers of two channels, a tenth of a second each.
        let stereo = AVAudioFormat(standardFormatWithSampleRate: rate, channels: 2)!
        var shown = 0
        for piece in 0..<10 {
            let buffer = AVAudioPCMBuffer(pcmFormat: stereo, frameCapacity: 4_800)!
            buffer.frameLength = 4_800
            for i in 0..<4_800 {
                buffer.floatChannelData![0][i] = left[piece * 4_800 + i]
                buffer.floatChannelData![1][i] = right[piece * 4_800 + i]
            }
            capture.accept(buffer, now: Double(piece) * 0.1)
            shown += capture.readings(now: Double(piece) * 0.1 + 0.09).count
        }
        XCTAssertEqual(capture.elapsedSeconds, 1, accuracy: 1e-9)
        XCTAssertGreaterThan(shown, 50)
        let (take, unseen) = capture.finish(.stopped)
        XCTAssertEqual(shown + unseen.count, 100, "every reading is shown once")
        XCTAssertEqual(take.seconds, 1, accuracy: 1e-9)
        XCTAssertEqual(take.sampleRate, rate)
        XCTAssertEqual(take.end, .stopped)
        XCTAssertFalse(take.clipped)
        XCTAssertEqual(take.peakDB, -6.02, accuracy: 0.05, "the second channel's level, not the first's")
        XCTAssertEqual(take.waveform.count, 100)
        XCTAssertEqual(take.waveform.secondsPerSlice, 0.01, accuracy: 1e-9)
        XCTAssertEqual(take.waveform.peak(at: 50), 0.5, accuracy: 0.01)

        let back = try VoiceFX.read(take.file).channels
        XCTAssertEqual(back.count, 1)
        XCTAssertGreaterThan(VoiceFX.likeness(back[0], right), 0.99999, "the file is the chosen channel")
        XCTAssertEqual(VoiceFX.pitch(of: back[0], sampleRate: rate), 880, accuracy: 0.5)

        // Finishing twice gives the same take; sound after the end is ignored.
        capture.accept(left, now: 5)
        XCTAssertEqual(capture.finish(.deviceLost).take, take)
        XCTAssertEqual(try VoiceFX.read(take.file).channels[0].count, 48_000)

        // A channel the buffer does not have falls back to its last one rather than crashing.
        let other = try TakeCapture(url: file("other.wav"), sampleRate: rate, channel: 7)
        other.accept(channels: [left, right], now: 0)
        XCTAssertEqual(other.finish(.stopped).take.peakDB, -6.02, accuracy: 0.05)
    }

    // MARK: The recorder, with a scripted microphone

    private func interface() -> InputDevice {
        InputDevice(uid: "interface", name: "Studio Interface", kind: .usb, inputChannels: 2,
                    sampleRates: [44_100, 48_000], currentSampleRate: 44_100, hasSettableVolume: true)
    }

    func testATakeFromStartToStop() throws {
        let devices = ScriptedInputDevices([InputDevice(uid: "built-in", name: "Built-in", kind: .builtIn, isSystemDefault: true), interface()])
        let recorder = ScriptedTakeRecorder(devices: devices)
        var batches: [Int] = []
        var readings: [TakeReading] = []
        var ended: [RecordedTake] = []
        recorder.onReadings = { batches.append($0.count); readings += $0 }
        recorder.onEnd = { ended.append($0) }

        XCTAssertFalse(recorder.isRecording)
        XCTAssertNil(recorder.stop(), "nothing to stop")
        try recorder.start(deviceUID: "interface", channel: 1, to: file())
        XCTAssertTrue(recorder.isRecording)
        XCTAssertEqual(recorder.elapsedSeconds, 0)

        let rate = 44_100.0
        let voice = VoiceFX.voiceLike(seconds: 2, sampleRate: rate)
        let silent = [Float](repeating: 0, count: voice.count)
        recorder.record([silent, voice])                              // the voice is on the second channel
        XCTAssertEqual(recorder.elapsedSeconds, 2, accuracy: 1e-6)
        XCTAssertLessThanOrEqual(batches.max() ?? 99, 3, "the meter is fed smoothly: \(batches.prefix(24))")

        let take = try XCTUnwrap(recorder.stop())
        XCTAssertFalse(recorder.isRecording)
        XCTAssertEqual(recorder.elapsedSeconds, 2, accuracy: 1e-6, "the length of the last take stays readable")
        XCTAssertEqual(ended, [take])
        XCTAssertEqual(take.end, .stopped)
        XCTAssertNil(take.end.sentence)
        XCTAssertEqual(take.sampleRate, rate, "the device's own rate")
        XCTAssertEqual(take.seconds, 2, accuracy: 1e-6)
        XCTAssertEqual(take.peakDB, -6, accuracy: 0.1)
        XCTAssertEqual(readings.count, 200, "a hundred readings a second, each shown once")
        XCTAssertEqual(readings.map(\.timeSeconds), readings.map(\.timeSeconds).sorted())
        XCTAssertEqual(take.waveform.count, 200)

        let back = try VoiceFX.read(take.file)
        XCTAssertEqual(back.sampleRate, rate)
        XCTAssertEqual(back.channels.count, 1)
        XCTAssertGreaterThan(VoiceFX.likeness(back.channels[0], voice), 0.99999)

        // The take can go straight into the effects.
        let report = try VoiceRenderer.render(take: take.file, sound: .warmNarrator, to: file("take with effects.wav"))
        XCTAssertEqual(report.result.sampleRate, rate)
        XCTAssertEqual(try XCTUnwrap(report.result.loudness), -16, accuracy: 0.5)

        // And a second take records into a new file.
        try recorder.start(deviceUID: nil, channel: 0, to: file("second.wav"))
        recorder.record([VoiceFX.sine(440, seconds: 0.5, sampleRate: 48_000)])
        let second = try XCTUnwrap(recorder.stop())
        XCTAssertEqual(second.sampleRate, 48_000, "the system default's rate this time")
        XCTAssertEqual(second.seconds, 0.5, accuracy: 1e-6)
        XCTAssertEqual(ended.count, 2)
    }

    func testAMicrophonePulledOutMidTakeEndsItCleanlyAndKeepsWhatWasRecorded() throws {
        let devices = ScriptedInputDevices([interface()])
        let recorder = ScriptedTakeRecorder(devices: devices)
        var ended: [RecordedTake] = []
        var shown = 0
        recorder.onEnd = { ended.append($0) }
        recorder.onReadings = { shown += $0.count }
        try recorder.start(deviceUID: "interface", channel: 0, to: file())
        let voice = VoiceFX.voiceLike(seconds: 2, sampleRate: 44_100)
        recorder.record([Array(voice.prefix(66_150)), Array(voice.prefix(66_150))])     // a second and a half

        devices.unplug(uid: "interface")                                               // the cable comes out
        XCTAssertFalse(recorder.isRecording, "the take ended by itself")
        let take = try XCTUnwrap(ended.first)
        XCTAssertEqual(ended.count, 1)
        XCTAssertEqual(take.end, .deviceLost)
        XCTAssertEqual(take.end.sentence, "The microphone was disconnected, so the take ended there. What was recorded is kept.")
        XCTAssertEqual(take.seconds, 1.5, accuracy: 1e-6)
        XCTAssertEqual(shown, 150, "the readings still waiting were handed over at the end")
        let back = try VoiceFX.read(take.file).channels[0]
        XCTAssertEqual(back.count, 66_150, "everything recorded before the cable came out is in the file")
        XCTAssertGreaterThan(VoiceFX.likeness(back, Array(voice.prefix(66_150))), 0.99999)

        // Sound "arriving" after the end goes nowhere, and stop has nothing to stop.
        recorder.feed([voice])
        XCTAssertNil(recorder.stop())
        XCTAssertEqual(ended.count, 1)
        XCTAssertThrowsError(try recorder.start(deviceUID: "interface", channel: 0, to: file("again.wav"))) { error in
            XCTAssertEqual(error as? TakeRecorderError, .deviceMissing)
            XCTAssertEqual(error.localizedDescription, "That microphone is no longer connected. Choose another.")
        }
        XCTAssertFalse(FileManager.default.fileExists(atPath: file("again.wav").path))

        // Another device going away does not end a take on this one.
        devices.plugIn(interface())
        devices.plugIn(InputDevice(uid: "other", name: "Other", kind: .bluetooth))
        try recorder.start(deviceUID: "interface", channel: 0, to: file("third.wav"))
        devices.unplug(uid: "other")
        XCTAssertTrue(recorder.isRecording)
        recorder.loseDevice()
        XCTAssertFalse(recorder.isRecording)
        XCTAssertEqual(ended.last?.end, .deviceLost)
        XCTAssertEqual(ended.last?.seconds, 0)
    }

    func testRefusalsArePlainSentencesAndOpenNothing() throws {
        let devices = ScriptedInputDevices([interface()])
        for (access, sentence) in [
            (MicrophoneAccess.notAsked, "Directors Chair has not been allowed to use the microphone yet. Allow it when asked, then record again."),
            (.denied, "Directors Chair is not allowed to use the microphone. Allow it in System Settings, under Privacy & Security, Microphone."),
            (.restricted, "This Mac does not let apps use the microphone, and that cannot be changed here.")
        ] {
            let permission = ScriptedMicrophonePermission(access)
            for recorder in [ScriptedTakeRecorder(permission: permission, devices: devices),
                             EngineTakeRecorder(permission: permission, devices: devices)] as [TakeRecording] {
                XCTAssertThrowsError(try recorder.start(deviceUID: "interface", channel: 0, to: file())) { error in
                    XCTAssertEqual(error as? TakeRecorderError, .notAllowed(access))
                    XCTAssertEqual(error.localizedDescription, sentence)
                }
                XCTAssertFalse(recorder.isRecording)
            }
            XCTAssertEqual(permission.timesAsked, 0, "a recorder never asks for permission itself")
        }
        XCTAssertFalse(FileManager.default.fileExists(atPath: file().path), "a refusal leaves no file")

        // Allowed, but the device or the channel is not there. The real
        // recorder refuses these before it goes near a microphone.
        let allowed = ScriptedMicrophonePermission(.allowed)
        for recorder in [ScriptedTakeRecorder(permission: allowed, devices: devices),
                         EngineTakeRecorder(permission: allowed, devices: devices)] as [TakeRecording] {
            XCTAssertThrowsError(try recorder.start(deviceUID: "gone", channel: 0, to: file())) { error in
                XCTAssertEqual(error as? TakeRecorderError, .deviceMissing)
            }
            XCTAssertThrowsError(try recorder.start(deviceUID: "interface", channel: 2, to: file())) { error in
                XCTAssertEqual(error.localizedDescription, "That microphone has 2 channels, so channel 3 cannot be recorded.")
            }
            XCTAssertThrowsError(try recorder.start(deviceUID: "interface", channel: -1, to: file()))
        }
        XCTAssertFalse(FileManager.default.fileExists(atPath: file().path))
        XCTAssertEqual(TakeRecorderError.noSuchChannel(asked: 1, has: 1).localizedDescription,
                       "That microphone has one channel, so channel 2 cannot be recorded.")

        // Asking is the screen's job, through the same seam.
        let fresh = ScriptedMicrophonePermission(.notAsked, answer: .denied)
        var answer: MicrophoneAccess?
        fresh.ask { answer = $0 }
        XCTAssertEqual(answer, .denied)
        XCTAssertEqual(fresh.timesAsked, 1)
        XCTAssertFalse(MicrophoneAccess.denied.explanation.isEmpty)
        XCTAssertNotNil(SystemMicrophonePermission.settingsAddress)
    }

    func testOneTakeAtATimeAndNeverOverAnExistingFile() throws {
        let recorder = ScriptedTakeRecorder()
        try recorder.start(deviceUID: nil, channel: 0, to: file())
        XCTAssertThrowsError(try recorder.start(deviceUID: nil, channel: 0, to: file("other.wav"))) { error in
            XCTAssertEqual(error as? TakeRecorderError, .alreadyRecording)
            XCTAssertEqual(error.localizedDescription, "A take is already being recorded. Stop it first.")
        }
        recorder.record([VoiceFX.sine(440, seconds: 0.3, sampleRate: 48_000)])
        let take = try XCTUnwrap(recorder.stop())
        let before = try Data(contentsOf: take.file)

        XCTAssertThrowsError(try recorder.start(deviceUID: nil, channel: 0, to: take.file)) { error in
            XCTAssertEqual(error.localizedDescription, "There is already a file called “take.wav”. A take is never recorded over another.")
        }
        XCTAssertFalse(recorder.isRecording)
        XCTAssertEqual(try Data(contentsOf: take.file), before)

        // A take too loud for the microphone says so.
        try recorder.start(deviceUID: nil, channel: 0, to: file("loud.wav"))
        recorder.record([VoiceFX.sine(440, seconds: 0.3, sampleRate: 48_000, level: 1.0)])
        let loud = try XCTUnwrap(recorder.stop())
        XCTAssertTrue(loud.clipped)
        XCTAssertEqual(loud.peakDB, 0, accuracy: 0.01)
    }

    // MARK: When the engine says its settings changed

    func testAnEngineThatIsStillRunningOnTheSameSoundHasNotChanged() {
        // What the owner's first try ran into: choosing the microphone makes
        // a new engine announce a change a moment after it starts. It is
        // running and the sound is the same, so nothing is done about it,
        // take or no take.
        XCTAssertEqual(EngineTakeRecorder.answer(toChange: (running: true, sameSound: true, recording: false, startedAgainLately: 0)), .carryOn)
        XCTAssertEqual(EngineTakeRecorder.answer(toChange: (running: true, sameSound: true, recording: true, startedAgainLately: 0)), .carryOn)
        XCTAssertEqual(EngineTakeRecorder.answer(toChange: (running: true, sameSound: true, recording: false, startedAgainLately: 9)), .carryOn)
    }

    func testAMicrophoneOpenForItsLevelIsStartedAgainWhereItStands() {
        // The engine stopped itself, or the microphone gives another rate now.
        XCTAssertEqual(EngineTakeRecorder.answer(toChange: (running: false, sameSound: true, recording: false, startedAgainLately: 0)), .startAgain)
        XCTAssertEqual(EngineTakeRecorder.answer(toChange: (running: true, sameSound: false, recording: false, startedAgainLately: 0)), .startAgain)
        XCTAssertEqual(EngineTakeRecorder.answer(toChange: (running: false, sameSound: false, recording: false, startedAgainLately: 3)), .startAgain)
        // One that never settles is given up, and the screen is told.
        XCTAssertEqual(EngineTakeRecorder.answer(toChange: (running: false, sameSound: true, recording: false, startedAgainLately: 4)), .end)
    }

    func testATakeEndsWhereTheSoundReallyChanged() {
        // A take cannot go on across a gap, or at another rate.
        XCTAssertEqual(EngineTakeRecorder.answer(toChange: (running: false, sameSound: true, recording: true, startedAgainLately: 0)), .end)
        XCTAssertEqual(EngineTakeRecorder.answer(toChange: (running: true, sameSound: false, recording: true, startedAgainLately: 0)), .end)
    }

    /// Opens a real input for two seconds. Never run by the gate: a person
    /// asks for it by naming the input, and nothing it hears is kept.
    ///
    ///     DC_LIVE_INPUT="BlackHole" swift test --filter testARealInputStaysOpen
    ///
    /// With DC_LIVE_INPUT_TAKE=1 a one-second take is also recorded into a
    /// temporary file and removed again (meant for a silent virtual input).
    func testARealInputStaysOpen() throws {
        let wanted = ProcessInfo.processInfo.environment["DC_LIVE_INPUT"] ?? ""
        try XCTSkipIf(wanted.isEmpty, "Opens a real input. Run by hand with DC_LIVE_INPUT=<part of its name>.")
        let devices = SystemInputDevices()
        let device = try XCTUnwrap(devices.devices().first { $0.name.localizedCaseInsensitiveContains(wanted) },
                                   "no input named like “\(wanted)”: \(devices.devices().map(\.name))")
        let recorder = EngineTakeRecorder(devices: devices)
        var readings = 0
        var loudest = -200.0
        var ended: [String] = []
        recorder.onLevel = { readings += $0.count; loudest = max(loudest, $0.map(\.peakDB).max() ?? -200) }
        recorder.onListeningEnded = { ended.append($0) }

        try recorder.listen(deviceUID: device.uid, channel: 0)
        RunLoop.main.run(until: Date().addingTimeInterval(2))
        XCTAssertTrue(recorder.isListening, "the microphone is still open after two seconds")
        XCTAssertEqual(ended, [], "and was never reported as stopped")
        XCTAssertGreaterThan(readings, 100, "its level arrived all the while (a hundred readings a second)")
        print("LIVE INPUT “\(device.name)”\(device.isSystemDefault ? " (the system's default)" : ""): \(readings) readings in 2 s, loudest \(String(format: "%.1f", loudest)) dBFS, stopped \(ended.count) times")

        if ProcessInfo.processInfo.environment["DC_LIVE_INPUT_TAKE"] == "1" {
            var takeReadings = 0
            recorder.onReadings = { takeReadings += $0.count }
            try recorder.start(deviceUID: device.uid, channel: 0, to: file("live.wav"))
            RunLoop.main.run(until: Date().addingTimeInterval(1))
            let take = try XCTUnwrap(recorder.stop())
            XCTAssertEqual(take.seconds, 1, accuracy: 0.25)
            XCTAssertGreaterThan(takeReadings, 50)
            XCTAssertTrue(recorder.isListening, "the microphone stays open for the level after a take")
            XCTAssertEqual(ended, [])
            print("LIVE TAKE: \(String(format: "%.2f", take.seconds)) s at \(Int(take.sampleRate)) Hz, \(takeReadings) readings; the file is removed with the test's folder")
        }
        recorder.stopListening()
        XCTAssertFalse(recorder.isListening)
    }
}
