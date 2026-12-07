// DirectorsChairViews/Editor/EditorLiveTab.swift
//
// DC-0137 Editor › Live: where the person watches the edit being made.
// Left: the picture and the timeline, updating as each tool call lands.
// Right: the conversation with Claude — what it was told, what it is doing,
// each tool it calls with the result and any frame it looked at, the context
// it is working from — and the box for the next instruction.

import AVKit
import AppKit
import DirectorsChairCore
import DirectorsChairServices
import SwiftUI

struct EditorLiveTab: View {
    @ObservedObject var workspace: EditorWorkspace
    @ObservedObject var session: EditSession
    @ObservedObject var engine: EditEngine
    @ObservedObject var connection: ClaudeConnectionModel
    let onOpenClaudeSettings: () -> Void
    let onShowSource: (String) -> Void

    init(workspace: EditorWorkspace, onOpenClaudeSettings: @escaping () -> Void, onShowSource: @escaping (String) -> Void) {
        self.workspace = workspace
        self.session = workspace.session
        self.engine = workspace.engine
        self.connection = workspace.connection
        self.onOpenClaudeSettings = onOpenClaudeSettings
        self.onShowSource = onShowSource
    }

    var body: some View {
        HSplitView {
            VSplitView {
                viewer
                    .frame(minHeight: 200)
                EditorTimelineView(session: session, engine: engine)
                    .frame(minHeight: 130, idealHeight: 220)
            }
            .frame(minWidth: 420)
            EditorAgentPanel(workspace: workspace, onOpenClaudeSettings: onOpenClaudeSettings, onShowSource: onShowSource)
                .frame(minWidth: 320, idealWidth: 380, maxWidth: 520)
        }
    }

    // MARK: Viewer

    private var viewer: some View {
        VStack(spacing: 0) {
            ZStack {
                Color.black
                if session.document.duration > 0 {
                    EditorPlayerView(player: engine.player)
                        .aspectRatio(session.document.settings.aspect, contentMode: .fit)
                } else {
                    VStack(spacing: 8) {
                        Image(systemName: "film").font(.system(size: 36, weight: .light))
                        Text("The timeline is empty").font(.headline)
                        Text("Tell Claude what to make, or add clips from Sources.")
                            .font(.subheadline)
                    }
                    .foregroundColor(.white.opacity(0.6))
                }
                if workspace.isClaudeWorking {
                    VStack {
                        HStack {
                            Spacer()
                            HStack(spacing: 6) {
                                ProgressView().controlSize(.small)
                                Text("Claude is editing")
                            }
                            .font(.caption.weight(.medium))
                            .padding(.horizontal, 10).padding(.vertical, 5)
                            .background(.ultraThinMaterial, in: Capsule())
                            .padding(10)
                        }
                        Spacer()
                    }
                }
            }
            transport
        }
    }

    private var transport: some View {
        HStack(spacing: 12) {
            Button { engine.step(frames: -1) } label: { Image(systemName: "backward.frame.fill") }
                .help("Back one frame")
            Button { engine.togglePlay() } label: {
                Image(systemName: engine.isPlaying ? "pause.fill" : "play.fill").frame(width: 16)
            }
            .keyboardShortcut(.space, modifiers: [])
            .help(engine.isPlaying ? "Pause" : "Play")
            Button { engine.step(frames: 1) } label: { Image(systemName: "forward.frame.fill") }
                .help("Forward one frame")
            Text(EditFormat.timecode(EditClock.ticks(seconds: engine.currentTime), rate: session.document.settings.frameRate))
                .font(.system(.body, design: .monospaced))
            Text("/ " + EditFormat.timecode(session.document.duration, rate: session.document.settings.frameRate))
                .font(.system(.caption, design: .monospaced)).foregroundColor(.secondary)
            Spacer()
            if engine.isCompiling { ProgressView().controlSize(.small) }
            if let warning = engine.warnings.first {
                Label(warning, systemImage: "exclamationmark.triangle.fill")
                    .font(.caption).foregroundColor(.orange).lineLimit(1)
                    .help(engine.warnings.joined(separator: "\n"))
            }
            Text("\(session.document.settings.width)×\(session.document.settings.height) · \(String(format: "%g", (session.document.settings.frameRate.fps * 100).rounded() / 100)) fps")
                .font(.caption).foregroundColor(.secondary)
            Button { Task { await workspace.perform("undo") } } label: { Image(systemName: "arrow.uturn.backward") }
                .disabled(!session.canUndo)
                .help(session.undoLabel.map { "Undo \($0)" } ?? "Nothing to undo")
            Button { Task { await workspace.perform("redo") } } label: { Image(systemName: "arrow.uturn.forward") }
                .disabled(!session.canRedo)
                .help(session.redoLabel.map { "Redo \($0)" } ?? "Nothing to redo")
        }
        .buttonStyle(.borderless)
        .padding(.horizontal, 12).padding(.vertical, 7)
        .background(Color(NSColor.controlBackgroundColor))
    }
}

