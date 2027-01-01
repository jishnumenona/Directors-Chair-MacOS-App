// DC-0199: loudness, peak, average level, length and waveform, checked
// against figures that can be worked out by hand.

import XCTest
@testable import DirectorsChairServices

final class SoundMeasureTests: XCTestCase {

    func testEarFiltersAt48kAreTheStandardsOwnFigures() {
        let filter = SoundMeasure.KWeighting(sampleRate: 48_000)
        let shelf = [1.53512485958697, -2.69169618940638, 1.19839281085285, -1.69065929318241, 0.73248077421585]
        let highPass = [1.0, -2.0, 1.0, -1.99004745483398, 0.99007225036621]
        for (mine, theirs) in zip(filter.shelf, shelf) { XCTAssertEqual(mine, theirs, accuracy: 1e-8) }
        for (mine, theirs) in zip(filter.highPass, highPass) { XCTAssertEqual(mine, theirs, accuracy: 1e-8) }
    }

    func testFullLevelToneReadsMinusThreeAtEveryRate() throws {
        // The standard's reference: a full-level 997 Hz tone in one channel is −3.01 LUFS.
        for rate in [24_000.0, 44_100, 48_000, 96_000] {
            let tone = VoiceFX.sine(997, seconds: 5, sampleRate: rate, level: 1)
            let loudness = try XCTUnwrap(SoundMeasure.loudness(tone, sampleRate: rate))
            XCTAssertEqual(loudness, -3.01, accuracy: 0.03, "\(Int(rate)) Hz")
        }
        let quiet = VoiceFX.sine(997, seconds: 5, sampleRate: 48_000, level: 0.1)
        XCTAssertEqual(try XCTUnwrap(SoundMeasure.loudness(quiet, sampleRate: 48_000)), -23.01, accuracy: 0.03)
    }

    func testSilenceBetweenPhrasesDoesNotPullTheLoudnessDown() throws {
        let rate = 48_000.0
        let loud = VoiceFX.sine(997, seconds: 10, sampleRate: rate, level: 0.1)
        let alone = try XCTUnwrap(SoundMeasure.loudness(loud, sampleRate: rate))
        // Twice as much silence as sound: thrown away by the −70 gate. (The
        // three blocks that straddle the end of the tone stay in, as the
        // standard has it, and cost 0.07.)
        let withSilence = loud + [Float](repeating: 0, count: Int(20 * rate))
        XCTAssertEqual(try XCTUnwrap(SoundMeasure.loudness(withSilence, sampleRate: rate)), alone, accuracy: 0.1)
        // A murmur 30 dB down: above −70, but thrown away by the relative gate.
        let murmur = VoiceFX.sine(997, seconds: 20, sampleRate: rate, level: 0.1 * 0.0316)
        XCTAssertEqual(try XCTUnwrap(SoundMeasure.loudness(loud + murmur, sampleRate: rate)), alone, accuracy: 0.1)
        // A second half 6 dB down stays in: the loudness is the average energy of both.
        let softer = VoiceFX.sine(997, seconds: 10, sampleRate: rate, level: 0.05)
        let expected = alone + 10 * log10((1 + 0.25) / 2)
        XCTAssertEqual(try XCTUnwrap(SoundMeasure.loudness(loud + softer, sampleRate: rate)), expected, accuracy: 0.1)
    }

    func testSilenceAndShortSounds() {
        let silent = SoundMeasure.measure([Float](repeating: 0, count: 48_000), sampleRate: 48_000)
        XCTAssertNil(silent.loudness)
        XCTAssertEqual(silent.samplePeakDB, SoundMeasure.silenceDB)
        XCTAssertEqual(silent.rmsDB, SoundMeasure.silenceDB)
        XCTAssertEqual(silent.seconds, 1)

        let nothing = SoundMeasure.measure([], sampleRate: 48_000)
        XCTAssertNil(nothing.loudness)
        XCTAssertEqual(nothing.seconds, 0)

        // A fifth of a second: shorter than one block, measured whole.
        let short = SoundMeasure.measure(VoiceFX.sine(997, seconds: 0.2, sampleRate: 48_000, level: 1), sampleRate: 48_000)
        XCTAssertFalse(short.loudnessIsGated)
        XCTAssertEqual(short.loudness ?? 0, -3.0, accuracy: 0.3)
        let long = SoundMeasure.measure(VoiceFX.sine(997, seconds: 2, sampleRate: 48_000, level: 1), sampleRate: 48_000)
        XCTAssertTrue(long.loudnessIsGated)
    }

