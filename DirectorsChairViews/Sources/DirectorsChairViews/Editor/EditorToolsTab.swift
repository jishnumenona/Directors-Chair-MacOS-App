// DirectorsChairViews/Editor/EditorToolsTab.swift
//
// DC-0137 Editor › Tools: every tool Claude can use to edit, in three
// sections. Built-in ships with the app. Downloadable packs are data — looks
// and presets, nothing that runs. Third-party packs carry shader effects and
// transitions. Each tool shows what it does and every attribute it exposes,
// because that list is exactly what the agent sees.

import AppKit
import DirectorsChairCore
import DirectorsChairServices
import SwiftUI

struct EditorToolsTab: View {
    @ObservedObject var workspace: EditorWorkspace
    @ObservedObject var plugins: EditPluginStore

    @State private var section: EditToolOrigin = .builtIn
    @State private var category = "All"
    @State private var search = ""
    @State private var selectedId: String?
    @State private var message: String?
    @State private var showFormat = false

    init(workspace: EditorWorkspace) {
        self.workspace = workspace
        self.plugins = workspace.plugins
    }

    static let categoryOrder = ["Cut", "Trim", "Assemble", "Time", "Framing", "Camera moves", "Keyframes", "Compositing", "Effects",
                                "Colour", "Looks", "Presets", "Blur", "Stylize", "Keying", "Transitions", "Titles", "Sound", "Project sound",
                                "Timeline", "Inspect", "Look", "Sources", "Deliver", "Session", "Project", "Stage", "Manual"]

    private var builtIn: [EditToolSpec] { workspace.host.specs() + EditCatalog.effects + EditCatalog.transitions }

    private func specs(for origin: EditToolOrigin) -> [EditToolSpec] {
        origin == .builtIn ? builtIn : plugins.plugins.filter { $0.origin == origin }.flatMap(\.specs)
    }

    private var categories: [(String, Int)] {
        let counts = Dictionary(grouping: specs(for: section), by: \.category).mapValues(\.count)
        return counts.sorted {
            (EditorToolsTab.categoryOrder.firstIndex(of: $0.key) ?? 99, $0.key) < (EditorToolsTab.categoryOrder.firstIndex(of: $1.key) ?? 99, $1.key)
        }.map { ($0.key, $0.value) }
    }

    private var visible: [EditToolSpec] {
        let words = search.lowercased().split(separator: " ").map(String.init)
        return specs(for: section).filter { spec in
            if category != "All", spec.category != category { return false }
            guard !words.isEmpty else { return true }
            let haystack = "\(spec.title) \(spec.summary) \(spec.id) \(spec.category) \(spec.params.map(\.name).joined(separator: " "))".lowercased()
            return words.allSatisfy { haystack.contains($0) }
        }
    }

    private var grouped: [(String, [EditToolSpec])] {
        Dictionary(grouping: visible, by: \.category).sorted {
            (EditorToolsTab.categoryOrder.firstIndex(of: $0.key) ?? 99, $0.key) < (EditorToolsTab.categoryOrder.firstIndex(of: $1.key) ?? 99, $1.key)
        }.map { ($0.key, $0.value) }
    }

    var body: some View {
        VStack(spacing: 0) {
            header
            Divider()
            HSplitView {
                rail.frame(minWidth: 160, idealWidth: 180, maxWidth: 230)
                content.frame(minWidth: 380)
                detail.frame(minWidth: 280, idealWidth: 340, maxWidth: 460)
            }
        }
        .onChange(of: section) { _, _ in category = "All"; selectedId = nil }
    }

    // MARK: Header

