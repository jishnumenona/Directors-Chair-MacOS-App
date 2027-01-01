// DirectorsChairViews/Editor/EditorSourcesTab.swift
//
// DC-0137 Editor › Sources: everything the edit can draw on, laid out to be
// read — not edited. Left: what kinds of material there are. Middle: the
// material itself as cards (a frame, a waveform or the opening words) with
// its story context. Right: one source in full — a player, its facts, the
// scene and take it came from, its text, and where the edit already uses it.

import AVKit
import AppKit
import DirectorsChairCore
import DirectorsChairServices
import SwiftUI
import UniformTypeIdentifiers

struct EditorSourcesTab: View {
    @ObservedObject var workspace: EditorWorkspace
    @ObservedObject var session: EditSession
    @ObservedObject private var media = EditorMediaCache.shared
    @Binding var selectedId: String?
    let onRescanProject: () -> Void

    @State private var filter = "all"
    @State private var search = ""
    @State private var grouping = "scene"
    @State private var importing = false

    init(workspace: EditorWorkspace, selectedId: Binding<String?>, onRescanProject: @escaping () -> Void) {
        self.workspace = workspace
        self.session = workspace.session
        self._selectedId = selectedId
        self.onRescanProject = onRescanProject
    }

    private var sources: [EditSource] { session.document.sources }

    private var usage: [String: Int] {
        var counts: [String: Int] = [:]
        for clip in session.document.allClips { if let id = clip.sourceId { counts[id, default: 0] += 1 } }
        return counts
    }

    private var roles: [(String, Int)] {
        Dictionary(grouping: sources, by: \.role).map { ($0.key, $0.value.count) }
            .sorted { EditorSourcesTab.roleOrder($0.0) < EditorSourcesTab.roleOrder($1.0) }
    }

    static func roleOrder(_ role: String) -> Int {
        ["footage", "generated", "still", "voice", "music", "sfx", "sound", "script", "reference"].firstIndex(of: role) ?? 99
    }

    private var filtered: [EditSource] {
        let words = search.lowercased().split(separator: " ").map(String.init)
        return sources.filter { source in
            switch filter {
            case "all": break
            case "used": if usage[source.id] == nil { return false }
            case "unused": if usage[source.id] != nil || source.kind == .text { return false }
            case "missing": if !source.missing { return false }
            case "imports": if source.origin != "import" { return false }
            default: if source.role != filter { return false }
            }
            guard !words.isEmpty else { return true }
            let haystack = ([source.name, source.role, source.text] + source.tags + Array(source.context.values)).joined(separator: " ").lowercased()
            return words.allSatisfy { haystack.contains($0) }
        }
    }

    /// Sources in sections: by scene (the story's order), by kind, or flat.
    private var sections: [(String, [EditSource])] {
        let list = filtered
        switch grouping {
        case "kind":
            return Dictionary(grouping: list, by: \.role).sorted { EditorSourcesTab.roleOrder($0.key) < EditorSourcesTab.roleOrder($1.key) }
                .map { (EditorFormat.roleTitle($0.key), $0.value) }
        case "none":
            return [("", list)]
        default:
            var order: [String] = []
            var groups: [String: [EditSource]] = [:]
            for source in list {
                let key: String
                if let number = source.context["sceneNumber"] {
                    key = "Scene \(number)" + (source.context["scene"].map { " — \($0)" } ?? "")
                } else if source.origin == "import" {
                    key = "Imported"
                } else {
                    key = "Project"
                }
                if groups[key] == nil { order.append(key) }
                groups[key, default: []].append(source)
            }
            return order.map { ($0, groups[$0] ?? []) }
        }
    }

