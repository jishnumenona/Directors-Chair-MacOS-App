// DirectorsChairViews/Sound/RecordTake/RecordTakeTakes.swift
//
// DC-0202: the left-hand column of the "Record a take" screen. The scene's
// picture, and under it every take of the line in a list that scrolls: the
// take the film plays now, the takes kept with the line on another day, the
// takes of this sitting. Each is listened to, approved or rejected where it
// stands; the take being recorded grows in a red row at the end.
//
// The column stands still while the playhead moves: it is drawn again only
// when a take is chosen or judged, and while one is being recorded.

import DirectorsChairServices
import SwiftUI

// MARK: - The column

struct RTTakes: View, Equatable {
    let state: RecordTakeState
    /// The take being recorded: its waveform, its length, its loudest
    /// moment, whether it distorted. Empty when nothing is being recorded.
    let liveWave: WaveformSummary
    let liveSeconds: Double
    let liveLoudestDB: Double?
    let liveClipped: Bool
    let actions: RecordTakeActions
    /// A picture of the scene already in hand (a test's).
    var readyPicture: CGImage?

    static let liveID = "live"

    init(state: RecordTakeState, live: RecordTakeLive, actions: RecordTakeActions, readyPicture: CGImage? = nil) {
        self.state = state
        self.liveWave = state.isRecording ? live.wave : WaveformSummary(secondsPerSlice: 0.01, low: [], high: [])
        self.liveSeconds = state.isRecording ? live.seconds : 0
        self.liveLoudestDB = state.isRecording ? live.loudestDB : nil
        self.liveClipped = state.isRecording && live.clipped
        self.actions = actions
        self.readyPicture = readyPicture
    }

    nonisolated static func == (lhs: RTTakes, rhs: RTTakes) -> Bool {
        let one = lhs.state, other = rhs.state
        return lhs.liveSeconds == rhs.liveSeconds && lhs.liveLoudestDB == rhs.liveLoudestDB && lhs.liveClipped == rhs.liveClipped
            && one.takeID == other.takeID && one.isPlaying == other.isPlaying && one.isRecording == other.isRecording
            && (one.countdown == nil) == (other.countdown == nil) && one.takeNumber == other.takeNumber
            && one.spanSeconds == other.spanSeconds && one.takesNote == other.takesNote
            && one.scene == other.scene && one.person == other.person && lhs.readyPicture === rhs.readyPicture
            && one.takes == other.takes && lhs.liveWave == rhs.liveWave
    }

    var body: some View {
        let groups = RecordTakeFaces.groups(for: state)
        VStack(alignment: .leading, spacing: 8) {
            RTStill(scene: state.scene, person: state.person, ready: readyPicture).equatable()
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                RTLook.cap("TAKES OF THIS LINE")
                Spacer(minLength: 4)
                Text("↑ ↓ to move").font(.system(size: 10)).foregroundColor(RTLook.soft).lineLimit(1).fixedSize()
            }
            .padding(.horizontal, 2)
            .padding(.top, 2)
            list(busy: groups.liveTake)
            if !state.takesNote.isEmpty {
                Text(RTLook.rich(state.takesNote, bold: RTLook.mid))
                    .font(.system(size: 10)).foregroundColor(RTLook.dim).lineSpacing(2.5)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.bottom, 10)
            }
        }
    }

    /// The rows. More takes than the column is tall: the list scrolls, and
    /// the take being listened to, or the one being recorded, is kept in view.
    private func list(busy: Bool) -> some View {
        let span = max(0.1, state.spanSeconds)
        return ScrollViewReader { reader in
            ScrollView(.vertical, showsIndicators: false) {
                VStack(spacing: 8) {
                    RTTakeRows(takes: state.takes, takeID: state.takeID, isPlaying: state.isPlaying, isBusy: busy,
                               span: span, actions: actions)
                        .equatable()
                    if busy {
                        RTLiveTakeRow(number: state.takeNumber, isRecording: state.isRecording, seconds: liveSeconds,
                                      wave: liveWave, loudestDB: liveLoudestDB, clipped: liveClipped, span: span)
                            .equatable()
                            .id(Self.liveID)
                    } else if state.takes.isEmpty {
                        Text("No take yet").font(.system(size: 11)).foregroundColor(RTLook.faint)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(.horizontal, 2)
                    }
                }
                // Room under the last row, so it clears the fade below.
                .padding(.bottom, 14)
            }
            // The list fades out at its lower edge: a row that is cut there
            // is seen to go on, which says the list scrolls.
            .mask {
                VStack(spacing: 0) {
                    Rectangle()
                    LinearGradient(colors: [.black, .clear], startPoint: .top, endPoint: .bottom).frame(height: 14)
                }
            }
            .onAppear {
                if busy { reader.scrollTo(Self.liveID, anchor: .bottom) } else if let id = state.takeID { reader.scrollTo(id) }
            }
            .onChange(of: state.takeID) { _, id in
                guard let id else { return }
                withAnimation(.easeOut(duration: 0.2)) { reader.scrollTo(id) }
            }
            .onChange(of: busy) { _, busy in
                if busy { reader.scrollTo(Self.liveID, anchor: .bottom) }
            }
        }
        .frame(maxHeight: .infinity, alignment: .top)
    }
}

