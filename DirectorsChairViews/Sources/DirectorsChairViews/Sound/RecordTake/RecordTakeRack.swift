// DirectorsChairViews/Sound/RecordTake/RecordTakeRack.swift
//
// DC-0199: "The sound, in order": the stages a take passes through after it
// was recorded, each with its switch and its dials. The rack changes the
// `VoiceSound` it is given and nothing else; the take is heard and made
// again by whoever holds that sound.

import DirectorsChairServices
import SwiftUI

// MARK: - A dial

/// A round dial with its figure and its name under it. Dragged up to turn
/// it up and down to turn it down; a double click puts it back.
struct RTDial: View {
    let value: Double
    let range: ClosedRange<Double>
    var step = 0.0
    /// Where a dial that goes both ways rests; nil for one that starts at the left.
    var neutral: Double?
    var isOn = true
    /// "+4.0 dB"
    let text: String
    /// "gain"
    let caption: String
    /// What a double click puts it back to.
    var resting: Double?
    var help = ""
    let identifier: String
    let set: (Double) -> Void

    @State private var dragFrom: Double?

    var body: some View {
        VStack(spacing: 2) {
            face
                .frame(width: 34, height: 34)
                .contentShape(Rectangle())
                .gesture(DragGesture(minimumDistance: 1)
                    .onChanged { drag in
                        let from = dragFrom ?? value
                        dragFrom = from
                        set(RecordTakeDialMath.dragged(from: from, by: -drag.translation.height, in: range, step: step))
                    }
                    .onEnded { _ in dragFrom = nil })
                .onTapGesture(count: 2) { if let resting { set(resting) } }
            Text(text).font(RTLook.mono(10)).foregroundColor(RTLook.text).lineLimit(1).fixedSize()
            Text(caption).font(.system(size: 9)).foregroundColor(RTLook.soft).lineLimit(1).fixedSize()
        }
        .frame(width: 54)
        .help(help.isEmpty ? "Drag up or down to change. Double-click to put it back." : help)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(caption)
        .accessibilityValue(text)
        .accessibilityAdjustableAction { direction in
            let nudge = (range.upperBound - range.lowerBound) / 20
            let next = direction == .increment ? value + nudge : value - nudge
            set(RecordTakeDialMath.value(RecordTakeDialMath.fraction(next, in: range), in: range, step: step))
        }
        .accessibilityIdentifier(identifier)
    }

    private var face: some View {
        Canvas { context, size in
            let centre = CGPoint(x: size.width / 2, y: size.height / 2)
            let radius = 12.0
            let disc = Path(ellipseIn: CGRect(x: centre.x - radius, y: centre.y - radius, width: radius * 2, height: radius * 2))
            context.fill(disc, with: .color(RTLook.menu))
            context.stroke(disc, with: .color(Color(hex: "#3a3a3a")), lineWidth: 1)

            let at = RecordTakeDialMath.fraction(value, in: range)
            let angle = RecordTakeDialMath.angle(at)
            if isOn {
                let rest = neutral.map { RecordTakeDialMath.fraction($0, in: range) } ?? 0
                let from = RecordTakeDialMath.angle(min(rest, at)), to = RecordTakeDialMath.angle(max(rest, at))
                if to - from > 0.5 {
                    var arc = Path()
                    arc.addArc(center: centre, radius: radius, startAngle: .degrees(from), endAngle: .degrees(to), clockwise: false)
                    context.stroke(arc, with: .color(RTLook.accent), style: StrokeStyle(lineWidth: 2.4, lineCap: .round))
                }
            }
            var needle = Path()
            needle.move(to: centre)
            let radians = angle * .pi / 180
            needle.addLine(to: CGPoint(x: centre.x + cos(radians) * 10, y: centre.y + sin(radians) * 10))
            context.stroke(needle, with: .color(isOn ? RTLook.text : RTLook.cap), style: StrokeStyle(lineWidth: 2, lineCap: .round))
        }
    }
}

// MARK: - The tone curve

/// The four bands of the tone stage as a curve with a point each. A point
/// is dragged sideways for its frequency and up or down for how much.
struct RTToneCurve: View {
    let tone: VoiceSound.Tone
    let isOn: Bool
    let set: (VoiceSound.Tone) -> Void

    static let size = CGSize(width: 118, height: 40)
    /// The points keep clear of the edge so they can be seen and caught.
    static let inset = CGSize(width: 6, height: 5)

    @State private var dragging: RecordTakeToneMap.Band?

