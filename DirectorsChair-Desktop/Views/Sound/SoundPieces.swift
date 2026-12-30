//
//  SoundPieces.swift
//  DirectorsChair-Desktop
//
//  DC-0148: the Sound section's look and its small parts — the stage
//  colours, waveforms, portraits and scene stills, chips and buttons.
//

import AppKit
import ImageIO
import SwiftUI
import DirectorsChairCore
import DirectorsChairServices
import DirectorsChairViews

/// The section is a dark stage: the only strong colours are the characters'.
enum SoundLook {
    static let stage = Color(red: 0.071, green: 0.071, blue: 0.071)
    static let panel = Color(red: 0.102, green: 0.102, blue: 0.102)
    static let raised = Color(red: 0.122, green: 0.122, blue: 0.122)
    static let hairline = Color.white.opacity(0.08)
    static let text = Color(red: 0.95, green: 0.95, blue: 0.95)
    static let soft = Color(red: 0.71, green: 0.71, blue: 0.71)
    static let dim = Color(red: 0.6, green: 0.6, blue: 0.6)
    static let accent = Color(red: 0.176, green: 0.831, blue: 0.749)
    static let onAccent = Color(red: 0.024, green: 0.137, blue: 0.122)
    static let amber = Color(red: 0.91, green: 0.70, blue: 0.22)
    static let music = Color(red: 0.22, green: 0.78, blue: 0.85)
    static let bed = Color(red: 0.165, green: 0.227, blue: 0.188)

    /// A character's colour made readable on the dark stage: a dark or
    /// muddy colour is lifted, a bright one is left as it is.
    static func tint(_ hex: String?) -> Color {
        let color = NSColor(Color(hex: hex ?? "#8a8a8a")).usingColorSpace(.deviceRGB) ?? .gray
        var hue: CGFloat = 0, saturation: CGFloat = 0, brightness: CGFloat = 0, alpha: CGFloat = 0
        color.getHue(&hue, saturation: &saturation, brightness: &brightness, alpha: &alpha)
        return Color(hue: Double(hue), saturation: Double(min(saturation, 0.78)), brightness: Double(max(brightness, 0.8)))
    }

    static func label(_ text: String) -> some View {
        Text(text.uppercased())
            .font(.system(size: 10, weight: .semibold))
            .tracking(1.4)
            .foregroundColor(dim)
    }
}

/// A waveform drawn as mirrored bars. With no samples yet it draws a quiet line.
struct SoundWave: View {
    var samples: [Float]?
    var color: Color
    /// 0…1: the part already heard is drawn brighter.
    var progress: Double? = nil

    var body: some View {
        Canvas { context, size in
            let step: CGFloat = 4
            let count = max(1, Int(size.width / step))
            let values = samples ?? []
            let peak = max(values.max() ?? 1, 0.0001)
            for index in 0..<count {
                var level: CGFloat = 0.08
                if !values.isEmpty {
                    let at = min(values.count - 1, index * values.count / count)
                    level = max(0.08, CGFloat(values[at] / peak))
                }
                let height = max(2, level * size.height)
                let rect = CGRect(x: CGFloat(index) * step, y: (size.height - height) / 2, width: 2, height: height)
                let heard = progress.map { Double(index) / Double(count) <= $0 } ?? true
                context.fill(Path(roundedRect: rect, cornerRadius: 1), with: .color(color.opacity(heard ? 1 : 0.4)))
            }
        }
        .accessibilityHidden(true)
    }
}

/// Pictures from the project folder, read once at the size they are shown.
final class SoundPictures {
    static let shared = SoundPictures()
    private let cache = NSCache<NSString, NSImage>()
    private init() { cache.countLimit = 200 }

    func cached(_ key: String) -> NSImage? { cache.object(forKey: key as NSString) }

