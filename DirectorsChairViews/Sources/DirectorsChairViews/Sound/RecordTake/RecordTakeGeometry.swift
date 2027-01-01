// DirectorsChairViews/Sound/RecordTake/RecordTakeGeometry.swift
//
// DC-0199: the arithmetic of the "Record a take" screen, apart from any
// drawing so it can be tested by itself: where a dial points, where the
// ruler's ticks fall, how a long waveform becomes a few hundred bars, where
// a tone point sits, how tall the meter's bar is, and which groups each
// face of the screen shows.

import DirectorsChairServices
import Foundation

// MARK: - The columns

enum RecordTakeColumns {
    /// The script column as drawn.
    static let script: CGFloat = 268
    /// Narrower than this its lines cannot be read, and it steps aside.
    static let narrowestScript: CGFloat = 200
    /// The waveform at its narrowest.
    static let narrowestWave: CGFloat = 300
    static let meter: CGFloat = 46
    /// The right-hand column: its rule, its margins and the rack.
    static let side: CGFloat = 1 + 14 + 300 + 4
    static let gap: CGFloat = 10
    static let margin: CGFloat = 16

    /// What the screen needs beside the script column.
    static let withoutScript = margin * 2 + narrowestWave + gap + meter + gap + side

    /// How wide the script column is in a screen this wide: as drawn when
    /// there is room, narrower when there is less, and 0 (not shown) when
    /// it could not be read. It gives way before the waveform does.
    static func scriptWidth(in width: CGFloat) -> CGFloat {
        let room = (width - withoutScript - gap).rounded(.down)
        if room >= script { return script }
        return room >= narrowestScript ? room : 0
    }
}

// MARK: - A dial

enum RecordTakeDialMath {
    /// The dial starts at the lower left and turns three quarters of a
    /// circle to the lower right, as drawn. Degrees, measured the way the
    /// screen draws them (0 to the right, growing clockwise).
    static let startDegrees = 135.0
    static let sweepDegrees = 270.0
    /// How far the pointer is dragged, in points, to go from one end to the other.
    static let pointsForFullTurn = 160.0

    /// Where a value lies in its range, 0...1. A value outside is held at the end.
    static func fraction(_ value: Double, in range: ClosedRange<Double>) -> Double {
        let width = range.upperBound - range.lowerBound
        guard width > 0, value.isFinite else { return 0 }
        return min(1, max(0, (value - range.lowerBound) / width))
    }

    /// The value a fraction stands for, held inside the range and, when a
    /// step is given, moved to the nearest step.
    static func value(_ fraction: Double, in range: ClosedRange<Double>, step: Double = 0) -> Double {
        let held = min(1, max(0, fraction.isFinite ? fraction : 0))
        var value = range.lowerBound + held * (range.upperBound - range.lowerBound)
        if step > 0 { value = (value / step).rounded() * step }
        return min(range.upperBound, max(range.lowerBound, value))
    }

    /// The pointer's angle for a fraction, in degrees.
    static func angle(_ fraction: Double) -> Double {
        startDegrees + sweepDegrees * min(1, max(0, fraction))
    }

    /// The value after the pointer was dragged up by `points` (down is negative).
    static func dragged(from start: Double, by points: Double, in range: ClosedRange<Double>, step: Double = 0) -> Double {
        value(fraction(start, in: range) + points / pointsForFullTurn, in: range, step: step)
    }
}

// MARK: - The ruler

enum RecordTakeRuler {
    struct Tick: Equatable {
        var seconds: Double
        /// "0:07", "1:05"
        var label: String
        /// 0 at the left edge, 1 at the right.
        var position: Double
    }

    static let steps: [Double] = [0.5, 1, 2, 5, 10, 15, 30, 60, 120, 300, 600]

    /// The spacing of the labels, so that there are at most `most` of them.
    static func step(for span: Double, most: Int = 9) -> Double {
        guard span > 0, most > 1 else { return 1 }
        return steps.first { span / $0 <= Double(most - 1) + 0.0001 } ?? steps.last!
    }

    static func ticks(span: Double, most: Int = 9) -> [Tick] {
        guard span > 0 else { return [] }
        let step = step(for: span, most: most)
        var ticks: [Tick] = []
        var index = 0
        while Double(index) * step <= span + 0.0001 {
            let seconds = Double(index) * step
            ticks.append(Tick(seconds: seconds, label: label(seconds), position: min(1, seconds / span)))
            index += 1
        }
        return ticks
    }

    /// "0:07", "1:05"; a half second as "0:00.5".
    static func label(_ seconds: Double) -> String {
        let tenths = Int((max(0, seconds) * 10).rounded())
        let whole = String(format: "%d:%02d", tenths / 600, (tenths / 10) % 60)
        return tenths % 10 == 0 ? whole : whole + ".\(tenths % 10)"
    }
}

// MARK: - A waveform as bars

enum RecordTakeBars {
    /// One bar every three points, two wide, as drawn: never more than one
    /// bar for two points however long the take is.
    static let pitch = 3.0
    /// A sound this far below full, in dB, is drawn as the quiet dotted line.
    static let quietDB = -42.0

