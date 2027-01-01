// DirectorsChairViews/Sound/RecordTake/RecordTakeChrome.swift
//
// DC-0199: the fixed parts around the waveforms of the "Record a take"
// screen: the title bar, the toolbar, the script down the left, the help
// down the right while recording, and the transport along the bottom.

import DirectorsChairServices
import SwiftUI

// MARK: - The title bar

struct RTHeader: View, Equatable {
    let state: RecordTakeState
    let actions: RecordTakeActions

    nonisolated static func == (lhs: RTHeader, rhs: RTHeader) -> Bool {
        lhs.state.title == rhs.state.title && lhs.state.subtitle == rhs.state.subtitle && lhs.state.status == rhs.state.status
            && lhs.state.statusIsLive == rhs.state.statusIsLive && lhs.state.canUseTake == rhs.state.canUseTake
    }

    var body: some View {
        HStack(spacing: 12) {
            Button("‹ Sound") { actions.close() }
                .buttonStyle(RTButtonStyle(kind: .bare))
                .help("Back to Sound. Takes you have not used are let go.")
                .accessibilityIdentifier("record-take-back")
            Text(state.title).font(.system(size: 14, weight: .bold)).foregroundColor(RTLook.text).lineLimit(1)
                .padding(.leading, 11)
            Text(state.subtitle).font(.system(size: 11)).foregroundColor(RTLook.soft).lineLimit(1)
            Spacer(minLength: 8)
            if !state.status.isEmpty {
                HStack(spacing: 6) {
                    if state.statusIsLive { Circle().fill(RTLook.red).frame(width: 8, height: 8) }
                    Text(state.status).font(.system(size: 11)).lineLimit(1)
                }
                .foregroundColor(state.statusIsLive ? RTLook.redText : RTLook.soft)
                .accessibilityIdentifier("record-take-status")
            }
            Button("Close") { actions.close() }
                .buttonStyle(RTButtonStyle())
                .accessibilityIdentifier("record-take-close")
            Button("Use This Take") { actions.useThisTake() }
                .buttonStyle(RTButtonStyle(kind: .solid))
                .disabled(!state.canUseTake)
                .help("Puts this take, with its sound, in the film. The take the line has now is kept among its takes.")
                .accessibilityIdentifier("record-take-use")
        }
        .padding(.horizontal, 16)
        .frame(height: 47)
        .background(RTLook.title)
        .overlay(alignment: .bottom) { Rectangle().fill(RTLook.line(0.06)).frame(height: 1) }
    }
}

// MARK: - The toolbar

struct RTStrip: View, Equatable {
    let state: RecordTakeState
    let actions: RecordTakeActions

    nonisolated static func == (lhs: RTStrip, rhs: RTStrip) -> Bool { lhs.state == rhs.state }

    @State private var asksName = false
    @State private var name = ""