    func load(_ url: URL, maxPixel: Int) -> NSImage? {
        let key = "\(url.path)#\(maxPixel)"
        if let known = cached(key) { return known }
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil) else { return nil }
        let options: [CFString: Any] = [kCGImageSourceCreateThumbnailFromImageAlways: true,
                                        kCGImageSourceThumbnailMaxPixelSize: maxPixel,
                                        kCGImageSourceCreateThumbnailWithTransform: true]
        guard let made = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary) else { return nil }
        let image = NSImage(cgImage: made, size: NSSize(width: made.width, height: made.height))
        cache.setObject(image, forKey: key as NSString)
        return image
    }
}

/// A picture from the project folder, filling its frame; `fallback` shows
/// when there is none.
struct SoundPicture<Fallback: View>: View {
    let path: String
    let folder: URL?
    var maxPixel = 480
    /// Which part of the picture is kept when it is cropped to its frame.
    var alignment: Alignment = .center
    @ViewBuilder var fallback: () -> Fallback
    @State private var image: NSImage?

    var body: some View {
        GeometryReader { space in
            if let image {
                Image(nsImage: image).resizable().scaledToFill()
                    .frame(width: space.size.width, height: space.size.height, alignment: alignment)
                    .clipped()
            } else {
                fallback().frame(width: space.size.width, height: space.size.height)
            }
        }
        .task(id: path) {
            guard !path.isEmpty, let folder else { image = nil; return }
            let url = folder.appendingPathComponent(path)
            let size = maxPixel
            image = await Task.detached(priority: .utility) { SoundPictures.shared.load(url, maxPixel: size) }.value
        }
    }
}

/// A character's face: their portrait from Story Design, else a figure in their colour.
struct SoundPortrait: View {
    let character: Character?
    let folder: URL?
    var dimmed = false

    var body: some View {
        let tint = dimmed ? Color(white: 0.29) : SoundLook.tint(character?.color)
        SoundPicture(path: character?.representativeImage ?? "", folder: folder, alignment: .top) {
            GeometryReader { space in
                let side = min(space.size.width, space.size.height)
                ZStack {
                    tint.opacity(0.28)
                    Circle().fill(tint)
                        .frame(width: side * 0.34, height: side * 0.34)
                        .position(x: space.size.width / 2, y: space.size.height * 0.36)
                    Ellipse().fill(tint)
                        .frame(width: side * 0.82, height: side * 0.7)
                        .position(x: space.size.width / 2, y: space.size.height * 0.92)
                }
            }
        }
        .saturation(dimmed ? 0 : 1)
        .opacity(dimmed ? 0.55 : 1)
        .clipped()
    }
}

/// A capsule that is on or off: filters, tones, kinds.
struct SoundChip: View {
    let title: String
    var isOn = false
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: 11, weight: isOn ? .semibold : .regular))
                .padding(.horizontal, 12)
                .padding(.vertical, 5)
                .foregroundColor(isOn ? SoundLook.stage : SoundLook.text.opacity(0.85))
                .background(Capsule().fill(isOn ? SoundLook.text : Color.clear))
                .overlay(Capsule().stroke(Color.white.opacity(isOn ? 0 : 0.16), lineWidth: 1))
                .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isOn ? [.isSelected] : [])
    }
}

/// The section's buttons: `solid` for the main action, `tinted` for the paid
/// one, `outline` for the rest.
struct SoundButtonStyle: ButtonStyle {
    enum Kind { case solid, tinted, outline, dashed }
    var kind: Kind = .outline
    var round = false
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        let shape = RoundedRectangle(cornerRadius: round ? 16 : 8)
        return configuration.label
            .font(.system(size: 12, weight: kind == .outline || kind == .dashed ? .medium : .semibold))
            .padding(.horizontal, 13)
            .padding(.vertical, 7)
            .foregroundColor(kind == .solid ? SoundLook.stage : kind == .tinted ? SoundLook.onAccent : SoundLook.text)
            .background(shape.fill(kind == .solid ? SoundLook.text : kind == .tinted ? SoundLook.accent : Color.clear))
            .overlay(shape.stroke(Color.white.opacity(kind == .outline || kind == .dashed ? 0.18 : 0),
                                  style: StrokeStyle(lineWidth: 1, dash: kind == .dashed ? [4, 3] : [])))
            .contentShape(shape)
            .opacity(isEnabled ? (configuration.isPressed ? 0.7 : 1) : 0.4)
    }
}