// MARK: - The scene's picture

/// The picture of the scene the line is in, with where it is and who speaks
/// written on it. It is cut to the column: a wide picture does not widen it.
struct RTStill: View, Equatable {
    let scene: RecordTakeState.SceneCard
    let person: RecordTakeState.Person
    var ready: CGImage?

    static let height: CGFloat = 84

    nonisolated static func == (lhs: RTStill, rhs: RTStill) -> Bool {
        lhs.scene == rhs.scene && lhs.person == rhs.person && lhs.ready === rhs.ready
    }

    var body: some View {
        let caption = RecordTakeRows.stillCaption(scene: scene, person: person)
        RTPicture(url: scene.picture, maxPixel: 720, ready: ready) {
            // No picture of the scene yet: a dark room with one warm light.
            ZStack {
                LinearGradient(colors: [Color(hex: "#141b24"), Color(hex: "#1c2430"), Color(hex: "#2a2018")],
                               startPoint: .topLeading, endPoint: .bottomTrailing)
                RadialGradient(colors: [Color(hex: "#3c5878").opacity(0.55), .clear], center: UnitPoint(x: 0.3, y: 0.4),
                               startRadius: 0, endRadius: 190)
                RadialGradient(colors: [Color(hex: "#ffc478").opacity(0.55), .clear], center: UnitPoint(x: 0.72, y: 0.58),
                               startRadius: 0, endRadius: 95)
            }
        }
        .frame(height: Self.height)
        .frame(maxWidth: .infinity)
        .overlay {
            LinearGradient(stops: [.init(color: .clear, location: 0.4), .init(color: .black.opacity(0.66), location: 1)],
                           startPoint: .top, endPoint: .bottom)
        }
        .overlay(alignment: .bottomLeading) {
            VStack(alignment: .leading, spacing: 1) {
                Text(scene.title).font(.system(size: 11, weight: .semibold)).foregroundColor(RTLook.text).lineLimit(1)
                if !caption.isEmpty {
                    Text(caption).font(.system(size: 10)).foregroundColor(Color(hex: "#d8d8d8")).lineLimit(1)
                }
            }
            .padding(.horizontal, 10)
            .padding(.bottom, 7)
        }
        .clipShape(RoundedRectangle(cornerRadius: 10))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel([scene.title, caption].filter { !$0.isEmpty }.joined(separator: ", "))
    }
}

// MARK: - The rows

/// Every take there is, one row each. It is drawn again only when a take
/// is added, chosen, judged, played or paused.
struct RTTakeRows: View, Equatable {
    let takes: [RecordTakeState.Take]
    let takeID: String?
    let isPlaying: Bool
    /// A take is being recorded or counted in: nothing here can be pressed.
    let isBusy: Bool
    let span: Double
    let actions: RecordTakeActions

