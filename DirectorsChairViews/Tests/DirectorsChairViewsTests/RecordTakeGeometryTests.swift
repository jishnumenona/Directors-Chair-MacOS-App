// DC-0199: the arithmetic behind the "Record a take" screen: dials, the
// ruler, waveform bars, the tone curve, the meter, and which groups each
// face of the screen shows.
//
// DC-0202: how wide the column of takes is, what a take's row carries, how
// large the line to say is written and what gives way when it has no room.

import SwiftUI
import XCTest
@testable import DirectorsChairServices
@testable import DirectorsChairViews

@MainActor
final class RecordTakeGeometryTests: XCTestCase {

    // MARK: The columns

    func testTheTakesColumnNarrowsButIsNeverHidden() {
        // Beside the takes and the middle: margins, meter, right-hand column, gaps.
        XCTAssertEqual(RecordTakeColumns.fixed, 427)
        XCTAssertEqual(RecordTakeColumns.takesWidth(in: 1440), 288, "as drawn")
        XCTAssertEqual(RecordTakeColumns.takesWidth(in: 1015), 288)
        // Less room: the column narrows, and the middle keeps its 300.
        XCTAssertEqual(RecordTakeColumns.takesWidth(in: 1000), 273)
        XCTAssertEqual(RecordTakeColumns.waveWidth(in: 1000), 300)
        XCTAssertEqual(RecordTakeColumns.takesWidth(in: 947), 220)
        XCTAssertEqual(RecordTakeColumns.waveWidth(in: 947), 300)
        // Less still: the takes stay (they are never hidden) and the middle gives way.
        XCTAssertEqual(RecordTakeColumns.takesWidth(in: 900), 220)
        XCTAssertEqual(RecordTakeColumns.waveWidth(in: 900), 253)
        XCTAssertEqual(RecordTakeColumns.takesWidth(in: 827), 220)
        XCTAssertEqual(RecordTakeColumns.waveWidth(in: 827), 180)
        XCTAssertEqual(RecordTakeColumns.takesWidth(in: 600), 220)
        XCTAssertEqual(RecordTakeColumns.waveWidth(in: 600), 180)
        XCTAssertEqual(RecordTakeColumns.narrowest, 827)
        // From the narrowest screen up, the columns add up to no more than the screen.
        for width in stride(from: RecordTakeColumns.narrowest, through: 1600, by: 7) {
            let takes = RecordTakeColumns.takesWidth(in: width)
            XCTAssertGreaterThanOrEqual(takes, RecordTakeColumns.narrowestTakes, "at \(width)")
            XCTAssertLessThanOrEqual(takes, RecordTakeColumns.takes, "at \(width)")
            XCTAssertLessThanOrEqual(RecordTakeColumns.fixed + takes + RecordTakeColumns.waveWidth(in: width), width, "at \(width)")
        }
    }

    // MARK: A take's row

    private func take(_ id: String, verdict: RecordTakeState.Take.Verdict = .undecided, isInFilm: Bool = false,
                      badge: String = "", caption: String = "loudest −6.1 dB") -> RecordTakeState.Take {
        .init(id: id, number: 2, seconds: 5.3, wave: wave([0.3, 0.5]), name: isInFilm ? "In the film now" : nil,
              verdict: verdict, isInFilm: isInFilm, badge: badge, caption: caption)
    }

    func testARowOffersWhatCanBeDoneWithItsTake() {
        // The take the film plays is listened to: it is neither approved nor rejected.
        XCTAssertEqual(RecordTakeRows.actions(of: take("in-use", isInFilm: true)), [.listen])
        XCTAssertEqual(RecordTakeRows.actions(of: take("take-2")), [.listen, .approve, .reject])
        XCTAssertEqual(RecordTakeRows.actions(of: take("take-2", verdict: .approved)), [.listen, .approve, .reject],
                       "an approved take can still be heard, un-approved or rejected")
        XCTAssertEqual(RecordTakeRows.actions(of: take("take-1", verdict: .rejected)), [.putBack], "a rejected one is only put back")
    }