/// The preview picture: an AVPlayerView with no controls of its own.
struct EditorPlayerView: NSViewRepresentable {
    let player: AVPlayer

    func makeNSView(context: Context) -> AVPlayerView {
        let view = AVPlayerView()
        view.controlsStyle = .none
        view.player = player
        view.videoGravity = .resizeAspect
        return view
    }

    func updateNSView(_ view: AVPlayerView, context: Context) {
        if view.player !== player { view.player = player }
    }
}

// MARK: - Timeline

struct EditorTimelineView: View {
    @ObservedObject var session: EditSession
    @ObservedObject var engine: EditEngine
    @State private var flashed: Set<String> = []
    @State private var flashToken = 0

    private let labelWidth: CGFloat = 58
    private let rowHeight: CGFloat = 34
    private let rulerHeight: CGFloat = 20

    private var rows: [EditTrack] {
        session.document.videoTracks.reversed() + session.document.audioTracks
    }

    var body: some View {
        GeometryReader { geometry in
            let total = max(EditClock.seconds(session.document.duration) * 1.05, 6)
            let scale = max(1, (geometry.size.width - labelWidth - 8) / CGFloat(total))
            ScrollView(.vertical) {
                ZStack(alignment: .topLeading) {
                    VStack(alignment: .leading, spacing: 2) {
                        ruler(total: total, scale: scale)
                        ForEach(rows) { track in
                            trackRow(track, scale: scale, width: geometry.size.width)
                        }
                    }
                    markers(scale: scale)
                    // Playhead.
                    Rectangle()
                        .fill(Color.red)
                        .frame(width: 1.5, height: rulerHeight + CGFloat(rows.count) * (rowHeight + 2))
                        .offset(x: labelWidth + CGFloat(engine.currentTime) * scale)
                        .allowsHitTesting(false)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(Rectangle())
                .gesture(DragGesture(minimumDistance: 0).onChanged { value in
                    engine.pause()
                    engine.seek(to: Double((value.location.x - labelWidth) / scale))
                })
            }
        }
        .padding(.vertical, 4)
        .background(Color(NSColor.textBackgroundColor).opacity(0.5))
        .onChange(of: session.changes.last?.id) { _, _ in flashLastChange() }
        .accessibilityIdentifier("editor.timeline")
    }

    /// Briefly outlines the clips the last change touched, so the eye finds them.
    private func flashLastChange() {
        guard let change = session.changes.last else { return }
        let before = Dictionary(uniqueKeysWithValues: change.before.allClips.map { ($0.id, $0) })
        let changed = change.after.allClips.filter { before[$0.id] != $0 }.map(\.id)
        guard !changed.isEmpty else { return }
        flashed = Set(changed)
        flashToken += 1
        let token = flashToken
        Task {
            try? await Task.sleep(nanoseconds: 1_600_000_000)
            if token == flashToken { withAnimation(.easeOut(duration: 0.4)) { flashed = [] } }
        }
    }

    private func ruler(total: Double, scale: CGFloat) -> some View {
        let step: Double = total <= 12 ? 1 : (total <= 60 ? 5 : (total <= 300 ? 30 : 60))
        return ZStack(alignment: .topLeading) {
            Color.clear.frame(height: rulerHeight)
            ForEach(Array(stride(from: 0.0, through: total, by: step)), id: \.self) { second in
                VStack(alignment: .leading, spacing: 0) {
                    Text(second < 60 ? "\(Int(second))s" : String(format: "%d:%02d", Int(second) / 60, Int(second) % 60))
                        .font(.system(size: 9, design: .monospaced)).foregroundColor(.secondary)
                    Rectangle().fill(Color.secondary.opacity(0.4)).frame(width: 1, height: 5)
                }
                .offset(x: labelWidth + CGFloat(second) * scale)
            }
        }
    }

    private func trackRow(_ track: EditTrack, scale: CGFloat, width: CGFloat) -> some View {
        ZStack(alignment: .leading) {
            RoundedRectangle(cornerRadius: 4)
                .fill(Color.secondary.opacity(track.enabled ? 0.07 : 0.03))
                .frame(height: rowHeight)
                .padding(.leading, labelWidth)
            HStack(spacing: 3) {
                Text(track.name).font(.caption.weight(.medium)).lineLimit(1)
                if track.locked { Image(systemName: "lock.fill").font(.system(size: 8)) }
                if track.muted { Image(systemName: "speaker.slash.fill").font(.system(size: 8)) }
            }
            .foregroundColor(track.enabled ? .primary : .secondary)
            .frame(width: labelWidth - 6, alignment: .leading)
            .padding(.leading, 6)
            ForEach(track.clips) { clip in
                clipView(clip, track: track, scale: scale)
            }
            ForEach(track.transitions) { transition in
                if let window = session.document.window(of: transition, on: track) {
                    transitionView(transition, start: window.start, end: window.end, scale: scale)
                }
            }
        }
        .frame(height: rowHeight)
        .opacity(track.enabled ? 1 : 0.5)
    }

    private func color(for clip: EditClip, track: EditTrack) -> Color {
        if track.kind == .audio { return .green }
        switch clip.kind {
        case .title: return .purple
        case .solid: return .gray
        case .adjustment: return .yellow
        case .media: return session.document.source(clip.sourceId)?.kind == .image ? .teal : .blue
        }
    }

    private func clipView(_ clip: EditClip, track: EditTrack, scale: CGFloat) -> some View {
        let width = max(2, CGFloat(EditClock.seconds(clip.duration)) * scale - 1)
        let tint = color(for: clip, track: track)
        return ZStack(alignment: .leading) {
            RoundedRectangle(cornerRadius: 4).fill(tint.opacity(clip.enabled ? 0.55 : 0.2))
            RoundedRectangle(cornerRadius: 4)
                .strokeBorder(flashed.contains(clip.id) ? Color.accentColor : tint.opacity(0.9),
                              lineWidth: flashed.contains(clip.id) ? 2.5 : 1)
            if width > 34 {
                HStack(spacing: 4) {
                    Text(clip.name.isEmpty ? clip.kind.rawValue.capitalized : clip.name)
                        .font(.system(size: 10, weight: .medium)).lineLimit(1)
                    if !clip.effects.isEmpty { Image(systemName: "sparkles").font(.system(size: 8)) }
                    if clip.isAnimated { Image(systemName: "diamond.fill").font(.system(size: 6)) }
                    if clip.speed != 1 { Text(String(format: "%.2g×", clip.speed)).font(.system(size: 8, design: .monospaced)) }
                }
                .foregroundColor(.white)
                .padding(.horizontal, 5)
            }
        }
        .frame(width: width, height: rowHeight - 4)
        .offset(x: labelWidth + CGFloat(EditClock.seconds(clip.start)) * scale)
        .help(clipHelp(clip))
    }

    private func clipHelp(_ clip: EditClip) -> String {
        var lines = ["\(clip.name) — \(EditorFormat.duration(clip.duration))", "id \(clip.id)"]
        if let source = session.document.source(clip.sourceId) { lines.append("from \(source.name)") }
        if !clip.effects.isEmpty { lines.append("effects: " + clip.effects.map(\.type).joined(separator: ", ")) }
        if clip.isAnimated { lines.append("animated: " + clip.keyframes.keys.sorted().joined(separator: ", ")) }
        return lines.joined(separator: "\n")
    }

    private func transitionView(_ transition: EditTransition, start: EditTicks, end: EditTicks, scale: CGFloat) -> some View {
        let width = max(6, CGFloat(EditClock.seconds(end - start)) * scale)
        // A thin band along the bottom of the row, so it never covers a clip's name.
        return RoundedRectangle(cornerRadius: 2)
            .fill(LinearGradient(colors: [Color.white.opacity(0.25), Color.white.opacity(0.95), Color.white.opacity(0.25)],
                                 startPoint: .leading, endPoint: .trailing))
            .frame(width: width, height: 5)
            .offset(x: labelWidth + CGFloat(EditClock.seconds(start)) * scale, y: rowHeight / 2 - 5)
        .help("\(EditCatalog.transition(transition.type)?.title ?? transition.type) — \(EditorFormat.duration(transition.duration))")
    }

    private func markers(scale: CGFloat) -> some View {
        ForEach(session.document.markers) { marker in
            Image(systemName: "bookmark.fill")
                .font(.system(size: 9))
                .foregroundColor(.orange)
                .offset(x: labelWidth + CGFloat(EditClock.seconds(marker.time)) * scale - 4, y: 8)
                .help(marker.note.isEmpty ? marker.name : "\(marker.name)\n\(marker.note)")
        }
    }
}

// MARK: - Agent panel

struct EditorAgentPanel: View {
    @ObservedObject var workspace: EditorWorkspace
    @ObservedObject var session: EditSession
    @ObservedObject var connection: ClaudeConnectionModel
    let onOpenClaudeSettings: () -> Void
    let onShowSource: (String) -> Void