    static func point(_ band: VoiceSound.ToneBand) -> CGPoint {
        CGPoint(x: inset.width + RecordTakeToneMap.x(hz: band.frequencyHz) * (size.width - 2 * inset.width),
                y: inset.height + RecordTakeToneMap.y(gainDB: band.gainDB) * (size.height - 2 * inset.height))
    }

    /// A place on the curve as (x, y) 0...1 of the part the points move in.
    static func unit(_ place: CGPoint) -> (x: Double, y: Double) {
        (min(1, max(0, (place.x - inset.width) / (size.width - 2 * inset.width))),
         min(1, max(0, (place.y - inset.height) / (size.height - 2 * inset.height))))
    }

    var body: some View {
        Canvas { context, size in
            var middle = Path()
            middle.move(to: CGPoint(x: 0, y: size.height / 2))
            middle.addLine(to: CGPoint(x: size.width, y: size.height / 2))
            context.stroke(middle, with: .color(Color(hex: "#2a2a2a")), lineWidth: 1)

            var curve = Path()
            let usable = size.width - 2 * Self.inset.width
            for step in 0...Int(size.width) {
                let x = Double(step)
                let hertz = RecordTakeToneMap.hz(x: (x - Self.inset.width) / usable)
                let gain = isOn ? RecordTakeToneMap.response(tone, atHz: hertz) : 0
                let y = Self.inset.height + RecordTakeToneMap.y(gainDB: gain) * (size.height - 2 * Self.inset.height)
                if step == 0 { curve.move(to: CGPoint(x: x, y: y)) } else { curve.addLine(to: CGPoint(x: x, y: y)) }
            }
            context.stroke(curve, with: .color(isOn ? RTLook.accent : RTLook.cap), style: StrokeStyle(lineWidth: 1.8, lineJoin: .round))

            for band in RecordTakeToneMap.Band.allCases {
                let point = Self.point(RecordTakeToneMap.band(band, of: tone))
                let dot = Path(ellipseIn: CGRect(x: point.x - 3.2, y: point.y - 3.2, width: 6.4, height: 6.4))
                context.fill(dot, with: .color(isOn ? RTLook.text : RTLook.cap))
            }
        }
        .frame(width: Self.size.width, height: Self.size.height)
        .background(RTLook.well)
        .clipShape(RoundedRectangle(cornerRadius: 6))
        .contentShape(Rectangle())
        .gesture(DragGesture(minimumDistance: 0)
            .onChanged { drag in
                let start = Self.unit(drag.startLocation)
                let band = dragging ?? RecordTakeToneMap.nearest(to: start.x, start.y, in: tone)
                dragging = band
                let place = Self.unit(drag.location)
                var changed = tone
                RecordTakeToneMap.set(band, to: RecordTakeToneMap.moved(RecordTakeToneMap.band(band, of: tone), toX: place.x, y: place.y),
                                      in: &changed)
                changed.on = true
                set(changed)
            }
            .onEnded { _ in dragging = nil })
        .help("Four points: low, mid, presence, air. Drag a point sideways for where it works, up or down for how much.")
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Tone curve")
        .accessibilityValue(Self.words(tone))
        .accessibilityIdentifier("record-take-tone-curve")
    }

    static func words(_ tone: VoiceSound.Tone) -> String {
        let names = ["low", "mid", "presence", "air"]
        return RecordTakeToneMap.Band.allCases.map { band in
            let value = RecordTakeToneMap.band(band, of: tone)
            return "\(names[band.rawValue]) \(RecordTakeWords.decibels(value.gainDB)) dB at \(Int(value.frequencyHz)) Hz"
        }.joined(separator: ", ")
    }
}

// MARK: - A stage

/// One stage of the sound: its switch, its name, its controls.
struct RTUnit<Content: View>: View {
    let name: String
    let small: String
    let isOn: Bool
    /// nil for the stage that cannot be turned off.
    var toggle: (() -> Void)?
    let identifier: String
    @ViewBuilder let content: Content