/// A round play / stop button for a sound in the project folder.
struct SoundPlayButton: View {
    @ObservedObject var desk: SoundDeskModel
    let path: String
    var size: CGFloat = 26
    var filled = false

    var body: some View {
        let isPlaying = !path.isEmpty && desk.playing == path
        Button {
            desk.toggle(path)
        } label: {
            Image(systemName: isPlaying ? "stop.fill" : "play.fill")
                .font(.system(size: size * 0.36))
                .foregroundColor(filled ? SoundLook.stage : SoundLook.text)
                .frame(width: size, height: size)
                .background(Circle().fill(filled ? SoundLook.text : Color.clear))
                .overlay(Circle().stroke(Color.white.opacity(filled ? 0 : 0.2), lineWidth: 1))
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .disabled(path.isEmpty)
        .opacity(path.isEmpty ? 0.35 : 1)
        .soundTip(isPlaying ? "Stop" : "Play")
        .accessibilityLabel(isPlaying ? "Stop" : "Play")
    }
}

/// Text that is edited in place: it keeps what is typed to itself and hands
/// it over on Return or when the field is left, so the project changes once
/// per edit and not once per keystroke.
struct SoundCommitField: View {
    let prompt: String
    let value: String
    var axis: Axis = .horizontal
    let commit: (String) -> Void

    @State private var draft = ""
    @FocusState private var focused: Bool

    var body: some View {
        TextField(prompt, text: $draft, axis: axis)
            .textFieldStyle(.plain)
            .focused($focused)
            .onAppear { draft = value }
            .onChange(of: value) { _, now in if !focused { draft = now } }
            .onChange(of: focused) { _, isFocused in if !isFocused { send() } }
            .onSubmit { send() }
    }

    private func send() {
        if draft != value { commit(draft) }
    }
}

extension Character {
    /// "Lead · 34 · 12 lines".
    func soundCaption(lines: Int) -> String {
        var parts: [String] = []
        if !role.isEmpty { parts.append(role) }
        if age > 0 { parts.append("\(age)") }
        parts.append(lines == 0 ? "no lines" : "\(lines) line\(lines == 1 ? "" : "s")")
        return parts.joined(separator: " · ")
    }
}

extension Project {
    func soundCharacter(named name: String) -> Character? {
        characters.first { $0.name.caseInsensitiveCompare(name) == .orderedSame }
    }
}

/// A line's direction, shown the way a screenplay shows it: in brackets
/// under the name. Click it to rewrite it.
struct SoundDirection: View {
    let line: SoundDesk.Line
    @ObservedObject var desk: SoundDeskModel
    @State private var editing = false
    @State private var draft = ""
    @FocusState private var focused: Bool

    var body: some View {
        Group {
            if editing {
                TextField("How is it spoken? Emotion, volume, pace, pauses", text: $draft, axis: .vertical)
                    .textFieldStyle(.plain)
                    .focused($focused)
                    .onSubmit { finish() }
                    .onChange(of: focused) { _, isFocused in if !isFocused { finish() } }
                    .onExitCommand { editing = false }
            } else {
                Text(shown)
                    .foregroundColor(line.hasDirection ? Color(white: 0.66) : SoundLook.dim)
                    .fixedSize(horizontal: false, vertical: true)
                    .contentShape(Rectangle())
                    .onTapGesture {
                        draft = line.delivery
                        editing = true
                        focused = true
                    }
                    .soundTip("Click to rewrite how this line is spoken")
            }
        }
        .accessibilityLabel("Direction")
        .accessibilityValue(line.delivery)
    }

