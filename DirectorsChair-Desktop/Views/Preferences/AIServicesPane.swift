// DirectorsChair-Desktop/Views/Preferences/AIServicesPane.swift
//
// DC-0140: Settings › AI Services, laid out around one question per task:
// does it run on this Mac or online, and with which model? Three parts:
//
//   1. Tasks — each of the six AI tasks has an "On this Mac / Online"
//      switch, then the service and the model for that side.
//   2. On this Mac — the local engines (built-in text model, built-in
//      picture model, the user's own ComfyUI, the system voice): whether
//      each is ready, which tasks use it, and its setup.
//   3. Online — the server, which services it offers, and cost settings.
//
// The stored choices are the same keys as before (DC-0056/0059), so
// nothing a user already chose changes.

import AppKit
import DirectorsChairServices
import SwiftUI

struct AIServicesPane: View {
    @ObservedObject var prefs: PreferencesManager
    @ObservedObject var health: ServiceHealthModel
    @ObservedObject var comfy: ComfySetupModel

    @AppStorage(AIProviderSelection.reviewImagePromptsKey) private var reviewImagePrompts = false
    @AppStorage(AIProviderSelection.visualStyleKey) private var visualStyle = VisualStyle.sketch.rawValue
    /// The engines whose details are open. Settable so a caller can open one (the Sound settings link, tests).
    @State var expanded: Set<AILocalEngine> = []
    @State private var facts = MacFacts.current
    /// The Seed-VC folder (DC-0196): the same storage VoiceChangerInstall reads.
    @AppStorage(VoiceChangerInstall.folderKey) private var changerFolder = ""
    @State private var changerStatus: VoiceChangerStatus?
    /// The app's own download of Seed-VC (DC-0196 phase 2): where it stands,
    /// why it cannot start if it cannot, and what the last press was told.
    @State private var changerDownload: VoiceChangerDownloadStatus?
    @State private var changerRefusal: String?
    @State private var changerDownloadError: String?

    private var readiness: AILocalReadiness {
        AILocalReadiness(localText: health.insightsAvailability == .ready,
                         storyboard: health.storyboardGenerationAvailability == .ready,
                         comfyUI: comfy.isConfigured,
                         localVoice: health.voicesReady)
    }

    /// The preferences field each task's choice lives in. The keys are
    /// asserted equal in tests — the pane and AIProviderSelection must
    /// read the same storage or a choice here would silently not apply.
    private func selection(for function: AIFunction) -> Binding<String> {
        switch function {
        case .chat: return $prefs.aiChatProvider
        case .text: return $prefs.aiTextProvider
        case .image: return $prefs.aiImageProvider
        case .video: return $prefs.aiVideoProvider
        case .speech: return $prefs.aiSpeechProvider
        case .voiceReplies: return $prefs.voiceReplyEngine
        }
    }

    private func apply(_ preset: AIServicePreset) {
        for (function, wireId) in preset.choices(readiness: readiness) {
            selection(for: function).wrappedValue = wireId
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 24) {
            VStack(alignment: .leading, spacing: 4) {
                Text("AI Services")
                    .font(.system(size: 18, weight: .bold, design: .rounded))
                Text("For each task, choose whether it runs on this Mac or online, and which model does it.")
                    .font(.system(size: 12))
                    .foregroundColor(.secondary)
            }

            PrefCard(title: "TASKS", icon: "square.grid.2x2") { tasks }
            PrefCard(title: "ON THIS MAC", icon: "laptopcomputer") { engines }
            PrefCard(title: "ONLINE", icon: "cloud") { online }
            PrefCard(title: "PICTURES AND TEXT", icon: "slider.horizontal.3") { options }
        }
        .task {
            await health.refreshIfNeeded()
            await comfy.refresh()
            facts = MacFacts.current
        }
        .task { await followChangerDownload() }
    }

    /// Keeps the voice changer's row true while this pane is open: a
    /// download goes on in the app whether or not anyone is looking.
    private func followChangerDownload() async {
        var last: VoiceChangerDownloadStatus.Phase?
        var sinceCheck = 0
        while !Task.isCancelled {
            let download = VoiceChangerDownload.shared
            let status = await download.status()
            if status != changerDownload { changerDownload = status }
            sinceCheck += 1
            if status.phase != last || (sinceCheck >= 5 && !status.isRunning && !status.isDone) {
                // The disk check walks the folder, so it is asked when the state changes and now and then while idle.
                let refusal = (status.isRunning || status.isDone) ? nil : await download.refusal()
                if refusal != changerRefusal { changerRefusal = refusal }
                if status.phase != last {
                    changerStatus = await VoiceChanger.shared.status()
                    facts = MacFacts.current
                }
                last = status.phase
                sinceCheck = 0
            }
            try? await Task.sleep(nanoseconds: status.isRunning ? 700_000_000 : 2_000_000_000)
        }
    }

    private var changerRow: VoiceChangerDownloadRow? {
        changerDownload.map { VoiceChangerDownload.row(for: $0, chosenFolder: changerFolder, refusal: changerRefusal) }
    }

    private func changerPressed(_ action: VoiceChangerDownloadRow.Action) {
        changerDownloadError = nil
        let download = VoiceChangerDownload.shared
        switch action {
        case .download, .carryOn, .tryAgain:
            Task {
                do { try await download.start() } catch {
                    changerDownloadError = (error as? LocalizedError)?.errorDescription ?? error.localizedDescription
                }
                changerDownload = await download.status()
            }
        case .stop:
            Task {
                await download.cancel()
                await download.wait()
                changerDownload = await download.status()
            }
        case .use:
            guard let folder = changerDownload?.folder, !folder.isEmpty else { return }
            Task {
                // A program started from the folder before is let go.
                await VoiceChanger.shared.stop()
                VoiceChangerInstall.choose(URL(fileURLWithPath: folder, isDirectory: true))
                changerStatus = await VoiceChanger.shared.status()
            }
        case .remove:
            let alert = NSAlert()
            alert.messageText = "Remove the downloaded voice changer?"
            alert.informativeText = "Seed-VC, its Python and its weights are deleted from this Mac. Takes that were already changed are kept. It can be downloaded again."
            alert.addButton(withTitle: "Remove")
            alert.addButton(withTitle: "Cancel")
            guard alert.runModal() == .alertFirstButtonReturn else { return }
            Task {
                await VoiceChanger.shared.stop()
                do { try await download.remove() } catch {
                    changerDownloadError = (error as? LocalizedError)?.errorDescription ?? error.localizedDescription
                }
                changerDownload = await download.status()
                changerStatus = await VoiceChanger.shared.status()
            }
        }
    }