    func testARowSaysWhatWasDecidedAndWhatKindTheFilmsTakeIs() {
        XCTAssertNil(RecordTakeRows.badge(of: take("take-2")), "nothing decided, nothing to say")
        XCTAssertEqual(RecordTakeRows.badge(of: take("take-2", verdict: .approved)), .approved)
        XCTAssertEqual(RecordTakeRows.badge(of: take("take-1", verdict: .rejected)), .rejected)
        XCTAssertEqual(RecordTakeRows.badge(of: take("in-use", isInFilm: true, badge: "VOICE CHANGED")), .film("VOICE CHANGED"))
        XCTAssertNil(RecordTakeRows.badge(of: take("in-use", isInFilm: true)), "no word for its kind: no plate")
        XCTAssertEqual(RecordTakeRows.Badge.film("VOICE CHANGED").text, "VOICE CHANGED")
        XCTAssertEqual(RecordTakeRows.Badge.approved.text, "APPROVED")
        XCTAssertEqual(RecordTakeRows.Badge.rejected.text, "REJECTED")
        XCTAssertEqual(RecordTakeRows.Badge.recording.text, "RECORDING")
        XCTAssertEqual(RecordTakeRows.Badge.getReady.text, "GET READY")

        XCTAssertEqual(RecordTakeRows.caption(of: take("take-2"), isPlaying: false), "loudest −6.1 dB")
        XCTAssertEqual(RecordTakeRows.caption(of: take("take-2"), isPlaying: true), "playing")
        XCTAssertEqual(RecordTakeRows.liveCaption(loudestDB: -5.9, clipped: false), "loudest so far −5.9 dB")
        XCTAssertEqual(RecordTakeRows.liveCaption(loudestDB: -0.2, clipped: true), "loudest so far −0.2 dB · distorted")
        XCTAssertEqual(RecordTakeRows.liveCaption(loudestDB: nil, clipped: false), "", "before any sound")

        XCTAssertEqual(RecordTakeRows.spoken(take("take-2", verdict: .approved)), "Take 2, 0:05.3, approved")
        XCTAssertEqual(RecordTakeRows.spoken(take("in-use", isInFilm: true)), "In the film now, 0:05.3")
    }

    func testTheScenesPictureSaysWhereItIsAndWhoSpeaks() {
        let scene = RecordTakeState.SceneCard(title: "2 · The Tree Older Than Time", caption: "The Shadow Screen")
        XCTAssertEqual(RecordTakeRows.stillCaption(scene: scene, person: .init(name: "Narrator", detail: "Man, 55")),
                       "The Shadow Screen · Narrator, man, 55")
        XCTAssertEqual(RecordTakeRows.stillCaption(scene: scene, person: .init(name: "Narrator")), "The Shadow Screen · Narrator")
        XCTAssertEqual(RecordTakeRows.stillCaption(scene: .init(title: "2"), person: .init(name: "Dana Okafor", detail: "Woman, 34 · low, steady")),
                       "Dana Okafor, woman, 34 · low, steady")
        XCTAssertEqual(RecordTakeRows.stillCaption(scene: .init(), person: .init()), "")
    }

    // MARK: The line to say

    func testTheLineToSayIsAsLargeAsItsStepAndTheWindowAllow() {
        let drawn = RecordTakeWordsSize.drawnWidth
        XCTAssertEqual(RecordTakeWordsSize.points(step: 0, width: drawn), 46, "as drawn, in a screen 1440 wide")
        XCTAssertEqual(RecordTakeWordsSize.points(step: 1, width: drawn), 54)
        XCTAssertEqual(RecordTakeWordsSize.points(step: 4, width: drawn), 89)
        XCTAssertEqual(RecordTakeWordsSize.points(step: -2, width: drawn), 33)
        // Each step is larger than the one before, and the ends hold.
        let steps = Array(RecordTakeState.wordsSizes)
        let sizes = steps.map { RecordTakeWordsSize.points(step: $0, width: drawn) }
        XCTAssertEqual(sizes, sizes.sorted())
        XCTAssertEqual(Set(sizes).count, steps.count)
        XCTAssertEqual(RecordTakeWordsSize.points(step: 99, width: drawn), sizes.last)
        XCTAssertEqual(RecordTakeWordsSize.points(step: -99, width: drawn), sizes.first)
        // A narrow window writes it smaller, a wide one a little larger, within limits.
        XCTAssertEqual(RecordTakeWordsSize.points(step: 0, width: 580), 37)
        XCTAssertEqual(RecordTakeWordsSize.points(step: 0, width: 200), 28, "no smaller than six tenths")
        XCTAssertEqual(RecordTakeWordsSize.points(step: 0, width: 4000), 60, "no larger than thirteen tenths")
        XCTAssertEqual(RecordTakeWordsSize.points(step: 0, width: 0), 46)
        XCTAssertEqual(RecordTakeWordsSize.cuePoints(width: drawn), 17)
        XCTAssertEqual(RecordTakeWordsSize.cuePoints(width: 4000), 17, "the lines around it do not grow")
        XCTAssertEqual(RecordTakeWordsSize.cuePoints(width: 300), 12)

        XCTAssertTrue(RecordTakeWordsSize.canGrow(0) && RecordTakeWordsSize.canShrink(0))
        XCTAssertFalse(RecordTakeWordsSize.canGrow(RecordTakeState.wordsSizes.upperBound), "the larger A is off at the top step")
        XCTAssertFalse(RecordTakeWordsSize.canShrink(RecordTakeState.wordsSizes.lowerBound))
    }

