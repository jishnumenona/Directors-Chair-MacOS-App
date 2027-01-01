// DirectorsChair-Desktop/Views/Preferences/ComfyUISettingsView.swift
//
// DC-0138: Settings › AI Services › ComfyUI. Points the app at a ComfyUI
// the user installed themselves and at their folder of workflows, shows
// what each workflow can do, and lets them pick one for new pictures and
// one for edits. Nothing is installed or downloaded from here.

import AppKit
import DirectorsChairServices
import SwiftUI

@MainActor
final class ComfySetupModel: ObservableObject {
    @Published var settings = ComfySettings()
    @Published private(set) var entries: [ComfyWorkflowEntry] = []
    /// nil = not checked yet.
    @Published private(set) var running: Bool?
    @Published private(set) var startedHere = false
    @Published private(set) var busy = false
    @Published private(set) var message: String?

    /// True once a usable workflow exists — what the ComfyUI chip is gated on.
    var isConfigured: Bool { entries.contains(where: \.isUsable) }

    /// Every workflow that can make a new picture from text, FLUX 2 and FLUX 3 first.
    var generateChoices: [ComfyWorkflowEntry] { ComfyLibrary.choices(.generate, from: entries) }
    var editChoices: [ComfyWorkflowEntry] { ComfyLibrary.choices(.edit, from: entries) }
    var unused: [ComfyWorkflowEntry] { entries.filter { !$0.isUsable } }

    func chosen(_ kind: ComfyWorkflowKind) -> String {
        ComfyLibrary.chosen(kind, in: settings, from: entries)?.fileName ?? ""
    }

    func save() {
        settings.save()
    }

    func refresh() async {
        let current = settings
        entries = await Task.detached { ComfyLibrary.workflows(in: current) }.value
        if let base = current.baseURL {
            running = await ComfyClient(base: base).isRunning()
        } else {
            running = false
        }
        startedHere = await ComfyServer.shared.startedHere
    }

    /// Takes any folder the user points at and finds the installation and
    /// the workflows beside it.
    func choose(_ folder: URL) async {
        let found = ComfySettings.locate(from: folder)
        if let install = found.install { settings.installFolder = install.path }
        if let workflows = found.workflows { settings.workflowsFolder = workflows.path }
        if found.install == nil, found.workflows == nil {
            message = "No ComfyUI and no workflow files were found in \(folder.lastPathComponent). Choose the ComfyUI folder, or a folder of workflows saved with Export (API)."
        } else if found.workflows == nil {
            message = "ComfyUI was found. Now choose the folder that holds your workflows saved with Export (API)."
        } else {
            message = nil
        }
        save()
        await refresh()
    }

    func start() async {
        busy = true
        message = "Starting ComfyUI…"
        var forced = settings
        forced.startWhenNeeded = true
        do {
            try await ComfyServer.shared.ensureRunning(forced)
            message = nil
        } catch {
            message = error.localizedDescription
        }
        busy = false
        await refresh()
    }

    func stop() async {
        await ComfyServer.shared.stop()
        try? await Task.sleep(nanoseconds: 800_000_000)
        await refresh()
    }
}

struct ComfyUISettingsView: View {
    @ObservedObject var model: ComfySetupModel

    private func text(_ key: WritableKeyPath<ComfySettings, String>) -> Binding<String> {
        Binding(get: { model.settings[keyPath: key] },
                set: { model.settings[keyPath: key] = $0; model.save() })
    }

    private func flag(_ key: WritableKeyPath<ComfySettings, Bool>) -> Binding<Bool> {
        Binding(get: { model.settings[keyPath: key] },
                set: { model.settings[keyPath: key] = $0; model.save() })
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Use a ComfyUI you installed yourself, with the models you already have. Pictures are made on this Mac, free, and nothing is sent anywhere.")
                .font(.system(size: 10))
                .foregroundColor(.secondary)
                .fixedSize(horizontal: false, vertical: true)

            statusRow
            folderRow(title: "ComfyUI folder", path: model.settings.installFolder,
                      empty: "Not chosen — needed to start ComfyUI from here", id: "comfy-install-folder")
            folderRow(title: "Workflows folder", path: model.settings.workflowsFolder,
                      empty: "Not chosen — workflows saved with Export (API)", id: "comfy-workflows-folder")

            if model.isConfigured {
                Divider().opacity(0.5)
                workflowPicker(title: "New pictures", kind: .generate, choices: model.generateChoices,
                               key: \.generateWorkflow, none: "No text-to-picture workflow in the folder")
                workflowPicker(title: "Edits and reference pictures", kind: .edit, choices: model.editChoices,
                               key: \.editWorkflow, none: "No editing workflow in the folder")
                HStack(spacing: 8) {
                    label("New picture size")
                    Picker("New picture size", selection: Binding(
                        get: { model.settings.pictureSize },
                        set: { model.settings.pictureSize = $0; model.save() })) {
                        ForEach(ComfyPictureSize.allCases, id: \.self) { Text($0.displayName).tag($0) }
                    }
                    .pickerStyle(.segmented).labelsHidden().controlSize(.small).frame(maxWidth: 140)
                    .accessibilityIdentifier("comfy-picture-size")
                    Text(model.settings.pictureSize == .draft ? "about 0.6 megapixels, faster" : "about 1 megapixel")
                        .font(.system(size: 9)).foregroundColor(.secondary)
                    Spacer()
                }
                toggle("Send reference pictures (characters, places) through the editing workflow",
                       \.useReferencePictures, id: "comfy-use-references")
            }

            Divider().opacity(0.5)
            toggle("Start ComfyUI when a picture is asked for and it is not running", \.startWhenNeeded, id: "comfy-start-when-needed")
            toggle("Unload the models after each picture (frees memory; the next picture starts slower)",
                   \.unloadAfterEachPicture, id: "comfy-unload")
            field("Address", text(\.serverURL), placeholder: ComfySettings.defaultServerURL, id: "comfy-address")
            field("Start options", text(\.launchArguments), placeholder: "for example --reserve-vram 8", id: "comfy-launch-arguments")

            if !model.unused.isEmpty {
                DisclosureGroup("Workflows not used (\(model.unused.count))") {
                    VStack(alignment: .leading, spacing: 4) {
                        ForEach(model.unused) { entry in
                            VStack(alignment: .leading, spacing: 1) {
                                Text(entry.fileName).font(.system(size: 10, weight: .medium))
                                Text(entry.summary).font(.system(size: 9)).foregroundColor(.secondary)
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                        }
                    }
                    .padding(.top, 4)
                }
                .font(.system(size: 10))
                .accessibilityIdentifier("comfy-unused-workflows")
            }

            if let message = model.message {
                Label(message, systemImage: "info.circle")
                    .font(.system(size: 10))
                    .foregroundColor(.orange)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityIdentifier("comfy-message")
            }
        }
        .task { await model.refresh() }
    }