    // MARK: - 1. Tasks

    private var tasks: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 8) {
                Text("Set all at once")
                    .font(.system(size: 10))
                    .foregroundColor(.secondary)
                Button {
                    apply(.thisMac)
                } label: {
                    Label("Use this Mac where it can", systemImage: "laptopcomputer")
                }
                .help("Text, pictures and voice replies move to a local engine that is ready. The assistant stays as it is: a local model can talk but cannot carry out project actions.")
                .accessibilityIdentifier("ai-preset-this-mac")
                Button {
                    apply(.cloud)
                } label: {
                    Label("Use online services", systemImage: "cloud")
                }
                .accessibilityIdentifier("ai-preset-online")
                Spacer()
            }
            .controlSize(.small)
            .font(.system(size: 10))

            ForEach(AIFunction.allCases) { function in
                Divider().opacity(0.5)
                AITaskRow(function: function, model: health, readiness: readiness,
                          comfy: comfy, visualStyle: $visualStyle,
                          selection: selection(for: function)) { engine in
                    expanded.insert(engine)
                }
            }
        }
    }

    // MARK: - 2. On this Mac

    private var engines: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 6) {
                Image(systemName: "memorychip")
                    .font(.system(size: 10))
                    .foregroundColor(.secondary)
                Text(facts.summary)
                    .font(.system(size: 11, weight: .medium))
                    .accessibilityIdentifier("ai-mac-facts")
                Spacer()
                Text("Everything here is free and stays on this Mac")
                    .font(.system(size: 10))
                    .foregroundColor(.secondary)
            }
            if !facts.isAppleSilicon {
                Label("The built-in models need a Mac with Apple silicon.", systemImage: "exclamationmark.triangle")
                    .font(.system(size: 10))
                    .foregroundColor(.orange)
            }
            ForEach(AILocalEngine.allCases) { engine in
                Divider().opacity(0.5)
                engineRow(engine)
            }
        }
    }

    private func engineRow(_ engine: AILocalEngine) -> some View {
        let state = engineState(engine)
        let users = engine.functionsInUse { selection(for: $0).wrappedValue }
        let open = expanded.contains(engine)
        return VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .top, spacing: 10) {
                Image(systemName: engine.systemImage)
                    .font(.system(size: 13))
                    .foregroundColor(.accentColor)
                    .frame(width: 28, height: 28)
                    .background(RoundedRectangle(cornerRadius: 7).fill(Color.accentColor.opacity(0.12)))
                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 6) {
                        Text(engine.title).font(.system(size: 12, weight: .semibold))
                        Text(engineModel(engine)).font(.system(size: 10)).foregroundColor(.secondary)
                    }
                    Text(engine.purpose)
                        .font(.system(size: 10))
                        .foregroundColor(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                    Text(engine == .voiceChanger ? "Used from Sound › Cast, and by agents"
                         : users.isEmpty ? "Not used by any task"
                         : "Used for: " + users.map(\.title).joined(separator: ", "))
                        .font(.system(size: 9, weight: .medium))
                        .foregroundColor(users.isEmpty ? .secondary : .accentColor)
                }
                Spacer(minLength: 8)
                VStack(alignment: .trailing, spacing: 6) {
                    AIStatePill(text: state.text, tone: state.tone)
                        .accessibilityIdentifier("ai-engine-state-\(engine.rawValue)")
                    if engine != .systemVoice {
                        Button(open ? "Hide" : state.action) {
                            if open { expanded.remove(engine) } else { expanded.insert(engine) }
                        }
                        .controlSize(.small)
                        .font(.system(size: 10))
                        .accessibilityIdentifier("ai-engine-toggle-\(engine.rawValue)")
                    }
                }
            }
            if case .downloading(let progress) = engineAvailability(engine) {
                ProgressView(value: progress).progressViewStyle(.linear).controlSize(.small)
            }
            if engine == .voiceChanger, !open, let fraction = changerRow?.fraction {
                ProgressView(value: fraction).progressViewStyle(.linear).controlSize(.small)
            }
            if open {
                Group {
                    switch engine {
                    case .localText: localTextDetail
                    case .storyboard: storyboardDetail
                    case .comfyUI: ComfyUISettingsView(model: comfy)
                    case .localVoice: localVoiceDetail
                    case .voiceChanger: voiceChangerDetail
                    case .systemVoice: EmptyView()
                    }
                }
                .padding(12)
                .background(RoundedRectangle(cornerRadius: 8).fill(Color(nsColor: .quaternarySystemFill).opacity(0.5)))
            }
        }
    }

    private func engineAvailability(_ engine: AILocalEngine) -> InsightAvailability? {
        switch engine {
        case .localText: return health.insightsAvailability
        case .storyboard: return health.storyboardAvailability
        case .localVoice: return voiceAvailability
        default: return nil
        }
    }

    private func engineModel(_ engine: AILocalEngine) -> String {
        switch engine {
        case .localText: return LocalModelCatalog.options.first { $0.id == health.selectedLocalModelId }?.displayName ?? ""
        case .storyboard: return LocalImageEngine.model.displayName
        case .comfyUI:
            let count = comfy.entries.filter(\.isUsable).count
            return count == 0 ? "" : "\(count) workflow\(count == 1 ? "" : "s") ready"
        case .localVoice:
            let ready = LocalVoiceCatalog.options.filter { health.voiceStates[$0.id] == .ready }
            return ready.isEmpty ? "" : ready.map(\.displayName).joined(separator: " + ")
        case .voiceChanger: return VoiceChanger.modelName
        case .systemVoice: return "macOS"
        }
    }

    /// The voice engine as a whole: ready when either model is, downloading
    /// while one is on its way, otherwise what the smaller download costs.
    private var voiceAvailability: InsightAvailability? {
        let states = LocalVoiceCatalog.options.compactMap { health.voiceStates[$0.id] }
        if states.isEmpty { return nil }
        if states.contains(.ready) { return .ready }
        for state in states { if case .downloading = state { return state } }
        if let reason = states.compactMap({ state -> String? in
            if case .unavailable(let reason) = state { return reason }
            return nil
        }).first, states.allSatisfy({ if case .unavailable = $0 { return true } else { return false } }) {
            return .unavailable(reason: reason)
        }
        return .needsDownload(expectedBytes: LocalVoiceCatalog.options.map(\.approxBytes).min() ?? 0)
    }

    private func engineState(_ engine: AILocalEngine) -> (text: String, tone: AIStatePill.Tone, action: String) {
        switch engine {
        case .systemVoice:
            return ("Ready", .good, "")
        case .comfyUI:
            if !comfy.isConfigured { return ("Not set up", .idle, "Set Up") }
            if comfy.running == true { return ("Running", .good, "Settings") }
            return (comfy.settings.startWhenNeeded ? "Ready · starts when needed" : "Not running", .good, "Settings")
        case .voiceChanger:
            let install = VoiceChangerInstall(folder: changerFolder.isEmpty ? nil : URL(fileURLWithPath: changerFolder, isDirectory: true))
            if let row = changerRow, let pill = row.pill {
                if row.fraction != nil { return (pill, .busy, "Details") }
                return (pill, row.isProblem ? .warning : .idle, row.isProblem ? "Why" : "Set Up")
            }
            if install.folder == nil { return ("Not set up", .idle, "Set Up") }
            if !install.isReady { return ("Folder incomplete", .warning, "Why") }
            if case .running? = changerStatus?.state { return ("Changing a take", .busy, "Settings") }
            return (changerStatus?.loaded == true ? "Running" : "Ready · starts when needed", .good, "Settings")
        case .localText, .storyboard, .localVoice:
            switch engineAvailability(engine) {
            case .ready: return ("Ready", .good, "Settings")
            case .needsDownload(let bytes):
                return ("Not downloaded · \(ByteCountFormatter.string(fromByteCount: bytes, countStyle: .file))", .idle, "Set Up")
            case .downloading(let progress): return ("Downloading \(Int(progress * 100))%", .busy, "Details")
            case .unavailable: return ("Not available on this Mac", .warning, "Why")
            case nil: return ("Checking…", .idle, "Details")
            }
        }
    }

    /// The local text model (DC-0059): which size serves on-device text and
    /// chat, each one's download state, and the download for the chosen one.
    private var localTextDetail: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("One model serves written text, insights and the assistant's local chat. Larger models write better and need more memory.")
                .font(.system(size: 10))
                .foregroundColor(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 150), spacing: 6)], alignment: .leading, spacing: 6) {
                ForEach(LocalModelCatalog.options) { option in
                    let selected = health.selectedLocalModelId == option.id
                    let downloaded = health.downloadedLocalModels.contains(option.id)
                    Button {
                        UserDefaults.standard.set(option.id, forKey: LocalModelCatalog.preferenceKey)
                        Task { await health.refresh() }
                    } label: {
                        HStack(spacing: 4) {
                            Circle()
                                .fill(downloaded ? Color.green : Color.secondary.opacity(0.4))
                                .frame(width: 5, height: 5)
                            VStack(alignment: .leading, spacing: 1) {
                                Text(option.displayName)
                                    .font(.system(size: 10, weight: selected ? .semibold : .regular))
                                Text(downloaded ? option.detail
                                     : "\(ByteCountFormatter.string(fromByteCount: option.approxBytes, countStyle: .file)) download")
                                    .font(.system(size: 8))
                                    .opacity(0.75)
                            }
                        }
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(RoundedRectangle(cornerRadius: 8)
                            .fill(selected ? Color.accentColor : Color(nsColor: .quaternarySystemFill)))
                        .foregroundColor(selected ? .white : .primary)
                    }
                    .buttonStyle(.plain)
                    .help(option.detail)
                    .accessibilityIdentifier("local-model-\(option.id)")
                }
            }
            if case .needsDownload(let bytes) = health.insightsAvailability {
                downloadButton(bytes: bytes, id: "local-model-download") {
                    Task { await health.downloadLocalModel() }
                }
            }
            if case .unavailable(let reason) = health.insightsAvailability {
                Label(reason, systemImage: "exclamationmark.triangle").font(.system(size: 10)).foregroundColor(.orange)
            }
        }
    }

    /// The voice changer (DC-0196): the Seed-VC folder it runs from, what
    /// that folder lacks when it cannot run, and its program when started.
    private var voiceChangerDetail: some View {
        let install = VoiceChangerInstall(folder: changerFolder.isEmpty ? nil : URL(fileURLWithPath: changerFolder, isDirectory: true))
        return VStack(alignment: .leading, spacing: 10) {
            Text("A voice changer does not read text. It takes a take that is already voiced, by any model or service, and gives it back in the voice of a recording: the same words and timing, in any language. Give a character a recording in Sound › Cast, voice their lines, then change their takes there.")
                .font(.system(size: 10))
                .foregroundColor(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            HStack(spacing: 8) {
                Text("Seed-VC folder").font(.system(size: 10)).foregroundColor(.secondary).frame(width: 96, alignment: .leading)
                Text(changerFolder.isEmpty ? "Not chosen" : (changerFolder as NSString).abbreviatingWithTildeInPath)
                    .font(.system(size: 10))
                    .foregroundColor(changerFolder.isEmpty ? .secondary : .primary)
                    .lineLimit(1).truncationMode(.middle)
                    .help(changerFolder)
                    .accessibilityIdentifier("voice-changer-folder")
                Spacer()
                Button(changerFolder.isEmpty ? "Choose…" : "Change…") {
                    let panel = NSOpenPanel()
                    panel.canChooseDirectories = true
                    panel.canChooseFiles = false
                    panel.allowsMultipleSelection = false
                    panel.message = "Choose the folder where Seed-VC is installed: the one that holds inference.py, .venv and checkpoints."
                    if panel.runModal() == .OK, let folder = panel.url {
                        Task {
                            // A program started from the folder before is let go.
                            await VoiceChanger.shared.stop()
                            VoiceChangerInstall.choose(folder)
                            changerStatus = await VoiceChanger.shared.status()
                        }
                    }
                }
                .controlSize(.small)
                .accessibilityIdentifier("voice-changer-choose")
                if !changerFolder.isEmpty {
                    Button("Forget") {
                        Task {
                            await VoiceChanger.shared.stop()
                            VoiceChangerInstall.choose(nil)
                            changerStatus = await VoiceChanger.shared.status()
                        }
                    }
                    .controlSize(.small)
                    .help("Directors Chair forgets the folder. Nothing in it is removed.")
                }
            }
            if install.folder == nil {
                Text("Download Seed-VC below, or choose a folder where it already works: its program (inference.py), its own Python environment (.venv) and its weights (checkpoints).")
                    .font(.system(size: 10))
                    .foregroundColor(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            } else if let problem = install.problem {
                Label(problem, systemImage: "exclamationmark.triangle")
                    .font(.system(size: 10))
                    .foregroundColor(.orange)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityIdentifier("voice-changer-problem")
            } else {
                HStack(alignment: .top, spacing: 8) {
                    Label(VoiceChanger.words(for: changerStatus ?? VoiceChangerStatus(state: .ready)),
                          systemImage: changerFailed ? "exclamationmark.triangle" : "checkmark.circle")
                        .font(.system(size: 10))
                        .foregroundColor(changerFailed ? .orange : .secondary)
                        .fixedSize(horizontal: false, vertical: true)
                        .accessibilityIdentifier("voice-changer-state")
                    Spacer()
                    if changerStatus?.loaded == true {
                        Button("Stop Its Program") {
                            Task {
                                await VoiceChanger.shared.stop()
                                changerStatus = await VoiceChanger.shared.status()
                            }
                        }
                        .controlSize(.small)
                        .help("Frees \(VoiceChanger.memoryWords) of memory. It starts again with the next take.")
                    }
                }
            }
            if let row = changerRow { changerDownloadBlock(row) }
            Text("On an M3 Max, \(VoiceChanger.speedWords): a 3-second line takes about 20 seconds. About \(Int(VoiceChanger.loadingSeconds)) seconds more when its program starts. Free; nothing leaves this Mac. Seed-VC is a separate program under the \(VoiceChanger.licence) licence: Directors Chair starts it and does not contain it. Use a voice only with its owner's permission.")
                .font(.system(size: 9))
                .foregroundColor(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .task(id: changerFolder) { changerStatus = await VoiceChanger.shared.status() }
    }

    private var changerFailed: Bool {
        if case .failed? = changerStatus?.state { return true }
        return false
    }

    /// The app's own download of Seed-VC: what it costs before it starts,
    /// how far it is while it runs, why it stopped, and its removal.
    private func changerDownloadBlock(_ row: VoiceChangerDownloadRow) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Image(systemName: row.isProblem ? "exclamationmark.triangle" : "arrow.down.circle")
                    .font(.system(size: 10))
                    .foregroundColor(row.isProblem ? .orange : .secondary)
                Text(row.text)
                    .font(.system(size: 10))
                    .foregroundColor(row.isProblem ? .orange : .secondary)
                    .fixedSize(horizontal: false, vertical: true)
                    .textSelection(.enabled)
                    .accessibilityIdentifier("voice-changer-download-text")
            }
            if let fraction = row.fraction {
                HStack(spacing: 8) {
                    ProgressView(value: fraction).progressViewStyle(.linear).controlSize(.small)
                    Text("\(Int((fraction * 100).rounded(.down)))%").font(.system(size: 9).monospacedDigit()).foregroundColor(.secondary)
                }
                .accessibilityIdentifier("voice-changer-download-progress")
            }
            if let error = changerDownloadError {
                Label(error, systemImage: "externaldrive.badge.exclamationmark")
                    .font(.system(size: 10)).foregroundColor(.orange)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityIdentifier("voice-changer-download-error")
            }
            if !row.actions.isEmpty {
                HStack(spacing: 8) {
                    ForEach(row.actions, id: \.rawValue) { action in
                        Button { changerPressed(action) } label: {
                            if action == .download {
                                Label(VoiceChangerDownload.title(of: action), systemImage: "arrow.down.circle").font(.system(size: 10))
                            } else {
                                Text(VoiceChangerDownload.title(of: action)).font(.system(size: 10))
                            }
                        }
                        .controlSize(.small)
                        .help(Self.changerHelp(action))
                        .accessibilityIdentifier("voice-changer-download-\(action.rawValue)")
                    }
                    Spacer()
                }
            }
        }
        .padding(10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 7).fill(Color(nsColor: .quaternarySystemFill).opacity(0.6)))
        .accessibilityIdentifier("voice-changer-download")
    }

    private static func changerHelp(_ action: VoiceChangerDownloadRow.Action) -> String {
        switch action {
        case .download: return "Fetches Seed-VC's program from its public source, a Python of its own, its packages and its weights, checks each, and changes one test take."
        case .carryOn, .tryAgain: return "Carries on from the step it had reached. What is finished is not fetched again."
        case .stop: return "Stop the download. What has arrived is kept, so starting again carries on."
        case .use: return "Make the downloaded copy the folder the voice changer runs from."
        case .remove: return "Delete what the download put on this Mac. A folder you chose yourself is never touched."
        }
    }

    /// The dialogue voice models (DC-0158): each one's languages, its
    /// download with a way to stop it, its removal, and which of the two
    /// speaks a line either could.
    private var localVoiceDetail: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("A line written in an Indian script is always spoken by svara-TTS. Any other line is spoken by the model marked as preferred. To use these, set Dialogue Voices to On this Mac in the tasks above.")
                .font(.system(size: 10))
                .foregroundColor(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            ForEach(LocalVoiceCatalog.downloads) { model in
                voiceModelRow(model)
            }
        }
    }

    private func voiceModelRow(_ model: LocalVoiceModel) -> some View {
        let state = health.voiceStates[model.id]
        let preferred = health.selectedVoiceModelId == model.id
        return VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Circle().fill(state == .ready ? Color.green : Color.secondary.opacity(0.4)).frame(width: 6, height: 6)
                Text(model.displayName).font(.system(size: 11, weight: .semibold))
                Text(ByteCountFormatter.string(fromByteCount: model.approxBytes, countStyle: .file))
                    .font(.system(size: 9)).foregroundColor(.secondary)
                Spacer()
                if state == .ready {
                    if LocalVoiceCatalog.options.contains(model) {
                        Button(preferred ? "Preferred" : "Prefer") { health.chooseVoiceModel(model) }
                            .controlSize(.small).font(.system(size: 10))
                            .disabled(preferred)
                            .help("The preferred model speaks lines that either model could.")
                            .accessibilityIdentifier("local-voice-prefer-\(model.kind.rawValue)")
                    }
                    Button("Remove") { Task { await health.removeVoiceModel(model) } }
                        .controlSize(.small).font(.system(size: 10))
                        .help("Delete this model's files from this Mac. It can be downloaded again.")
                        .accessibilityIdentifier("local-voice-remove-\(model.kind.rawValue)")
                }
            }
            Text(model.detail)
                .font(.system(size: 10)).foregroundColor(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            Text("Speaks: " + model.languages)
                .font(.system(size: 9)).foregroundColor(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            switch state {
            case .needsDownload(let bytes)?:
                downloadButton(bytes: bytes, id: "local-voice-download-\(model.kind.rawValue)") {
                    Task { await health.downloadVoiceModel(model) }
                }
            case .downloading(let progress)?:
                HStack(spacing: 8) {
                    ProgressView(value: progress).progressViewStyle(.linear).controlSize(.small)
                    Text("\(Int(progress * 100))%").font(.system(size: 9).monospacedDigit()).foregroundColor(.secondary)
                    Button("Stop") { health.cancelVoiceDownload(model) }
                        .controlSize(.small).font(.system(size: 10))
                        .help("Stop the download. What has arrived is kept, so starting again carries on.")
                        .accessibilityIdentifier("local-voice-stop-\(model.kind.rawValue)")
                }
            case .unavailable(let reason)?:
                Label(reason, systemImage: "exclamationmark.triangle").font(.system(size: 10)).foregroundColor(.orange)
            case .ready?, nil:
                EmptyView()
            }
            if let error = health.voiceErrors[model.id] {
                Label(error, systemImage: "externaldrive.badge.exclamationmark")
                    .font(.system(size: 10)).foregroundColor(.orange)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityIdentifier("local-voice-error-\(model.kind.rawValue)")
            }
        }
        .padding(10)
        .background(RoundedRectangle(cornerRadius: 7).fill(Color(nsColor: .quaternarySystemFill).opacity(0.6)))
        .accessibilityIdentifier("local-voice-\(model.kind.rawValue)")
    }

    /// The built-in picture model (DC-0063): its download, with the disk
    /// check's refusal shown as guidance, and the look it draws in.
    private var storyboardDetail: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(LocalImageEngine.model.detail)
                .font(.system(size: 10))
                .foregroundColor(.secondary)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityIdentifier("storyboard-model-\(LocalImageEngine.model.id)")
            HStack(spacing: 8) {
                Text("Look").font(.system(size: 10)).foregroundColor(.secondary)
                Picker("Look", selection: $visualStyle) {
                    ForEach(VisualStyle.allCases, id: \.rawValue) { Text($0.displayName).tag($0.rawValue) }
                }
                .pickerStyle(.segmented).labelsHidden().controlSize(.small).frame(maxWidth: 160)
                .accessibilityIdentifier("storyboard-visual-style")
                Text(VisualStyle(rawValue: visualStyle)?.detail ?? "")
                    .font(.system(size: 9))
                    .foregroundColor(.secondary)
                    .accessibilityIdentifier("storyboard-visual-style-detail")
                Spacer()
            }
            if case .needsDownload(let bytes) = health.storyboardAvailability {
                downloadButton(bytes: bytes, id: "storyboard-model-download") {
                    Task { await health.downloadStoryboardModel() }
                }
            }
            if case .unavailable(let reason) = health.storyboardAvailability {
                Label(reason, systemImage: "exclamationmark.triangle").font(.system(size: 10)).foregroundColor(.orange)
            }
            if let error = health.storyboardDownloadError {
                Label(error, systemImage: "externaldrive.badge.exclamationmark")
                    .font(.system(size: 10))
                    .foregroundColor(.orange)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityIdentifier("storyboard-model-error")
            }
        }
    }

    /// A download is never started silently: the button names the size, and
    /// says so when this Mac's free space is short.
    private func downloadButton(bytes: Int64, id: String, action: @escaping () -> Void) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Button(action: action) {
                Label("Download \(ByteCountFormatter.string(fromByteCount: bytes, countStyle: .file)) — runs on this Mac, free",
                      systemImage: "arrow.down.circle")
                    .font(.system(size: 10))
            }
            .accessibilityIdentifier(id)
            if !facts.hasRoom(for: bytes) {
                Label("This Mac has \(ByteCountFormatter.string(fromByteCount: facts.freeDiskBytes, countStyle: .file)) free, which may not be enough.",
                      systemImage: "externaldrive.badge.exclamationmark")
                    .font(.system(size: 9))
                    .foregroundColor(.orange)
            }
        }
    }

    // MARK: - 3. Online

    private static let onlineServices: [(key: String, name: String)] = [
        ("google", "Google"), ("anthropic", "Anthropic"), ("deepseek", "DeepSeek"), ("openai", "OpenAI"),
        ("stability", "Stability AI"), ("elevenlabs", "ElevenLabs"), ("google_veo", "Google Veo")
    ]

    private var online: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 8) {
                switch health.state {
                case .unchecked, .checking:
                    ProgressView().controlSize(.mini)
                    Text("Checking which services the server offers…")
                case .checked(let checked):
                    Image(systemName: "checkmark.circle").foregroundColor(.green)
                    Text("Server reached at \(checked.checkedAt.formatted(date: .omitted, time: .shortened))")
                case .unreachable:
                    Image(systemName: "wifi.slash").foregroundColor(.orange)
                    Text("The server could not be reached. Tasks set to this Mac still work; your choices are saved.")
                }
                Spacer()
                Button("Refresh") { Task { await health.refresh(); await comfy.refresh() } }
                    .buttonStyle(.link)
                    .accessibilityIdentifier("ai-services-refresh")
            }
            .font(.system(size: 10))
            .foregroundColor(.secondary)

            if let checked = health.health {
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 110), spacing: 6)], alignment: .leading, spacing: 6) {
                    ForEach(Self.onlineServices, id: \.key) { service in
                        let offered = checked.providers[service.key] ?? false
                        HStack(spacing: 5) {
                            Circle().fill(offered ? Color.green : Color.secondary.opacity(0.4)).frame(width: 5, height: 5)
                            Text(service.name).font(.system(size: 10))
                                .foregroundColor(offered ? .primary : .secondary)
                        }
                        .help(offered ? "\(service.name) is offered by the server" : "\(service.name) is not enabled on the server")
                    }
                }
            }

            PrefTextField(label: "Server address", icon: "link", placeholder: "http://...", text: $prefs.aiProxyURL)
            PrefSliderRow(label: "Connection timeout", icon: "clock", value: $prefs.aiTimeout,
                          range: 30...300, step: 10, unit: "s", formatter: { "\(Int($0))" })
            Divider().opacity(0.5)
            PrefToggle(label: "Show cost estimates before online requests", icon: "exclamationmark.bubble",
                       isOn: $prefs.aiShowCostEstimates)
            PrefSliderRow(label: "Monthly budget alert", icon: "bell.badge", value: $prefs.aiMonthlyBudget,
                          range: 0...100, step: 5, unit: "$",
                          formatter: { $0 == 0 ? "Off" : String(format: "$%.0f", $0) })
        }
    }

    // MARK: - 4. Options

    private var options: some View {
        VStack(alignment: .leading, spacing: 12) {
            // DC-0093: the prompt review gate — every picture surface.
            PrefToggle(label: "Review each picture prompt before it is sent", icon: "text.magnifyingglass",
                       isOn: $reviewImagePrompts)
                .accessibilityIdentifier("pref-review-image-prompts")
            Text("Shows exactly what will be sent for every generated picture, local or online, and lets you change or cancel it.")
                .font(.system(size: 9))
                .foregroundColor(.secondary)
            Divider().opacity(0.5)
            PrefSliderRow(label: "Temperature (creativity)", icon: "thermometer.medium", value: $prefs.aiTemperature,
                          range: 0.0...1.0, step: 0.05, unit: "", formatter: { String(format: "%.2f", $0) })
            PrefSliderRow(label: "Longest assistant reply", icon: "number",
                          value: Binding(get: { Double(prefs.aiMaxTokensChat) }, set: { prefs.aiMaxTokensChat = Int($0) }),
                          range: 500...8000, step: 500, unit: "tokens", formatter: { "\(Int($0))" })
            PrefSliderRow(label: "Longest script import reply", icon: "doc.text.magnifyingglass",
                          value: Binding(get: { Double(prefs.aiMaxTokensImport) }, set: { prefs.aiMaxTokensImport = Int($0) }),
                          range: 1000...65000, step: 1000, unit: "tokens", formatter: { "\(Int($0))" })
        }
    }
}