    private var header: some View {
        HStack(spacing: 12) {
            Picker("Section", selection: $section) {
                Text("Built-in  \(builtIn.count)").tag(EditToolOrigin.builtIn)
                Text("Downloadable  \(specs(for: .downloadable).count)").tag(EditToolOrigin.downloadable)
                Text("Third-party  \(specs(for: .thirdParty).count)").tag(EditToolOrigin.thirdParty)
            }
            .pickerStyle(.segmented).labelsHidden().fixedSize()
            HStack(spacing: 5) {
                Image(systemName: "magnifyingglass").foregroundColor(.secondary)
                TextField("Search tools and attributes", text: $search).textFieldStyle(.plain)
            }
            .padding(.horizontal, 8).padding(.vertical, 5)
            .background(RoundedRectangle(cornerRadius: 7).fill(Color(NSColor.textBackgroundColor)))
            .frame(maxWidth: 300)
            Spacer()
            if let message { Text(message).font(.caption).foregroundColor(.secondary).lineLimit(2) }
        }
        .padding(.horizontal, 12).padding(.vertical, 8)
    }

    // MARK: Rail

    private var rail: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 2) {
                railRow("All", count: specs(for: section).count)
                ForEach(categories, id: \.0) { name, count in railRow(name, count: count) }
            }
            .padding(8)
        }
        .background(Color(NSColor.controlBackgroundColor).opacity(0.6))
    }

    private func railRow(_ name: String, count: Int) -> some View {
        Button { category = name } label: {
            HStack {
                Text(name).lineLimit(1)
                Spacer()
                Text("\(count)").font(.caption).monospacedDigit().foregroundColor(.secondary)
            }
            .font(.callout)
            .padding(.horizontal, 8).padding(.vertical, 5)
            .background(RoundedRectangle(cornerRadius: 6).fill(category == name ? Color.accentColor.opacity(0.14) : Color.clear))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    // MARK: Content

    @ViewBuilder private var content: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                if section != .builtIn { packs }
                if visible.isEmpty, section == .builtIn {
                    EditorEmptyState(icon: "magnifyingglass", title: "No tool matches", message: "Try another word.") { EmptyView() }
                }
                ForEach(grouped, id: \.0) { name, items in
                    VStack(alignment: .leading, spacing: 8) {
                        Text(name).font(.subheadline.weight(.semibold))
                        LazyVGrid(columns: [GridItem(.adaptive(minimum: 190, maximum: 280), spacing: 8)], alignment: .leading, spacing: 8) {
                            ForEach(items) { spec in
                                EditorToolCard(spec: spec, selected: selectedId == spec.id)
                                    .onTapGesture { selectedId = spec.id }
                            }
                        }
                    }
                }
            }
            .padding(12)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    // MARK: Packs (downloadable and third-party)

    private var packs: some View {
        let installed = plugins.plugins.filter { $0.origin == section }
        return VStack(alignment: .leading, spacing: 10) {
            Text(section == .downloadable
                 ? "Downloadable packs are data: colour looks (.cube LUTs) and presets built from the built-in effects. Nothing in them runs, so they are safe to install from anywhere."
                 : "Third-party packs add effects and transitions written as shaders. A shader computes the colour of a pixel on the graphics card and can do nothing else — it cannot read files or use the network. The app compiles and checks each one when it is installed.")
                .font(.callout).foregroundColor(.secondary)
            HStack(spacing: 8) {
                Button { choosePack() } label: { Label("Install a pack…", systemImage: "plus") }
                    .buttonStyle(.borderedProminent)
                Button(section == .downloadable ? "Add Starter Looks" : "Add Starter Shaders") { addStarter() }
                    .help("A small example pack that shows the format")
                Button("Open packs folder") {
                    try? FileManager.default.createDirectory(at: plugins.folder, withIntermediateDirectories: true)
                    NSWorkspace.shared.open(plugins.folder)
                }
                Button(showFormat ? "Hide the format" : "How to make a pack") { showFormat.toggle() }
            }
            if showFormat { formatHelp }
            ForEach(plugins.problems, id: \.self) { problem in
                Label(problem, systemImage: "exclamationmark.triangle.fill").font(.caption).foregroundColor(.orange)
            }
            if installed.isEmpty {
                Text("No \(section == .downloadable ? "downloadable" : "third-party") packs are installed.")
                    .font(.callout).foregroundColor(.secondary).padding(.top, 4)
            }
            ForEach(installed) { plugin in
                HStack(alignment: .top, spacing: 10) {
                    Image(systemName: section == .downloadable ? "shippingbox" : "puzzlepiece.extension")
                        .font(.title3).foregroundColor(.accentColor).frame(width: 26)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("\(plugin.manifest.name)  ").font(.callout.weight(.semibold))
                            + Text("\(plugin.manifest.version)\(plugin.manifest.author.map { " · \($0)" } ?? "")").font(.caption).foregroundColor(.secondary)
                        if let summary = plugin.manifest.summary { Text(summary).font(.caption).foregroundColor(.secondary) }
                        Text("\(plugin.specs.count) tool\(plugin.specs.count == 1 ? "" : "s")").font(.caption2).foregroundColor(.secondary)
                    }
                    Spacer()
                    Button("Remove") {
                        plugins.remove(plugin.id, from: workspace.engine.resources)
                        workspace.engine.refresh()
                        message = "Removed \(plugin.manifest.name)."
                    }
                }
                .padding(10)
                .background(RoundedRectangle(cornerRadius: 8).fill(Color.secondary.opacity(0.07)))
            }
        }
    }

    private var formatHelp: some View {
        Text("""
        A pack is a folder named Something.dcplugin containing manifest.json and the files it names.

        {
          "id": "my_pack", "name": "My Pack", "version": "1.0",
          "luts":    [{"id": "noir", "title": "Noir", "file": "luts/noir.cube"}],
          "presets": [{"id": "soft", "title": "Soft", "effects": [{"type": "stylize.glow", "params": {"intensity": 0.6}}]}],
          "effects": [{"id": "lines", "title": "Lines", "shader": "shaders/lines.metal", "function": "lines",
                       "params": [{"name": "strength", "default": 0.3, "min": 0, "max": 1}]}],
          "transitions": [{"id": "blocks", "title": "Blocks", "shader": "shaders/blocks.metal", "function": "blocks"}]
        }

        Effect shader:      [[stitchable]] float4 lines(coreimage::sample_t s, float2 size, float time, float strength, coreimage::destination dest)
        Transition shader:  [[stitchable]] float4 blocks(coreimage::sample_t from, coreimage::sample_t to, float2 size, float progress, coreimage::destination dest)

        Parameters arrive as floats in manifest order. Every item becomes a tool Claude can use, with its parameters and ranges.
        """)
        .font(.system(size: 11, design: .monospaced))
        .textSelection(.enabled)
        .padding(10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 8).fill(Color(NSColor.textBackgroundColor)))
    }

    private func install(_ url: URL) {
        do {
            let plugin = try plugins.install(from: url, into: workspace.engine.resources)
            section = plugin.origin
            message = "Installed \(plugin.manifest.name): \(plugin.specs.count) tools."
        } catch {
            message = error.localizedDescription
        }
    }

    private func choosePack() {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = true
        panel.treatsFilePackagesAsDirectories = false
        panel.allowsMultipleSelection = false
        panel.message = "Choose a folder whose name ends in .dcplugin"
        if panel.runModal() == .OK, let url = panel.url { install(url) }
    }

    private func addStarter() {
        let temporary = FileManager.default.temporaryDirectory.appendingPathComponent("dc-starter-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: temporary) }
        do {
            try FileManager.default.createDirectory(at: temporary, withIntermediateDirectories: true)
            let pack = section == .downloadable ? try EditPluginSamples.writeStarterLooks(in: temporary)
                                                : try EditPluginSamples.writeStarterShaders(in: temporary)
            install(pack)
        } catch {
            message = error.localizedDescription
        }
    }

    // MARK: Detail

    private var detail: some View {
        Group {
            if let spec = (specs(for: section)).first(where: { $0.id == selectedId }) {
                EditorToolDetail(spec: spec)
            } else {
                EditorEmptyState(icon: "wrench.and.screwdriver", title: "Select a tool",
                                 message: "See what it does and every attribute Claude can set on it.") { EmptyView() }
            }
        }
        .background(Color(NSColor.controlBackgroundColor).opacity(0.6))
    }
}

