//
//  SoundTableReadView.swift
//  DirectorsChair-Desktop
//
//  DC-0148: the Table Read — a scene as a script page that can be heard.
//  The direction sits under each name where a screenplay puts it, the
//  scene's sounds fall where they are written, and the read plays the takes
//  one after another, lighting the line being spoken.
//

import SwiftUI
import DirectorsChairCore
import DirectorsChairServices

struct SoundTableReadView: View {
    @ObservedObject var desk: SoundDeskModel
    let project: Project
    let score: SoundScore
    let askToVoice: ([SoundDesk.Line]) -> Void

    @State private var newKind = "ambient"
    @State private var newText = ""

    private var folder: URL? { desk.bridge.projectFolder }

    var body: some View {
        HStack(spacing: 0) {
            rail
            Rectangle().fill(SoundLook.hairline).frame(width: 1)
            if let scene = score.scenes.first(where: { $0.id == desk.sceneID }) {
                ScrollViewReader { reader in
                    ScrollView {
                        page(scene)
                            .frame(maxWidth: 820, alignment: .leading)
                            .frame(maxWidth: .infinity)
                            .padding(.top, 26)
                            .padding(.bottom, 120)
                    }
                    .onChange(of: desk.readingLine) { _, id in
                        guard !id.isEmpty else { return }
                        withAnimation(.easeInOut(duration: 0.3)) { reader.scrollTo("line-" + id, anchor: .center) }
                    }
                    .onChange(of: desk.revealLine) { _, id in
                        guard !id.isEmpty else { return }
                        withAnimation(.easeInOut(duration: 0.3)) { reader.scrollTo("line-" + id, anchor: .center) }
                    }
                }
            } else {
                ContentUnavailableView("Choose a scene", systemImage: "text.book.closed",
                                       description: Text("Its lines appear here as a script page you can listen to."))
            }
        }
    }

    // MARK: - Scenes

