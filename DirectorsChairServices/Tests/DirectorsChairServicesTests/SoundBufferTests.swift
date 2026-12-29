// DC-0154: the edits the waveform editor and the agent's tools make to a
// sound, checked on samples small enough to read.

import XCTest
@testable import DirectorsChairServices

final class SoundBufferTests: XCTestCase {

    private func ramp(_ count: Int, rate: Double = 10) -> SoundBuffer {
        SoundBuffer(sampleRate: rate, channels: [(0..<count).map { Float($0 + 1) / Float(count) }])
    }

    private func tone(seconds: Double, rate: Double = 8_000, level: Float = 0.5) -> SoundBuffer {
        SoundBuffer(sampleRate: rate, channels: [(0..<Int(seconds * rate)).map { level * sin(Float($0) * 0.2) }])
    }

    func testTimeAndFrames() {
        let sound = ramp(20)
        XCTAssertEqual(sound.seconds, 2)
        XCTAssertEqual(sound.frame(at: 0.5), 5)
        XCTAssertEqual(sound.frame(at: 99), 20, "kept inside the sound")
        XCTAssertEqual(sound.clamped(-3..<50), 0..<20)
        XCTAssertEqual(sound.clamped(30..<50), 20..<20)
    }

    func testCutKeepSilenceAndPauses() throws {
        var sound = ramp(10)
        sound.delete(2..<5)
        XCTAssertEqual(sound.frames, 7)
        XCTAssertEqual(sound.channels[0][2], 0.6, accuracy: 0.0001)
        sound.silence(0..<2)
        XCTAssertEqual(Array(sound.channels[0][0..<3]), [0, 0, 0.6])
        sound.keep(2..<4)
        XCTAssertEqual(sound.channels[0], [0.6, 0.7])
        sound.insertSilence(at: 1, seconds: 0.2)
        XCTAssertEqual(sound.channels[0], [0.6, 0, 0, 0.7])
        try sound.insert(SoundBuffer(sampleRate: 10, channels: [[0.1]]), at: 0)
        XCTAssertEqual(sound.channels[0].first, 0.1)
        XCTAssertThrowsError(try sound.insert(SoundBuffer(sampleRate: 20, channels: [[0.1]]), at: 0),
                             "a sound at another rate is refused, not pitched by accident")
    }

    func testLevelEdits() {
        var sound = SoundBuffer(sampleRate: 10, channels: [[0.25, -0.5, 0.25, 0.1]])
        XCTAssertEqual(sound.peak(), 0.5)
        sound.gain(6.0206, in: 0..<2)
        XCTAssertEqual(sound.channels[0][0], 0.5, accuracy: 0.001)
        XCTAssertEqual(sound.channels[0][1], -1, accuracy: 0.001)
        XCTAssertEqual(sound.channels[0][2], 0.25, "outside the range is untouched")
        sound.gain(12)
        XCTAssertEqual(sound.peak(), 1, "never past full scale")

        var quiet = SoundBuffer(sampleRate: 10, channels: [[0.1, -0.2, 0.05]])
        quiet.normalize(toPeak: -1)
        XCTAssertEqual(SoundBuffer.decibels(quiet.peak()), -1, accuracy: 0.01)
        var silent = SoundBuffer(sampleRate: 10, channels: [[0, 0]])
        silent.normalize()
        XCTAssertEqual(silent.channels[0], [0, 0], "silence is left alone")
    }

    func testFadesAndReverse() {
        var sound = SoundBuffer(sampleRate: 10, channels: [[1, 1, 1, 1, 1]])
        sound.fade(in: true, 0..<5)
        XCTAssertEqual(sound.channels[0][0], 0, accuracy: 0.0001)
        XCTAssertEqual(sound.channels[0][4], 1, accuracy: 0.0001)
        XCTAssertGreaterThan(sound.channels[0][2], 0.5, "an even-sounding curve, not a straight line")
        var out = SoundBuffer(sampleRate: 10, channels: [[1, 1, 1]])
        out.fade(in: false, 0..<3)
        XCTAssertEqual(out.channels[0][2], 0, accuracy: 0.0001)
        var order = ramp(4)
        order.reverse(1..<3)
        XCTAssertEqual(order.channels[0], [0.25, 0.75, 0.5, 1])
    }

    func testTrimmingSilentEndsAndFindingPauses() {
        let rate = 1_000.0
        let quiet = [Float](repeating: 0, count: 300)
        let loud = [Float](repeating: 0.5, count: 400)
        var sound = SoundBuffer(sampleRate: rate, channels: [quiet + loud + quiet + loud + quiet])
        XCTAssertEqual(sound.quietStretches().map(\.count), [300, 300, 300])
        sound.trimSilentEnds()
        XCTAssertEqual(sound.frames, 400 + 300 + 400 + 60, "30 ms of breath is left at each end")
        var nothing = SoundBuffer(sampleRate: rate, channels: [quiet])
        nothing.trimSilentEnds()
        XCTAssertEqual(nothing.frames, 300, "a wholly silent sound is not emptied")
    }