    func testWhenRoomIsShortTheNextLineGoesFirstThenTheLineBeforeThenTheLineShrinks() {
        let tries = RecordTakePrompter.tries(points: 46, hasBefore: true, hasAfter: true)
        XCTAssertEqual(tries[0], .init(points: 46, showsBefore: true, showsAfter: true), "everything, as drawn")
        XCTAssertEqual(tries[1], .init(points: 46, showsBefore: true, showsAfter: false), "the next line goes first")
        XCTAssertEqual(tries[2], .init(points: 46, showsBefore: false, showsAfter: false), "then the line before")
        XCTAssertEqual(tries[3], .init(points: 41, showsBefore: false, showsAfter: false), "then the line is written smaller")
        XCTAssertEqual(tries.last?.points, RecordTakePrompter.smallest)
        let sizes = tries.dropFirst(2).map(\.points)
        XCTAssertEqual(sizes, sizes.sorted(by: >), "smaller and smaller")
        XCTAssertEqual(Set(tries).count, tries.count, "no way is tried twice")
        XCTAssertFalse(tries.dropFirst(3).contains { $0.showsBefore || $0.showsAfter })

        // A line with nothing around it starts by itself.
        XCTAssertEqual(RecordTakePrompter.tries(points: 46, hasBefore: false, hasAfter: false).first,
                       .init(points: 46, showsBefore: false, showsAfter: false))
        // The first line of a scene: only the next line to let go.
        let first = RecordTakePrompter.tries(points: 46, hasBefore: false, hasAfter: true)
        XCTAssertEqual(first[0], .init(points: 46, showsBefore: false, showsAfter: true))
        XCTAssertEqual(first[1], .init(points: 46, showsBefore: false, showsAfter: false))
        // The last line of a scene: only the line before.
        let last = RecordTakePrompter.tries(points: 46, hasBefore: true, hasAfter: false)
        XCTAssertEqual(last[0], .init(points: 46, showsBefore: true, showsAfter: false))
        XCTAssertEqual(last[1], .init(points: 46, showsBefore: false, showsAfter: false))
        // Asked for smaller than the smallest: the smallest, once.
        XCTAssertEqual(RecordTakePrompter.tries(points: 9, hasBefore: false, hasAfter: false),
                       [.init(points: RecordTakePrompter.smallest, showsBefore: false, showsAfter: false)])
        XCTAssertEqual(RTPrompter.cueLabel(speaker: "Narrator", what: "THE LINE BEFORE"), "NARRATOR · THE LINE BEFORE")
        XCTAssertEqual(RTPrompter.cueLabel(speaker: "", what: "NEXT"), "NEXT")
    }

    // MARK: Dials

    func testADialPointsWhereItsValueIsAndStaysInItsRange() {
        XCTAssertEqual(RecordTakeDialMath.fraction(0.4, in: 0...1), 0.4, accuracy: 1e-9)
        XCTAssertEqual(RecordTakeDialMath.fraction(0, in: -12...12), 0.5, accuracy: 1e-9, "a dial that goes both ways rests in the middle")
        XCTAssertEqual(RecordTakeDialMath.fraction(99, in: 0...1), 1, "a value past the end is held at the end")
        XCTAssertEqual(RecordTakeDialMath.fraction(-5, in: 0...1), 0)
        XCTAssertEqual(RecordTakeDialMath.fraction(.nan, in: 0...1), 0)
        XCTAssertEqual(RecordTakeDialMath.fraction(3, in: 3...3), 0, "a range with no width cannot divide")

        XCTAssertEqual(RecordTakeDialMath.angle(0), 135, "lower left")
        XCTAssertEqual(RecordTakeDialMath.angle(0.5), 270, "straight up")
        XCTAssertEqual(RecordTakeDialMath.angle(1), 405, "lower right")
        XCTAssertEqual(RecordTakeDialMath.angle(7), 405)

        XCTAssertEqual(RecordTakeDialMath.value(0.5, in: -12...12), 0, accuracy: 1e-9)
        XCTAssertEqual(RecordTakeDialMath.value(1.4, in: 0...400), 400)
        XCTAssertEqual(RecordTakeDialMath.value(-1, in: 0...400), 0)
        XCTAssertEqual(RecordTakeDialMath.value(0.333, in: 0...1, step: 0.05), 0.35, accuracy: 1e-9, "moved to the nearest step")
        XCTAssertEqual(RecordTakeDialMath.value(0.2, in: 0...400, step: 5), 80, accuracy: 1e-9)
    }

    func testDraggingADialUpTurnsItUpAndStopsAtTheEnds() {
        let full = RecordTakeDialMath.pointsForFullTurn
        XCTAssertEqual(RecordTakeDialMath.dragged(from: 0.5, by: full / 4, in: 0...1), 0.75, accuracy: 1e-9)
        XCTAssertEqual(RecordTakeDialMath.dragged(from: 0.5, by: -full / 4, in: 0...1), 0.25, accuracy: 1e-9)
        XCTAssertEqual(RecordTakeDialMath.dragged(from: 0.5, by: full * 3, in: 0...1), 1)
        XCTAssertEqual(RecordTakeDialMath.dragged(from: 0.5, by: -full * 3, in: 0...1), 0)
        XCTAssertEqual(RecordTakeDialMath.dragged(from: 0, by: full / 2, in: -12...12, step: 0.5), 12, accuracy: 1e-9)
        XCTAssertEqual(RecordTakeDialMath.dragged(from: 0, by: full / 48, in: -12...12, step: 0.5), 0.5, accuracy: 1e-9)
    }

    // MARK: The ruler

