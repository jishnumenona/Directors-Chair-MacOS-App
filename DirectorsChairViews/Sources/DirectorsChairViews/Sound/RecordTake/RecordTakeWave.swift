// DirectorsChairViews/Sound/RecordTake/RecordTakeWave.swift
//
// DC-0199: the middle of the "Record a take" screen: the ruler, the take
// in use as a guide, the large waveform of the take being recorded or
// shaped, the row of takes, and the level meter beside them.

import DirectorsChairServices
import SwiftUI

// MARK: - A waveform as bars

/// A waveform drawn as bars two points wide, three apart, over `span`
/// seconds. Bars past the end of the sound are not drawn; a pause is a
/// dotted line.
struct RTBars: View, Equatable {
    let wave: WaveformSummary
    let span: Double
    let color: Color
    /// How much of half the height the loudest bar takes.
    var amplitude = 0.8
    /// Bars after this many seconds are drawn fainter: the ringing tail.
    var fadeAfter: Double?
    var quietHeight = 0.8

    nonisolated static func == (lhs: RTBars, rhs: RTBars) -> Bool {
        lhs.span == rhs.span && lhs.amplitude == rhs.amplitude && lhs.fadeAfter == rhs.fadeAfter
            && lhs.quietHeight == rhs.quietHeight && lhs.color == rhs.color && lhs.wave == rhs.wave
    }

    var body: some View {
        Canvas { context, size in
            let count = RecordTakeBars.count(width: size.width)
            let bars = RecordTakeBars.bars(wave, span: span, count: count)
            let mid = size.height / 2
            let fadeFrom = fadeAfter.map { Int(($0 / span * Double(count)).rounded(.up)) } ?? Int.max
            var main = Path(), tail = Path()
            for (index, bar) in bars.enumerated() {
                guard let bar else { break }
                let height = max(quietHeight, RecordTakeBars.height(peak: bar) * amplitude * mid)
                let rect = CGRect(x: Double(index) * RecordTakeBars.pitch, y: mid - height, width: 2, height: height * 2)
                if index >= fadeFrom {
                    tail.addRoundedRect(in: rect, cornerSize: CGSize(width: 1, height: 1))
                } else {
                    main.addRoundedRect(in: rect, cornerSize: CGSize(width: 1, height: 1))
                }
            }
            context.fill(main, with: .color(color))
            context.fill(tail, with: .color(color.opacity(0.7)))
        }
    }
}

// MARK: - The ruler

struct RTRuler: View, Equatable {
    let span: Double

    nonisolated static func == (lhs: RTRuler, rhs: RTRuler) -> Bool { lhs.span == rhs.span }

    var body: some View {
        Canvas { context, size in
            let most = min(9, max(2, Int(size.width / 70)))
            for tick in RecordTakeRuler.ticks(span: span, most: most) {
                let text = Text(tick.label).font(.system(size: 10)).monospacedDigit().foregroundColor(RTLook.soft)
                let x = 2 + tick.position * (size.width - 4)
                let anchor: UnitPoint = tick.position < 0.001 ? .leading : tick.position > 0.999 ? .trailing : .center
                context.draw(text, at: CGPoint(x: x, y: size.height / 2), anchor: anchor)
            }
        }
        .frame(height: 13)
        .accessibilityHidden(true)
    }
}

// MARK: - A lane

/// The rounded dark bed a waveform lies in.
struct RTLane<Content: View>: View {
    var border: Color = RTLook.line(0.06)
    @ViewBuilder let content: Content

    var body: some View {
        content
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(RTLook.lane)
            .clipShape(RoundedRectangle(cornerRadius: 10))
            .overlay(RoundedRectangle(cornerRadius: 10).stroke(border, lineWidth: 1))
    }
}

/// The small lane on top: the take in use while recording, the chosen take
/// as it was recorded while shaping.
struct RTSmallLane: View, Equatable {
    let label: String
    let wave: WaveformSummary
    let span: Double
    var amplitude = 0.62

    nonisolated static func == (lhs: RTSmallLane, rhs: RTSmallLane) -> Bool {
        lhs.label == rhs.label && lhs.span == rhs.span && lhs.amplitude == rhs.amplitude && lhs.wave == rhs.wave
    }

    var body: some View {
        RTLane {
            ZStack(alignment: .topLeading) {
                RTBars(wave: wave, span: span, color: RTLook.guideWave, amplitude: amplitude).equatable()
                RTLook.cap(label, color: RTLook.dim).padding(.leading, 10).padding(.top, 6)
            }
        }
        .frame(height: 64)
    }