    func testPeakAverageAndLength() {
        let rate = 44_100.0
        var tone = VoiceFX.sine(440, seconds: 3, sampleRate: rate, level: 0.5)
        tone[1_000] = -0.8
        let m = SoundMeasure.measure(tone, sampleRate: rate)
        XCTAssertEqual(m.seconds, 3, accuracy: 1e-9)
        XCTAssertEqual(m.sampleRate, rate)
        XCTAssertEqual(m.channels, 1)
        XCTAssertEqual(m.samplePeakDB, 20 * log10(0.8), accuracy: 0.001)
        XCTAssertEqual(m.rmsDB, 20 * log10(0.5 / 2.0.squareRoot()), accuracy: 0.01)
    }

    func testTwoEqualChannelsAreThreeLouderThanOne() throws {
        let tone = VoiceFX.sine(997, seconds: 4, sampleRate: 48_000, level: 0.25)
        let one = try XCTUnwrap(SoundMeasure.loudness(channels: [tone], sampleRate: 48_000).lufs)
        let two = try XCTUnwrap(SoundMeasure.loudness(channels: [tone, tone], sampleRate: 48_000).lufs)
        XCTAssertEqual(two - one, 3.01, accuracy: 0.01)
        let m = SoundMeasure.measure(channels: [tone, tone.map { $0 * 2 }], sampleRate: 48_000)
        XCTAssertEqual(m.channels, 2)
        XCTAssertEqual(m.samplePeakDB, 20 * log10(0.5), accuracy: 0.001, "the peak is the higher channel's")
    }

    func testMeasuresAFileAsItIsOnDisk() throws {
        let folder = VoiceFX.temporaryFolder()
        defer { try? FileManager.default.removeItem(at: folder) }
        let tone = VoiceFX.sine(997, seconds: 2, sampleRate: 24_000, level: 0.5)
        let file = try VoiceFX.write([tone], sampleRate: 24_000, to: folder.appendingPathComponent("tone.wav"))
        let m = try SoundMeasure.measure(file: file)
        XCTAssertEqual(m.sampleRate, 24_000)
        XCTAssertEqual(m.seconds, 2, accuracy: 0.001)
        XCTAssertEqual(m.samplePeakDB, -6.02, accuracy: 0.01)
        XCTAssertEqual(m.loudness ?? 0, -9.03, accuracy: 0.05)
        XCTAssertThrowsError(try SoundMeasure.measure(file: folder.appendingPathComponent("missing.wav"))) { error in
            XCTAssertEqual((error as? LocalizedError)?.errorDescription, "There is no file called “missing.wav” to read.")
        }
    }

    func testWaveformPairs() {
        // A ramp up then down: each slice's low and high are its ends.
        let samples: [Float] = [0, 0.1, 0.2, 0.3, 0.4, -0.5, -0.4, -0.3, 0.9, 0.8]
        let pairs = SoundMeasure.waveform(samples, sampleRate: 100, secondsPerSlice: 0.04)   // 4 samples a slice
        XCTAssertEqual(pairs.count, 3, "a last, shorter slice is kept")
        XCTAssertEqual(pairs.low, [0, -0.5, 0.8])
        XCTAssertEqual(pairs.high, [0.3, 0.4, 0.9])
        XCTAssertEqual(pairs.secondsPerSlice, 0.04, accuracy: 1e-9)
        XCTAssertEqual(pairs.peak(at: 1), 0.5)
        XCTAssertEqual(pairs.peak(at: 99), 0)

        let columns = SoundMeasure.waveform(samples, sampleRate: 100, columns: 5)
        XCTAssertEqual(columns.count, 5)
        XCTAssertEqual(columns.high, [0.1, 0.3, 0.4, -0.3, 0.9])
        XCTAssertEqual(columns.low, [0, 0.2, -0.5, -0.4, 0.8])
        XCTAssertEqual(columns.seconds, 0.1, accuracy: 1e-9)

        // More columns than samples: every column still has a value.
        XCTAssertEqual(SoundMeasure.waveform([0.5, -0.5], sampleRate: 100, columns: 4).count, 4)
        XCTAssertEqual(SoundMeasure.waveform([], sampleRate: 100, columns: 4).count, 0)

        // A hundred a second by default: a minute is six thousand pairs.
        let minute = SoundMeasure.waveform([Float](repeating: 0.1, count: 60 * 8_000), sampleRate: 8_000)
        XCTAssertEqual(minute.count, 6_000)
    }
}