    var body: some View {
        let groups = RecordTakeFaces.groups(for: state)
        HStack(spacing: 0) {
            RTGroup(caption: "MICROPHONE") {
                RTPopMenu(title: microphoneName, symbol: "mic", heading: "RECORD FROM",
                          rows: state.microphones.map { RTMenuRow(id: $0.id, title: $0.name, detail: $0.detail) },
                          chosen: state.microphoneID,
                          footer: RTMenuRow(id: "", title: "For Directors Chair only", detail: "The Mac's own sound setting stays as it is"),
                          help: "The microphone or sound card to record from", identifier: "record-take-microphone") { id in
                    actions.chooseMicrophone(id)
                }
                .disabled(state.microphones.isEmpty)
                if groups.inputMenu {
                    RTPopMenu(title: state.inputs.indices.contains(state.input) ? state.inputs[state.input] : "Input",
                              heading: "THE INPUT THE MICROPHONE IS PLUGGED INTO",
                              rows: state.inputs.enumerated().map { RTMenuRow(id: "\($0.offset)", title: $0.element) },
                              chosen: "\(state.input)", listWidth: 250,
                              help: "Which input of the sound card the microphone is plugged into",
                              identifier: "record-take-input") { id in
                        if let index = Int(id) { actions.chooseInput(index) }
                    }
                }
            }
            if groups.inputLevel, let level = state.inputLevel {
                RTGroup(caption: "INPUT LEVEL") {
                    RTLevelSlider(value: level) { actions.setInputLevel($0) }
                    Text(RecordTakeSoundEdit.percent(level)).font(RTLook.mono(11)).foregroundColor(RTLook.text)
                        .frame(width: 36, alignment: .leading).padding(.leading, 4)
                }
            }
            if groups.cue {
                RTGroup(caption: "CUE") {
                    RTSwitch(isOn: state.countsIn, help: "Count 3, 2, 1 before recording starts",
                             identifier: "record-take-count-in") { actions.setCountsIn(!state.countsIn) } label: {
                        Text("3·2·1").font(RTLook.mono(10))
                    }
                    RTSwitch(isOn: state.hearsLineBefore && state.canHearLineBefore,
                             help: state.canHearLineBefore ? "Play the line before this one, then record"
                                                           : "The line before this one has no take to play",
                             identifier: "record-take-hear-before") { actions.setHearsLineBefore(!state.hearsLineBefore) } label: {
                        Image(systemName: "backward.end").font(.system(size: 14))
                    }
                    .disabled(!state.canHearLineBefore)
                    RTSwitch(isOn: state.showsGuide && state.guide != nil,
                             help: state.guide == nil ? "This line has no take yet to show as a guide"
                                                      : "Show the take in use above the new take, as a guide",
                             identifier: "record-take-show-guide") { actions.setShowsGuide(!state.showsGuide) } label: {
                        Image(systemName: "waveform.path.ecg").font(.system(size: 14))
                    }
                    .disabled(state.guide == nil)
                }
            }
            if groups.sounds {
                RTGroup(caption: "A SOUND IN ONE CLICK") { sounds }
            }
            Spacer(minLength: 0)
            if groups.format {
                RTGroup(caption: "THIS RECORDING", lineOnLeft: true) {
                    Text(state.format).font(.system(size: 11)).foregroundColor(RTLook.soft).lineSpacing(2)
                        .lineLimit(2).frame(maxWidth: 250, alignment: .leading).fixedSize(horizontal: false, vertical: true)
                }
            }
            if groups.allLines {
                RTGroup(caption: "THIS SOUND", lineOnLeft: true) {
                    Button(state.allLinesTitle) { actions.useForAllLines() }
                        .buttonStyle(RTButtonStyle(horizontal: 10, vertical: 5))
                        .help("Gives every line of this character the sound set here. The take each line has now is kept.")
                        .accessibilityIdentifier("record-take-all-lines")
                }
            }
        }
        .padding(.horizontal, 12)
        .frame(height: 67)
        .background(RTLook.strip)
        .overlay(alignment: .bottom) { Rectangle().fill(RTLook.line(0.08)).frame(height: 1) }
    }

    private var microphoneName: String {
        state.microphones.first { $0.id == state.microphoneID }?.name
            ?? (state.microphones.isEmpty ? "No microphone" : "Choose a microphone")
    }