    var body: some View {
        HSplitView {
            rail.frame(minWidth: 170, idealWidth: 190, maxWidth: 240)
            VStack(spacing: 0) {
                toolbar
                Divider()
                if sources.isEmpty {
                    EditorEmptyState(icon: "tray", title: "No sources yet",
                                     message: "Sources are the footage, pictures, sound and script the edit is made from. Bring in what the project already has, or import files.") {
                        HStack {
                            Button("Use the project's media", action: onRescanProject).buttonStyle(.borderedProminent)
                            Button("Import files…") { importing = true }
                        }
                    }
                } else if filtered.isEmpty {
                    EditorEmptyState(icon: "magnifyingglass", title: "Nothing matches", message: "Try another filter or search.") { EmptyView() }
                } else {
                    grid
                }
            }
            .frame(minWidth: 360)
            inspector.frame(minWidth: 280, idealWidth: 340, maxWidth: 460)
        }
        .fileImporter(isPresented: $importing, allowedContentTypes: [.movie, .audio, .image], allowsMultipleSelection: true) { result in
            guard case .success(let urls) = result else { return }
            Task {
                let added = await workspace.importFiles(urls)
                if let first = added.first { selectedId = first.id }
            }
        }
        .onDrop(of: [.fileURL], isTargeted: nil) { providers in
            for provider in providers {
                _ = provider.loadObject(ofClass: URL.self) { url, _ in
                    guard let url else { return }
                    Task { @MainActor in
                        let added = await workspace.importFiles([url])
                        if let first = added.first { selectedId = first.id }
                    }
                }
            }
            return true
        }
    }

    // MARK: Rail

    private func railRow(_ id: String, _ title: String, _ icon: String, count: Int, color: Color = .secondary) -> some View {
        Button { filter = id } label: {
            HStack(spacing: 7) {
                Image(systemName: icon).frame(width: 16).foregroundColor(filter == id ? .accentColor : color)
                Text(title).lineLimit(1)
                Spacer()
                Text("\(count)").font(.caption).monospacedDigit().foregroundColor(.secondary)
            }
            .font(.callout)
            .padding(.horizontal, 8).padding(.vertical, 5)
            .background(RoundedRectangle(cornerRadius: 6).fill(filter == id ? Color.accentColor.opacity(0.14) : Color.clear))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private var rail: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 2) {
                railRow("all", "Everything", "tray.full", count: sources.count)
                Text("BY KIND").font(.caption2.weight(.semibold)).foregroundColor(.secondary).padding(.top, 10).padding(.leading, 8)
                ForEach(roles, id: \.0) { role, count in
                    railRow(role, EditorFormat.roleTitle(role), EditorFormat.roleIcon(role, kind: .video), count: count,
                            color: EditorFormat.roleColor(role, kind: .video))
                }
                Text("IN THE EDIT").font(.caption2.weight(.semibold)).foregroundColor(.secondary).padding(.top, 10).padding(.leading, 8)
                railRow("used", "Used", "checkmark.circle", count: sources.filter { usage[$0.id] != nil }.count)
                railRow("unused", "Not used yet", "circle.dashed", count: sources.filter { usage[$0.id] == nil && $0.kind != .text }.count)
                railRow("imports", "Imported", "square.and.arrow.down", count: sources.filter { $0.origin == "import" }.count)
                let missing = sources.filter(\.missing).count
                if missing > 0 { railRow("missing", "Missing files", "exclamationmark.triangle", count: missing, color: .orange) }
            }
            .padding(8)
        }
        .background(Color(NSColor.controlBackgroundColor).opacity(0.6))
    }

    // MARK: Toolbar and grid

    private var toolbar: some View {
        HStack(spacing: 10) {
            HStack(spacing: 5) {
                Image(systemName: "magnifyingglass").foregroundColor(.secondary)
                TextField("Search names, scenes, characters, words", text: $search).textFieldStyle(.plain)
                if !search.isEmpty {
                    Button { search = "" } label: { Image(systemName: "xmark.circle.fill") }.buttonStyle(.plain).foregroundColor(.secondary)
                }
            }
            .padding(.horizontal, 8).padding(.vertical, 5)
            .background(RoundedRectangle(cornerRadius: 7).fill(Color(NSColor.textBackgroundColor)))
            .frame(maxWidth: 340)
            Picker("Group", selection: $grouping) {
                Text("By scene").tag("scene")
                Text("By kind").tag("kind")
                Text("No groups").tag("none")
            }
            .pickerStyle(.segmented).labelsHidden().fixedSize()
            Spacer()
            if workspace.isScanning { ProgressView().controlSize(.small) }
            Button(action: onRescanProject) { Label("Refresh from project", systemImage: "arrow.clockwise") }
                .help("Find the takes, generated shots, pictures, sound and script the project holds")
            Button { importing = true } label: { Label("Import…", systemImage: "square.and.arrow.down") }
                .help("Add video, sound or picture files (or drop them here)")
        }
        .padding(.horizontal, 12).padding(.vertical, 8)
    }

    private var grid: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 14, pinnedViews: [.sectionHeaders]) {
                ForEach(sections, id: \.0) { title, items in
                    Section {
                        LazyVGrid(columns: [GridItem(.adaptive(minimum: 168, maximum: 240), spacing: 10)], alignment: .leading, spacing: 10) {
                            ForEach(items) { source in
                                EditorSourceCard(source: source, url: session.url(for: source), uses: usage[source.id] ?? 0,
                                                 selected: selectedId == source.id, media: media)
                                    .onTapGesture { selectedId = source.id }
                            }
                        }
                    } header: {
                        if !title.isEmpty {
                            HStack {
                                Text(title).font(.subheadline.weight(.semibold))
                                Text("\(items.count)").font(.caption).foregroundColor(.secondary)
                                Spacer()
                            }
                            .padding(.vertical, 4)
                            .background(Color(NSColor.windowBackgroundColor))
                        }
                    }
                }
            }
            .padding(12)
        }
    }

    // MARK: Inspector

    private var inspector: some View {
        Group {
            if let source = sources.first(where: { $0.id == selectedId }) {
                EditorSourceInspector(source: source, url: session.url(for: source), session: session, media: media)
                    .id(source.id)
            } else {
                EditorEmptyState(icon: "sidebar.right", title: "Select a source",
                                 message: "See it play, where it came from in the story, and where the edit uses it.") { EmptyView() }
            }
        }
        .background(Color(NSColor.controlBackgroundColor).opacity(0.6))
    }
}