    private var statusRow: some View {
        HStack(spacing: 6) {
            Circle()
                .fill(model.running == true ? Color.green : Color.secondary.opacity(0.4))
                .frame(width: 6, height: 6)
            Text(statusText)
                .font(.system(size: 11, weight: .medium))
                .accessibilityIdentifier("comfy-status")
            Spacer()
            if model.busy { ProgressView().controlSize(.small) }
            if model.running == true {
                if model.startedHere {
                    Button("Stop") { Task { await model.stop() } }.accessibilityIdentifier("comfy-stop")
                }
                Button("Open in Browser") {
                    if let url = model.settings.baseURL { NSWorkspace.shared.open(url) }
                }
            } else if !model.settings.installFolder.isEmpty {
                Button("Start") { Task { await model.start() } }
                    .disabled(model.busy)
                    .accessibilityIdentifier("comfy-start")
            }
            Button("Check") { Task { await model.refresh() } }.accessibilityIdentifier("comfy-check")
        }
        .controlSize(.small)
    }

    private var statusText: String {
        switch model.running {
        case true?: return "Running at \(model.settings.serverURL)"
        case false?: return "Not running"
        case nil: return "Checking…"
        }
    }

    private func label(_ text: String) -> some View {
        Text(text).font(.system(size: 10)).foregroundColor(.secondary).frame(width: 150, alignment: .leading)
    }

    private func folderRow(title: String, path: String, empty: String, id: String) -> some View {
        HStack(spacing: 8) {
            label(title)
            Text(path.isEmpty ? empty : (path as NSString).abbreviatingWithTildeInPath)
                .font(.system(size: 10))
                .foregroundColor(path.isEmpty ? .secondary : .primary)
                .lineLimit(1).truncationMode(.middle)
                .help(path)
            Spacer()
            Button("Choose…") {
                let panel = NSOpenPanel()
                panel.canChooseDirectories = true
                panel.canChooseFiles = false
                panel.allowsMultipleSelection = false
                panel.message = "Choose your ComfyUI folder, the folder above it, or your workflows folder."
                if panel.runModal() == .OK, let folder = panel.url {
                    Task { await model.choose(folder) }
                }
            }
            .controlSize(.small)
            .accessibilityIdentifier(id)
        }
    }

    private func workflowPicker(title: String, kind: ComfyWorkflowKind, choices: [ComfyWorkflowEntry],
                                key: WritableKeyPath<ComfySettings, String>, none: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack(spacing: 8) {
                label(title)
                if choices.isEmpty {
                    Text(none).font(.system(size: 10)).foregroundColor(.secondary)
                } else {
                    Picker(title, selection: Binding(
                        get: { model.chosen(kind) },
                        set: { model.settings[keyPath: key] = $0; model.save() })) {
                        ForEach(choices) { Text($0.title).tag($0.fileName) }
                    }
                    .labelsHidden().controlSize(.small).frame(maxWidth: 260)
                    .accessibilityIdentifier("comfy-workflow-\(kind.rawValue)")
                }
                Spacer()
            }
            if let entry = choices.first(where: { $0.fileName == model.chosen(kind) }) {
                Text(entry.summary).font(.system(size: 9)).foregroundColor(.secondary).padding(.leading, 158)
            }
        }
    }

    private func toggle(_ title: String, _ key: WritableKeyPath<ComfySettings, Bool>, id: String) -> some View {
        Toggle(isOn: flag(key)) {
            Text(title).font(.system(size: 11)).fixedSize(horizontal: false, vertical: true)
        }
        .toggleStyle(.checkbox)
        .accessibilityIdentifier(id)
    }

    private func field(_ title: String, _ value: Binding<String>, placeholder: String, id: String) -> some View {
        HStack(spacing: 8) {
            label(title)
            TextField(placeholder, text: value)
                .textFieldStyle(.roundedBorder)
                .font(.system(size: 11))
                .frame(maxWidth: 260)
                .accessibilityIdentifier(id)
            Spacer()
        }
    }
}