    /// The chips side by side when there is room, as drawn; in a row that
    /// scrolls sideways when saved sounds or a narrow window leave none.
    private var sounds: some View {
        ViewThatFits(in: .horizontal) {
            chips
            ScrollView(.horizontal, showsIndicators: false) { chips }
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private var chips: some View {
        HStack(spacing: 6) {
            ForEach(state.sounds + state.savedSounds, id: \.self) { sound in
                RTChip(title: sound, isOn: sound == state.soundName) { actions.chooseSound(sound) }
                    .accessibilityIdentifier("record-take-sound-\(sound)")
            }
            RTChip(title: "Save mine…", isOn: false, dashed: true) {
                name = ""
                asksName = true
            }
            .help("Keep the sound as it is set now under a name of your own")
            .accessibilityIdentifier("record-take-save-sound")
            .popover(isPresented: $asksName, arrowEdge: .bottom) { naming }
        }
        .padding(.vertical, 1)
    }

    private var naming: some View {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        return VStack(alignment: .leading, spacing: 10) {
            RTLook.cap("KEEP THIS SOUND AS")
            TextField("A name of your own", text: $name)
                .textFieldStyle(.roundedBorder)
                .frame(width: 220)
                .onSubmit { save(trimmed) }
                .accessibilityIdentifier("record-take-sound-name")
            HStack {
                Spacer()
                Button("Cancel") { asksName = false }.buttonStyle(RTButtonStyle())
                Button("Save") { save(trimmed) }
                    .buttonStyle(RTButtonStyle(kind: .solid))
                    .disabled(trimmed.isEmpty)
                    .accessibilityIdentifier("record-take-sound-name-save")
            }
        }
        .padding(14)
        .background(RTLook.pop)
        .environment(\.colorScheme, .dark)
    }

    private func save(_ trimmed: String) {
        guard !trimmed.isEmpty else { return }
        asksName = false
        actions.saveSound(trimmed)
    }
}

/// A one-click sound.
struct RTChip: View {
    let title: String
    let isOn: Bool
    var dashed = false
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: 11, weight: isOn ? .semibold : .regular))
                .lineLimit(1)
                .fixedSize()
                .padding(.horizontal, 10)
                .padding(.vertical, 5)
                .foregroundColor(isOn ? RTLook.onAccent : RTLook.light)
                .background(RTPill().fill(isOn ? RTLook.accent : Color.clear))
                .overlay(RTPill()
                    .stroke(isOn ? RTLook.accent : RTLook.line(0.16),
                            style: StrokeStyle(lineWidth: 1, lineJoin: .round, dash: dashed ? [4, 3] : [])))
                .contentShape(RTPill())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isOn ? .isSelected : [])
    }
}

/// A shape with fully round ends, drawn as an outline of its own.
struct RTPill: Shape {
    func path(in rect: CGRect) -> Path {
        // A capsule, not a rounded rectangle with the largest radius: there
        // the two arcs of each end meet at a point and the outline grows a
        // small spike where they join.
        Capsule(style: .circular).path(in: rect)
    }
}

/// The input level: a thin track with a round handle, as drawn.
struct RTLevelSlider: View {
    let value: Double
    let set: (Double) -> Void
    static let width = 150.0

    var body: some View {
        let held = min(1, max(0, value))
        ZStack(alignment: .leading) {
            Capsule().fill(Color(hex: "#333333")).frame(width: Self.width, height: 4)
            Capsule().fill(RTLook.light).frame(width: Self.width * held, height: 4)
            Circle().fill(RTLook.text).frame(width: 16, height: 16).offset(x: Self.width * held - 8)
        }
        .frame(width: Self.width, height: 18)
        .contentShape(Rectangle())
        .gesture(DragGesture(minimumDistance: 0).onChanged { drag in
            set(min(1, max(0, drag.location.x / Self.width)))
        })
        .help("How loud the microphone comes into the Mac")
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Input level")
        .accessibilityValue(RecordTakeSoundEdit.percent(held))
        .accessibilityAdjustableAction { direction in
            set(min(1, max(0, held + (direction == .increment ? 0.05 : -0.05))))
        }
        .accessibilityIdentifier("record-take-input-level")
    }
}

// MARK: - Something to say

/// A strip under the toolbar: red for what went wrong, quiet for what was done.
struct RTMessage: View {
    let text: String
    let isProblem: Bool
    let dismiss: (() -> Void)?

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: isProblem ? "exclamationmark.triangle.fill" : "checkmark.circle")
                .font(.system(size: 12))
            Text(text).font(.system(size: 12)).fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 8)
            if let dismiss {
                Button(action: dismiss) {
                    Image(systemName: "xmark").font(.system(size: 10, weight: .semibold)).frame(width: 22, height: 22).contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .help("Dismiss")
                .accessibilityLabel("Dismiss")
                .accessibilityIdentifier("record-take-dismiss-problem")
            }
        }
        .foregroundColor(isProblem ? RTLook.redText : RTLook.mid)
        .padding(.horizontal, 16)
        .padding(.vertical, 7)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(isProblem ? RTLook.red.opacity(0.14) : RTLook.line(0.04))
        .overlay(alignment: .bottom) { Rectangle().fill(RTLook.line(0.08)).frame(height: 1) }
        .accessibilityIdentifier(isProblem ? "record-take-problem" : "record-take-notice")
    }
}

// MARK: - The script