    @State private var instruction = ""
    @State private var brief = ""
    @State private var showContext = true
    @FocusState private var inputFocused: Bool

    init(workspace: EditorWorkspace, onOpenClaudeSettings: @escaping () -> Void, onShowSource: @escaping (String) -> Void) {
        self.workspace = workspace
        self.session = workspace.session
        self.connection = workspace.connection
        self.onOpenClaudeSettings = onOpenClaudeSettings
        self.onShowSource = onShowSource
    }

    var body: some View {
        VStack(spacing: 0) {
            header
            Divider()
            if !connection.status.isReady { connectCard }
            contextCard
            Divider()
            feed
            Divider()
            composer
        }
        .background(Color(NSColor.controlBackgroundColor).opacity(0.6))
        .onAppear { brief = session.document.brief }
        .onChange(of: session.document.brief) { _, new in if new != brief { brief = new } }
    }

    // MARK: Header and connection

    private var header: some View {
        HStack(spacing: 8) {
            Circle().fill(statusColor).frame(width: 8, height: 8)
            VStack(alignment: .leading, spacing: 0) {
                Text("Claude").font(.headline)
                Text(statusText).font(.caption).foregroundColor(.secondary).lineLimit(1)
            }
            Spacer()
            if workspace.agentPaused {
                EditorChip(text: "Paused", color: .orange, filled: true)
            }
            Menu {
                Button("New conversation") { workspace.newConversation() }
                    .disabled(workspace.feed.isEmpty)
                Toggle("Pause agent control", isOn: $workspace.agentPaused)
                Divider()
                Button("Connect to Claude…", action: onOpenClaudeSettings)
            } label: {
                Image(systemName: "ellipsis.circle")
            }
            .menuStyle(.borderlessButton)
            .fixedSize()
            .help("Conversation and connection")
        }
        .padding(.horizontal, 12).padding(.vertical, 8)
    }