struct EditorToolCard: View {
    let spec: EditToolSpec
    let selected: Bool

    static func kindTitle(_ kind: EditToolKind) -> String {
        switch kind {
        case .operation: return "Tool"
        case .effect: return "Effect"
        case .transition: return "Transition"
        case .preset: return "Preset"
        }
    }

    static func kindColor(_ kind: EditToolKind) -> Color {
        switch kind {
        case .operation: return .blue
        case .effect: return .purple
        case .transition: return .orange
        case .preset: return .teal
        }
    }

    var body: some View {
        HStack(alignment: .top, spacing: 9) {
            Image(systemName: spec.symbol)
                .font(.system(size: 15))
                .foregroundColor(EditorToolCard.kindColor(spec.kind))
                .frame(width: 24, height: 24)
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 5) {
                    Text(spec.title).font(.callout.weight(.semibold)).lineLimit(1)
                    if spec.readOnly { Image(systemName: "eye").font(.system(size: 9)).foregroundColor(.secondary).help("Reads only; changes nothing") }
                }
                Text(spec.summary).font(.caption).foregroundColor(.secondary).lineLimit(2).multilineTextAlignment(.leading)
            }
            Spacer(minLength: 0)
        }
        .padding(9)
        .frame(maxWidth: .infinity, minHeight: 62, alignment: .topLeading)
        .background(RoundedRectangle(cornerRadius: 9).fill(selected ? Color.accentColor.opacity(0.14) : Color.secondary.opacity(0.06)))
        .overlay(RoundedRectangle(cornerRadius: 9).strokeBorder(selected ? Color.accentColor : Color.clear, lineWidth: 1.5))
        .contentShape(Rectangle())
    }
}