struct RTScript: View, Equatable {
    let state: RecordTakeState

    nonisolated static func == (lhs: RTScript, rhs: RTScript) -> Bool {
        lhs.state.scene == rhs.state.scene && lhs.state.person == rhs.state.person && lhs.state.before == rhs.state.before
            && lhs.state.after == rhs.state.after && lhs.state.text == rhs.state.text && lhs.state.delivery == rhs.state.delivery
            && lhs.state.lengthNote == rhs.state.lengthNote
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            still
            HStack(spacing: 9) {
                RTPicture(url: state.person.picture, maxPixel: 136) {
                    LinearGradient(colors: [Color(hex: state.person.tint), Color(hex: state.person.tint).opacity(0.35)],
                                   startPoint: .topLeading, endPoint: .bottomTrailing)
                }
                .frame(width: 34, height: 34)
                .clipShape(Circle())
                VStack(alignment: .leading, spacing: 1) {
                    Text(state.person.name).font(.system(size: 13, weight: .bold)).foregroundColor(RTLook.text).lineLimit(1)
                    if !state.person.detail.isEmpty {
                        Text(state.person.detail).font(.system(size: 10)).foregroundColor(RTLook.soft).lineLimit(2)
                    }
                }
            }
            ScrollView(.vertical, showsIndicators: false) {
                VStack(alignment: .leading, spacing: 10) {
                    if let before = state.before { neighbour(before) }
                    Text(state.text)
                        .font(RTLook.serif(21)).foregroundColor(RTLook.text).lineSpacing(2)
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(.top, 2)
                        .accessibilityIdentifier("record-take-line")
                    if !state.delivery.isEmpty {
                        Text("How it is spoken: \(state.delivery)")
                            .font(.system(size: 11)).foregroundColor(RTLook.amber).lineSpacing(2)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    if let after = state.after { neighbour(after) }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            if !state.lengthNote.isEmpty {
                Text(RTLook.rich(state.lengthNote))
                    .font(.system(size: 10)).foregroundColor(RTLook.soft).lineSpacing(2)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.bottom, 10)
            }
        }
    }

    private var still: some View {
        RTPicture(url: state.scene.picture, maxPixel: 720) {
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
        .frame(height: 150)
        .frame(maxWidth: .infinity)
        .overlay {
            LinearGradient(stops: [.init(color: .clear, location: 0.55), .init(color: .black.opacity(0.6), location: 1)],
                           startPoint: .top, endPoint: .bottom)
        }
        .overlay(alignment: .bottomLeading) {
            VStack(alignment: .leading, spacing: 1) {
                Text(state.scene.title).font(.system(size: 11, weight: .semibold)).foregroundColor(RTLook.text).lineLimit(1)
                if !state.scene.caption.isEmpty {
                    Text(state.scene.caption).font(.system(size: 10)).foregroundColor(Color(hex: "#c8c8c8")).lineLimit(1)
                }
            }
            .padding(.leading, 10)
            .padding(.bottom, 8)
        }
        .clipShape(RoundedRectangle(cornerRadius: 10))
    }

    private func neighbour(_ line: RecordTakeState.Neighbour) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            Text(line.speaker.uppercased()).font(.system(size: 9, weight: .semibold)).tracking(1.2).foregroundColor(RTLook.faint)
            Text(line.text).font(RTLook.serif(12)).foregroundColor(RTLook.dim).lineSpacing(2)
                .lineLimit(4).fixedSize(horizontal: false, vertical: true)
        }
        .padding(.top, 3.5)
        .padding(.bottom, 1.5)
    }
}

/// A picture from a file, made small off the main thread; a stand-in until
/// it is read and when there is none.
///
/// The picture fills the room the stand-in is given and is cut to it. It is
/// laid over the stand-in and not beside it: a picture that fills asks for
/// more room than it was offered whenever its shape is wider, and a column
/// holding it then grows past its own edge (a wide scene picture pushed the
/// script column over the scene list and the waveform).
struct RTPicture<Placeholder: View>: View {
    let url: URL?
    let maxPixel: Int
    /// A picture already in hand, shown until one is read from `url`.
    var ready: CGImage?
    @ViewBuilder let placeholder: Placeholder