    static func count(width: Double) -> Int {
        max(0, Int((width / pitch).rounded(.down)))
    }

    /// The waveform over `span` seconds as `count` bars. Each bar is the
    /// loudest slice under it; a bar past the end of the sound is nil and is
    /// not drawn.
    static func bars(_ wave: WaveformSummary, span: Double, count: Int) -> [Float?] {
        guard count > 0, span > 0, wave.secondsPerSlice > 0 else { return [] }
        let slices = wave.count
        let secondsPerBar = span / Double(count)
        var bars: [Float?] = []
        bars.reserveCapacity(count)
        for bar in 0..<count {
            let first = Int((Double(bar) * secondsPerBar / wave.secondsPerSlice).rounded(.down))
            guard first < slices else { bars.append(nil); continue }
            let after = Int((Double(bar + 1) * secondsPerBar / wave.secondsPerSlice).rounded(.up))
            let last = min(slices, max(first + 1, after))
            var peak: Float = 0
            for index in first..<last { peak = max(peak, wave.peak(at: index)) }
            bars.append(peak)
        }
        return bars
    }

    /// How tall a bar is for a peak, 0...1 of half the lane. Drawn by
    /// loudness in dB, so speech fills the lane whatever the input level
    /// and a pause falls to the dotted line.
    static func height(peak: Float) -> Double {
        guard peak > 0 else { return 0 }
        let db = 20 * log10(Double(peak))
        return min(1, max(0, (db - quietDB) / -quietDB))
    }

    /// The peak that draws at a height: the other way round, for samples.
    static func peak(height: Double) -> Float {
        guard height > 0 else { return 0 }
        return Float(pow(10, (min(1, height) * -quietDB + quietDB) / 20))
    }
}

// MARK: - The meter

enum RecordTakeMeterScale {
    /// How far up the meter a level reaches: 0 at the floor, 1 at full.
    static func height(_ db: Double, floor: Double = RecordTakeState.meterFloorDB) -> Double {
        guard db.isFinite, floor < 0 else { return 0 }
        return min(1, max(0, (db - floor) / -floor))
    }

    /// The dashed box: how far its top is from the top of the meter, and
    /// how tall it is, both as a part of the meter's height.
    static func target(low: Double = RecordTakeState.targetLowDB, high: Double = RecordTakeState.targetHighDB,
                       floor: Double = RecordTakeState.meterFloorDB) -> (top: Double, height: Double) {
        let top = 1 - height(high, floor: floor)
        return (top, height(high, floor: floor) - height(low, floor: floor))
    }
}

// MARK: - The tone curve

enum RecordTakeToneMap {
    enum Band: Int, CaseIterable, Equatable {
        case low, lowMid, presence, air
    }

    /// What the curve shows from left to right, and from top to bottom.
    static let lowHz = 40.0
    static let highHz = 16_000.0
    static let gainDB = 12.0
    /// The limits the engine keeps a band within.
    static let frequencies = 20.0...20_000.0

    static func x(hz: Double) -> Double {
        let held = min(highHz, max(lowHz, hz))
        return log(held / lowHz) / log(highHz / lowHz)
    }

    static func hz(x: Double) -> Double {
        lowHz * pow(highHz / lowHz, min(1, max(0, x)))
    }

    /// 0 at the top (+12 dB), 1 at the bottom (−12 dB).
    static func y(gainDB gain: Double) -> Double {
        min(1, max(0, 0.5 - gain / (2 * gainDB)))
    }

    static func gain(y: Double) -> Double {
        (0.5 - min(1, max(0, y))) * 2 * gainDB
    }

    static func band(_ band: Band, of tone: VoiceSound.Tone) -> VoiceSound.ToneBand {
        switch band {
        case .low: return tone.low
        case .lowMid: return tone.lowMid
        case .presence: return tone.presence
        case .air: return tone.air
        }
    }

    static func set(_ band: Band, to value: VoiceSound.ToneBand, in tone: inout VoiceSound.Tone) {
        switch band {
        case .low: tone.low = value
        case .lowMid: tone.lowMid = value
        case .presence: tone.presence = value
        case .air: tone.air = value
        }
    }

    /// A band after its point was put at (x, y) on the curve: the frequency
    /// to the nearest 10 Hz (5 below 200), the gain to the nearest half dB,
    /// both inside what the engine takes.
    static func moved(_ band: VoiceSound.ToneBand, toX x: Double, y: Double) -> VoiceSound.ToneBand {
        var moved = band
        let hertz = hz(x: x)
        let step = hertz < 200 ? 5.0 : hertz < 2_000 ? 10.0 : 100.0
        moved.frequencyHz = min(frequencies.upperBound, max(frequencies.lowerBound, (hertz / step).rounded() * step))
        moved.gainDB = (gain(y: y) * 2).rounded() / 2
        return moved
    }

    /// The band whose point is nearest to (x, y).
    static func nearest(to x: Double, _ y: Double, in tone: VoiceSound.Tone) -> Band {
        Band.allCases.min { first, second in
            distance(first, x, y, tone) < distance(second, x, y, tone)
        } ?? .low
    }