    func testTheRulerPutsALabelEachSecondOverEightSeconds() {
        let ticks = RecordTakeRuler.ticks(span: 8)
        XCTAssertEqual(ticks.map(\.label), ["0:00", "0:01", "0:02", "0:03", "0:04", "0:05", "0:06", "0:07", "0:08"])
        XCTAssertEqual(ticks.first?.position, 0)
        XCTAssertEqual(ticks.last?.position, 1)
        XCTAssertEqual(ticks[4].position, 0.5, accuracy: 1e-9)
    }

    func testTheRulerSpacesItsLabelsOutForLongerTakes() {
        XCTAssertEqual(RecordTakeRuler.ticks(span: 20).map(\.seconds), [0, 5, 10, 15, 20])
        XCTAssertEqual(RecordTakeRuler.ticks(span: 90).map(\.label), ["0:00", "0:15", "0:30", "0:45", "1:00", "1:15", "1:30"])
        XCTAssertEqual(RecordTakeRuler.ticks(span: 600).map(\.label).last, "10:00")
        // A span that is not a whole number of steps: the last label is before the end.
        let odd = RecordTakeRuler.ticks(span: 7.3)
        XCTAssertEqual(odd.count, 8)
        XCTAssertEqual(odd.last!.position, 7 / 7.3, accuracy: 1e-9)
        // A narrow lane takes fewer labels.
        XCTAssertEqual(RecordTakeRuler.ticks(span: 8, most: 5).map(\.seconds), [0, 2, 4, 6, 8])
        XCTAssertEqual(RecordTakeRuler.ticks(span: 3).map(\.label), ["0:00", "0:00.5", "0:01", "0:01.5", "0:02", "0:02.5", "0:03"])
        XCTAssertTrue(RecordTakeRuler.ticks(span: 0).isEmpty)
        XCTAssertEqual(RecordTakeRuler.label(65), "1:05")
    }

    // MARK: Waveform bars

    private func wave(_ peaks: [Float], secondsPerSlice: Double = 0.01) -> WaveformSummary {
        WaveformSummary(secondsPerSlice: secondsPerSlice, low: peaks.map { -$0 }, high: peaks)
    }

    func testALongWaveformBecomesOneBarForEveryThreePoints() {
        XCTAssertEqual(RecordTakeBars.count(width: 760), 253)
        XCTAssertEqual(RecordTakeBars.count(width: 0), 0)
        XCTAssertLessThanOrEqual(RecordTakeBars.count(width: 600), 300, "never more than one bar for two points")

        // Ten seconds in a thousand slices, drawn as a hundred bars: each bar is the loudest of its ten slices.
        var peaks = [Float](repeating: 0.1, count: 1_000)
        peaks[257] = 0.9
        let bars = RecordTakeBars.bars(wave(peaks), span: 10, count: 100)
        XCTAssertEqual(bars.count, 100)
        XCTAssertEqual(bars[25], 0.9, "a loud moment is not averaged away")
        XCTAssertEqual(bars.filter { $0 == 0.9 }.count, 1, "and is drawn once")
        XCTAssertEqual(bars[24], 0.1)

        // Three minutes in 18,000 slices still becomes only as many bars as fit.
        let long = RecordTakeBars.bars(wave([Float](repeating: 0.3, count: 18_000)), span: 180, count: 253)
        XCTAssertEqual(long.count, 253)
        XCTAssertTrue(long.allSatisfy { $0 == 0.3 })
    }

    func testBarsPastTheEndOfTheSoundAreNotDrawn() {
        let bars = RecordTakeBars.bars(wave([Float](repeating: 0.5, count: 500)), span: 10, count: 100)
        XCTAssertEqual(bars.prefix(50).compactMap { $0 }.count, 50)
        XCTAssertTrue(bars.suffix(50).allSatisfy { $0 == nil }, "a five-second take fills half of a ten-second lane")
        XCTAssertTrue(RecordTakeBars.bars(wave([]), span: 8, count: 100).allSatisfy { $0 == nil })
        XCTAssertTrue(RecordTakeBars.bars(wave([0.5]), span: 0, count: 100).isEmpty)
        // A take a little longer than the lane is cut at the lane's end, not stretched.
        let over = RecordTakeBars.bars(wave([Float](repeating: 0.5, count: 900)), span: 8, count: 80)
        XCTAssertEqual(over.compactMap { $0 }.count, 80)
    }

    func testABarIsAsTallAsItsLoudnessInDecibels() {
        XCTAssertEqual(RecordTakeBars.height(peak: 1), 1)
        XCTAssertEqual(RecordTakeBars.height(peak: 0), 0)
        XCTAssertEqual(RecordTakeBars.height(peak: Float(pow(10, -42.0 / 20))), 0, accuracy: 1e-4, "42 dB down is the dotted line")
        XCTAssertEqual(RecordTakeBars.height(peak: Float(pow(10, -21.0 / 20))), 0.5, accuracy: 1e-4)
        XCTAssertEqual(RecordTakeBars.height(peak: 4), 1, "louder than full is held at full")
        for height in [0.1, 0.5, 0.84, 1.0] {
            XCTAssertEqual(RecordTakeBars.height(peak: RecordTakeBars.peak(height: height)), height, accuracy: 1e-4)
        }
        XCTAssertEqual(RecordTakeBars.peak(height: 0), 0)
    }