/// One source in the grid.
struct EditorSourceCard: View {
    let source: EditSource
    let url: URL?
    let uses: Int
    let selected: Bool
    @ObservedObject var media: EditorMediaCache

    private var tint: Color { EditorFormat.roleColor(source.role, kind: source.kind) }

    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            ZStack(alignment: .bottomTrailing) {
                preview
                    .frame(height: 96)
                    .frame(maxWidth: .infinity)
                    .background(Color.black.opacity(source.kind == .text ? 0 : 0.85))
                    .clipShape(RoundedRectangle(cornerRadius: 6))
                if source.duration > 0 {
                    Text(EditorFormat.duration(source.duration))
                        .font(.system(size: 10, weight: .medium, design: .monospaced))
                        .padding(.horizontal, 4).padding(.vertical, 1)
                        .background(Color.black.opacity(0.65), in: RoundedRectangle(cornerRadius: 3))
                        .foregroundColor(.white).padding(4)
                }
            }
            .overlay(alignment: .topLeading) {
                HStack(spacing: 3) {
                    Image(systemName: EditorFormat.roleIcon(source.role, kind: source.kind)).font(.system(size: 9, weight: .semibold))
                    if source.missing { Image(systemName: "exclamationmark.triangle.fill").font(.system(size: 9)) }
                }
                .padding(4)
                .background(source.missing ? Color.orange : tint, in: RoundedRectangle(cornerRadius: 4))
                .foregroundColor(.white).padding(4)
            }
            .overlay(alignment: .topTrailing) {
                if uses > 0 {
                    Text(uses == 1 ? "in edit" : "in edit ×\(uses)")
                        .font(.system(size: 9, weight: .semibold))
                        .padding(.horizontal, 5).padding(.vertical, 2)
                        .background(Color.accentColor, in: Capsule()).foregroundColor(.white).padding(4)
                }
            }
            Text(source.name).font(.caption.weight(.medium)).lineLimit(1)
            EditorFlow(spacing: 3) {
                if let take = source.context["take"] { EditorChip(text: "Take \(take)") }
                if let rating = source.context["rating"] {
                    EditorChip(text: rating, color: rating == "Circle" ? .green : (rating == "NG" ? .red : .orange), filled: rating == "Circle")
                }
                if let character = source.context["character"] { EditorChip(text: character, color: .pink) }
                if let type = source.context["shotType"] { EditorChip(text: type) }
                if source.width > 0 { EditorChip(text: "\(source.width)×\(source.height)") }
            }
            .frame(maxWidth: .infinity, minHeight: 16, alignment: .leading)
        }
        .padding(6)
        .background(RoundedRectangle(cornerRadius: 9).fill(selected ? Color.accentColor.opacity(0.14) : Color.secondary.opacity(0.06)))
        .overlay(RoundedRectangle(cornerRadius: 9).strokeBorder(selected ? Color.accentColor : Color.clear, lineWidth: 1.5))
        .contentShape(Rectangle())
        .help(source.context["description"] ?? source.name)
    }

    @ViewBuilder private var preview: some View {
        switch source.kind {
        case .video, .image:
            if let image = media.image(for: source, url: url) {
                Image(nsImage: image).resizable().aspectRatio(contentMode: .fit)
            } else {
                Image(systemName: source.missing ? "questionmark.video" : EditorFormat.roleIcon(source.role, kind: source.kind))
                    .font(.title2).foregroundColor(.white.opacity(0.5))
            }
        case .audio:
            if let peaks = media.waveform(for: source, url: url), !peaks.isEmpty {
                EditorWaveformView(peaks: peaks, color: tint).padding(.horizontal, 6).padding(.vertical, 10)
            } else {
                Image(systemName: "waveform").font(.title2).foregroundColor(.white.opacity(0.5))
            }
        case .text:
            Text(source.text)
                .font(.system(size: 9, design: .monospaced)).foregroundColor(.secondary)
                .padding(.top, 20)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                .padding(6)
                .background(Color(NSColor.textBackgroundColor))
        }
    }
}