    private var statusColor: Color {
        if workspace.agentPaused { return .orange }
        switch connection.status {
        case .ready: return workspace.isClaudeWorking ? .blue : .green
        case .checking, .unknown: return .gray
        case .notInstalled, .notLoggedIn: return .orange
        }
    }

    private var statusText: String {
        switch connection.status {
        case .unknown, .checking: return "Looking for Claude Code on this Mac…"
        case .notInstalled: return "Claude Code is not installed"
        case .notLoggedIn: return "Claude Code is not signed in"
        case .ready(let install, _):
            if workspace.isClaudeWorking { return "Working…" }
            if let reason = workspace.claudeStoppedReason { return reason }
            let model = workspace.claude.model.isEmpty ? "" : " · \(workspace.claude.model)"
            return "Claude Code \(install.version)\(model)"
        }
    }

    private var connectCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            switch connection.status {
            case .notInstalled:
                Label("Claude Code was not found on this Mac.", systemImage: "exclamationmark.triangle.fill").foregroundColor(.orange)
                Text("The Editor is driven by Claude Code. Install it and sign in, then connect it here.")
                    .font(.caption).foregroundColor(.secondary)
            case .notLoggedIn:
                Label("Claude Code is installed but not signed in.", systemImage: "person.crop.circle.badge.exclamationmark").foregroundColor(.orange)
                Text("Sign in to Claude Code once in Terminal, then check again.")
                    .font(.caption).foregroundColor(.secondary)
            default:
                HStack(spacing: 6) { ProgressView().controlSize(.small); Text("Checking the connection…").font(.caption) }
            }
            Button(action: onOpenClaudeSettings) {
                Label("Connect to Claude", systemImage: "link")
            }
            .buttonStyle(.borderedProminent)
            .accessibilityIdentifier("editor.connectToClaude")
        }
        .font(.subheadline)
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(12)
        .background(Color.orange.opacity(0.08))
    }

    // MARK: Context

    private var roleCounts: [(String, Int)] {
        Dictionary(grouping: session.document.sources, by: \.role).map { ($0.key, $0.value.count) }.sorted { $0.1 > $1.1 }
    }

    private var contextCard: some View {
        DisclosureGroup(isExpanded: $showContext) {
            VStack(alignment: .leading, spacing: 8) {
                VStack(alignment: .leading, spacing: 3) {
                    Text("Brief").font(.caption.weight(.semibold)).foregroundColor(.secondary)
                    TextField("What is this edit for? Claude reads this first.", text: $brief, axis: .vertical)
                        .lineLimit(1...4)
                        .textFieldStyle(.roundedBorder)
                        .font(.callout)
                        .onSubmit { saveBrief() }
                }
                VStack(alignment: .leading, spacing: 3) {
                    Text("Material").font(.caption.weight(.semibold)).foregroundColor(.secondary)
                    if session.document.sources.isEmpty {
                        Text("No sources yet. Open Sources to bring in the project's media or import files.")
                            .font(.caption).foregroundColor(.secondary)
                    } else {
                        EditorFlow(spacing: 4) {
                            ForEach(roleCounts, id: \.0) { role, count in
                                EditorChip(text: "\(count) \(EditorFormat.roleTitle(role).lowercased())",
                                           color: EditorFormat.roleColor(role, kind: .video))
                            }
                        }
                    }
                }
                if !workspace.referencedSourceIds.isEmpty {
                    VStack(alignment: .leading, spacing: 3) {
                        Text("Looked at or used").font(.caption.weight(.semibold)).foregroundColor(.secondary)
                        EditorFlow(spacing: 4) {
                            ForEach(workspace.referencedSourceIds.suffix(10).reversed(), id: \.self) { id in
                                if let source = session.document.source(id) {
                                    Button { onShowSource(id) } label: {
                                        HStack(spacing: 3) {
                                            Image(systemName: EditorFormat.roleIcon(source.role, kind: source.kind)).font(.system(size: 9))
                                            Text(source.name).font(.caption2).lineLimit(1)
                                        }
                                        .padding(.horizontal, 6).padding(.vertical, 2)
                                        .background(Capsule().fill(Color.secondary.opacity(0.14)))
                                    }
                                    .buttonStyle(.plain)
                                    .help("Show in Sources")
                                }
                            }
                        }
                    }
                }
                HStack(spacing: 10) {
                    Label("\(workspace.host.specs().count + EditCatalog.effects.count + EditCatalog.transitions.count + EditCatalog.installed.count) tools", systemImage: "wrench.and.screwdriver")
                    Label("revision \(session.document.revision)", systemImage: "clock.arrow.circlepath")
                    if !workspace.server.clients.isEmpty {
                        Label(workspace.server.clients.map { "\($0.name) (\($0.calls))" }.joined(separator: ", "), systemImage: "terminal")
                            .help("Agents that have called the Editor in this session")
                    }
                }
                .font(.caption2).foregroundColor(.secondary).lineLimit(1)
            }
            .padding(.top, 6)
        } label: {
            Text("What Claude is working from").font(.subheadline.weight(.medium))
        }
        .padding(.horizontal, 12).padding(.vertical, 8)
    }

    private func saveBrief() {
        guard brief != session.document.brief else { return }
        Task { await workspace.perform("timeline_set_settings", ["brief": .string(brief)]) }
    }

    // MARK: Feed

    private var feed: some View {
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 8) {
                    if workspace.feed.isEmpty { suggestions }
                    ForEach(workspace.feed) { item in
                        EditorFeedRow(item: item)
                            .id(item.id)
                    }
                    Color.clear.frame(height: 1).id("bottom")
                }
                .padding(12)
            }
            .onChange(of: workspace.feed.last?.id) { _, _ in
                withAnimation(.easeOut(duration: 0.15)) { proxy.scrollTo("bottom", anchor: .bottom) }
            }
            .onChange(of: workspace.feed.last?.text) { _, _ in proxy.scrollTo("bottom", anchor: .bottom) }
        }
    }

    private let starters = [
        "Assemble a rough cut of the first scene from the best takes.",
        "Add the music and duck it under the dialogue.",
        "Tighten the pacing: nothing longer than four seconds unless it earns it.",
        "Give it a warm grade, a title at the start and a fade out at the end."
    ]

    private var suggestions: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Tell Claude what you want in plain English. It edits the timeline with the tools in the Tools tab while you watch, and shows each step here.")
                .font(.callout).foregroundColor(.secondary)
            ForEach(starters, id: \.self) { starter in
                Button { instruction = starter; inputFocused = true } label: {
                    HStack(alignment: .top, spacing: 6) {
                        Image(systemName: "text.bubble").foregroundColor(.accentColor)
                        Text(starter).multilineTextAlignment(.leading)
                    }
                    .font(.callout)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(8)
                    .background(RoundedRectangle(cornerRadius: 8).fill(Color.secondary.opacity(0.08)))
                }
                .buttonStyle(.plain)
            }
        }
    }

    // MARK: Composer

    private var composer: some View {
        HStack(alignment: .bottom, spacing: 8) {
            TextField("Tell Claude what to edit…", text: $instruction, axis: .vertical)
                .lineLimit(1...6)
                .textFieldStyle(.plain)
                .font(.body)
                .focused($inputFocused)
                .padding(8)
                .background(RoundedRectangle(cornerRadius: 8).fill(Color(NSColor.textBackgroundColor)))
                .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(Color.secondary.opacity(0.25)))
                .onSubmit(send)
                .accessibilityIdentifier("editor.instruction")
            if workspace.isClaudeWorking {
                Button { workspace.stopTurn() } label: {
                    Image(systemName: "stop.fill").frame(width: 18, height: 18)
                }
                .buttonStyle(.bordered)
                .help("Stop Claude")
            }
            Button(action: send) {
                Image(systemName: "arrow.up").font(.body.weight(.semibold)).frame(width: 18, height: 18)
            }
            .buttonStyle(.borderedProminent)
            .disabled(instruction.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            .keyboardShortcut(.return, modifiers: .command)
            .help("Send (⌘↩)")
        }
        .padding(10)
    }

    private func send() {
        let text = instruction.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return }
        saveBrief()
        instruction = ""
        workspace.send(text)
    }
}