    var body: some View {
        HStack(spacing: 10) {
            Button { toggle?() } label: {
                Circle()
                    .fill(toggle == nil ? RTLook.soft : isOn ? RTLook.accent : Color(hex: "#555555"))
                    .frame(width: 9, height: 9)
                    .shadow(color: toggle != nil && isOn ? RTLook.accent.opacity(0.7) : .clear, radius: 3)
                    .frame(width: 17, height: 24)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .disabled(toggle == nil)
            .padding(.horizontal, -4)
            .help(toggle == nil ? "\(name) is always on" : isOn ? "Turn \(name) off" : "Turn \(name) on")
            .accessibilityLabel(name)
            .accessibilityValue(isOn ? "On" : "Off")
            .accessibilityIdentifier("\(identifier)-switch")
            VStack(alignment: .leading, spacing: 1) {
                Text(name).font(.system(size: 12, weight: .semibold)).foregroundColor(RTLook.text)
                Text(small).font(.system(size: 10)).foregroundColor(RTLook.soft).fixedSize(horizontal: false, vertical: true)
            }
            .frame(width: 74, alignment: .leading)
            content
        }
        .padding(.horizontal, 11)
        .padding(.vertical, 9)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 10).fill(RTLook.card))
        .overlay(RoundedRectangle(cornerRadius: 10).stroke(RTLook.line(0.07), lineWidth: 1))
        .opacity(isOn ? 1 : 0.45)
        .accessibilityIdentifier(identifier)
    }
}

// MARK: - The rack

struct RTRack: View, Equatable {
    let sound: VoiceSound
    /// "matches the other lines"
    let levelNote: String
    /// How much the compressor is holding down just now, to the nearest half dB.
    let holdingDownDB: Double
    let set: (VoiceSound) -> Void

    nonisolated static func == (lhs: RTRack, rhs: RTRack) -> Bool {
        lhs.sound == rhs.sound && lhs.levelNote == rhs.levelNote && lhs.holdingDownDB == rhs.holdingDownDB
    }

    @State private var showsPitch = false

