//
//  SoundMakers.swift
//  DirectorsChair-Desktop
//
//  DC-0197: the Sound section says plainly which voice engine made each
//  take and which would make the next. Four pieces, all reading the same
//  words (TakeMakers, VoiceEngineInUse, TakeChangerRow in Services):
//
//    SoundTakeMaker    a line's side panel: "This take was made by".
//    SoundTakeChanger  a line's side panel: the voice changer, from the line.
//    SoundEngineMark   a few letters under a line on the Score.
//    SoundEngineStrip  the top of the section: the engine in use for the film.
//
//  Who made a take is what was written beside its sound when it was made.
//  A take with no such record says "Not recorded"; nothing here works a
//  maker out from the settings, which may have changed since.
//

import SwiftUI
import DirectorsChairCore
import DirectorsChairServices

/// The menu that sends dialogue to another voice service: the app-wide
/// Dialogue Voices setting, the same choices wherever it is shown.
struct SoundVoiceChangeMenu: View {
    @AppStorage(AIFunction.speech.preferenceKey) private var service = "google"
    @AppStorage(LocalVoiceCatalog.preferenceKey) private var preferred = LocalVoiceCatalog.qwen.id
    @AppStorage(AIProviderSelection.modelKey(function: .speech, wireId: "google")) private var googleModel = ""
    var identifier = "sound-voice-source-change"

    var body: some View {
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
        .accessibilityIdentifier(identifier)
    }
}

enum SoundMakerLook {
    /// The picture that stands for who made a take.
    static func icon(for standing: TakeMakers.Standing) -> String {
        guard case .recorded(let maker) = standing else { return "questionmark.circle" }
        switch maker.service {
        case TakeMakers.fileService: return "doc"
        case TakeMakers.changerService: return "person.wave.2"
        case TakeMakers.deviceService: return "laptopcomputer"
        default: return "cloud"
        }
    }
}

/// A line's side panel: who made the take it plays.
struct SoundTakeMaker: View {
    let standing: TakeMakers.Standing

    var body: some View {
        let words = TakeMakers.words(for: standing)
        let recorded = standing.maker != nil
        VStack(alignment: .leading, spacing: 5) {
            SoundLook.label("This take was made by")
            HStack(alignment: .firstTextBaseline, spacing: 7) {
                Image(systemName: SoundMakerLook.icon(for: standing))
                    .font(.system(size: 11)).foregroundColor(SoundLook.soft)
                VStack(alignment: .leading, spacing: 2) {
                    Text(words.title).font(.system(size: 12, weight: .semibold))
                        .foregroundColor(recorded ? SoundLook.text : SoundLook.soft)
                        .fixedSize(horizontal: false, vertical: true)
                    Text(words.detail).font(.system(size: 11)).foregroundColor(SoundLook.soft)
                        .lineSpacing(2)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .textSelection(.enabled)
            }
            .accessibilityElement(children: .combine)
            .accessibilityIdentifier("sound-take-maker")
        }
    }
}

/// A line's side panel: the voice changer, reached from the line. The
/// changing is the Cast's own (the take it is made from is kept); this
/// only makes it findable from the take it would change.
struct SoundTakeChanger: View {
    @ObservedObject var desk: SoundDeskModel
    let line: SoundDesk.Line
    let person: Character
    /// What the row says. Worked out off the drawing: it reads files.
    @State private var row: TakeChangerRow?

    private var running: Bool { desk.voiceChange != nil && desk.busyLines.contains(line.uuid) }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            SoundLook.label("Voice changer")
            if let row { SoundTakeChangerRow(row: row, act: act, disabled: desk.isBusy) }
        }
        .task(id: key) {
            let status = await VoiceChanger.shared.status()
            row = VoiceChangerTakes.row(for: line, character: person, projectFolder: desk.bridge.projectFolder,
                                        status: status, running: running)
        }
        .accessibilityIdentifier("sound-take-changer")
    }

    /// What the row was made from: it is made again when any of it changes.
    private var key: String {
        [line.uuid, line.take, person.characterId, person.voiceReference ?? "", person.voiceReferenceRecording ?? "",
         String(desk.soundRevision), running ? "changing" : "idle"].joined(separator: "|")
    }

    private func act(_ action: TakeChangerRow.Action) {
        switch action {
        case .change: Task { await desk.changeTake(of: line, by: person) }
        case .putBack: desk.restoreTake(of: line)
        case .openCast:
            desk.castID = person.characterId
            desk.mode = .cast
        }
    }
}