    // MARK: The tone curve

    func testATonePointSitsAtItsFrequencyAndGain() {
        XCTAssertEqual(RecordTakeToneMap.x(hz: 40), 0, accuracy: 1e-9)
        XCTAssertEqual(RecordTakeToneMap.x(hz: 16_000), 1, accuracy: 1e-9)
        XCTAssertEqual(RecordTakeToneMap.x(hz: 5), 0, "below the curve's left edge is drawn at the edge")
        XCTAssertEqual(RecordTakeToneMap.hz(x: RecordTakeToneMap.x(hz: 1_000)), 1_000, accuracy: 1e-6)
        XCTAssertEqual(RecordTakeToneMap.x(hz: 800), 0.5, accuracy: 1e-9, "800 Hz is the middle of 40 Hz to 16 kHz")
        XCTAssertEqual(RecordTakeToneMap.y(gainDB: 12), 0)
        XCTAssertEqual(RecordTakeToneMap.y(gainDB: 0), 0.5)
        XCTAssertEqual(RecordTakeToneMap.y(gainDB: -12), 1)
        XCTAssertEqual(RecordTakeToneMap.y(gainDB: 30), 0)
        XCTAssertEqual(RecordTakeToneMap.gain(y: 0.25), 6, accuracy: 1e-9)
    }

    func testMovingATonePointChangesItsBandWithinWhatTheEngineTakes() {
        let band = VoiceSound.ToneBand(frequencyHz: 4_000, gainDB: 2, widthOctaves: 1)
        let moved = RecordTakeToneMap.moved(band, toX: RecordTakeToneMap.x(hz: 3_040), y: RecordTakeToneMap.y(gainDB: 4.3))
        XCTAssertEqual(moved.frequencyHz, 3_000, "to the nearest hundred above 2 kHz")
        XCTAssertEqual(moved.gainDB, 4.5, "to the nearest half dB")
        XCTAssertEqual(moved.widthOctaves, 1, "the width is not the point's to change")

        let low = RecordTakeToneMap.moved(band, toX: RecordTakeToneMap.x(hz: 163), y: 0.5)
        XCTAssertEqual(low.frequencyHz, 165, "to the nearest five below 200 Hz")
        XCTAssertEqual(low.gainDB, 0)

        let off = RecordTakeToneMap.moved(band, toX: 9, y: -3)
        XCTAssertEqual(off.frequencyHz, 16_000, "dragged past the right edge: the edge")
        XCTAssertEqual(off.gainDB, 12)
        XCTAssertEqual(RecordTakeToneMap.moved(band, toX: -1, y: 5).gainDB, -12)
        XCTAssertGreaterThanOrEqual(RecordTakeToneMap.moved(band, toX: -1, y: 5).frequencyHz, 20)
    }

    func testEachOfTheFourPointsIsItsOwnBand() {
        var tone = VoiceSound.warmNarrator.tone
        XCTAssertEqual(RecordTakeToneMap.band(.low, of: tone), tone.low)
        XCTAssertEqual(RecordTakeToneMap.band(.air, of: tone), tone.air)
        RecordTakeToneMap.set(.presence, to: .init(frequencyHz: 2_500, gainDB: 5), in: &tone)
        XCTAssertEqual(tone.presence.frequencyHz, 2_500)
        XCTAssertEqual(tone.lowMid, VoiceSound.warmNarrator.tone.lowMid, "the others are left alone")

        // The point nearest to where the pointer went down is the one that is moved.
        for band in RecordTakeToneMap.Band.allCases {
            let value = RecordTakeToneMap.band(band, of: tone)
            XCTAssertEqual(RecordTakeToneMap.nearest(to: RecordTakeToneMap.x(hz: value.frequencyHz),
                                                     RecordTakeToneMap.y(gainDB: value.gainDB), in: tone), band)
        }
        // And each is drawn inside the curve's box.
        for band in RecordTakeToneMap.Band.allCases {
            let point = RTToneCurve.point(RecordTakeToneMap.band(band, of: tone))
            XCTAssertTrue((0...RTToneCurve.size.width).contains(point.x) && (0...RTToneCurve.size.height).contains(point.y))
            let back = RTToneCurve.unit(point)
            XCTAssertEqual(back.x, RecordTakeToneMap.x(hz: RecordTakeToneMap.band(band, of: tone).frequencyHz), accuracy: 1e-6)
        }
    }