    nonisolated static func == (lhs: RTTakeRows, rhs: RTTakeRows) -> Bool {
        lhs.takeID == rhs.takeID && lhs.isPlaying == rhs.isPlaying && lhs.isBusy == rhs.isBusy && lhs.span == rhs.span
            && lhs.takes == rhs.takes
    }

    var body: some View {
        VStack(spacing: 8) {
            ForEach(takes) { take in
                // While a take is being recorded none of the others is the one in hand.
                let chosen = !isBusy && take.id == takeID
                RTTakeRow(take: take, span: span, isChosen: chosen, isPlaying: chosen && isPlaying, isBusy: isBusy,
                          actions: actions)
                    .equatable()
                    .id(take.id)
            }
        }
    }
}

/// One take: its name and what was decided about it, how long it is, its
/// waveform, a line about it, and what can be done with it.
struct RTTakeRow: View, Equatable {
    let take: RecordTakeState.Take
    let span: Double
    /// The take being listened to: a light border, and its buttons say what they do.
    let isChosen: Bool
    let isPlaying: Bool
    let isBusy: Bool
    let actions: RecordTakeActions

    nonisolated static func == (lhs: RTTakeRow, rhs: RTTakeRow) -> Bool {
        lhs.isChosen == rhs.isChosen && lhs.isPlaying == rhs.isPlaying && lhs.isBusy == rhs.isBusy && lhs.span == rhs.span
            && lhs.take == rhs.take
    }

    var body: some View {
        let approved = take.verdict == .approved, rejected = take.verdict == .rejected
        let shape = RoundedRectangle(cornerRadius: 9)
        VStack(alignment: .leading, spacing: 5) {
            RTTakeTop(title: take.title, badge: RecordTakeRows.badge(of: take), length: RecordTakeWords.length(take.seconds),
                      tint: approved ? RTLook.accent : RTLook.text, lengthColor: RTLook.soft, isStruck: rejected,
                      clipped: take.clipped, ended: take.endedBecause != nil)
            RTBars(wave: take.wave, span: span, color: approved ? RTLook.accent : RTLook.cardWave, amplitude: 0.9)
                .equatable()
                .frame(height: 22)
            bottom
        }
        .padding(EdgeInsets(top: 8, leading: 10, bottom: 7, trailing: 10))
        .background(shape.fill(approved ? RTLook.chosenCard : RTLook.card))
        .overlay(shape.stroke(isChosen ? RTLook.light : approved ? RTLook.accent : RTLook.line(0.07), lineWidth: 1))
        .opacity(rejected ? 0.46 : 1)
        .contentShape(shape)
        .onTapGesture {
            guard !rejected, !isBusy else { return }
            actions.chooseTake(take.id)
        }
        .help(take.endedBecause ?? (rejected ? "Rejected: it is let go when you close. Put it back to keep it."
                                             : "Click to listen to this take and shape its sound"))
        .accessibilityElement(children: .contain)
        .accessibilityLabel(RecordTakeRows.spoken(take))
        .accessibilityAddTraits(isChosen ? .isSelected : [])
        .accessibilityIdentifier("record-take-row-\(take.id)")
    }

    /// The line about the take and its buttons side by side, as drawn; the
    /// buttons under the line when the two together are wider than the row.
    private var bottom: some View {
        let caption = RecordTakeRows.caption(of: take, isPlaying: isPlaying)
        let kinds = RecordTakeRows.actions(of: take)
        return ViewThatFits(in: .horizontal) {
            HStack(spacing: 6) {
                words(caption).lineLimit(1).fixedSize()
                Spacer(minLength: 0)
                buttons(kinds)
            }
            VStack(alignment: .leading, spacing: 5) {
                words(caption).lineLimit(2).fixedSize(horizontal: false, vertical: true)
                HStack(spacing: 0) {
                    Spacer(minLength: 0)
                    buttons(kinds)
                }
            }
        }
    }

    private func words(_ caption: String) -> some View {
        Text(caption).font(.system(size: 10)).foregroundColor(RTLook.soft)
    }