    @State private var image: CGImage?

    var body: some View {
        placeholder
            .overlay {
                if let image = image ?? ready {
                    Image(decorative: image, scale: 1).resizable().scaledToFill()
                }
            }
            .clipped()
        .task(id: url) {
            guard let url else { image = nil; return }
            let maxPixel = maxPixel
            image = await Task.detached(priority: .utility) { RTPictureBox(Self.small(url, maxPixel: maxPixel)) }.value.image
        }
    }

    nonisolated static func small(_ url: URL, maxPixel: Int) -> CGImage? {
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil) else { return nil }
        let options: [CFString: Any] = [kCGImageSourceCreateThumbnailFromImageAlways: true,
                                        kCGImageSourceCreateThumbnailWithTransform: true,
                                        kCGImageSourceThumbnailMaxPixelSize: maxPixel]
        return CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary)
    }
}

private struct RTPictureBox: @unchecked Sendable {
    let image: CGImage?
    init(_ image: CGImage?) { self.image = image }
}

// MARK: - The help while recording

struct RTHelp: View, Equatable {
    let state: RecordTakeState

    nonisolated static func == (lhs: RTHelp, rhs: RTHelp) -> Bool {
        lhs.state.level == rhs.state.level && lhs.state.levelSentence == rhs.state.levelSentence
            && lhs.state.canHearLineBefore == rhs.state.canHearLineBefore
    }

    static func levelWords(_ state: RecordTakeState) -> (mark: String, sentence: String, color: Color) {
        let said = state.levelSentence
        switch state.level {
        case .waiting: return ("…", said.isEmpty ? "Waiting to hear you" : said, RTLook.soft)
        case .tooQuiet: return ("↑", said.isEmpty ? "Too quiet: come closer, or turn the level up" : said, RTLook.amber)
        case .good: return ("✓", said.isEmpty ? "The level is good" : said, RTLook.accent)
        case .tooLoud: return ("!", said.isEmpty ? "Too loud: it will distort. Move back, or turn the level down" : said, RTLook.redText)
        }
    }

    var body: some View {
        let level = Self.levelWords(state)
        VStack(alignment: .leading, spacing: 8) {
            RTLook.cap("BEFORE YOU RECORD").padding(.top, 2)
            Text("Speak the line once at the level you will use. The bar should reach the dashed box and stay under the red lamp.")
                .font(.system(size: 12)).foregroundColor(RTLook.light).lineSpacing(3)
                .fixedSize(horizontal: false, vertical: true)
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text(level.mark).font(.system(size: 12, weight: .semibold))
                Text(level.sentence).font(.system(size: 12)).fixedSize(horizontal: false, vertical: true)
            }
            .foregroundColor(level.color)
            .accessibilityElement(children: .combine)
            .accessibilityIdentifier("record-take-level-check")
            separator
            RTLook.cap("WHILE RECORDING")
            VStack(spacing: 4) {
                key("Record / stop", "R")
                key("Stop and record again", "⇧R")
                key("Listen to the take", "Space")
                key("Hear the line before, then record", "⌥R").opacity(state.canHearLineBefore ? 1 : 0.45)
            }
            Spacer(minLength: 8)
            Text("When you stop, the sound can be shaped: louder, cleaner, a room around it, an echo. The recording itself is never changed.")
                .font(.system(size: 11)).foregroundColor(RTLook.dim).lineSpacing(2.5)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.bottom, 12)
        }
    }

    private var separator: some View {
        Rectangle().fill(RTLook.line(0.1)).frame(height: 1).padding(.vertical, 6)
    }

    private func key(_ what: String, _ key: String) -> some View {
        HStack {
            Text(what).font(.system(size: 12)).foregroundColor(RTLook.mid)
            Spacer(minLength: 8)
            Text(key).font(.system(size: 11, weight: .semibold)).foregroundColor(RTLook.text)
        }
    }
}

/// In place of the waveforms while the app may not use the microphone.
struct RTAccess: View {
    let access: MicrophoneAccess
    let actions: RecordTakeActions