    func testTheCurveRisesWhereABandLiftsAndIsFlatWhenNothingIsSet() {
        var tone = VoiceSound.Tone(on: true)
        for hertz in [50.0, 300, 4_000, 12_000] {
            XCTAssertEqual(RecordTakeToneMap.response(tone, atHz: hertz), 0, accuracy: 1e-9)
        }
        tone.presence = .init(frequencyHz: 4_000, gainDB: 6, widthOctaves: 1)
        XCTAssertEqual(RecordTakeToneMap.response(tone, atHz: 4_000), 6, accuracy: 1e-6, "a bell is at its full height at its own frequency")
        XCTAssertLessThan(RecordTakeToneMap.response(tone, atHz: 500), 0.01, "and gone three octaves away")
        tone = VoiceSound.Tone(on: true, low: .init(frequencyHz: 160, gainDB: 3))
        XCTAssertEqual(RecordTakeToneMap.response(tone, atHz: 20), 3, accuracy: 0.1, "the low band lifts everything below it")
        XCTAssertEqual(RecordTakeToneMap.response(tone, atHz: 160), 1.5, accuracy: 1e-6)
        XCTAssertLessThan(RecordTakeToneMap.response(tone, atHz: 5_000), 0.01)
        tone = VoiceSound.Tone(on: true, air: .init(frequencyHz: 10_000, gainDB: -4))
        XCTAssertEqual(RecordTakeToneMap.response(tone, atHz: 10_000), -2, accuracy: 1e-6, "the air band works above its frequency")
        XCTAssertGreaterThan(RecordTakeToneMap.response(tone, atHz: 200), -0.01)
    }

    // MARK: The meter

    func testTheMeterIsAsTallAsTheLevelBetweenItsFloorAndFull() {
        XCTAssertEqual(RecordTakeMeterScale.height(0), 1)
        XCTAssertEqual(RecordTakeMeterScale.height(-60), 0)
        XCTAssertEqual(RecordTakeMeterScale.height(-30), 0.5, accuracy: 1e-9)
        XCTAssertEqual(RecordTakeMeterScale.height(-120), 0, "silence is the bottom")
        XCTAssertEqual(RecordTakeMeterScale.height(3), 1, "over full is the top")
        XCTAssertEqual(RecordTakeMeterScale.height(.nan), 0)
        let box = RecordTakeMeterScale.target()
        XCTAssertEqual(box.top, 0.1, accuracy: 1e-9, "the dashed box starts 6 dB below full")
        XCTAssertEqual(box.height, 0.2, accuracy: 1e-9, "and reaches down to 18 dB below")
    }

    func testTheFigureUnderTheMeterIsTheLoudestLatelyOrTheTakesOwn() {
        var state = RecordTakeState()
        var live = RecordTakeLive()
        XCTAssertEqual(RecordTakeScreen.peakFigure(state, live: live), "−∞", "nothing heard yet")
        live.heldDB = -7.4
        XCTAssertEqual(RecordTakeScreen.peakFigure(state, live: live), "−7.4")
        live.heldDB = -120
        state.face = .shaping
        state.takes = [.init(id: "a", number: 1, seconds: 3, wave: wave([0.2]), peakDB: -9.2)]
        state.takeID = "a"
        XCTAssertEqual(RecordTakeScreen.peakFigure(state, live: live), "−9.2", "the take as it was recorded")
        state.shaped = .init(seconds: 3, tailSeconds: 0, wave: wave([0.8]), peakDB: -1)
        XCTAssertEqual(RecordTakeScreen.peakFigure(state, live: live), "−1.0", "the take with its sound")
        state.side = .asRecorded
        XCTAssertEqual(RecordTakeScreen.peakFigure(state, live: live), "−9.2")
    }

    // MARK: Faces

    private func recording() -> RecordTakeState {
        var state = RecordTakeState()
        state.face = .recording
        state.microphones = [.init(id: "m", name: "MacBook Pro Microphone", detail: "Built in · 1 input · 48 kHz")]
        state.microphoneID = "m"
        state.inputs = ["Input 1"]
        state.inputLevel = 0.68
        state.format = "48 kHz · one channel"
        state.guide = .init(label: "The take in use · svara-TTS", seconds: 6.9, wave: wave([0.3, 0.4]))
        state.sounds = VoiceSound.oneClick.map(\.name)
        state.allLinesTitle = "Use for all of Dana's lines…"
        state.canOpenInEditor = true
        return state
    }

    func testTheRecordingFaceShowsTheMicrophoneTheCueAndTheHelp() {
        var state = recording()
        var groups = RecordTakeFaces.groups(for: state)
        XCTAssertTrue(groups.inputLevel && groups.cue && groups.format && groups.guide && groups.guideEnd)
        XCTAssertTrue(groups.targetBox && groups.help && groups.takeFigures && groups.prompter)
        XCTAssertFalse(groups.inputMenu, "one input: no second menu")
        XCTAssertFalse(groups.sounds || groups.allLines || groups.rack || groups.pickers || groups.asRecorded || groups.shaped
                       || groups.openInEditor || groups.needsAccess || groups.line || groups.liveTake)

        // The take being recorded, or counted in, has a row of its own at the end of the takes.
        state.countdown = 3
        XCTAssertTrue(RecordTakeFaces.groups(for: state).liveTake)
        state.countdown = nil
        state.isRecording = true
        XCTAssertTrue(RecordTakeFaces.groups(for: state).liveTake)
        state.isRecording = false

        state.inputs = ["Input 1", "Input 2"]
        state.inputLevel = nil
        state.showsGuide = false
        groups = RecordTakeFaces.groups(for: state)
        XCTAssertTrue(groups.inputMenu, "a sound card with two inputs gets the second menu")
        XCTAssertFalse(groups.inputLevel, "no slider for a device that does not let the Mac set its level")
        XCTAssertFalse(groups.guide || groups.guideEnd, "the guide can be hidden")

        state.showsGuide = true
        state.guide = nil
        XCTAssertFalse(RecordTakeFaces.groups(for: state).guide, "a line with no take has no guide")
    }