    private func buttons(_ kinds: [RecordTakeRows.Action]) -> some View {
        HStack(spacing: 5) {
            ForEach(kinds, id: \.self) { kind in button(kind) }
        }
        .disabled(isBusy)
    }

    @ViewBuilder
    private func button(_ kind: RecordTakeRows.Action) -> some View {
        let approved = take.verdict == .approved
        switch kind {
        case .listen:
            Button {
                if isChosen { actions.play() } else { actions.chooseTake(take.id) }
            } label: {
                Image(systemName: isPlaying ? "pause.fill" : "play.fill").font(.system(size: 9))
            }
            .buttonStyle(RTTakeButtonStyle(kind: isPlaying ? .playing : .plain))
            .help(isPlaying ? "Pause" : "Listen to this take")
            .accessibilityLabel(isPlaying ? "Pause" : "Listen")
            .accessibilityIdentifier("record-take-listen-\(take.id)")
        case .approve:
            Button { actions.approveTake(take.id) } label: {
                HStack(spacing: 5) {
                    Image(systemName: "checkmark").font(.system(size: 9, weight: .bold))
                    // The approved take says so wherever it stands; the others
                    // say what the button does only on the take in hand.
                    if approved { Text("Approved") } else if isChosen { Text("Approve") }
                }
            }
            .buttonStyle(RTTakeButtonStyle(kind: approved ? .on : .plain))
            .help(approved ? "Approved: Use This Take puts it in the film. Click to take the mark off."
                           : "Approve this take: Use This Take then puts it in the film")
            .accessibilityLabel(approved ? "Approved" : "Approve")
            .accessibilityAddTraits(approved ? .isSelected : [])
            .accessibilityIdentifier("record-take-approve-\(take.id)")
        case .reject:
            Button { actions.rejectTake(take.id) } label: {
                HStack(spacing: 5) {
                    Image(systemName: "xmark").font(.system(size: 9, weight: .bold))
                    if isChosen { Text("Reject") }
                }
            }
            .buttonStyle(RTTakeButtonStyle(kind: .reject))
            .help("Reject this take: it is let go when you close")
            .accessibilityLabel("Reject")
            .accessibilityIdentifier("record-take-reject-\(take.id)")
        case .putBack:
            Button("Put back") { actions.putBackTake(take.id) }
                .buttonStyle(RTTakeButtonStyle())
                .help("Put this take back among the others")
                .accessibilityIdentifier("record-take-put-back-\(take.id)")
        }
    }
}

/// The take being recorded, or about to be: red, growing, with nothing to press.
struct RTLiveTakeRow: View, Equatable {
    let number: Int
    /// False while the count before it runs.
    let isRecording: Bool
    let seconds: Double
    let wave: WaveformSummary
    let loudestDB: Double?
    let clipped: Bool
    let span: Double

    nonisolated static func == (lhs: RTLiveTakeRow, rhs: RTLiveTakeRow) -> Bool {
        lhs.number == rhs.number && lhs.isRecording == rhs.isRecording && lhs.seconds == rhs.seconds
            && lhs.loudestDB == rhs.loudestDB && lhs.clipped == rhs.clipped && lhs.span == rhs.span && lhs.wave == rhs.wave
    }

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 9)
        let caption = isRecording ? RecordTakeRows.liveCaption(loudestDB: loudestDB, clipped: clipped) : ""
        VStack(alignment: .leading, spacing: 5) {
            RTTakeTop(title: "Take \(number)", badge: isRecording ? .recording : .getReady,
                      length: RecordTakeWords.length(seconds), tint: RTLook.redText, lengthColor: RTLook.redText,
                      isStruck: false, clipped: false, ended: false)
            RTBars(wave: wave, span: span, color: RTLook.redWave, amplitude: 0.9).equatable().frame(height: 22)
            // The line keeps its room before any sound has come in, so the row does not grow as it starts.
            Text(caption.isEmpty ? " " : caption).font(.system(size: 10)).foregroundColor(RTLook.soft).lineLimit(1)
        }
        .padding(EdgeInsets(top: 8, leading: 10, bottom: 7, trailing: 10))
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(shape.fill(RTLook.liveCard))
        .overlay(shape.stroke(RTLook.red, lineWidth: 1))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Take \(number), \(isRecording ? "recording" : "get ready")")
        .accessibilityIdentifier("record-take-row-live")
    }
}

