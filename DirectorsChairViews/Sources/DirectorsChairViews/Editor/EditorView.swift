// DirectorsChairViews/Editor/EditorView.swift
//
// DC-0137 Editor: the AI-first editing view. Three tabs, like Story Design:
//
//   Live     watch the edit happen — viewer, timeline, what Claude is doing
//            and why, and a box to tell it what you want in plain English
//   Sources  everything the edit can draw on, with its story context
//   Tools    every tool Claude can use: built in, downloadable, third-party
//
// The view draws an EditorWorkspace; it never edits the timeline itself.
// A person's actions go through the same tools an agent calls.

import AppKit
import DirectorsChairCore
import DirectorsChairServices
import SwiftUI

public enum EditorSection: String, CaseIterable, Identifiable {
    case live, sources, tools

    public var id: String { rawValue }

    var title: String {
        switch self {
        case .live: return "Live"
        case .sources: return "Sources"
        case .tools: return "Tools"
        }
    }

    var icon: String {
        switch self {
        case .live: return "play.rectangle.on.rectangle"
        case .sources: return "tray.full"
        case .tools: return "wrench.and.screwdriver"
        }
    }

    var help: String {
        switch self {
        case .live: return "Watch the edit and tell Claude what you want"
        case .sources: return "Everything the edit can use"
        case .tools: return "Every tool Claude can use to edit"
        }
    }
}

public struct EditorView: View {
    @ObservedObject var workspace: EditorWorkspace
    @ObservedObject var session: EditSession
    @ObservedObject var connection: ClaudeConnectionModel
    @State private var tab: EditorSection
    @State private var selectedSourceId: String?

    let onOpenClaudeSettings: () -> Void
    let onRescanProject: () -> Void
    var onTabChanged: ((EditorSection) -> Void)?

    public init(workspace: EditorWorkspace, initialTab: EditorSection = .live,
                onOpenClaudeSettings: @escaping () -> Void, onRescanProject: @escaping () -> Void,
                onTabChanged: ((EditorSection) -> Void)? = nil) {
        self.workspace = workspace
        self.session = workspace.session
        self.connection = workspace.connection
        self._tab = State(initialValue: initialTab)
        self.onOpenClaudeSettings = onOpenClaudeSettings
        self.onRescanProject = onRescanProject
        self.onTabChanged = onTabChanged
    }

    public var body: some View {
        VStack(spacing: 0) {
            tabBar
            Divider()
            switch tab {
            case .live:
                EditorLiveTab(workspace: workspace, onOpenClaudeSettings: onOpenClaudeSettings,
                              onShowSource: { id in selectedSourceId = id; tab = .sources })
            case .sources:
                EditorSourcesTab(workspace: workspace, selectedId: $selectedSourceId, onRescanProject: onRescanProject)
            case .tools:
                EditorToolsTab(workspace: workspace)
            }
        }
        .background(Color(NSColor.windowBackgroundColor))
        .onChange(of: tab) { _, new in onTabChanged?(new) }
        .task {
            if connection.status == .unknown { await connection.refresh() }
        }
    }

    private var tabBar: some View {
        HStack(spacing: 0) {
            ForEach(EditorSection.allCases) { item in
                Button { tab = item } label: {
                    HStack(spacing: 6) {
                        Image(systemName: item.icon)
                        Text(item.title)
                        if item == .sources, !session.document.sources.isEmpty {
                            Text("\(session.document.sources.count)")
                                .font(.caption2).monospacedDigit()
                                .padding(.horizontal, 5).padding(.vertical, 1)
                                .background(Capsule().fill(Color.secondary.opacity(0.18)))
                        }
                    }
                    .font(.subheadline)
                    .fontWeight(tab == item ? .semibold : .regular)
                    .padding(.horizontal, 20)
                    .padding(.vertical, 10)
                    .background(tab == item ? Color.accentColor.opacity(0.1) : Color.clear)
                    .foregroundColor(tab == item ? .accentColor : .primary)
                }
                .buttonStyle(.plain)
                .overlay(alignment: .bottom) {
                    if tab == item { Rectangle().fill(Color.accentColor).frame(height: 2) }
                }
                .help(item.help)
                .accessibilityIdentifier("editor.tab.\(item.rawValue)")
            }
            Spacer()
            Text(session.document.name)
                .font(.subheadline).foregroundColor(.secondary).lineLimit(1)
            Text("·").foregroundColor(.secondary)
            Text(EditorFormat.duration(session.document.duration))
                .font(.subheadline).monospacedDigit().foregroundColor(.secondary)
                .padding(.trailing, 14)
        }
        .background(Color(NSColor.controlBackgroundColor))
    }
}

// MARK: - Shared pieces

enum EditorFormat {
    /// "1:23.4" for clocks in lists and headers.
    static func duration(_ ticks: EditTicks) -> String {
        let seconds = EditClock.seconds(ticks)
        if seconds <= 0 { return "0:00" }
        let whole = Int(seconds)
        if seconds < 60 { return String(format: "0:%04.1f", seconds) }
        return String(format: "%d:%02d", whole / 60, whole % 60)
    }