    func testTheShapingFaceShowsTheSoundsTheRackAndThePickers() {
        var state = recording()
        state.face = .shaping
        state.takes = [.init(id: "a", number: 1, seconds: 6.4, wave: wave([0.2])),
                       .init(id: "b", number: 2, seconds: 7.1, wave: wave([0.3]))]
        state.takeID = "b"
        var groups = RecordTakeFaces.groups(for: state)
        XCTAssertTrue(groups.sounds && groups.allLines && groups.rack && groups.pickers && groups.asRecorded && groups.openInEditor
                      && groups.line)
        XCTAssertFalse(groups.cue || groups.inputLevel || groups.format || groups.guide || groups.guideEnd || groups.targetBox
                       || groups.help || groups.takeFigures || groups.prompter || groups.liveTake)
        XCTAssertFalse(groups.shaped, "nothing made with the sound yet: the take is drawn as recorded")
        XCTAssertEqual(state.take?.number, 2)

        state.shaped = .init(seconds: 7.1, tailSeconds: 0.8, wave: wave([0.5]))
        XCTAssertTrue(RecordTakeFaces.groups(for: state).shaped)
        state.side = .asRecorded
        XCTAssertFalse(RecordTakeFaces.groups(for: state).shaped, "As recorded draws the take without its sound")

        state.allLinesTitle = ""
        state.canOpenInEditor = false
        groups = RecordTakeFaces.groups(for: state)
        XCTAssertFalse(groups.allLines || groups.openInEditor)
        XCTAssertTrue(groups.line, "the line is there with or without the button at its right")
    }

    func testWithoutTheMicrophoneTheRecordingFaceAsksForIt() {
        var state = recording()
        state.access = .notAsked
        XCTAssertTrue(RecordTakeFaces.groups(for: state).needsAccess)
        XCTAssertFalse(RecordTakeFaces.groups(for: state).prompter, "the explanation stands where the line to say would")
        state.access = .denied
        XCTAssertTrue(RecordTakeFaces.groups(for: state).needsAccess)
        state.face = .shaping
        XCTAssertFalse(RecordTakeFaces.groups(for: state).needsAccess, "a take there already can be shaped without the microphone")
    }

    func testTheLargeLaneSaysWhatItIsDrawing() {
        var state = recording()
        var live = RecordTakeLive()
        state.takeNumber = 3
        XCTAssertEqual(RTBigLane.showing(state, live: live).label, "TAKE 3 · READY TO RECORD")
        XCTAssertNil(RTBigLane.showing(state, live: live).wave)

        state.countdown = 2
        XCTAssertEqual(RTBigLane.showing(state, live: live).label, "TAKE 3 · GET READY")
        XCTAssertTrue(RTBigLane.showing(state, live: live).isLive)

        state.countdown = nil
        state.isRecording = true
        live.wave = wave([0.1, 0.5, 0.4])
        var showing = RTBigLane.showing(state, live: live)
        XCTAssertEqual(showing.label, "TAKE 3 · RECORDING")
        XCTAssertEqual(showing.wave, live.wave, "the take as it grows")
        XCTAssertTrue(showing.isLive)

        state.isRecording = false
        state.face = .shaping
        state.takes = [.init(id: "b", number: 2, seconds: 7.1, wave: wave([0.3]))]
        state.takeID = "b"
        state.soundName = "Warm narrator"
        showing = RTBigLane.showing(state, live: live)
        XCTAssertEqual(showing.label, "TAKE 2 · AS RECORDED")
        XCTAssertEqual(showing.wave, state.takes[0].wave)

        state.isShaping = true
        XCTAssertEqual(RTBigLane.showing(state, live: live).label, "TAKE 2 · AS RECORDED · MAKING THE SOUND")
        state.isShaping = false

        state.shaped = .init(seconds: 7.1, tailSeconds: 0.8, wave: wave([0.6]))
        showing = RTBigLane.showing(state, live: live)
        XCTAssertEqual(showing.label, "TAKE 2 · WITH EFFECTS · Warm narrator")
        XCTAssertEqual(showing.wave, state.shaped?.wave)
        XCTAssertEqual(showing.fadeAfter, 7.1, "the ringing tail is drawn fainter")
        XCTAssertEqual(showing.tailEnds ?? 0, 7.9, accuracy: 1e-9)

        state.soundName = ""
        state.shaped?.tailSeconds = 0
        showing = RTBigLane.showing(state, live: live)
        XCTAssertEqual(showing.label, "TAKE 2 · WITH EFFECTS", "settings of the owner's own have no name to show")
        XCTAssertNil(showing.tailEnds, "no room and no echo: no tail to point at")

        XCTAssertEqual(RTSmallLane.guideLabel("The take in use · Gemini 3.8 Flash TTS"), "GUIDE · THE TAKE IN USE · Gemini 3.8 Flash TTS")
        XCTAssertEqual(RTSmallLane.guideLabel("The take in the film"), "GUIDE · THE TAKE IN THE FILM")
        XCTAssertEqual(RTSmallLane.guideLabel(""), "GUIDE")

        // The count before a take is as large as its lane lets it be.
        XCTAssertEqual(RTBigLane.countPoints(height: RTBigLane.whileRecording), 73)
        XCTAssertEqual(RTBigLane.countPoints(height: 400), 140)
        XCTAssertEqual(RTBigLane.countPoints(height: 10), 28)
    }