/// One line of the conversation.
struct EditorFeedRow: View {
    let item: EditorFeedItem
    @State private var expanded = false

    var body: some View {
        switch item.kind {
        case .user:
            HStack {
                Spacer(minLength: 40)
                Text(item.text)
                    .font(.callout)
                    .padding(.horizontal, 10).padding(.vertical, 7)
                    .background(RoundedRectangle(cornerRadius: 10).fill(Color.accentColor.opacity(0.18)))
                    .textSelection(.enabled)
            }
        case .claude:
            VStack(alignment: .leading, spacing: 2) {
                Text(item.text + (item.streaming ? " ▍" : ""))
                    .font(.callout)
                    .textSelection(.enabled)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
        case .tool:
            VStack(alignment: .leading, spacing: 4) {
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    Image(systemName: item.ok ? "checkmark.circle.fill" : "xmark.octagon.fill")
                        .foregroundColor(item.ok ? .green : .red).font(.caption)
                    Text(item.text).font(.caption.weight(.semibold))
                    if item.actor != "claude", !item.actor.isEmpty { EditorChip(text: item.actor == "user" ? "you" : item.actor) }
                    Spacer(minLength: 0)
                    if !item.arguments.isEmpty {
                        Button { expanded.toggle() } label: {
                            Image(systemName: expanded ? "chevron.up" : "chevron.down").font(.system(size: 9, weight: .semibold))
                        }
                        .buttonStyle(.plain).foregroundColor(.secondary)
                        .help("Show what was sent")
                    }
                }
                if !item.detail.isEmpty {
                    Text(item.detail).font(.caption).foregroundColor(item.ok ? .secondary : .red)
                        .lineLimit(expanded ? nil : 3).textSelection(.enabled)
                }
                if expanded {
                    Text("\(item.tool) \(item.arguments)")
                        .font(.system(size: 10, design: .monospaced)).foregroundColor(.secondary)
                        .textSelection(.enabled)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                if let data = item.image, let image = NSImage(data: data) {
                    Image(nsImage: image).resizable().aspectRatio(contentMode: .fit)
                        .frame(maxWidth: 260, maxHeight: 160, alignment: .leading)
                        .clipShape(RoundedRectangle(cornerRadius: 5))
                        .help("What Claude looked at")
                }
            }
            .padding(8)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: 8).fill(Color.secondary.opacity(0.07)))
        case .notice:
            Label(item.text, systemImage: item.ok ? "info.circle" : "exclamationmark.triangle.fill")
                .font(.caption).foregroundColor(item.ok ? .secondary : .orange)
                .frame(maxWidth: .infinity, alignment: .leading)
        case .result:
            HStack(spacing: 6) {
                Rectangle().fill(Color.secondary.opacity(0.25)).frame(height: 1)
                Text(item.ok ? "\(item.text) · \(item.detail)" : item.text)
                    .font(.caption2).foregroundColor(item.ok ? .secondary : .red).lineLimit(3).fixedSize(horizontal: false, vertical: true)
                Rectangle().fill(Color.secondary.opacity(0.25)).frame(height: 1)
            }
        }
    }
}

/// Lays chips out left to right, wrapping to new lines.
struct EditorFlow: Layout {
    var spacing: CGFloat = 4

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let width = proposal.width ?? 300
        var x: CGFloat = 0, y: CGFloat = 0, line: CGFloat = 0
        for view in subviews {
            let size = view.sizeThatFits(.unspecified)
            if x + size.width > width, x > 0 { x = 0; y += line + spacing; line = 0 }
            x += size.width + spacing
            line = max(line, size.height)
        }
        return CGSize(width: width, height: y + line)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var x = bounds.minX, y = bounds.minY, line: CGFloat = 0
        for view in subviews {
            let size = view.sizeThatFits(.unspecified)
            if x + size.width > bounds.maxX, x > bounds.minX { x = bounds.minX; y += line + spacing; line = 0 }
            view.place(at: CGPoint(x: x, y: y), proposal: ProposedViewSize(size))
            x += size.width + spacing
            line = max(line, size.height)
        }
    }
}