    static func bytes(_ count: Int64) -> String {
        ByteCountFormatter.string(fromByteCount: count, countStyle: .file)
    }

    static func roleTitle(_ role: String) -> String {
        switch role {
        case "footage": return "Footage"
        case "generated": return "Generated shots"
        case "still": return "Stills"
        case "music": return "Music"
        case "sfx": return "Sound effects"
        case "voice": return "Voice"
        case "sound": return "Sound"
        case "script": return "Script"
        case "reference": return "Reference"
        default: return role.isEmpty ? "Other" : role.capitalized
        }
    }

    static func roleIcon(_ role: String, kind: EditSourceKind) -> String {
        switch role {
        case "footage": return "video"
        case "generated": return "sparkles.rectangle.stack"
        case "still": return "photo"
        case "music": return "music.note"
        case "sfx": return "speaker.wave.3"
        case "voice": return "person.wave.2"
        case "script": return "text.alignleft"
        default:
            switch kind {
            case .video: return "video"
            case .audio: return "waveform"
            case .image: return "photo"
            case .text: return "text.alignleft"
            }
        }
    }

    static func roleColor(_ role: String, kind: EditSourceKind) -> Color {
        switch role {
        case "footage": return .blue
        case "generated": return .purple
        case "still": return .teal
        case "music": return .green
        case "sfx": return .orange
        case "voice": return .pink
        case "script": return .gray
        default: return kind == .audio ? .green : .blue
        }
    }
}

/// Small pictures of sources and waveforms of sounds, loaded once and kept.
@MainActor
final class EditorMediaCache: ObservableObject {
    static let shared = EditorMediaCache()

    private var images: [String: NSImage] = [:]
    private var waveforms: [String: [Float]] = [:]
    private var loading: Set<String> = []

    func image(for source: EditSource, url: URL?) -> NSImage? {
        let key = source.id + "|" + source.path
        if let cached = images[key] { return cached }
        guard let url, !loading.contains(key), source.kind == .video || source.kind == .image, !source.missing else { return nil }
        loading.insert(key)
        let at = min(1.0, EditClock.seconds(source.duration) / 3)
        Task {
            let rendered = await EditMediaProbe.thumbnail(for: url, at: at, maxSize: 480)
            loading.remove(key)
            if let rendered {
                images[key] = NSImage(cgImage: rendered, size: NSSize(width: rendered.width, height: rendered.height))
                objectWillChange.send()
            }
        }
        return nil
    }

    func waveform(for source: EditSource, url: URL?) -> [Float]? {
        let key = source.id + "|" + source.path
        if let cached = waveforms[key] { return cached }
        guard let url, !loading.contains("w" + key), source.hasAudio, !source.missing else { return nil }
        loading.insert("w" + key)
        Task {
            let peaks = await EditMediaProbe.waveform(for: url, buckets: 160)
            loading.remove("w" + key)
            waveforms[key] = peaks
            objectWillChange.send()
        }
        return nil
    }
}

/// A sound drawn as mirrored bars.
struct EditorWaveformView: View {
    let peaks: [Float]
    var color: Color = .green

    var body: some View {
        Canvas { context, size in
            guard !peaks.isEmpty else { return }
            let step = size.width / CGFloat(peaks.count)
            let peak = max(0.05, CGFloat(peaks.max() ?? 1))
            for (index, value) in peaks.enumerated() {
                let height = max(1, CGFloat(value) / peak * size.height * 0.92)
                let rect = CGRect(x: CGFloat(index) * step, y: (size.height - height) / 2, width: max(1, step * 0.7), height: height)
                context.fill(Path(roundedRect: rect, cornerRadius: 0.5), with: .color(color.opacity(0.85)))
            }
        }
    }
}

/// A capsule label: "Sc 4", "Take 2", "Circle".
struct EditorChip: View {
    let text: String
    var color: Color = .secondary
    var filled = false

    var body: some View {
        Text(text)
            .font(.caption2.weight(.medium))
            .lineLimit(1)
            .padding(.horizontal, 6).padding(.vertical, 2)
            .foregroundColor(filled ? .white : color)
            .background(Capsule().fill(filled ? color : color.opacity(0.14)))
    }
}

/// An empty-state block: icon, headline, one line of help, optional action.
struct EditorEmptyState<Action: View>: View {
    let icon: String
    let title: String
    let message: String
    @ViewBuilder var action: () -> Action

    var body: some View {
        VStack(spacing: 10) {
            Image(systemName: icon).font(.system(size: 34, weight: .light)).foregroundColor(.secondary)
            Text(title).font(.headline)
            Text(message).font(.subheadline).foregroundColor(.secondary).multilineTextAlignment(.center).frame(maxWidth: 380)
            action()
        }
        .padding(24)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}