    /// "GUIDE · THE TAKE IN USE · Gemini 3.8 Flash TTS": the first part of
    /// the guide's label in capitals, who made it as it is written.
    static func guideLabel(_ label: String) -> String {
        let parts = label.components(separatedBy: " · ")
        guard let first = parts.first, !first.isEmpty else { return "GUIDE" }
        return (["GUIDE", first.uppercased()] + parts.dropFirst()).joined(separator: " · ")
    }
}

// MARK: - The large lane

struct RTBigLane: View {
    let state: RecordTakeState
    let live: RecordTakeLive
    let seek: (Double) -> Void

    /// What the lane is drawing just now.
    struct Showing: Equatable {
        var label: String
        var labelColor: Color
        var wave: WaveformSummary?
        var color: Color
        var fadeAfter: Double?
        var tailEnds: Double?
        var isLive = false
    }

    static func showing(_ state: RecordTakeState, live: RecordTakeLive) -> Showing {
        let groups = RecordTakeFaces.groups(for: state)
        if state.isRecording {
            return Showing(label: "TAKE \(state.takeNumber) · RECORDING", labelColor: RTLook.redText,
                           wave: live.wave, color: RTLook.redWave, isLive: true)
        }
        if state.countdown != nil {
            return Showing(label: "TAKE \(state.takeNumber) · GET READY", labelColor: RTLook.redText,
                           wave: nil, color: RTLook.redWave, isLive: true)
        }
        guard state.face == .shaping, let take = state.take else {
            return Showing(label: "TAKE \(state.takeNumber) · READY TO RECORD", labelColor: RTLook.dim, wave: nil, color: RTLook.redWave)
        }
        if groups.shaped, let shaped = state.shaped {
            let name = state.soundName.isEmpty ? "" : " · \(state.soundName)"
            return Showing(label: "TAKE \(take.number) · WITH EFFECTS\(name)", labelColor: RTLook.blue,
                           wave: shaped.wave, color: RTLook.blue,
                           fadeAfter: shaped.tailSeconds > 0 ? shaped.seconds : nil,
                           tailEnds: shaped.tailSeconds > 0 ? shaped.seconds + shaped.tailSeconds : nil)
        }
        let making = state.isShaping && state.side == .withEffects ? " · MAKING THE SOUND" : ""
        return Showing(label: "TAKE \(take.number) · AS RECORDED\(making)", labelColor: RTLook.soft,
                       wave: take.wave, color: RTLook.light)
    }