    private var rail: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 2) {
                ForEach(Array(sequences.enumerated()), id: \.offset) { _, group in
                    SoundLook.label(group.name)
                        .padding(.horizontal, 12).padding(.top, 16).padding(.bottom, 6)
                    ForEach(group.scenes) { scene in
                        let selected = scene.id == desk.sceneID
                        Button {
                            desk.stop()
                            desk.sceneID = scene.id
                            desk.selection = .scene(scene.id)
                        } label: {
                            VStack(alignment: .leading, spacing: 5) {
                                Text(scene.name)
                                    .font(.system(size: 12, weight: selected ? .semibold : .regular))
                                    .foregroundColor(scene.lines == 0 ? SoundLook.dim : SoundLook.text)
                                    .lineLimit(1)
                                GeometryReader { space in
                                    ZStack(alignment: .leading) {
                                        Capsule().fill(Color.white.opacity(0.14))
                                        Capsule().fill(scene.voiced == scene.lines ? SoundLook.accent : SoundLook.text)
                                            .frame(width: scene.lines > 0 ? space.size.width * CGFloat(scene.voiced) / CGFloat(scene.lines) : 0)
                                    }
                                }
                                .frame(height: 3)
                                if selected {
                                    Text(scene.lines == 0 ? "No dialogue" : "\(scene.voiced) of \(scene.lines) lines voiced")
                                        .font(.system(size: 10).monospacedDigit()).foregroundColor(SoundLook.soft)
                                }
                            }
                            .padding(.horizontal, 12).padding(.vertical, 9)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .background(RoundedRectangle(cornerRadius: 9).fill(Color.white.opacity(selected ? 0.09 : 0)))
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityIdentifier("sound-scene-\(scene.id)")
                    }
                }
            }
            .padding(.horizontal, 10)
            .padding(.bottom, 20)
        }
        .frame(width: 250)
        .background(SoundLook.panel)
    }

    private var sequences: [(name: String, scenes: [SoundScore.SceneSpan])] {
        var groups: [(name: String, scenes: [SoundScore.SceneSpan])] = []
        for scene in score.scenes {
            if groups.last?.name == scene.sequence {
                groups[groups.count - 1].scenes.append(scene)
            } else {
                groups.append((scene.sequence, [scene]))
            }
        }
        return groups
    }

    // MARK: - The page

    private func page(_ scene: SoundScore.SceneSpan) -> some View {
        let items = SoundDesk.script(of: scene.id, in: project)
        let lines = score.clips.filter { $0.line.sceneUUID == scene.id }.map(\.line)
        return VStack(alignment: .leading, spacing: 4) {
            HStack(alignment: .firstTextBaseline, spacing: 14) {
                Text(scene.name).font(.system(size: 24, weight: .bold)).lineLimit(1).layoutPriority(1)
                Text(scene.caption.uppercased()).font(.system(size: 12)).tracking(1.4).foregroundColor(SoundLook.dim)
                    .lineLimit(1).truncationMode(.tail)
                Spacer()
                Button("Direct this scene") { Task { await desk.direct(lines.filter { !$0.hasDirection }, replacing: false) } }
                    .buttonStyle(SoundButtonStyle())
                    .disabled(desk.isBusy || lines.allSatisfy(\.hasDirection))
                    .help("A cloud text service reads the scene and writes how each line without a direction is spoken. One paid text request.")
                    .accessibilityIdentifier("sound-direct-scene")
            }
            .padding(.horizontal, 18).padding(.bottom, 12)

            if items.isEmpty {
                Text("Nothing is spoken or heard in this scene yet. Write it in Script or Bubble, or add a sound below.")
                    .font(.system(size: 13)).foregroundColor(SoundLook.dim)
                    .padding(.horizontal, 18).padding(.vertical, 10)
            }
            ForEach(items) { item in
                switch item {
                case .line(let line): lineRow(line, in: lines).id(item.id)
                case .note(let note): noteRow(note)
                }
            }
            addSound(to: scene)
        }
    }

    private func lineRow(_ line: SoundDesk.Line, in lines: [SoundDesk.Line]) -> some View {
        let person = project.soundCharacter(named: line.character)
        let tint = SoundLook.tint(person?.color)
        let reading = desk.readingLine == line.uuid
        let selected = desk.selection == .line(line.uuid)
        return HStack(alignment: .top, spacing: 14) {
            SoundPortrait(character: person, folder: folder).frame(width: 32, height: 32).clipShape(Circle())
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 8) {
                    Text(line.character.uppercased()).font(.system(size: 12, weight: .bold)).tracking(1.6).foregroundColor(tint)
                    if selected {
                        Button { desk.showInBubble?(line) } label: {
                            Label("Bubble", systemImage: "bubble.left.and.bubble.right").font(.system(size: 10, weight: .medium))
                        }
                        .buttonStyle(.plain)
                        .foregroundColor(SoundLook.soft)
                        .help("Show this line in the Bubble view")
                    }
                }
                SoundDirection(line: line, desk: desk)
                    .font(.system(size: 13).italic())
                    .id("direction-" + line.uuid)
                Text(line.text)
                    .font(.system(size: 17, design: .serif))
                    .lineSpacing(4)
                    .foregroundColor(line.hasTake ? SoundLook.text : SoundLook.soft)
                    .textSelection(.enabled)
                    .fixedSize(horizontal: false, vertical: true)
                if reading {
                    SoundWave(samples: desk.wave(line.take), color: tint, progress: desk.readProgress)
                        .frame(height: 30).padding(.top, 4)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            HStack(spacing: 8) {
                if desk.busyLines.contains(line.uuid) {
                    ProgressView().controlSize(.small)
                } else if reading {
                    Text("Playing").font(.system(size: 11, weight: .semibold)).foregroundColor(SoundLook.accent)
                } else if line.hasTake {
                    SoundWave(samples: desk.wave(line.take), color: tint).frame(width: 62, height: 20)
                        .contentShape(Rectangle())
                        .onTapGesture(count: 2) { desk.edit(line: line, in: project) }
                        .help("Double-click to open this take in the editor")
                    SoundPlayButton(desk: desk, path: line.take)
                } else {
                    Button("Voice this line") { Task { await desk.voice([line]) } }
                        .buttonStyle(SoundButtonStyle(kind: .dashed, round: true))
                        .disabled(desk.isBusy)
                        .help(SoundDesk.voicedOnThisMac ? SoundDesk.callNote : "One paid voice call, \(SoundDesk.price(of: [line]))")
                }
            }
            .frame(width: 136, alignment: .trailing)
        }
        .padding(.horizontal, 18).padding(.vertical, 14)
        .background(RoundedRectangle(cornerRadius: 12).fill(reading || selected ? SoundLook.raised : Color.clear))
        .overlay(RoundedRectangle(cornerRadius: 12).stroke(Color.white.opacity(reading || selected ? 0.12 : 0), lineWidth: 1))
        .contentShape(RoundedRectangle(cornerRadius: 12))
        .onTapGesture(count: 2) { desk.read(lines, from: line.uuid) }
        .onTapGesture { desk.select(line: line) }
        .contextMenu { SoundLineMenu(desk: desk, line: line, project: project) }
        .dropDestination(for: URL.self) { urls, _ in
            guard let url = urls.first else { return false }
            desk.useRecording(url, forLine: line.uuid)
            return true
        }
        .accessibilityIdentifier("sound-line-\(line.uuid)")
    }

    private func noteRow(_ note: SoundDesk.Note) -> some View {
        let selected = desk.selection == .note(note.id)
        return HStack(spacing: 10) {
            Group {
                switch note.kind.lowercased() {
                case "music": Image(systemName: "diamond.fill").foregroundColor(SoundLook.amber)
                case "ambient": Image(systemName: "speaker.wave.2")
                default: Image(systemName: "burst")
                }
            }
            .font(.system(size: 11))
            .frame(width: 16)
            Text("\(SoundDesk.kindName(note.kind).uppercased()). ").font(.system(size: 12, weight: .semibold)).tracking(0.6)
                + Text(note.description).font(.system(size: 12))
            Spacer()
            if note.hasFile {
                SoundPlayButton(desk: desk, path: note.file, size: 22)
            } else {
                Button(note.kind.lowercased() == "music" ? "Add music…" : "Add a sound…") {
                    desk.chooseSound { desk.attach($0, toNote: note.id) }
                }
                .buttonStyle(SoundButtonStyle(kind: .dashed, round: true))
            }
        }
        .foregroundColor(selected ? SoundLook.text : Color(white: 0.66))
        .padding(.leading, 64).padding(.trailing, 18).padding(.vertical, 5)
        .background(RoundedRectangle(cornerRadius: 10).fill(selected ? SoundLook.raised : Color.clear))
        .contentShape(Rectangle())
        .onTapGesture { desk.selection = .note(note.id) }
        .noteDrop(desk, note)
        .accessibilityIdentifier("sound-note-\(note.id)")
    }

    private func addSound(to scene: SoundScore.SceneSpan) -> some View {
        HStack(spacing: 8) {
            Image(systemName: "plus").font(.system(size: 11)).foregroundColor(SoundLook.dim).frame(width: 16)
            TextField("What else do we hear in this scene?", text: $newText)
                .textFieldStyle(.plain)
                .font(.system(size: 12))
                .onSubmit { add(to: scene) }
                .accessibilityIdentifier("sound-new-text")
            if !newText.trimmingCharacters(in: .whitespaces).isEmpty {
                ForEach(["ambient", "effects", "music"], id: \.self) { kind in
                    SoundChip(title: SoundDesk.kindName(kind), isOn: newKind == kind) { newKind = kind }
                }
                Button("Add") { add(to: scene) }.buttonStyle(SoundButtonStyle(kind: .solid))
            }
        }
        .padding(.leading, 64).padding(.trailing, 18).padding(.vertical, 12)
    }

    private func add(to scene: SoundScore.SceneSpan) {
        let text = newText.trimmingCharacters(in: .whitespaces)
        guard !text.isEmpty else { return }
        desk.change { try SoundDesk.addNote(.init(kind: newKind, description: text), toScene: scene.id, in: &$0) }
        if desk.problem == nil { newText = "" }
    }
}