    var body: some View {
        VStack(spacing: 14) {
            Image(systemName: "mic.slash").font(.system(size: 30, weight: .light)).foregroundColor(RTLook.soft)
            Text(access.explanation)
                .font(.system(size: 13)).foregroundColor(RTLook.light).multilineTextAlignment(.center).lineSpacing(3)
                .frame(maxWidth: 400).fixedSize(horizontal: false, vertical: true)
            switch access {
            case .notAsked:
                Button("Allow the Microphone") { actions.allowMicrophone() }
                    .buttonStyle(RTButtonStyle(kind: .solid))
                    .accessibilityIdentifier("record-take-allow-microphone")
            case .denied:
                Button("Open System Settings") { actions.openMicrophoneSettings() }
                    .buttonStyle(RTButtonStyle(kind: .solid))
                    .accessibilityIdentifier("record-take-open-settings")
            case .allowed, .restricted:
                EmptyView()
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(RTLook.lane)
        .clipShape(RoundedRectangle(cornerRadius: 10))
        .overlay(RoundedRectangle(cornerRadius: 10).stroke(RTLook.line(0.06), lineWidth: 1))
        .padding(.bottom, 10)
        .accessibilityIdentifier("record-take-no-access")
    }
}

// MARK: - The transport

struct RTTransport: View {
    let state: RecordTakeState
    let live: RecordTakeLive
    let actions: RecordTakeActions

    var body: some View {
        let groups = RecordTakeFaces.groups(for: state)
        let isLive = state.isRecording || state.countdown != nil
        HStack(spacing: 16) {
            RTTransportButtons(state: state, actions: actions).equatable()
            Text(RecordTakeWords.clock(live.seconds))
                .font(RTLook.mono(30)).tracking(1)
                .foregroundColor(isLive ? RTLook.redText : RTLook.text)
                .lineLimit(1).fixedSize()
                .padding(.horizontal, 14).padding(.vertical, 8)
                .background(RoundedRectangle(cornerRadius: 10).fill(RTLook.well))
                .overlay(RoundedRectangle(cornerRadius: 10).stroke(RTLook.line(0.1), lineWidth: 1))
                .accessibilityLabel("Time")
                .accessibilityIdentifier("record-take-clock")
            if groups.takeFigures {
                figure("TAKE", "\(state.takeNumber)")
                figure("LOUDEST SO FAR", live.loudestDB.map { "\(RecordTakeWords.decibels($0)) dB" } ?? "—")
            }
            if groups.pickers {
                RTPickers(state: state, actions: actions).equatable()
            }
            Spacer(minLength: 8)
            RTHints(hints: state.hints).equatable()
        }
        .padding(.horizontal, 20)
        .frame(height: 93)
        .frame(maxWidth: .infinity)
        .background(RTLook.transport)
        .overlay(alignment: .top) { Rectangle().fill(RTLook.line(0.07)).frame(height: 1) }
    }

    private func figure(_ caption: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            RTLook.cap(caption)
            Text(value).font(RTLook.mono(14)).foregroundColor(RTLook.text).lineLimit(1).fixedSize()
        }
    }
}

struct RTTransportButtons: View, Equatable {
    let state: RecordTakeState
    let actions: RecordTakeActions

    nonisolated static func == (lhs: RTTransportButtons, rhs: RTTransportButtons) -> Bool {
        lhs.state.face == rhs.state.face && lhs.state.isRecording == rhs.state.isRecording && lhs.state.isPlaying == rhs.state.isPlaying
            && lhs.state.countdown == rhs.state.countdown && lhs.state.takeID == rhs.state.takeID
            && lhs.state.access == rhs.state.access && lhs.state.microphoneID == rhs.state.microphoneID
    }