    var body: some View {
        let showing = Self.showing(state, live: live)
        let groups = RecordTakeFaces.groups(for: state)
        let span = max(0.1, state.spanSeconds)
        let canSeek = !showing.isLive && state.take != nil
        RTLane(border: showing.isLive ? RTLook.red.opacity(0.35) : RTLook.line(0.06)) {
            GeometryReader { geo in
                let width = geo.size.width, height = geo.size.height
                ZStack(alignment: .topLeading) {
                    Rectangle().fill(RTLook.line(0.08)).frame(height: 1).offset(y: height / 2)
                    if let wave = showing.wave {
                        RTBars(wave: wave, span: span, color: showing.color, amplitude: 0.84, fadeAfter: showing.fadeAfter)
                            .equatable()
                            .opacity(state.isShaping ? 0.55 : 1)
                    }
                    if groups.guideEnd, let guide = state.guide, guide.seconds > 0, guide.seconds <= span {
                        guideEnd(at: guide.seconds / span * width, seconds: guide.seconds, width: width, height: height)
                    }
                    if let tailEnds = showing.tailEnds {
                        Text("the room dies away here; it is kept")
                            .font(.system(size: 10)).foregroundColor(RTLook.soft).lineLimit(1)
                            .frame(width: 260, alignment: .trailing)
                            .offset(x: min(width - 8, tailEnds / span * width) - 260, y: height - 22)
                    }
                    if let at = playhead(showing) {
                        Rectangle().fill(showing.isLive ? RTLook.red : RTLook.text)
                            .frame(width: 2, height: height)
                            .offset(x: min(width - 2, max(0, at / span * width)))
                    }
                    RTLook.cap(showing.label, color: showing.labelColor).padding(.leading, 10).padding(.top, 8)
                    if let count = state.countdown {
                        Text("\(count)")
                            .font(RTLook.mono(140, weight: .semibold))
                            .foregroundColor(RTLook.text.opacity(0.92))
                            .frame(width: width, height: height)
                            .accessibilityIdentifier("record-take-countdown")
                    } else if showing.wave == nil {
                        Text(RTLook.rich("Press **R** or the red button to record"))
                            .font(.system(size: 12)).foregroundColor(RTLook.dim)
                            .padding(.horizontal, 12).padding(.vertical, 4)
                            .background(RTLook.lane)
                            .frame(width: width, height: height)
                    }
                }
                .contentShape(Rectangle())
                .gesture(DragGesture(minimumDistance: 0).onChanged { drag in
                    guard canSeek, width > 0 else { return }
                    seek(min(span, max(0, drag.location.x / width * span)))
                })
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(showing.label.capitalized)
        .accessibilityIdentifier("record-take-waveform")
    }

    private func playhead(_ showing: Showing) -> Double? {
        if state.isRecording { return live.playheadSeconds ?? live.seconds }
        guard state.countdown == nil, state.take != nil else { return nil }
        return live.playheadSeconds
    }

    private func guideEnd(at x: Double, seconds: Double, width: Double, height: Double) -> some View {
        let label = "\(RecordTakeWords.length(seconds)) · where the take in use ends"
        let fitsOnLeft = x > 232
        return ZStack(alignment: .topLeading) {
            Path { path in
                path.move(to: CGPoint(x: x, y: 0))
                path.addLine(to: CGPoint(x: x, y: height))
            }
            .stroke(RTLook.amber, style: StrokeStyle(lineWidth: 1.5, dash: [5, 4]))
            Text(label)
                .font(.system(size: 10)).foregroundColor(RTLook.amber).lineLimit(1)
                .frame(width: 224, alignment: fitsOnLeft ? .trailing : .leading)
                .offset(x: fitsOnLeft ? x - 232 : x + 8, y: height - 22)
        }
    }
}

// MARK: - The takes

/// A button that looks only like what is drawn inside it, whether or not
/// it can be pressed just now: the earlier takes stay bright while another
/// is being recorded, as drawn.
struct RTAsDrawnStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.opacity(configuration.isPressed ? 0.8 : 1)
    }
}

/// The row of takes. While a take is being recorded its card grows with
/// it; at any other time the row stands still, whatever the playhead does.
struct RTTakeCards: View, Equatable {
    let state: RecordTakeState
    /// The take being recorded: its waveform, its length, whether it
    /// distorted. Empty when nothing is being recorded.
    let liveWave: WaveformSummary
    let liveSeconds: Double
    let liveClipped: Bool
    let actions: RecordTakeActions

    init(state: RecordTakeState, live: RecordTakeLive, actions: RecordTakeActions) {
        self.state = state
        self.liveWave = state.isRecording ? live.wave : WaveformSummary(secondsPerSlice: 0.01, low: [], high: [])
        self.liveSeconds = state.isRecording ? live.seconds : 0
        self.liveClipped = state.isRecording && live.clipped
        self.actions = actions
    }

    nonisolated static func == (lhs: RTTakeCards, rhs: RTTakeCards) -> Bool {
        lhs.liveSeconds == rhs.liveSeconds && lhs.liveClipped == rhs.liveClipped && lhs.state == rhs.state
            && lhs.liveWave == rhs.liveWave
    }