// MARK: - The parts of a row

/// The first line of a row: the take's name, its plate, its length. The
/// plate goes under the name when the three are wider than the row.
struct RTTakeTop: View {
    let title: String
    let badge: RecordTakeRows.Badge?
    let length: String
    let tint: Color
    let lengthColor: Color
    let isStruck: Bool
    let clipped: Bool
    let ended: Bool

    var body: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 7) {
                name.fixedSize()
                if let badge { RTBadge(badge: badge) }
                marks
                Spacer(minLength: 4)
                time
            }
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 7) {
                    name
                    marks
                    Spacer(minLength: 4)
                    time
                }
                if let badge { RTBadge(badge: badge) }
            }
        }
    }

    private var name: some View {
        Text(title).font(.system(size: 12, weight: .bold)).foregroundColor(tint).strikethrough(isStruck).lineLimit(1)
    }

    private var time: some View {
        Text(length).font(RTLook.mono(10)).foregroundColor(lengthColor).lineLimit(1).fixedSize()
    }

    @ViewBuilder private var marks: some View {
        if clipped {
            Circle().fill(RTLook.red).frame(width: 6, height: 6).accessibilityLabel("Distorted")
        }
        if ended {
            Image(systemName: "exclamationmark.triangle.fill").font(.system(size: 9)).foregroundColor(RTLook.amber)
                .accessibilityLabel("Ended by itself")
        }
    }
}

/// The small plate after a take's name.
struct RTBadge: View {
    let badge: RecordTakeRows.Badge

    var body: some View {
        let colors = Self.colors(badge)
        Text(badge.text)
            .font(.system(size: 8.5, weight: .bold))
            .tracking(0.9)
            .lineLimit(1)
            .fixedSize()
            .padding(.horizontal, 6)
            .padding(.vertical, 2)
            .foregroundColor(colors.text)
            .background(RoundedRectangle(cornerRadius: 4).fill(colors.plate))
    }

    static func colors(_ badge: RecordTakeRows.Badge) -> (text: Color, plate: Color) {
        switch badge {
        case .film: return (RTLook.light, RTLook.plate)
        case .approved: return (RTLook.onAccent, RTLook.accent)
        case .rejected: return (RTLook.rejectText, RTLook.rejectedPlate)
        case .recording, .getReady: return (.white, RTLook.red)
        }
    }
}

/// A button of a take's row. It looks the same whether or not it can be
/// pressed just now: the earlier takes stay bright while another is being
/// recorded, as drawn.
struct RTTakeButtonStyle: ButtonStyle {
    enum Kind { case plain, on, playing, reject }
    var kind: Kind = .plain

    func makeBody(configuration: Configuration) -> some View {
        let shape = RoundedRectangle(cornerRadius: 6)
        let text: Color, fill: Color, line: Color
        switch kind {
        case .plain: (text, fill, line) = (RTLook.bright, .clear, RTLook.line(0.18))
        case .on: (text, fill, line) = (RTLook.onAccent, RTLook.accent, RTLook.accent)
        case .playing: (text, fill, line) = (RTLook.board, RTLook.text, RTLook.text)
        case .reject: (text, fill, line) = (RTLook.rejectText, .clear, RTLook.redText.opacity(0.4))
        }
        return configuration.label
            .font(.system(size: 11, weight: .semibold))
            .lineLimit(1)
            .fixedSize()
            .padding(.horizontal, 7)
            .frame(minWidth: 26)
            .frame(height: 24)
            .foregroundColor(text)
            .background(shape.fill(fill))
            .overlay(shape.stroke(line, lineWidth: 1))
            .contentShape(shape)
            .opacity(configuration.isPressed ? 0.7 : 1)
    }
}