    private var shown: String {
        if line.hasDirection { return "(\(line.delivery))" }
        return line.tags.isEmpty ? "(click to say how this is spoken)" : "(\(line.tags.joined(separator: ", ")))"
    }

    private func finish() {
        guard editing else { return }
        editing = false
        if draft != line.delivery {
            desk.change { try SoundDesk.setDirection(draft, line: line.uuid, in: &$0) }
        }
    }
}

/// A line's emotion in the side panel: shown, written from the scene when
/// there is none, and open to rewriting by hand or by the AI.
struct SoundEmotion: View {
    let line: SoundDesk.Line
    @ObservedObject var desk: SoundDeskModel
    let tint: Color
    @State private var editing = false
    @State private var draft = ""
    @FocusState private var focused: Bool

    private var writing: Bool { desk.directingLines.contains(line.uuid) }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 6) {
                SoundLook.label("Emotion")
                Spacer()
                if line.hasDirection, !editing, !writing {
                    tool("pencil", "Edit the emotion") { begin() }
                        .accessibilityIdentifier("sound-emotion-edit")
                    tool("sparkles", "Rewrite from the scene: the AI reads the scene and writes this line's emotion again. One paid text request.") {
                        generate()
                    }
                    .disabled(desk.isBusy)
                    .accessibilityIdentifier("sound-emotion-rewrite")
                }
            }
            Group {
                if writing {
                    HStack(spacing: 8) {
                        ProgressView().controlSize(.small)
                        Text("Reading the scene…").font(.system(size: 12)).foregroundColor(SoundLook.soft)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                } else if editing {
                    VStack(alignment: .leading, spacing: 8) {
                        TextField("Emotion, volume, pace, pauses", text: $draft, axis: .vertical)
                            .textFieldStyle(.plain)
                            .font(.system(size: 13))
                            .lineLimit(1...6)
                            .focused($focused)
                            .onSubmit { finish() }
                            .onExitCommand { editing = false }
                            .accessibilityIdentifier("sound-emotion-field")
                        HStack(spacing: 8) {
                            Spacer()
                            Button("Cancel") { editing = false }.buttonStyle(SoundButtonStyle())
                            Button("Done") { finish() }.buttonStyle(SoundButtonStyle(kind: .solid))
                        }
                    }
                } else if line.hasDirection {
                    Text(line.delivery)
                        .font(.system(size: 13).italic())
                        .lineSpacing(3)
                        .foregroundColor(SoundLook.text)
                        .fixedSize(horizontal: false, vertical: true)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .contentShape(Rectangle())
                        .onTapGesture { begin() }
                        .soundTip("Click to edit the emotion")
                } else {
                    VStack(alignment: .leading, spacing: 10) {
                        Text(line.tags.isEmpty ? "This line has no emotion yet." : "Tagged \(line.emotion). No emotion written yet.")
                            .font(.system(size: 12)).foregroundColor(SoundLook.soft)
                            .fixedSize(horizontal: false, vertical: true)
                        HStack(spacing: 8) {
                            Button { generate() } label: { Label("Generate emotion", systemImage: "sparkles") }
                                .buttonStyle(SoundButtonStyle(kind: .tinted))
                                .disabled(desk.isBusy)
                                .soundTip("Generate emotion: the AI reads the scene and writes how this line is spoken. One paid text request.")
                                .accessibilityIdentifier("sound-emotion-generate")
                            Button("Write it") { begin() }
                                .buttonStyle(SoundButtonStyle())
                                .soundTip("Write it: type the emotion yourself")
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
            .padding(12)
            .background(RoundedRectangle(cornerRadius: 10).fill(tint.opacity(line.hasDirection || editing ? 0.12 : 0.06)))
            .overlay(RoundedRectangle(cornerRadius: 10).stroke(editing ? SoundLook.accent : tint.opacity(0.28), lineWidth: 1))
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Emotion")
        .accessibilityValue(line.delivery)
    }

    private func tool(_ symbol: String, _ tip: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol).font(.system(size: 11, weight: .semibold))
                .frame(width: 24, height: 22)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .foregroundColor(SoundLook.soft)
        .soundTip(tip)
    }

    private func begin() {
        draft = line.delivery
        editing = true
        focused = true
    }

    private func generate() {
        Task { await desk.direct([line], replacing: true) }
    }

    private func finish() {
        guard editing else { return }
        editing = false
        if draft.trimmingCharacters(in: .whitespacesAndNewlines) != line.delivery {
            desk.change { try SoundDesk.setDirection(draft, line: line.uuid, in: &$0) }
        }
    }
}

/// Momentary sounds inside a line (DC-0195): a sigh, a laugh, a pause,
/// written where they happen in the line's own words. Part of the Emotion
/// block of the side panel. The script's text is not changed.
struct SoundLineSounds: View {
    let line: SoundDesk.Line
    @ObservedObject var desk: SoundDeskModel
    let tint: Color
    @State private var editing = false
    @State private var draft = ""
    @State private var refusal: String?
    @FocusState private var focused: Bool
    @AppStorage(AIFunction.speech.preferenceKey) private var service = "google"
    @AppStorage(AIProviderSelection.modelKey(function: .speech, wireId: "google")) private var googleModel = ""

    /// Whether the voice chosen for dialogue reads the marks.
    private var read: Bool { service == "google" && OnlineVoiceModel.readsInlineSounds(googleModel) }
    private var marked: Bool { !line.marked.isEmpty }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 6) {
                SoundLook.label("Sounds in the line")
                Spacer()
                if marked, !editing {
                    Button { begin() } label: {
                        Image(systemName: "pencil").font(.system(size: 11, weight: .semibold))
                            .frame(width: 24, height: 22).contentShape(Rectangle())
                    }
                    .buttonStyle(.plain).foregroundColor(SoundLook.soft)
                    .soundTip("Edit the sounds in the line")
                    .accessibilityIdentifier("sound-line-sounds-edit")
                }
            }
            Group {
                if editing {
                    VStack(alignment: .leading, spacing: 8) {
                        TextField("The line's words, with a sound where it happens", text: $draft, axis: .vertical)
                            .textFieldStyle(.plain)
                            .font(.system(size: 13))
                            .lineLimit(1...8)
                            .focused($focused)
                            .onSubmit { finish() }
                            .onExitCommand { editing = false }
                            .accessibilityIdentifier("sound-line-sounds-field")
                        Text("Keep every word. Add a sound in angle brackets where it happens: <sigh>  <laugh>  <gasp>  <short pause>  <long pause>")
                            .font(.system(size: 11)).foregroundColor(SoundLook.soft)
                            .fixedSize(horizontal: false, vertical: true)
                        if let refusal {
                            Label(refusal, systemImage: "exclamationmark.triangle.fill")
                                .font(.system(size: 11)).foregroundColor(SoundLook.amber)
                                .fixedSize(horizontal: false, vertical: true)
                                .accessibilityIdentifier("sound-line-sounds-problem")
                        }
                        HStack(spacing: 8) {
                            if marked {
                                Button("Clear") { clear() }.buttonStyle(SoundButtonStyle())
                                    .soundTip("Clear: the line is spoken as written, with no sounds")
                            }
                            Spacer()
                            Button("Cancel") { editing = false }.buttonStyle(SoundButtonStyle())
                            Button("Done") { finish() }.buttonStyle(SoundButtonStyle(kind: .solid))
                        }
                    }
                } else if marked {
                    Text(Self.tinted(line.marked, tint: tint))
                        .font(.system(size: 13))
                        .lineSpacing(3)
                        .fixedSize(horizontal: false, vertical: true)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .contentShape(Rectangle())
                        .onTapGesture { begin() }
                        .soundTip("Click to edit the sounds in the line")
                } else {
                    HStack(spacing: 8) {
                        Text("A sigh, a laugh or a pause, where it happens.")
                            .font(.system(size: 12)).foregroundColor(SoundLook.soft)
                            .fixedSize(horizontal: false, vertical: true)
                        Spacer(minLength: 4)
                        Button("Mark sounds") { begin() }
                            .buttonStyle(SoundButtonStyle())
                            .soundTip("Mark sounds: write a sigh, a laugh or a pause into the line where it happens. Google's Gemini 3.8 voices perform them.")
                            .accessibilityIdentifier("sound-line-sounds-mark")
                    }
                }
            }
            .padding(12)
            .background(RoundedRectangle(cornerRadius: 10).fill(tint.opacity(marked || editing ? 0.12 : 0.06)))
            .overlay(RoundedRectangle(cornerRadius: 10).stroke(editing ? SoundLook.accent : tint.opacity(0.28), lineWidth: 1))
            if (marked || editing), !read {
                Text("These sounds are performed by Google's Gemini 3.8 voices. Choose one under Dialogue Voices in Settings › AI Services; other voices speak the line as written.")
                    .font(.system(size: 11)).foregroundColor(SoundLook.soft)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityIdentifier("sound-line-sounds-note")
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Sounds in the line")
        .accessibilityValue(line.marked)
    }

    /// The marked text with its tags in the character's colour.
    static func tinted(_ marked: String, tint: Color) -> AttributedString {
        var text = AttributedString(marked)
        text.foregroundColor = SoundLook.text
        var from = text.startIndex
        while let open = text[from...].range(of: "<"), let close = text[open.upperBound...].range(of: ">") {
            text[open.lowerBound..<close.upperBound].foregroundColor = tint
            text[open.lowerBound..<close.upperBound].font = .system(size: 12, weight: .semibold)
            from = close.upperBound
        }
        return text
    }

    private func begin() {
        draft = marked ? line.marked : line.text
        refusal = nil
        editing = true
        focused = true
    }

    private func clear() {
        editing = false
        desk.change { try SoundDesk.setMarked("", line: line.uuid, in: &$0) }
    }

    private func finish() {
        guard editing else { return }
        let text = draft.trimmingCharacters(in: .whitespacesAndNewlines)
        // Nothing was added: there is nothing to keep.
        let asWritten = InlineSounds.sounds(in: text).isEmpty && InlineSounds.words(of: text) == InlineSounds.words(of: line.text)
        if text.isEmpty || asWritten {
            editing = false
            if marked { desk.change { try SoundDesk.setMarked("", line: line.uuid, in: &$0) } }
            return
        }
        if let problem = InlineSounds.problem(with: text, for: line.text) {
            refusal = problem
            return
        }
        editing = false
        if text != line.marked {
            desk.change { try SoundDesk.setMarked(text, line: line.uuid, in: &$0) }
        }
    }
}

/// Which model will speak a line, with a menu to send dialogue to another
/// voice service. The choice is the app-wide Dialogue Voices setting.
struct SoundVoiceSource: View {
    let line: SoundDesk.Line
    let project: Project
    @AppStorage(AIFunction.speech.preferenceKey) private var service = "google"
    @AppStorage(LocalVoiceCatalog.preferenceKey) private var preferred = LocalVoiceCatalog.qwen.id
    @AppStorage(AIProviderSelection.modelKey(function: .speech, wireId: "google")) private var googleModel = ""
    /// Google's voice models as the server lists them, once it has been
    /// asked. nil: not asked yet, or it could not be reached.
    @State private var onTheServer: [String]?

    /// The chosen Gemini 3.8 model is not one the server has (DC-0195).
    private var notOnTheServer: String? {
        guard service == "google", OnlineVoiceModel.readsInlineSounds(googleModel),
              let onTheServer, !onTheServer.contains(googleModel) else { return nil }
        return "The server cannot speak with \(OnlineVoiceModel.displayName(googleModel)) yet. Choose Server default under Change, or try again once the server has been updated."
    }

    var body: some View {
        // Read through the stored values so a change redraws this.
        let _ = (service, preferred, googleModel, onTheServer)
        let source = SoundDesk.voiceSource(of: line, in: project)
        VStack(alignment: .leading, spacing: 5) {
            HStack(spacing: 6) {
                SoundLook.label(line.hasTake ? "A new take is voiced by" : "Voiced by")
                Spacer()
                Menu {
                    Picker("Dialogue voices", selection: $service) {
                        ForEach(AIProviderCatalog.options(for: .speech)) { Text($0.displayName).tag($0.wireId) }
                    }
                    .pickerStyle(.inline)
                    if service == "device" {
                        Picker("Preferred model on this Mac", selection: $preferred) {
                            ForEach(LocalVoiceCatalog.options) { Text($0.displayName).tag($0.id) }
                        }
                        .pickerStyle(.inline)
                    }
                    if service == "google" {
                        Picker("Google's voice model", selection: $googleModel) {
                            ForEach(AIModelCatalog.options(for: .speech, wireId: "google")) { Text($0.displayName).tag($0.id) }
                        }
                        .pickerStyle(.inline)
                    }
                } label: {
                    Text("Change").font(.system(size: 11, weight: .medium)).foregroundColor(SoundLook.soft)
                }
                .menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize()
                .soundTip("Change: choose the voice service for all dialogue")
                .accessibilityIdentifier("sound-voice-source-change")
            }
            HStack(alignment: .firstTextBaseline, spacing: 7) {
                Image(systemName: service == "device" ? "laptopcomputer" : "cloud")
                    .font(.system(size: 11)).foregroundColor(SoundLook.soft)
                VStack(alignment: .leading, spacing: 2) {
                    Text(source.model).font(.system(size: 12, weight: .semibold))
                    Text(source.detail).font(.system(size: 11)).foregroundColor(SoundLook.soft)
                }
            }
            .accessibilityElement(children: .combine)
            .accessibilityIdentifier("sound-voice-source")
            if let told = SoundDesk.told(for: line, in: project) {
                Text("It is told: " + told)
                    .font(.system(size: 11).italic()).foregroundColor(SoundLook.soft)
                    .lineSpacing(2)
                    .fixedSize(horizontal: false, vertical: true)
                    .textSelection(.enabled)
                    .accessibilityIdentifier("sound-voice-told")
            }
            if let problem = source.problem ?? notOnTheServer {
                Label(problem, systemImage: "exclamationmark.triangle.fill")
                    .font(.system(size: 11)).foregroundColor(SoundLook.amber)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityIdentifier("sound-voice-problem")
            }
            if SoundDesk.voicedOnThisMac,
               let warning = LocalVoicePrompt.speakerWarning(for: SoundTools.localRequest(for: line, in: project)) {
                Label(warning, systemImage: "exclamationmark.triangle.fill")
                    .font(.system(size: 11)).foregroundColor(SoundLook.amber)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityIdentifier("sound-voice-speaker-warning")
            }
        }
        // The server says which of Google's models it has; asked at most once in ten minutes.
        .task(id: service) {
            if service == "google" { onTheServer = await OnlineVoiceModel.refresh() }
        }
    }
}

extension View {
    /// The name of a tool, shown the moment the pointer is over it (the
    /// system's own tooltip waits; the owner asked for none). A text with an
    /// explanation after a colon shows only the name before it.
    func soundTip(_ text: String) -> some View {
        let name = SoundTip.name(in: text)
        return onHover { hovering in
            if hovering {
                TooltipWindowController.shared.show(text: name, near: NSEvent.mouseLocation)
            } else {
                TooltipWindowController.shared.hide()
            }
        }
        .onDisappear { TooltipWindowController.shared.hide() }
    }
}

enum SoundTip {
    /// "Select (S): drag to select…" → "Select (S)".
    static func name(in text: String) -> String {
        guard let colon = text.firstIndex(of: ":"), text.distance(from: text.startIndex, to: colon) <= 48 else { return text }
        return String(text[..<colon])
    }
}