struct EditorToolDetail: View {
    let spec: EditToolSpec

    private var callLine: String {
        switch spec.kind {
        case .operation: return spec.id
        case .effect, .preset: return "effect_add   type: \(spec.id)"
        case .transition: return "transition_add   type: \(spec.id)"
        }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                HStack(spacing: 10) {
                    Image(systemName: spec.symbol).font(.title2).foregroundColor(EditorToolCard.kindColor(spec.kind))
                    VStack(alignment: .leading, spacing: 2) {
                        Text(spec.title).font(.title3.weight(.semibold))
                        HStack(spacing: 5) {
                            EditorChip(text: EditorToolCard.kindTitle(spec.kind), color: EditorToolCard.kindColor(spec.kind), filled: true)
                            EditorChip(text: spec.category)
                            if spec.readOnly { EditorChip(text: "Reads only") }
                            if spec.origin != .builtIn { EditorChip(text: spec.pack, color: .accentColor) }
                        }
                    }
                }
                Text(spec.summary).font(.callout).textSelection(.enabled).fixedSize(horizontal: false, vertical: true)
                VStack(alignment: .leading, spacing: 3) {
                    Text("HOW CLAUDE CALLS IT").font(.caption2.weight(.semibold)).foregroundColor(.secondary)
                    Text(callLine).font(.system(size: 11, design: .monospaced)).textSelection(.enabled)
                        .padding(6).frame(maxWidth: .infinity, alignment: .leading)
                        .background(RoundedRectangle(cornerRadius: 6).fill(Color(NSColor.textBackgroundColor)))
                }
                VStack(alignment: .leading, spacing: 6) {
                    Text(spec.params.isEmpty ? "NO ATTRIBUTES" : "ATTRIBUTES  \(spec.params.count)")
                        .font(.caption2.weight(.semibold)).foregroundColor(.secondary)
                    ForEach(spec.params, id: \.name) { param in
                        VStack(alignment: .leading, spacing: 2) {
                            HStack(spacing: 5) {
                                Text(param.name).font(.system(size: 12, weight: .semibold, design: .monospaced))
                                if param.required { EditorChip(text: "required", color: .red) }
                                EditorChip(text: typeText(param))
                                if let range = rangeText(param) { EditorChip(text: range, color: .blue) }
                                if let value = param.defaultValue { EditorChip(text: "default \(value.jsonString())", color: .green) }
                            }
                            Text(param.summary + (param.unit.isEmpty ? "" : " (\(param.unit))"))
                                .font(.caption).foregroundColor(.secondary).fixedSize(horizontal: false, vertical: true)
                            if !param.options.isEmpty {
                                Text(param.options.joined(separator: " · ")).font(.system(size: 10, design: .monospaced))
                                    .foregroundColor(.secondary).fixedSize(horizontal: false, vertical: true)
                            }
                        }
                        .padding(7)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(RoundedRectangle(cornerRadius: 6).fill(Color.secondary.opacity(0.07)))
                    }
                }
            }
            .padding(14)
        }
    }

    private func typeText(_ param: EditParamSpec) -> String {
        switch param.type {
        case .number: return "number"
        case .integer: return "whole number"
        case .seconds: return "seconds"
        case .string: return "text"
        case .boolean: return "yes / no"
        case .choice: return "choice"
        case .color: return "colour"
        case .list: return "list"
        case .object: return "group"
        }
    }

    private func rangeText(_ param: EditParamSpec) -> String? {
        func show(_ value: Double) -> String { String(format: "%g", value) }
        switch (param.min, param.max) {
        case (let low?, let high?): return "\(show(low)) to \(show(high))"
        case (let low?, nil): return "from \(show(low))"
        case (nil, let high?): return "up to \(show(high))"
        default: return nil
        }
    }
}