    private func change(_ edit: (inout VoiceSound) -> Void) {
        let changed = RecordTakeSoundEdit.changed(sound, edit)
        if changed != sound { set(changed) }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            RTLook.cap("THE SOUND, IN ORDER").padding(.top, 2)
            ScrollView(.vertical, showsIndicators: false) { stages }
            Text("The recording as it was is always kept. The sound can be changed or taken off later, from the line.")
                .font(.system(size: 10)).foregroundColor(RTLook.dim).lineSpacing(2)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.bottom, 10)
        }
        .accessibilityIdentifier("record-take-rack")
    }

    /// The eight stages, top to bottom. Together they must fit the column
    /// they are drawn in (`RTRack.width`) whatever the sound is set to.
    var stages: some View {
        VStack(spacing: 6) {
            amplifier
            cleanUp
            toneStage
            evenOut
            room
            echo
            character
            limiter
        }
    }

    /// The width of the column the rack is drawn in.
    static let width: CGFloat = 300

    // Amplifier: louder, quieter.
    private var amplifier: some View {
        let on = RecordTakeSoundEdit.amplifierIsOn(sound)
        return RTUnit(name: "Amplifier", small: "louder, quieter", isOn: on, toggle: {
            change {
                if on { $0.level.auto = false; $0.level.trimDB = 0 } else { $0.level.auto = true }
            }
        }, identifier: "record-take-stage-amplifier") {
            RTDial(value: sound.level.trimDB, range: -12...12, step: 0.5, neutral: 0, isOn: on,
                   text: "\(RecordTakeWords.decibels(sound.level.trimDB)) dB", caption: "gain", resting: 0,
                   identifier: "record-take-dial-gain") { value in change { $0.level.trimDB = value } }
            Spacer(minLength: 0)
            Button { change { $0.level.auto.toggle() } } label: {
                HStack(alignment: .top, spacing: 4) {
                    Text(sound.level.auto && !sound.untouched ? "✓" : "○")
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundColor(sound.level.auto && !sound.untouched ? RTLook.accent : RTLook.dim)
                    Text(levelNote.isEmpty ? "matches the other lines" : levelNote)
                        .font(.system(size: 10)).foregroundColor(RTLook.soft)
                        .multilineTextAlignment(.leading)
                        .frame(maxWidth: 70, alignment: .leading)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .help("Brings the take to the loudness of the other lines by itself. The gain dial is added on top.")
            .accessibilityLabel("Match the other lines")
            .accessibilityValue(sound.level.auto && !sound.untouched ? "On" : "Off")
            .accessibilityIdentifier("record-take-level-auto")
        }
    }

    // Clean up: hum, hiss, room.
    private var cleanUp: some View {
        let on = !sound.untouched && sound.cleanUp.on
        return RTUnit(name: "Clean up", small: "hum, hiss, room", isOn: on, toggle: {
            change { $0.cleanUp.on = !on }
        }, identifier: "record-take-stage-cleanup") {
            RTDial(value: sound.cleanUp.rumbleCutHz, range: 0...400, step: 5, isOn: on,
                   text: sound.cleanUp.rumbleCutHz > 0 ? "\(Int(sound.cleanUp.rumbleCutHz)) Hz" : "off", caption: "rumble cut",
                   resting: 80, identifier: "record-take-dial-rumble") { value in
                change { $0.cleanUp.rumbleCutHz = value > 0 ? max(20, value) : 0; $0.cleanUp.on = true }
            }
            RTDial(value: sound.cleanUp.voiceIsolation, range: 0...1, step: 0.01, isOn: on,
                   text: RecordTakeSoundEdit.percent(sound.cleanUp.voiceIsolation), caption: "voice only", resting: 0,
                   help: "Takes away what is not the voice: hiss, hum, the room. Drag up or down.",
                   identifier: "record-take-dial-voice-only") { value in
                change { $0.cleanUp.voiceIsolation = value; $0.cleanUp.on = true }
            }
            Spacer(minLength: 0)
        }
    }

    // Tone: warmth, clarity.
    private var toneStage: some View {
        let on = !sound.untouched && sound.tone.on
        return RTUnit(name: "Tone", small: "warmth, clarity", isOn: on, toggle: {
            change { $0.tone.on = !on }
        }, identifier: "record-take-stage-tone") {
            HStack(spacing: 8) {
                RTToneCurve(tone: sound.tone, isOn: on) { tone in change { $0.tone = tone } }
                Text("low · mid\npresence\nair").font(.system(size: 9)).foregroundColor(RTLook.soft).lineSpacing(1.5).fixedSize()
            }
        }
    }

    // Even out: the compressor.
    private var evenOut: some View {
        let on = !sound.untouched && sound.compressor.on
        let held = on ? max(0, holdingDownDB) : 0
        return RTUnit(name: "Even out", small: "compressor", isOn: on, toggle: {
            change { $0.compressor.on = !on }
        }, identifier: "record-take-stage-evenout") {
            RTDial(value: sound.compressor.amount, range: 0...1, step: 0.01, isOn: on,
                   text: RecordTakeSoundEdit.percent(sound.compressor.amount), caption: "amount", resting: 0.4,
                   identifier: "record-take-dial-evenout") { value in
                // A one-click sound may carry exact settings; the dial takes over from them.
                change { $0.compressor.amount = value; $0.compressor.exact = nil; $0.compressor.on = true }
            }
            VStack(alignment: .leading, spacing: 3) {
                GeometryReader { geo in
                    ZStack(alignment: .trailing) {
                        RoundedRectangle(cornerRadius: 3).fill(RTLook.well)
                        RoundedRectangle(cornerRadius: 3).fill(RTLook.amber)
                            .frame(width: geo.size.width * min(1, held / 12))
                    }
                }
                .frame(height: 5)
                Text(held >= 0.5 ? "holding down \(RecordTakeSoundEdit.level(held)) dB" : "not holding down")
                    .font(.system(size: 9)).foregroundColor(RTLook.soft).lineLimit(1)
            }
            .frame(maxWidth: .infinity)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Holding down")
            .accessibilityValue("\(RecordTakeSoundEdit.level(held)) decibels")
        }
    }

    // Room: reverb.
    private var room: some View {
        let on = !sound.untouched && sound.room.on
        return RTUnit(name: "Room", small: "reverb", isOn: on, toggle: {
            change { $0.room.on = !on }
        }, identifier: "record-take-stage-room") {
            RTPopMenu(title: sound.room.kind.title, heading: "THE ROOM",
                      rows: VoiceSound.RoomKind.allCases.map {
                          RTMenuRow(id: $0.rawValue, title: $0.title, detail: Self.rings($0.measuredTailSeconds))
                      },
                      chosen: sound.room.kind.rawValue, compact: true, listWidth: 220,
                      help: "The room the voice is heard in", identifier: "record-take-room-kind") { id in
                guard let kind = VoiceSound.RoomKind(rawValue: id) else { return }
                change { $0.room.kind = kind; $0.room.on = true }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            RTDial(value: sound.room.amount, range: 0...1, step: 0.01, isOn: on,
                   text: RecordTakeSoundEdit.percent(sound.room.amount), caption: "how much", resting: 0.18,
                   identifier: "record-take-dial-room") { value in change { $0.room.amount = value; $0.room.on = true } }
        }
    }

    static func rings(_ seconds: Double) -> String {
        "rings for \(String(format: seconds < 1 ? "%.2f" : "%.1f", seconds)) s"
    }

    // Echo: delay.
    private var echo: some View {
        let on = !sound.untouched && sound.echo.on
        return RTUnit(name: "Echo", small: "delay", isOn: on, toggle: {
            change { $0.echo.on = !on }
        }, identifier: "record-take-stage-echo") {
          HStack(spacing: 6.5) {
            RTDial(value: sound.echo.timeSeconds, range: 0...2, step: 0.01, isOn: on,
                   text: String(format: "%.2f s", sound.echo.timeSeconds), caption: "time", resting: 0.28,
                   identifier: "record-take-dial-echo-time") { value in change { $0.echo.timeSeconds = value; $0.echo.on = true } }
            RTDial(value: sound.echo.repeats, range: 0...0.9, step: 0.01, isOn: on,
                   text: RecordTakeSoundEdit.percent(sound.echo.repeats), caption: "repeats", resting: 0.3,
                   identifier: "record-take-dial-echo-repeats") { value in change { $0.echo.repeats = value; $0.echo.on = true } }
            RTDial(value: sound.echo.amount, range: 0...1, step: 0.01, isOn: on,
                   text: RecordTakeSoundEdit.percent(sound.echo.amount), caption: "how much", resting: 0.18,
                   identifier: "record-take-dial-echo-amount") { value in change { $0.echo.amount = value; $0.echo.on = true } }
          }
        }
    }

    // Character: telephone, radio, pitch and speed.
    private var character: some View {
        let on = RecordTakeSoundEdit.characterIsOn(sound)
        let moved = sound.character.pitchCents != 0 || sound.character.speed != 1
        return RTUnit(name: "Character", small: "telephone, radio", isOn: on, toggle: {
            change {
                if on { $0.character = VoiceSound.VoiceCharacter() } else { $0.character.kind = .telephone }
            }
        }, identifier: "record-take-stage-character") {
            RTPopMenu(title: sound.character.kind.title,
                      rows: VoiceSound.CharacterKind.allCases.map { RTMenuRow(id: $0.rawValue, title: $0.title) },
                      chosen: sound.character.kind.rawValue, compact: true, listWidth: 160,
                      help: "Make the voice sound as if heard down a telephone or over a radio",
                      identifier: "record-take-character-kind") { id in
                guard let kind = VoiceSound.CharacterKind(rawValue: id) else { return }
                change { $0.character.kind = kind }
            }
            .fixedSize()
            Button { showsPitch.toggle() } label: {
                Text(RecordTakeSoundEdit.pitchAndSpeed(sound.character))
                    .font(.system(size: 10)).foregroundColor(moved ? RTLook.text : RTLook.soft)
                    .multilineTextAlignment(.trailing).lineLimit(2)
                    .frame(maxWidth: .infinity, alignment: .trailing)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .help("Make the voice higher or lower, faster or slower")
            .accessibilityIdentifier("record-take-pitch-speed")
            .popover(isPresented: $showsPitch, arrowEdge: .leading) { pitchAndSpeed }
        }
    }

    private var pitchAndSpeed: some View {
        VStack(alignment: .leading, spacing: 10) {
            RTLook.cap("PITCH AND SPEED")
            HStack(spacing: 14) {
                RTDial(value: sound.character.pitchCents, range: -2_400...2_400, step: 10, neutral: 0,
                       text: "\(RecordTakeSoundEdit.cents(sound.character.pitchCents)) cents", caption: "pitch", resting: 0,
                       help: "Higher or lower: 100 cents is one semitone. Drag up or down; double-click to put it back.",
                       identifier: "record-take-dial-pitch") { value in change { $0.character.pitchCents = value } }
                    .frame(width: 72)
                RTDial(value: sound.character.speed, range: 0.5...2, step: 0.01, neutral: 1,
                       text: RecordTakeSoundEdit.speed(sound.character.speed), caption: "speed", resting: 1,
                       help: "Faster or slower; the take becomes shorter or longer. Double-click to put it back.",
                       identifier: "record-take-dial-speed") { value in change { $0.character.speed = value } }
                    .frame(width: 72)
            }
            Text("Changing the speed changes how long the take is.")
                .font(.system(size: 10)).foregroundColor(RTLook.soft)
        }
        .padding(14)
        .background(RTLook.pop)
        .environment(\.colorScheme, .dark)
    }

    // Limiter: always on.
    private var limiter: some View {
        RTUnit(name: "Limiter", small: "always on", isOn: !sound.untouched, toggle: nil, identifier: "record-take-stage-limiter") {
            Text(sound.untouched
                 ? "Off while the take is as recorded"
                 : "Never louder than \(RecordTakeSoundEdit.level(sound.ceilingDB)) dB, so nothing distorts")
                .font(.system(size: 10)).foregroundColor(RTLook.soft).lineSpacing(1.5)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}