/// The voice changer's row as it is drawn, from what it says.
struct SoundTakeChangerRow: View {
    let row: TakeChangerRow
    var act: (TakeChangerRow.Action) -> Void = { _ in }
    var disabled = false

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            if let title = row.title {
                HStack(alignment: .firstTextBaseline, spacing: 7) {
                    Image(systemName: "person.wave.2").font(.system(size: 11)).foregroundColor(SoundLook.soft)
                    Text(title).font(.system(size: 12, weight: .semibold))
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            if !row.text.isEmpty {
                HStack(spacing: 7) {
                    if row.isRunning { ProgressView().controlSize(.mini) }
                    Text(row.text).font(.system(size: 11)).foregroundColor(SoundLook.soft)
                        .lineSpacing(2)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            if !row.actions.isEmpty {
                HStack(spacing: 8) {
                    ForEach(row.actions, id: \.self) { action in
                        Button(TakeChangerRow.label(action)) { act(action) }
                            .buttonStyle(SoundButtonStyle())
                            .disabled(disabled && action != .openCast)
                            .accessibilityIdentifier("sound-take-changer-\(action.rawValue)")
                    }
                }
                .padding(.top, 1)
            }
        }
    }
}

/// A few letters under a line on the Score: who made the take it plays.
/// The whole sentence is shown the moment the pointer is over it. The
/// letters are never cut: a line with room carries the mark whole
/// ("Gemini 3.8"), a shorter one its short form ("G3.8"), and one too
/// short for either a dot. A take with no record shows a ring and no letters.
struct SoundEngineMark: View {
    let standing: TakeMakers.Standing
    /// How wide it may be: to the start of the next line.
    var width: CGFloat

    private static let font = NSFont.systemFont(ofSize: 9, weight: .medium)
    @MainActor private static var measured: [String: CGFloat] = [:]

    /// How wide a mark is drawn.
    @MainActor static func width(of text: String) -> CGFloat {
        if let known = measured[text] { return known }
        let wide = ceil((text as NSString).size(withAttributes: [.font: font]).width)
        measured[text] = wide
        return wide
    }

    /// The longest way of writing the maker that fits in `room`, or nil
    /// when none does or the maker is not on record.
    @MainActor static func letters(for standing: TakeMakers.Standing, in room: CGFloat) -> String? {
        guard let maker = standing.maker else { return nil }
        return [TakeMakers.mark(of: maker), TakeMakers.shortMark(of: maker)].first { width(of: $0) <= room }
    }

    var body: some View {
        let sentence = TakeMakers.words(for: standing).sentence
        Group {
            if let letters = SoundEngineMark.letters(for: standing, in: width) {
                Text(letters)
                    .font(.system(size: 9, weight: .medium))
                    .foregroundColor(SoundLook.dim)
                    .lineLimit(1)
                    .fixedSize()
            } else if standing.maker != nil {
                Circle().fill(SoundLook.dim.opacity(0.8)).frame(width: 4, height: 4)
                    .frame(width: 10, height: 12, alignment: .leading)
            } else {
                Circle().stroke(SoundLook.dim.opacity(0.7), lineWidth: 1).frame(width: 5, height: 5)
                    .frame(width: 10, height: 12, alignment: .leading)
            }
        }
        .contentShape(Rectangle())
        .soundTip(sentence, whole: true)
        .accessibilityLabel(sentence)
    }
}

/// The top of the Sound section, in every tab: which voice engine speaks
/// this film's dialogue now, with the menu that changes it.
struct SoundEngineStrip: View {
    @ObservedObject var desk: SoundDeskModel
    let project: Project
    let lines: [SoundDesk.Line]
    @AppStorage(AIFunction.speech.preferenceKey) private var service = "google"
    @AppStorage(LocalVoiceCatalog.preferenceKey) private var preferred = LocalVoiceCatalog.qwen.id
    @AppStorage(AIProviderSelection.modelKey(function: .speech, wireId: "google")) private var googleModel = ""
    /// Google's voice models as the server lists them, once it has been asked.
    @State private var onTheServer: [String]?

    var body: some View {
        let key = [service, preferred, googleModel, onTheServer?.joined(separator: ",") ?? "-"].joined(separator: "|")
        let engine = desk.engineInUse(lines: lines, project: project, key: key, onTheServer: onTheServer)
        SoundEngineLine(engine: engine)
            // The server says which of Google's models it has; asked at most once in ten minutes.
            .task(id: service) {
                if service == "google" { onTheServer = await OnlineVoiceModel.refresh() }
            }
    }
}

/// The strip as it is drawn, from what it says.
struct SoundEngineLine: View {
    let engine: VoiceEngineInUse

    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: engine.service == "device" ? "laptopcomputer" : "cloud")
                .font(.system(size: 11)).foregroundColor(SoundLook.soft)
            (Text("Dialogue voices: ").foregroundColor(SoundLook.soft)
             + Text(engine.place + (engine.detail.isEmpty ? "" : " · " + engine.detail)).fontWeight(.medium))
                .font(.system(size: 11))
                .lineLimit(1).truncationMode(.tail)
                .layoutPriority(1)
                .soundTip(engine.sentence, whole: true)
                .accessibilityIdentifier("sound-engine-says")
            SoundVoiceChangeMenu(identifier: "sound-engine-change")
            if let warning = engine.warning {
                Label(warning, systemImage: "exclamationmark.triangle.fill")
                    .font(.system(size: 11)).foregroundColor(SoundLook.amber)
                    .lineLimit(1).truncationMode(.tail)
                    .soundTip(warning, whole: true)
                    .accessibilityIdentifier("sound-engine-warning")
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 20)
        .frame(height: 28)
        .background(SoundLook.panel)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("sound-engine")
    }
}