// MARK: - One task

/// One AI task: where it runs (this Mac or online), which service does it,
/// and which model. A side with nothing to offer is shown and explained,
/// never hidden.
private struct AITaskRow: View {
    let function: AIFunction
    @ObservedObject var model: ServiceHealthModel
    let readiness: AILocalReadiness
    @ObservedObject var comfy: ComfySetupModel
    @Binding var visualStyle: String
    @Binding var selection: String
    /// Opens a local engine's setup in the "On this Mac" card.
    let setUp: (AILocalEngine) -> Void

    private var all: [AIServiceOption] { AIProviderCatalog.options(for: function) }
    private var local: [AIServiceOption] { all.filter(\.runsOnThisMac) }
    private var cloud: [AIServiceOption] { all.filter { !$0.runsOnThisMac } }
    private var chosen: AIServiceOption? { all.first { $0.wireId == selection } }
    private var onThisMac: Bool { chosen?.runsOnThisMac ?? false }
    private var health: AIProviderHealth? { model.health }

    private func available(_ option: AIServiceOption) -> Bool {
        readiness.isAvailable(option, for: function, health: health)
    }

    /// Switching sides picks that side's first usable service (else its first).
    private func switchSide(toThisMac: Bool) {
        guard toThisMac != onThisMac else { return }
        let side = toThisMac ? local : cloud
        if let pick = side.first(where: available) ?? side.first { selection = pick.wireId }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .top, spacing: 10) {
                Image(systemName: function.systemImage)
                    .font(.system(size: 12))
                    .foregroundColor(.secondary)
                    .frame(width: 18)
                VStack(alignment: .leading, spacing: 2) {
                    Text(function.title).font(.system(size: 12, weight: .semibold))
                    Text(function.purpose)
                        .font(.system(size: 10))
                        .foregroundColor(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 8)
                sidePicker
            }

            let side = onThisMac ? local : cloud
            if side.count > 1 {
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 104), spacing: 6)], alignment: .leading, spacing: 6) {
                    ForEach(side) { chip($0) }
                }
                .padding(.leading, 28)
            }

            modelLine.padding(.leading, 28)

            if let chosen, !available(chosen) {
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    Label("\(chosen.displayName) cannot be used yet: \(unavailableReason(chosen)). Requests will fail until then.",
                          systemImage: "exclamationmark.triangle")
                        .font(.system(size: 10))
                        .foregroundColor(.orange)
                        .fixedSize(horizontal: false, vertical: true)
                    if let engine = AILocalEngine.engine(for: function, wireId: chosen.wireId) {
                        Button("Set Up") { setUp(engine) }
                            .controlSize(.small)
                            .font(.system(size: 10))
                    }
                }
                .padding(.leading, 28)
            }
        }
    }

    /// "On this Mac / Online". A side with no service for this task is
    /// disabled and says why on hover.
    private var sidePicker: some View {
        HStack(spacing: 0) {
            sideButton("On this Mac", icon: "laptopcomputer", selected: onThisMac, enabled: !local.isEmpty,
                       help: local.isEmpty ? "No model on this Mac can do this yet" : "Free, runs on this Mac",
                       id: "ai-side-\(function.rawValue)-mac") { switchSide(toThisMac: true) }
            sideButton("Online", icon: "cloud", selected: !onThisMac, enabled: !cloud.isEmpty,
                       help: "Uses your plan's online allowance", id: "ai-side-\(function.rawValue)-online") {
                switchSide(toThisMac: false)
            }
        }
        .background(RoundedRectangle(cornerRadius: 7).fill(Color(nsColor: .quaternarySystemFill)))
        .fixedSize()
    }

    private func sideButton(_ title: String, icon: String, selected: Bool, enabled: Bool, help: String,
                            id: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 4) {
                Image(systemName: icon).font(.system(size: 9))
                Text(title).font(.system(size: 10, weight: selected ? .semibold : .regular))
            }
            .padding(.horizontal, 9)
            .padding(.vertical, 5)
            .background(RoundedRectangle(cornerRadius: 6).fill(selected ? Color.accentColor : Color.clear).padding(1))
            .foregroundColor(selected ? .white : .primary)
            .opacity(enabled ? 1 : 0.4)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(!enabled)
        .help(help)
        .accessibilityIdentifier(id)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    private func chip(_ option: AIServiceOption) -> some View {
        let usable = available(option)
        let selected = selection == option.wireId
        return Button {
            selection = option.wireId
        } label: {
            HStack(spacing: 4) {
                Circle().fill(usable ? Color.green : Color.secondary.opacity(0.4)).frame(width: 5, height: 5)
                Text(option.displayName).font(.system(size: 10, weight: selected ? .semibold : .regular))
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
            .frame(maxWidth: .infinity)
            .background(RoundedRectangle(cornerRadius: 8)
                .fill(selected ? Color.accentColor.opacity(0.85) : Color(nsColor: .quaternarySystemFill)))
            .foregroundColor(selected ? .white : .primary)
            .opacity(usable ? 1 : 0.5)
        }
        .buttonStyle(.plain)
        .help(usable ? option.displayName : unavailableReason(option))
        .accessibilityIdentifier("ai-service-\(function.rawValue)-\(option.wireId)")
    }

    /// The model behind the current choice: a picker where there is a
    /// choice to make, otherwise a plain statement of what will run.
    @ViewBuilder private var modelLine: some View {
        if let chosen {
            switch AILocalEngine.engine(for: function, wireId: chosen.wireId) {
            case .comfyUI?:
                VStack(alignment: .leading, spacing: 4) {
                    AIComfyWorkflowPicker(title: "New pictures", kind: .generate, choices: comfy.generateChoices,
                                          key: \.generateWorkflow, comfy: comfy)
                    AIComfyWorkflowPicker(title: "Edits", kind: .edit, choices: comfy.editChoices,
                                          key: \.editWorkflow, comfy: comfy)
                }
            case .storyboard?:
                HStack(spacing: 8) {
                    Text("Model").font(.system(size: 10)).foregroundColor(.secondary)
                    Text(LocalImageEngine.model.displayName).font(.system(size: 10))
                    Picker("Look", selection: $visualStyle) {
                        ForEach(VisualStyle.allCases, id: \.rawValue) { Text($0.displayName + " look").tag($0.rawValue) }
                    }
                    .labelsHidden().controlSize(.small).frame(maxWidth: 130)
                    .accessibilityIdentifier("ai-look-\(function.rawValue)")
                    Spacer()
                }
            case .localText?:
                VStack(alignment: .leading, spacing: 3) {
                    HStack(spacing: 8) {
                        Text("Model").font(.system(size: 10)).foregroundColor(.secondary)
                        Picker("Model", selection: Binding(
                            get: { model.selectedLocalModelId },
                            set: { picked in
                                UserDefaults.standard.set(picked, forKey: LocalModelCatalog.preferenceKey)
                                Task { await model.refresh() }
                            })) {
                            ForEach(LocalModelCatalog.options) { option in
                                Text(option.displayName + (model.downloadedLocalModels.contains(option.id)
                                     ? "" : " · \(ByteCountFormatter.string(fromByteCount: option.approxBytes, countStyle: .file)) download"))
                                    .tag(option.id)
                            }
                        }
                        .labelsHidden().controlSize(.small).frame(maxWidth: 260, alignment: .leading)
                        .accessibilityIdentifier("ai-local-model-\(function.rawValue)")
                        Spacer()
                    }
                    Text(function == .chat
                         ? "A local model can talk but cannot carry out project actions. The same local model serves Text Generation."
                         : "The same local model serves the assistant when it is set to this Mac.")
                        .font(.system(size: 9))
                        .foregroundColor(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            case .localVoice?:
                let ready = LocalVoiceCatalog.options.filter { model.voiceStates[$0.id] == .ready }
                modelText(ready.isEmpty ? "No voice model downloaded yet: see Dialogue voices under On this Mac"
                          : ready.map(\.displayName).joined(separator: " + "))
            case .voiceChanger?:
                EmptyView()
            case .systemVoice?:
                modelText("The voice chosen in macOS System Settings")
            case nil:
                if AIModelCatalog.hasChoice(for: function, wireId: chosen.wireId) {
                    PrefModelPicker(function: function, wireId: chosen.wireId)
                        .id(function.rawValue + chosen.wireId)
                } else {
                    modelText(cloud.count == 1 ? chosen.displayName : "\(chosen.displayName)'s standard model")
                }
            }
        }
    }

    private func modelText(_ text: String) -> some View {
        HStack(spacing: 8) {
            Text("Model").font(.system(size: 10)).foregroundColor(.secondary)
            Text(text).font(.system(size: 10))
            Spacer()
        }
    }

    private func unavailableReason(_ option: AIServiceOption) -> String {
        switch AILocalEngine.engine(for: function, wireId: option.wireId) {
        case .comfyUI?: return "your ComfyUI and workflows folders are not chosen yet"
        case .storyboard?: return "the built-in picture model is not downloaded yet"
        case .localText?: return "the built-in text model is not downloaded yet"
        case .localVoice?: return "no voice model is downloaded yet"
        case .voiceChanger?: return "the voice changer is not set up yet"
        case .systemVoice?: return "the system voice is not available"
        case nil: return "it is not enabled on the server right now"
        }
    }
}

/// Which of the user's ComfyUI workflows a kind of picture request uses.
private struct AIComfyWorkflowPicker: View {
    let title: String
    let kind: ComfyWorkflowKind
    let choices: [ComfyWorkflowEntry]
    let key: WritableKeyPath<ComfySettings, String>
    @ObservedObject var comfy: ComfySetupModel

    var body: some View {
        HStack(spacing: 8) {
            Text(title).font(.system(size: 10)).foregroundColor(.secondary).frame(width: 72, alignment: .leading)
            if choices.isEmpty {
                Text(kind == .generate ? "No text-to-picture workflow in your folder" : "No editing workflow in your folder")
                    .font(.system(size: 10))
                    .foregroundColor(.secondary)
            } else {
                Picker(title, selection: Binding(
                    get: { comfy.chosen(kind) },
                    set: { comfy.settings[keyPath: key] = $0; comfy.save() })) {
                    ForEach(choices) { Text("\($0.title) · \($0.workflow.modelName)").tag($0.fileName) }
                }
                .labelsHidden().controlSize(.small).frame(maxWidth: 320, alignment: .leading)
                .accessibilityIdentifier("ai-comfy-workflow-\(kind.rawValue)")
            }
            Spacer()
        }
    }
}

/// A small state label: Ready, Not downloaded, Downloading, Not available.
struct AIStatePill: View {
    enum Tone { case good, idle, busy, warning }
    let text: String
    let tone: Tone

    private var color: Color {
        switch tone {
        case .good: return .green
        case .idle: return .secondary
        case .busy: return .accentColor
        case .warning: return .orange
        }
    }

    var body: some View {
        HStack(spacing: 4) {
            Circle().fill(color).frame(width: 5, height: 5)
            Text(text).font(.system(size: 10, weight: .medium))
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 3)
        .background(Capsule().fill(color.opacity(0.14)))
        .fixedSize()
    }
}

// MARK: - Online model picker (DC-0059)

/// The model choice for one (task, online service) pairing. @AppStorage
/// can't take a dynamic key, so the row syncs a local copy against
/// UserDefaults; "" = the server's default (the request omits the field).
/// Custom entries are model ids forwarded as typed.
struct PrefModelPicker: View {
    let function: AIFunction
    let wireId: String

    @State private var value: String = ""
    @State private var customMode = false

    private static let customTag = "__custom__"

    private var key: String { AIProviderSelection.modelKey(function: function, wireId: wireId) }
    private var options: [AIModelOption] { AIModelCatalog.options(for: function, wireId: wireId) }
    private var valueIsCustom: Bool { !value.isEmpty && !options.contains { $0.id == value } }

    var body: some View {
        HStack(spacing: 8) {
            Text("Model").font(.system(size: 10)).foregroundColor(.secondary)
            Picker("", selection: Binding(
                get: { customMode || valueIsCustom ? Self.customTag : value },
                set: { picked in
                    if picked == Self.customTag {
                        customMode = true
                    } else {
                        customMode = false
                        value = picked
                        UserDefaults.standard.set(picked, forKey: key)
                    }
                })) {
                ForEach(options) { Text($0.displayName).tag($0.id) }
                Text("Custom…").tag(Self.customTag)
            }
            .labelsHidden()
            .controlSize(.small)
            .frame(maxWidth: 260, alignment: .leading)
            .accessibilityIdentifier("ai-model-\(function.rawValue)-\(wireId)")

            if customMode || valueIsCustom {
                TextField("model id", text: Binding(
                    get: { value },
                    set: { typed in
                        value = typed
                        UserDefaults.standard.set(typed, forKey: key)
                    }))
                    .textFieldStyle(.roundedBorder)
                    .font(.system(size: 10, design: .monospaced))
                    .frame(maxWidth: 220)
            }
            Spacer()
        }
        .onAppear { value = UserDefaults.standard.string(forKey: key) ?? "" }
    }
}