    var body: some View {
        let groups = RecordTakeFaces.groups(for: state)
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 8) {
                cards
                trailing(groups, narrow: false)
            }
            HStack(spacing: 8) {
                // More takes than fit: the row scrolls, and the chosen take is brought into view.
                ScrollViewReader { reader in
                    ScrollView(.horizontal, showsIndicators: false) { cards }
                        .onAppear { reader.scrollTo(state.isRecording ? "live" : state.takeID ?? "", anchor: .center) }
                        .onChange(of: state.takeID) { _, id in
                            withAnimation(.easeOut(duration: 0.2)) { reader.scrollTo(id ?? "", anchor: .center) }
                        }
                        .onChange(of: state.isRecording) { _, recording in
                            if recording { reader.scrollTo("live", anchor: .trailing) }
                        }
                }
                trailing(groups, narrow: true).layoutPriority(1)
            }
        }
        .frame(height: RTTakeCard.height)
        .padding(.bottom, 10)
    }

    private var cards: some View {
        HStack(spacing: 8) {
            ForEach(state.takes) { take in
                let chosen = !state.isRecording && state.countdown == nil && take.id == state.takeID
                Button { actions.chooseTake(take.id) } label: {
                    RTTakeCard(title: take.title, length: RecordTakeWords.length(take.seconds), wave: take.wave,
                               span: max(0.1, state.spanSeconds), look: chosen ? .chosen : .plain,
                               clipped: take.clipped, endedBecause: take.endedBecause)
                        .equatable()
                }
                .buttonStyle(RTAsDrawnStyle())
                .disabled(state.isRecording)
                .help(take.endedBecause ?? (take.clipped ? "This take distorted somewhere. Click to hear it."
                                                         : "Click to hear this take and shape its sound"))
                .accessibilityLabel("\(take.title), \(RecordTakeWords.length(take.seconds))")
                .accessibilityAddTraits(chosen ? .isSelected : [])
                .accessibilityIdentifier("record-take-card-\(take.number)")
                .id(take.id)
            }
            if state.isRecording {
                RTTakeCard(title: "Take \(state.takeNumber)", length: RecordTakeWords.length(liveSeconds), wave: liveWave,
                           span: max(0.1, state.spanSeconds), look: .live, clipped: liveClipped, endedBecause: nil)
                    .accessibilityIdentifier("record-take-card-live")
                    .id("live")
            }
        }
    }

    @ViewBuilder
    private func trailing(_ groups: RecordTakeFaces.Groups, narrow: Bool) -> some View {
        if groups.openInEditor {
            if !narrow { Spacer(minLength: 0) }
            Button("Open in the Editor") { actions.openInEditor() }
                .buttonStyle(RTButtonStyle())
                .help("Open this take in the waveform editor, to trim it or mend a word")
                .accessibilityIdentifier("record-take-open-editor")
        } else {
            let note = Text(state.takes.isEmpty && !state.isRecording
                            ? "Each recording is kept here as a take until you close." : state.takesNote)
                .font(.system(size: 10)).foregroundColor(RTLook.dim).lineSpacing(2)
                .fixedSize(horizontal: false, vertical: true)
            if narrow {
                note.frame(width: 150, alignment: .leading).padding(.leading, 6)
            } else {
                // Wraps as drawn beside three cards; asks for no more than that to count as fitting.
                note.frame(minWidth: 120, idealWidth: 160, maxWidth: .infinity, alignment: .leading).padding(.leading, 6)
            }
        }
    }
}

struct RTTakeCard: View, Equatable {
    enum Look { case plain, chosen, live }
    let title: String
    let length: String
    let wave: WaveformSummary
    let span: Double
    let look: Look
    let clipped: Bool
    let endedBecause: String?

    nonisolated static func == (lhs: RTTakeCard, rhs: RTTakeCard) -> Bool {
        lhs.title == rhs.title && lhs.length == rhs.length && lhs.span == rhs.span && lhs.look == rhs.look
            && lhs.clipped == rhs.clipped && lhs.endedBecause == rhs.endedBecause && lhs.wave == rhs.wave
    }

    static let height: CGFloat = 74

    var body: some View {
        let tint: Color = look == .live ? RTLook.redText : look == .chosen ? RTLook.accent : RTLook.text
        let waveColor: Color = look == .live ? RTLook.redWave : look == .chosen ? RTLook.accent : RTLook.cardWave
        VStack(alignment: .leading, spacing: 5) {
            HStack(spacing: 5) {
                Text(title).font(.system(size: 11, weight: .bold)).foregroundColor(tint)
                if clipped {
                    Circle().fill(RTLook.red).frame(width: 6, height: 6).accessibilityLabel("Distorted")
                }
                if endedBecause != nil {
                    Image(systemName: "exclamationmark.triangle.fill").font(.system(size: 9)).foregroundColor(RTLook.amber)
                }
                Spacer(minLength: 4)
                Text(length).font(RTLook.mono(10)).foregroundColor(look == .live ? RTLook.redText : RTLook.soft)
            }
            RTBars(wave: wave, span: span, color: waveColor, amplitude: 0.9).equatable().frame(height: 26)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 8)
        .frame(width: 186, height: RTTakeCard.height, alignment: .top)
        .background(RoundedRectangle(cornerRadius: 9)
            .fill(look == .live ? RTLook.liveCard : look == .chosen ? RTLook.chosenCard : RTLook.card))
        .overlay(RoundedRectangle(cornerRadius: 9)
            .stroke(look == .live ? RTLook.red : look == .chosen ? RTLook.accent : RTLook.line(0.07), lineWidth: 1))
        .contentShape(RoundedRectangle(cornerRadius: 9))
    }
}