    var body: some View {
        let going = state.isRecording || state.countdown != nil
        let hasTake = state.take != nil && !going
        HStack(spacing: 16) {
            Button { actions.toStart() } label: {
                Image(systemName: "backward.end.fill").font(.system(size: 14)).foregroundColor(RTLook.bright)
                    .frame(width: 36, height: 36).contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .disabled(!hasTake)
            .opacity(hasTake ? 1 : 0.4)
            .help("Back to the start")
            .accessibilityLabel("Back to the start")
            .accessibilityIdentifier("record-take-to-start")

            Button { actions.record() } label: {
                ZStack {
                    Circle().stroke(RTLook.text, lineWidth: 3).frame(width: 57, height: 57)
                    RoundedRectangle(cornerRadius: going ? 5 : 17).fill(RTLook.red)
                        .frame(width: going ? 22 : 34, height: going ? 22 : 34)
                }
                .frame(width: 60, height: 60)
                .contentShape(Circle())
            }
            .buttonStyle(.plain)
            .disabled(state.access != .allowed || state.microphoneID == nil)
            .opacity(state.access != .allowed || state.microphoneID == nil ? 0.4 : 1)
            .help(going ? "Stop recording (R)" : "Record a take (R)")
            .accessibilityLabel(going ? "Stop recording" : "Record a take")
            .accessibilityIdentifier("record-take-record")

            Button { actions.play() } label: {
                let symbol = Image(systemName: state.isPlaying ? "pause.fill" : "play.fill").font(.system(size: 15))
                if state.face == .shaping {
                    symbol.foregroundColor(RTLook.board).frame(width: 44, height: 44)
                        .background(Circle().fill(RTLook.text)).contentShape(Circle())
                } else {
                    symbol.foregroundColor(RTLook.bright).frame(width: 36, height: 36).contentShape(Rectangle())
                }
            }
            .buttonStyle(.plain)
            .disabled(!hasTake)
            .opacity(hasTake ? 1 : 0.4)
            .help(state.isPlaying ? "Pause (Space)" : "Listen to the take (Space)")
            .accessibilityLabel(state.isPlaying ? "Pause" : "Listen to the take")
            .accessibilityIdentifier("record-take-play")
        }
    }
}

struct RTPickers: View, Equatable {
    let state: RecordTakeState
    let actions: RecordTakeActions

    nonisolated static func == (lhs: RTPickers, rhs: RTPickers) -> Bool {
        lhs.state.side == rhs.state.side && lhs.state.scope == rhs.state.scope && lhs.state.canPlayInScene == rhs.state.canPlayInScene
    }

    var body: some View {
        HStack(spacing: 16) {
            RTSegments(choices: [.init(id: VoicePreviewSide.asRecorded.rawValue, title: "As recorded",
                                       help: "Hear the take as it was recorded"),
                                 .init(id: VoicePreviewSide.withEffects.rawValue, title: "With effects",
                                       help: "Hear the take with the sound set on the right")],
                       chosen: state.side.rawValue, identifier: "record-take-side") { id in
                if let side = VoicePreviewSide(rawValue: id) { actions.setSide(side) }
            }
            RTSegments(choices: [.init(id: RecordTakeState.Scope.lineAlone.rawValue, title: "This line alone",
                                       help: "Hear the take by itself"),
                                 .init(id: RecordTakeState.Scope.inTheScene.rawValue, title: "In the scene",
                                       isEnabled: state.canPlayInScene,
                                       help: state.canPlayInScene ? "Hear the take with the lines around it"
                                                                  : "There is nothing around this line to hear it with yet")],
                       chosen: state.scope.rawValue, identifier: "record-take-scope") { id in
                if let scope = RecordTakeState.Scope(rawValue: id) { actions.setScope(scope) }
            }
        }
    }
}

struct RTHints: View, Equatable {
    let hints: [String]

    /// On one line each when there is room, as drawn; smaller and wrapped
    /// in a narrow window, so nothing is cut off.
    var body: some View {
        ViewThatFits(in: .horizontal) {
            lines(size: 11, wraps: false)
            lines(size: 10, wraps: true).frame(width: 230, alignment: .trailing)
            lines(size: 10, wraps: true).frame(width: 150, alignment: .trailing)
        }
    }

    private func lines(size: CGFloat, wraps: Bool) -> some View {
        VStack(alignment: .trailing, spacing: 3) {
            ForEach(Array(hints.prefix(2).enumerated()), id: \.offset) { _, hint in
                Text(RTLook.rich(hint)).font(.system(size: size)).foregroundColor(RTLook.soft)
                    .lineLimit(wraps ? 2 : 1)
                    .fixedSize(horizontal: !wraps, vertical: true)
            }
        }
        .multilineTextAlignment(.trailing)
    }
}