// MARK: - Settings › Connect to Claude

/// The Settings section that connects Directors Chair to the Claude Code on this Mac.
public struct ClaudeConnectionSettingsView: View {
    @ObservedObject var connection: ClaudeConnectionModel
    @State private var copied = ""
    @State private var agentControl: Bool

    public init(connection: ClaudeConnectionModel? = nil) {
        let model = connection ?? ClaudeConnectionModel.shared
        self.connection = model
        self._agentControl = State(initialValue: model.agentControlEnabled)
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            VStack(alignment: .leading, spacing: 4) {
                Text("Connect to Claude").font(.title2.weight(.semibold))
                Text("The Editor is operated by Claude Code, the Claude app you run on this Mac. Directors Chair starts it for you and gives it the Editor's tools; it uses the Claude sign-in you already have. Directors Chair never sees your Claude password or key.")
                    .font(.callout).foregroundColor(.secondary).fixedSize(horizontal: false, vertical: true)
            }
            statusCard
            GroupBox("Claude Code on this Mac") {
                VStack(alignment: .leading, spacing: 8) {
                    HStack {
                        TextField("Found automatically. Set a path only if it is somewhere unusual.", text: $connection.customPath)
                            .textFieldStyle(.roundedBorder)
                        Button("Check again") { Task { await connection.refresh() } }
                            .disabled(connection.status == .checking)
                    }
                    if let install = connection.status.install {
                        Text(install.executable.path).font(.system(size: 11, design: .monospaced)).foregroundColor(.secondary).textSelection(.enabled)
                    }
                }
                .padding(6)
            }
            GroupBox("Let agents control the Editor") {
                VStack(alignment: .leading, spacing: 8) {
                    Toggle("Allow Claude to edit the timeline", isOn: $agentControl)
                        .onChange(of: agentControl) { _, new in connection.agentControlEnabled = new }
                    Text("When this is on and a project is open, the Editor listens on this Mac only (127.0.0.1), and only for requests carrying its private token. Turn it off and no agent can change an edit.")
                        .font(.caption).foregroundColor(.secondary).fixedSize(horizontal: false, vertical: true)
                    Divider()
                    Text("Use your own Claude Code session").font(.callout.weight(.medium))
                    Text("To drive the Editor from Claude Code in Terminal instead of from inside Directors Chair, run this once. Edits made that way show in the Editor's Live tab as they happen.")
                        .font(.caption).foregroundColor(.secondary).fixedSize(horizontal: false, vertical: true)
                    HStack(alignment: .top) {
                        Text(connection.configuration.terminalCommand.replacingOccurrences(of: connection.configuration.token, with: "••••••••"))
                            .font(.system(size: 11, design: .monospaced)).textSelection(.disabled)
                            .padding(6).frame(maxWidth: .infinity, alignment: .leading)
                            .background(RoundedRectangle(cornerRadius: 6).fill(Color(NSColor.textBackgroundColor)))
                        Button(copied == "command" ? "Copied" : "Copy") {
                            NSPasteboard.general.clearContents()
                            NSPasteboard.general.setString(connection.configuration.terminalCommand, forType: .string)
                            copied = "command"
                        }
                    }
                    Text(connection.serverPort == 0 ? "The address is confirmed when a project is open." : "Listening at \(connection.configuration.url)")
                        .font(.caption2).foregroundColor(.secondary)
                }
                .padding(6)
            }
            Spacer()
        }
        .padding(24)
        .frame(maxWidth: 640, alignment: .leading)
        .task { if connection.status == .unknown { await connection.refresh() } }
    }

    @ViewBuilder private var statusCard: some View {
        HStack(alignment: .top, spacing: 12) {
            switch connection.status {
            case .unknown, .checking:
                ProgressView().controlSize(.small)
                Text("Looking for Claude Code…")
            case .notInstalled:
                Image(systemName: "xmark.octagon.fill").foregroundColor(.red).font(.title2)
                VStack(alignment: .leading, spacing: 6) {
                    Text("Claude Code is not installed on this Mac").font(.headline)
                    Text("Install it, sign in, then choose Check again.").font(.callout).foregroundColor(.secondary)
                    step(1, "Install Claude Code", "curl -fsSL https://claude.ai/install.sh | bash")
                    step(2, "Sign in", "claude auth login")
                    Link("Claude Code set-up guide", destination: URL(string: "https://code.claude.com/docs/en/setup")!).font(.callout)
                }
            case .notLoggedIn(let install):
                Image(systemName: "person.crop.circle.badge.exclamationmark").foregroundColor(.orange).font(.title2)
                VStack(alignment: .leading, spacing: 6) {
                    Text("Claude Code \(install.version) is installed but not signed in").font(.headline)
                    Text("Sign in once in Terminal, then choose Check again.").font(.callout).foregroundColor(.secondary)
                    step(1, "Sign in", "claude auth login")
                }
            case .ready(let install, let login):
                Image(systemName: "checkmark.seal.fill").foregroundColor(.green).font(.title2)
                VStack(alignment: .leading, spacing: 3) {
                    Text("Connected").font(.headline)
                    Text("Claude Code \(install.version), signed in with \(login.method == "claude.ai" ? "your Claude account" : (login.method.isEmpty ? "your account" : login.method)).")
                        .font(.callout).foregroundColor(.secondary)
                    if let expires = login.expires {
                        Text("Sign-in is good until \(expires.formatted(date: .abbreviated, time: .omitted)).").font(.caption).foregroundColor(.secondary)
                    }
                    Text("Open the Editor and tell Claude what to make.").font(.callout).padding(.top, 2)
                }
            }
            Spacer()
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 10).fill(Color.secondary.opacity(0.08)))
        .accessibilityIdentifier("claude.connection.status")
    }

    private func step(_ number: Int, _ title: String, _ command: String) -> some View {
        HStack(spacing: 8) {
            Text("\(number). \(title)").font(.callout).frame(width: 150, alignment: .leading)
            Text(command).font(.system(size: 11, design: .monospaced)).textSelection(.enabled)
                .padding(.horizontal, 6).padding(.vertical, 3)
                .background(RoundedRectangle(cornerRadius: 5).fill(Color(NSColor.textBackgroundColor)))
            Button(copied == command ? "Copied" : "Copy") {
                NSPasteboard.general.clearContents()
                NSPasteboard.general.setString(command, forType: .string)
                copied = command
            }
            .controlSize(.small)
        }
    }
}