// MARK: - The meter

struct RTMeter: View, Equatable {
    let levelDB: Double
    let averageDB: Double
    let heldDB: Double
    let clipped: Bool
    let showsTarget: Bool
    /// The figure under the bars: "−7.4".
    let peak: String

    nonisolated static func == (lhs: RTMeter, rhs: RTMeter) -> Bool {
        lhs.levelDB == rhs.levelDB && lhs.averageDB == rhs.averageDB && lhs.heldDB == rhs.heldDB
            && lhs.clipped == rhs.clipped && lhs.showsTarget == rhs.showsTarget && lhs.peak == rhs.peak
    }

    private static let scale = Gradient(stops: [
        .init(color: RTLook.accent, location: 0), .init(color: RTLook.accent, location: 0.72),
        .init(color: RTLook.amber, location: 0.88), .init(color: RTLook.red, location: 1)
    ])

    var body: some View {
        VStack(spacing: 6) {
            Circle()
                .fill(clipped ? RTLook.red : Color(hex: "#3a1512"))
                .overlay(Circle().stroke(clipped ? RTLook.red : Color(hex: "#5a2a26"), lineWidth: 1))
                .frame(width: 9, height: 9)
                .help(clipped ? "The recording distorted: it was too loud" : "Turns red if the recording distorts")
            GeometryReader { geo in
                let height = geo.size.height, width = geo.size.width
                let target = RecordTakeMeterScale.target()
                // The two bars fill the lane exactly. The box and the held line
                // are laid over them and reach a little past each side, as drawn,
                // without taking part in the bars' own width.
                HStack(spacing: 4) {
                    bar(height: height) {
                        LinearGradient(gradient: Self.scale, startPoint: .bottom, endPoint: .top)
                    }
                    .mask(alignment: .bottom) { bed(height * RecordTakeMeterScale.height(levelDB), full: height) }
                    .background(RoundedRectangle(cornerRadius: 4).fill(RTLook.well))
                    bar(height: height) { RTLook.accentDim }
                        .mask(alignment: .bottom) { bed(height * RecordTakeMeterScale.height(averageDB), full: height) }
                        .background(RoundedRectangle(cornerRadius: 4).fill(RTLook.well))
                }
                .frame(width: width, height: height)
                .overlay(alignment: .topLeading) {
                    if showsTarget {
                        RoundedRectangle(cornerRadius: 3)
                            .stroke(RTLook.amber.opacity(0.7), style: StrokeStyle(lineWidth: 1, dash: [3, 2]))
                            .frame(width: width + 8, height: max(2, height * target.height))
                            .offset(x: -4, y: height * target.top)
                    }
                }
                .overlay(alignment: .topLeading) {
                    if heldDB > RecordTakeState.meterFloorDB {
                        Rectangle().fill(RTLook.text)
                            .frame(width: width + 4, height: 2)
                            .offset(x: -2, y: min(height - 2, height * (1 - RecordTakeMeterScale.height(heldDB))))
                    }
                }
            }
            RTLook.cap("PEAK", size: 8)
            Text(peak).font(RTLook.mono(10)).foregroundColor(RTLook.text).lineLimit(1).minimumScaleFactor(0.8)
        }
        .padding(.vertical, 8)
        .padding(.horizontal, 6)
        .frame(width: 46)
        .background(RoundedRectangle(cornerRadius: 10).fill(RTLook.card))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Level")
        .accessibilityValue("\(peak) decibels\(clipped ? ", distorted" : "")")
        .accessibilityIdentifier("record-take-meter")
    }

    private func bar<Fill: View>(height: Double, @ViewBuilder fill: () -> Fill) -> some View {
        fill().frame(maxWidth: .infinity).frame(height: height).clipShape(RoundedRectangle(cornerRadius: 4))
    }

    /// The part of a bar that is lit, from the bottom.
    private func bed(_ lit: Double, full: Double) -> some View {
        VStack(spacing: 0) {
            Spacer(minLength: 0)
            Rectangle().frame(height: max(0, min(full, lit)))
        }
        .frame(height: full)
    }
}