    func testTheLevelCheckSaysWhatToDo() {
        var state = RecordTakeState()
        XCTAssertEqual(RTHelp.levelWords(state).sentence, "Waiting to hear you")
        state.level = .good
        XCTAssertEqual(RTHelp.levelWords(state).mark, "✓")
        XCTAssertEqual(RTHelp.levelWords(state).sentence, "The level is good")
        state.level = .tooQuiet
        XCTAssertTrue(RTHelp.levelWords(state).sentence.hasPrefix("Too quiet"))
        state.level = .tooLoud
        XCTAssertTrue(RTHelp.levelWords(state).sentence.hasPrefix("Too loud"))
        state.levelSentence = "Too loud by 4 dB"
        XCTAssertEqual(RTHelp.levelWords(state).sentence, "Too loud by 4 dB", "the model's own sentence wins")
    }

    // MARK: The rack's changes

    func testTurningAControlMakesTheSoundTheOwnersOwn() {
        let narrator = VoiceSound.warmNarrator
        let same = RecordTakeSoundEdit.changed(narrator) { $0.room.amount = narrator.room.amount }
        XCTAssertEqual(same, narrator, "nothing changed: still the one-click sound")
        let changed = RecordTakeSoundEdit.changed(narrator) { $0.room.on = true }
        XCTAssertEqual(changed.name, "Custom")
        XCTAssertTrue(changed.room.on)
        XCTAssertEqual(changed.tone, narrator.tone)

        // "As recorded" with one stage turned on is no longer as recorded.
        let touched = RecordTakeSoundEdit.changed(.asRecorded) { $0.echo.on = true }
        XCTAssertFalse(touched.untouched)
        XCTAssertTrue(touched.usesEcho)
    }

    func testWhichStagesAreOnAndHowTheirFiguresRead() {
        XCTAssertFalse(RecordTakeSoundEdit.amplifierIsOn(.asRecorded))
        XCTAssertTrue(RecordTakeSoundEdit.amplifierIsOn(.cleanVoice), "its level is set by itself")
        var own = VoiceSound.cleanVoice
        own.level = .init(auto: false, trimDB: 0)
        XCTAssertFalse(RecordTakeSoundEdit.amplifierIsOn(own))
        own.level.trimDB = -3
        XCTAssertTrue(RecordTakeSoundEdit.amplifierIsOn(own))

        XCTAssertFalse(RecordTakeSoundEdit.characterIsOn(.cleanVoice))
        XCTAssertTrue(RecordTakeSoundEdit.characterIsOn(.telephone))
        own.character.speed = 1.1
        XCTAssertTrue(RecordTakeSoundEdit.characterIsOn(own), "pitch or speed alone is the character stage too")

        XCTAssertEqual(RecordTakeSoundEdit.pitchAndSpeed(.init()), "pitch · speed")
        XCTAssertEqual(RecordTakeSoundEdit.pitchAndSpeed(.init(pitchCents: 200, speed: 1.1)), "pitch +200 · speed 1.10×")
        XCTAssertEqual(RecordTakeSoundEdit.cents(-50), "−50")
        XCTAssertEqual(RecordTakeSoundEdit.cents(0), "0")
        XCTAssertEqual(RecordTakeSoundEdit.percent(0.18), "18%")
        XCTAssertEqual(RecordTakeSoundEdit.level(-1), "−1")
        XCTAssertEqual(RecordTakeSoundEdit.level(-1.5), "−1.5")
        XCTAssertEqual(RecordTakeSoundEdit.level(4), "4")
        XCTAssertEqual(RTRack.rings(0.26), "rings for 0.26 s")
        XCTAssertEqual(RTRack.rings(8.6), "rings for 8.6 s")
    }

    func testBoldPartsOfASentenceAreBright() {
        let text = RTLook.rich("The line has **0:06.9** in the film.")
        XCTAssertEqual(String(text.characters), "The line has 0:06.9 in the film.")
        let bold = text.runs.filter { $0.inlinePresentationIntent?.contains(.stronglyEmphasized) == true }
        XCTAssertEqual(bold.count, 1)
        XCTAssertEqual(String(text[bold[0].range].characters), "0:06.9")
        XCTAssertEqual(String(RTLook.rich("No bold here").characters), "No bold here")
    }
}