    private static func distance(_ band: Band, _ x: Double, _ y: Double, _ tone: VoiceSound.Tone) -> Double {
        let value = Self.band(band, of: tone)
        // The curve is about three times as wide as it is tall.
        let dx = (Self.x(hz: value.frequencyHz) - x) * 3, dy = Self.y(gainDB: value.gainDB) - y
        return dx * dx + dy * dy
    }

    /// About what the four bands do to a frequency, in dB: the low band a
    /// shelf below its frequency, the air band a shelf above, the two in
    /// between bells as wide as their width in octaves. Near enough to draw.
    static func response(_ tone: VoiceSound.Tone, atHz hertz: Double) -> Double {
        guard hertz > 0 else { return 0 }
        func bell(_ band: VoiceSound.ToneBand) -> Double {
            let octaves = log2(hertz / max(1, band.frequencyHz))
            let half = max(0.05, band.widthOctaves) / 2
            return band.gainDB * exp(-0.5 * (octaves / half) * (octaves / half))
        }
        let lowRatio = pow(hertz / max(1, tone.low.frequencyHz), 2)
        let airRatio = pow(hertz / max(1, tone.air.frequencyHz), 2)
        return tone.low.gainDB / (1 + lowRatio)
            + bell(tone.lowMid) + bell(tone.presence)
            + tone.air.gainDB * airRatio / (1 + airRatio)
    }
}

// MARK: - Changing the sound from the rack

enum RecordTakeSoundEdit {
    /// The name a sound takes once a control was turned by hand.
    static let ownName = "Custom"

    /// The sound after a change made on the rack. A sound that was changed
    /// is no longer "as recorded" and no longer the one-click sound it was.
    static func changed(_ sound: VoiceSound, _ edit: (inout VoiceSound) -> Void) -> VoiceSound {
        var changed = sound
        edit(&changed)
        guard changed != sound else { return sound }
        changed.untouched = false
        changed.name = ownName
        return changed
    }

    static func amplifierIsOn(_ sound: VoiceSound) -> Bool {
        !sound.untouched && (sound.level.auto || sound.level.trimDB != 0)
    }

    static func characterIsOn(_ sound: VoiceSound) -> Bool {
        !sound.untouched && (sound.usesCharacter || sound.usesPitchOrSpeed)
    }

    /// "pitch · speed" while both are as they were; what they are set to otherwise.
    static func pitchAndSpeed(_ character: VoiceSound.VoiceCharacter) -> String {
        guard character.pitchCents != 0 || character.speed != 1 else { return "pitch · speed" }
        return "pitch \(cents(character.pitchCents)) · speed \(speed(character.speed))"
    }

    /// "+200", "−50", "0"
    static func cents(_ value: Double) -> String {
        let whole = Int(value.rounded())
        return whole == 0 ? "0" : (whole < 0 ? "−" : "+") + "\(abs(whole))"
    }

    /// "1.10×"
    static func speed(_ value: Double) -> String { String(format: "%.2f×", value) }

    /// "60%"
    static func percent(_ value: Double) -> String { "\(Int((value * 100).rounded()))%" }

    /// "−1", "−1.5": a level without a needless ".0".
    static func level(_ value: Double) -> String {
        let rounded = (value * 10).rounded() / 10
        let sign = rounded < 0 ? "−" : ""
        return rounded == rounded.rounded() ? sign + "\(Int(abs(rounded)))" : sign + String(format: "%.1f", abs(rounded))
    }
}

// MARK: - Which groups a face shows

enum RecordTakeFaces {
    struct Groups: Equatable {
        /// The explanation and button in place of the waveforms.
        var needsAccess = false
        var inputMenu = false
        var inputLevel = false
        var cue = false
        var format = false
        var sounds = false
        var allLines = false
        /// The take in use above the new take.
        var guide = false
        /// Where the take in use ends, across the new take.
        var guideEnd = false
        /// The chosen take as it was recorded, above the take with its sound.
        var asRecorded = false
        /// The large waveform is the take with its sound on it.
        var shaped = false
        var targetBox = false
        var help = false
        var rack = false
        var takeFigures = false
        var pickers = false
        var openInEditor = false
        var takesNote = false
    }

    static func groups(for state: RecordTakeState) -> Groups {
        var groups = Groups()
        let recording = state.face == .recording
        groups.needsAccess = state.access != .allowed && recording
        groups.inputMenu = state.inputs.count > 1
        groups.inputLevel = recording && state.inputLevel != nil
        groups.cue = recording
        groups.format = recording && !state.format.isEmpty
        groups.sounds = !recording
        groups.allLines = !recording && !state.allLinesTitle.isEmpty
        groups.guide = recording && state.showsGuide && state.guide != nil
        groups.guideEnd = groups.guide
        groups.asRecorded = !recording && state.take != nil
        groups.shaped = !recording && state.shaped != nil && state.side == .withEffects
        groups.targetBox = recording
        groups.help = recording
        groups.rack = !recording
        groups.takeFigures = recording
        groups.pickers = !recording
        groups.openInEditor = !recording && state.canOpenInEditor
        groups.takesNote = !groups.openInEditor
        return groups
    }
}