/// One source in full.
struct EditorSourceInspector: View {
    let source: EditSource
    let url: URL?
    @ObservedObject var session: EditSession
    @ObservedObject var media: EditorMediaCache
    @State private var player: AVPlayer?

    private var uses: [(EditTrack, EditClip)] {
        session.document.tracks.flatMap { track in track.clips.filter { $0.sourceId == source.id }.map { (track, $0) } }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                viewer
                VStack(alignment: .leading, spacing: 4) {
                    Text(source.name).font(.title3.weight(.semibold)).textSelection(.enabled)
                    HStack(spacing: 5) {
                        EditorChip(text: EditorFormat.roleTitle(source.role), color: EditorFormat.roleColor(source.role, kind: source.kind), filled: true)
                        EditorChip(text: source.origin)
                        if source.missing { EditorChip(text: "File missing", color: .orange, filled: true) }
                    }
                }
                section("Story") {
                    ForEach(contextRows, id: \.0) { label, value in row(label, value) }
                    if contextRows.isEmpty { Text("No story context. It was imported, not made from a shot.").font(.caption).foregroundColor(.secondary) }
                }
                section("File") {
                    if source.duration > 0 { row("Length", EditorFormat.duration(source.duration) + String(format: "  (%.2f s)", EditClock.seconds(source.duration))) }
                    if source.width > 0 { row("Picture", "\(source.width) × \(source.height)" + (source.frameRate > 0 ? String(format: " at %g fps", (source.frameRate * 100).rounded() / 100) : "")) }
                    if source.hasAudio { row("Sound", source.audioChannels == 1 ? "Mono" : (source.audioChannels == 2 ? "Stereo" : "\(source.audioChannels) channels")) }
                    if source.fileSize > 0 { row("Size", EditorFormat.bytes(source.fileSize)) }
                    if !source.path.isEmpty {
                        row("Where", source.path)
                        if let url, FileManager.default.fileExists(atPath: url.path) {
                            Button("Show in Finder") { NSWorkspace.shared.activateFileViewerSelecting([url]) }
                                .buttonStyle(.link).font(.caption)
                        }
                    }
                    row("Id", source.id)
                }
                if !source.text.isEmpty {
                    section(source.kind == .text ? "Text" : "Words") {
                        Text(source.text).font(.callout).textSelection(.enabled).frame(maxWidth: .infinity, alignment: .leading)
                    }
                }
                section("In the edit") {
                    if uses.isEmpty {
                        Text("Not used yet.").font(.caption).foregroundColor(.secondary)
                    } else {
                        ForEach(uses, id: \.1.id) { track, clip in
                            HStack(spacing: 6) {
                                EditorChip(text: track.name)
                                Text("\(EditorFormat.duration(clip.start)) – \(EditorFormat.duration(clip.end))").font(.caption).monospacedDigit()
                                if clip.kind == .media, source.duration > 0 {
                                    Text("uses \(EditorFormat.duration(clip.sourceIn)) – \(EditorFormat.duration(clip.sourceOut))")
                                        .font(.caption).foregroundColor(.secondary)
                                }
                            }
                        }
                    }
                }
            }
            .padding(14)
        }
        .onDisappear { player?.pause() }
    }

    private var contextRows: [(String, String)] {
        let order: [(String, String)] = [("sequence", "Sequence"), ("sceneNumber", "Scene"), ("scene", "Scene name"), ("location", "Location"),
                                         ("shot", "Shot"), ("shotType", "Shot type"), ("description", "Shot"), ("characters", "Characters"),
                                         ("character", "Character"), ("take", "Take"), ("rating", "Rating"), ("camera", "Camera clip"), ("notes", "Notes")]
        var rows: [(String, String)] = []
        var seenLabels: Set<String> = []
        for (key, label) in order {
            guard let value = source.context[key], !value.isEmpty else { continue }
            let shown = seenLabels.insert(label).inserted ? label : "Description"
            rows.append((shown, value))
        }
        return rows
    }

    @ViewBuilder private var viewer: some View {
        switch source.kind {
        case .video:
            if let url, !source.missing {
                VideoPlayer(player: player)
                    .aspectRatio(source.height > 0 ? CGFloat(source.width) / CGFloat(source.height) : 16 / 9, contentMode: .fit)
                    .clipShape(RoundedRectangle(cornerRadius: 8))
                    .onAppear { if player == nil { player = AVPlayer(url: url) } }
            } else { missingBlock }
        case .image:
            if let image = media.image(for: source, url: url) {
                Image(nsImage: image).resizable().aspectRatio(contentMode: .fit).clipShape(RoundedRectangle(cornerRadius: 8))
            } else { missingBlock }
        case .audio:
            VStack(spacing: 8) {
                if let peaks = media.waveform(for: source, url: url), !peaks.isEmpty {
                    EditorWaveformView(peaks: peaks, color: EditorFormat.roleColor(source.role, kind: source.kind)).frame(height: 72)
                } else {
                    Image(systemName: "waveform").font(.largeTitle).foregroundColor(.secondary).frame(height: 72)
                }
                if let url, !source.missing {
                    HStack {
                        Button { toggleAudio(url) } label: {
                            Label(player?.rate ?? 0 > 0 ? "Pause" : "Play", systemImage: player?.rate ?? 0 > 0 ? "pause.fill" : "play.fill")
                        }
                        Spacer()
                    }
                }
            }
            .padding(10)
            .background(RoundedRectangle(cornerRadius: 8).fill(Color.black.opacity(0.8)))
        case .text:
            EmptyView()
        }
    }

    private var missingBlock: some View {
        VStack(spacing: 6) {
            Image(systemName: "questionmark.folder").font(.largeTitle)
            Text(source.missing ? "The file is missing" : "Loading…").font(.caption)
        }
        .foregroundColor(.secondary)
        .frame(maxWidth: .infinity).frame(height: 140)
        .background(RoundedRectangle(cornerRadius: 8).fill(Color.secondary.opacity(0.1)))
    }

    private func toggleAudio(_ url: URL) {
        if player == nil { player = AVPlayer(url: url) }
        guard let player else { return }
        if player.rate > 0 { player.pause() } else {
            if let item = player.currentItem, CMTimeCompare(player.currentTime(), item.duration) >= 0 { player.seek(to: .zero) }
            player.play()
        }
    }

    private func section<Content: View>(_ title: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            Text(title.uppercased()).font(.caption2.weight(.semibold)).foregroundColor(.secondary)
            content()
        }
    }

    private func row(_ label: String, _ value: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Text(label).font(.caption).foregroundColor(.secondary).frame(width: 78, alignment: .leading)
            Text(value).font(.caption).textSelection(.enabled).frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}