    /// N-044: "Trim the silent ends" stops at the hiss a copied voice leaves
    /// around its words; "trim to the words" does not.
    func testAVoiceTakeIsTrimmedToItsWords() {
        let rate = 24_000.0
        func tone(_ seconds: Double) -> [Float] { (0..<Int(seconds * rate)).map { sin(Float($0) * 0.05) * 0.4 } }
        func hiss(_ seconds: Double) -> [Float] { [Float](repeating: 0.004, count: Int(seconds * rate)) }   // -48 dB
        let take = SoundBuffer(sampleRate: rate, channels: [hiss(0.6) + tone(1.0) + hiss(0.5) + tone(0.4) + hiss(0.3)])
        var plain = take
        plain.trimSilentEnds()
        XCTAssertEqual(plain.seconds, take.seconds, accuracy: 0.001, "the hiss is over -50 dB, so nothing is cut")
        var words = take
        words.trimToSpeech()
        XCTAssertEqual(words.seconds, 1.0 + 0.5 + 0.4 + 0.1, accuracy: 0.03, "the words, the pause between them, 50 ms each side")
        XCTAssertEqual(SoundEdit.trimToSpeech.label(rate: rate), "Trimmed to the words")
        var silent = SoundBuffer(sampleRate: rate, channels: [hiss(1)])
        silent.trimToSpeech()
        XCTAssertEqual(silent.seconds, 1, accuracy: 0.001, "a take with no words in it is left alone")
    }

    func testOutlineForDrawing() {
        let sound = SoundBuffer(sampleRate: 10, channels: [[0.1, -0.4, 0.9, 0.2], [0, 0.5, -1, 0]])
        let outline = sound.outline(buckets: 2)
        XCTAssertEqual(outline.count, 2)
        XCTAssertEqual(outline[0].low, -0.4)
        XCTAssertEqual(outline[0].high, 0.5)
        XCTAssertEqual(outline[1].low, -1)
        XCTAssertEqual(outline[1].high, 0.9)
        XCTAssertTrue(sound.outline(buckets: 0).isEmpty)
    }

    func testReplacingAPartBlendsAtTheJoins() throws {
        var sound = tone(seconds: 1)
        let piece = tone(seconds: 0.5, level: 0.9)
        try sound.replace(2_000..<4_000, with: piece)
        XCTAssertEqual(sound.frames, 8_000 - 2_000 + 4_000)
        XCTAssertEqual(sound.channels[0][100], tone(seconds: 1).channels[0][100], "the sound before the part is untouched")
        XCTAssertLessThanOrEqual(sound.peak(), 1)
    }

    func testWritingAndReadingBack() throws {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("dc-buffer-\(UUID().uuidString).wav")
        defer { try? FileManager.default.removeItem(at: url) }
        let sound = tone(seconds: 0.25)
        try sound.write(to: url)
        let back = try SoundBuffer(contentsOf: url)
        XCTAssertEqual(back.sampleRate, 8_000)
        XCTAssertEqual(back.frames, sound.frames)
        XCTAssertEqual(back.channels[0][50], sound.channels[0][50], accuracy: 0.001)
    }

    func testSpeedChangesLengthAndKeepsTheRate() throws {
        let sound = tone(seconds: 1, rate: 22_050)
        let slow = try sound.retimed(rate: 0.5, semitones: 0)
        XCTAssertEqual(slow.seconds, 2, accuracy: 0.1)
        XCTAssertEqual(slow.sampleRate, 22_050)
        XCTAssertEqual(try sound.retimed(rate: 1, semitones: 0), sound, "no change asked: nothing is rendered")
    }

    func testEditingKeepsEveryStepAndTakesItBack() throws {
        var editing = SoundEditing(ramp(10))
        XCTAssertFalse(editing.isChanged)
        editing.selection = 6..<9
        try editing.apply(.delete(0..<5))
        try editing.apply(.gain(decibels: -6, nil))
        XCTAssertEqual(editing.done, ["Deleted 0.50 s", "Quieter, 6.0 dB"])
        XCTAssertEqual(editing.selection, nil, "a selection past the new end is dropped")
        XCTAssertTrue(editing.isChanged)
        XCTAssertEqual(editing.undo(), "Quieter, 6.0 dB")
        XCTAssertEqual(editing.sound.frames, 5)
        XCTAssertEqual(editing.undo(), "Deleted 0.50 s")
        XCTAssertFalse(editing.isChanged)
        XCTAssertNil(editing.undo())
        XCTAssertEqual(editing.redo(), "Deleted 0.50 s")
        XCTAssertEqual(editing.sound.frames, 5)
        try editing.apply(.silence(0..<0))
        XCTAssertEqual(editing.done.count, 1, "an edit that changes nothing is not a step")
        editing.markSaved()
        XCTAssertFalse(editing.isChanged)
    }

    func testEditLabels() {
        XCTAssertEqual(SoundEdit.fadeIn(0..<3).label(rate: 10), "Fade in, 0.30 s")
        XCTAssertEqual(SoundEdit.gain(decibels: 3, 0..<1).label(rate: 10), "Louder, 3.0 dB on the selection")
        XCTAssertEqual(SoundEdit.retime(rate: 1.25, semitones: -2).label(rate: 10), "Speed 1.25×, Pitch -2.0")
        XCTAssertEqual(SoundEdit.trimSilentEnds.label(rate: 10), "Trimmed the silent ends")
    }
}
