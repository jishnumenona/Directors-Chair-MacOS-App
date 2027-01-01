//
//  SoundInspector.swift
//  DirectorsChair-Desktop
//
//  DC-0148: the inspector follows whatever is selected in the Score or the
//  Table Read — a line, a scene, a music track, a written sound — and with
//  nothing selected it shows the film's sound as a whole.
//

import SwiftUI
import DirectorsChairCore
import DirectorsChairServices

struct SoundInspector: View {
    @ObservedObject var desk: SoundDeskModel
    let project: Project
    let score: SoundScore
    let askToVoice: ([SoundDesk.Line]) -> Void
    @EnvironmentObject var coordinator: AppCoordinator

    private var folder: URL? { desk.bridge.projectFolder }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                switch desk.selection {
                case .line(let id):
                    if let clip = score.clips.first(where: { $0.line.uuid == id }) {
                        line(clip.line)
                    } else { film }
                case .scene(let id):
                    if let scene = score.scenes.first(where: { $0.id == id }) { self.scene(scene) } else { film }
                case .track(let id):
                    if let track = project.soundtracks.first(where: { $0.id == id }) { self.track(track) } else { film }
                case .note(let id):
                    if let note = SoundDesk.notes(in: project).first(where: { $0.id == id }) { self.note(note) } else { film }
                case .none:
                    film
                }
            }
            .padding(20)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .background(SoundLook.panel)
        // DC-0198: a sound file dropped on a line's panel becomes its take.
        .dropDestination(for: URL.self) { urls, _ in
            guard case .line(let id) = desk.selection, let url = urls.first else { return false }
            desk.useRecording(url, forLine: id)
            return true
        }
        .accessibilityIdentifier("sound-inspector")
    }

    // MARK: - A line

    private func line(_ line: SoundDesk.Line) -> some View {
        let person = project.soundCharacter(named: line.character)
        let tint = SoundLook.tint(person?.color)
        let sceneLines = score.clips.filter { $0.line.sceneUUID == line.sceneUUID }.map(\.line)
        let index = sceneLines.firstIndex { $0.uuid == line.uuid } ?? 0
        let reading = desk.readingLine == line.uuid
        return Group {
            HStack(spacing: 12) {
                SoundPortrait(character: person, folder: folder).frame(width: 52, height: 52).clipShape(Circle())
                VStack(alignment: .leading, spacing: 2) {
                    Text(line.character).font(.system(size: 16, weight: .bold))
                    Text(person.map(SoundDesk.voiceCaption) ?? "Not in the cast")
                        .font(.system(size: 11)).foregroundColor(SoundLook.soft)
                }
                Spacer()
                if let person {
                    Button("Cast") { desk.castID = person.characterId; desk.mode = .cast }
                        .buttonStyle(SoundButtonStyle(round: true))
                        .help("Choose and shape \(person.name)'s voice")
                }
            }
            SoundLook.label("Line \(index + 1) of \(sceneLines.count) · \(line.sceneName)")
            Text(line.text)
                .font(.system(size: 17, weight: .medium))
                .lineSpacing(4)
                .textSelection(.enabled)
                .fixedSize(horizontal: false, vertical: true)
            SoundEmotion(line: line, desk: desk, tint: tint)
                .id("inspect-emotion-" + line.uuid)
            SoundLineSounds(line: line, desk: desk, tint: tint)
                .id("inspect-sounds-" + line.uuid)

            if line.hasTake {
                SoundWave(samples: desk.wave(line.take), color: tint,
                          progress: reading ? desk.readProgress : nil)
                    .padding(.horizontal, 12).padding(.vertical, 10)
                    .frame(height: 64)
                    .background(RoundedRectangle(cornerRadius: 10).fill(tint.opacity(0.14)))
                    .contentShape(Rectangle())
                    .onTapGesture(count: 2) { desk.edit(line: line, in: project) }
                    .help("Double-click to open this take in the editor")
            } else {
                Text("Not yet heard")
                    .font(.system(size: 11)).foregroundColor(SoundLook.dim)
                    .frame(maxWidth: .infinity, minHeight: 64)
                    .overlay(RoundedRectangle(cornerRadius: 10)
                        .stroke(tint.opacity(0.55), style: StrokeStyle(lineWidth: 1, dash: [4, 3])))
            }
            HStack(spacing: 8) {
                if line.hasTake {
                    Button(desk.playing == line.take ? "Stop" : "Play take") { desk.toggle(line.take) }
                        .buttonStyle(SoundButtonStyle(kind: .solid))
                    Button("Edit") { desk.edit(line: line, in: project) }.buttonStyle(SoundButtonStyle())
                }
                Button(desk.busyLines.contains(line.uuid) ? "Voicing…" : line.hasTake ? "New take" : "Voice this line") {
                    Task { await desk.voice([line]) }
                }
                .buttonStyle(SoundButtonStyle(kind: line.hasTake ? .outline : .solid))
                .disabled(desk.isBusy)
                .help(SoundDesk.voicedOnThisMac ? SoundDesk.callNote : "One paid voice call, \(SoundDesk.price(of: [line]))")
                Menu {
                    SoundLineMenu(desk: desk, line: line, project: project)
                } label: {
                    Image(systemName: "ellipsis")
                }
                .menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize()
                .accessibilityLabel("More")
            }
            // DC-0197: two facts, apart. Who made the take there is, and who would make the next.
            Group {
                if line.hasTake { SoundTakeMaker(standing: desk.standing(of: line)) }
                SoundVoiceSource(line: line, project: project)
                if let person {
                    SoundTakeChanger(desk: desk, line: line, person: person)
                        .id("inspect-changer-" + line.uuid)
                }
            }
            HStack(spacing: 8) {
                // DC-0199: record the line yourself, or put a sound on the take it has.
                Button {
                    desk.record(line: line, in: project)
                } label: {
                    Label("Record a Take…", systemImage: "mic.fill")
                }
                .buttonStyle(SoundButtonStyle())
                .disabled(desk.isBusy)
                .help("Record this line yourself, from a microphone or a sound card. Nothing in the film changes until you use a take, and the take the line has now is kept.")
                .accessibilityIdentifier("sound-record-take")
                if line.hasTake {
                    Button {
                        desk.record(line: line, in: project, shaping: true)
                    } label: {
                        Label("Shape the Sound…", systemImage: "slider.horizontal.3")
                    }
                    .buttonStyle(SoundButtonStyle())
                    .disabled(desk.isBusy)
                    .help("Put a sound on this take: louder, cleaner, a room around it, an echo, a telephone. The take as it is now is kept, and the sound can be changed or taken off later.")
                    .accessibilityIdentifier("sound-shape-sound")
                }
            }
            HStack(spacing: 8) {
                // DC-0198: a sound file of the owner's own in place of the take.
                Button {
                    desk.chooseFile(forLine: line.uuid)
                } label: {
                    Label("Use a File…", systemImage: "doc.badge.plus")
                }
                .buttonStyle(SoundButtonStyle())
                .disabled(desk.isBusy)
                .help("Use a sound file of your own as this line's take: \(LineFile.kindsInWords). The take it has now is kept in the line's takes.")
                .accessibilityIdentifier("sound-use-file")
                Button {
                    desk.showInBubble?(line)
                } label: {
                    Label("Show in Bubble", systemImage: "bubble.left.and.bubble.right")
                }
                .buttonStyle(SoundButtonStyle())
                .help("Open this line on its bubble in the Bubble view")
                .accessibilityIdentifier("sound-show-in-bubble")
            }
            hint("The emotion is what the voice is told when the line is spoken. Drop a sound file on this panel, or on the line, to use it as the take.")
        }
    }

    // MARK: - A scene

    private func scene(_ scene: SoundScore.SceneSpan) -> some View {
        let lines = score.clips.filter { $0.line.sceneUUID == scene.id }.map(\.line)
        let notes = SoundDesk.notes(in: project, scene: scene.id)
        return Group {
            SoundPicture(path: scene.still, folder: folder, maxPixel: 720) { SoundLook.raised }
                .frame(height: 150).frame(maxWidth: .infinity)
                .clipShape(RoundedRectangle(cornerRadius: 10))
            VStack(alignment: .leading, spacing: 2) {
                Text(scene.name).font(.system(size: 18, weight: .bold))
                Text(scene.caption.isEmpty ? scene.sequence : scene.caption)
                    .font(.system(size: 11)).foregroundColor(SoundLook.soft)
            }
            meter("Lines voiced", scene.voiced, scene.lines)
            meter("Lines directed", lines.filter(\.hasDirection).count, scene.lines)
            meter("Sounds with a file", notes.filter(\.hasFile).count, notes.count)
            HStack(spacing: 8) {
                Button("Table read") { desk.open(scene: scene.id, in: .read) }
                    .buttonStyle(SoundButtonStyle(kind: .solid))
                Button("Direct") { Task { await desk.direct(lines.filter { !$0.hasDirection }, replacing: false) } }
                    .buttonStyle(SoundButtonStyle())
                    .disabled(desk.isBusy || lines.allSatisfy(\.hasDirection))
                Button("Voice") { askToVoice(lines) }
                    .buttonStyle(SoundButtonStyle())
                    .disabled(desk.isBusy || lines.allSatisfy(\.hasTake))
            }
            if !notes.isEmpty {
                SoundLook.label("Heard in this scene")
                ForEach(notes) { note in
                    Button { desk.selection = .note(note.id) } label: {
                        HStack(spacing: 8) {
                            Circle().fill(note.hasFile ? SoundLook.amber : Color.clear)
                                .overlay(Circle().stroke(Color.white.opacity(note.hasFile ? 0 : 0.4), lineWidth: 1))
                                .frame(width: 8, height: 8)
                            Text(note.description).font(.system(size: 12)).lineLimit(2).multilineTextAlignment(.leading)
                            Spacer()
                            Text(SoundDesk.kindName(note.kind)).font(.system(size: 10)).foregroundColor(SoundLook.dim)
                        }
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    // MARK: - A music track

    private func track(_ track: SoundtrackTrack) -> some View {
        let tint = Color(hex: track.color)
        return Group {
            SoundLook.label("Music track")
            SoundCommitField(prompt: "Name", value: track.name) { name in
                desk.change { try SoundDesk.updateMusic(.init(name: name), track: track.id, in: &$0) }
            }
            .font(.system(size: 18, weight: .bold))
            .id("track-name-" + track.id)
            SoundWave(samples: track.waveformSamples, color: tint)
                .padding(.horizontal, 12).padding(.vertical, 10)
                .frame(height: 64)
                .background(RoundedRectangle(cornerRadius: 10).fill(tint.opacity(0.14)))
            HStack(spacing: 8) {
                Button(desk.playing == track.audioFilePath ? "Stop" : "Play") { desk.toggle(track.audioFilePath) }
                    .buttonStyle(SoundButtonStyle(kind: .solid))
                Button("Edit") { desk.edit(track: track) }.buttonStyle(SoundButtonStyle())
                SoundChip(title: track.isMuted ? "Muted" : "Mute", isOn: track.isMuted) {
                    desk.change { try SoundDesk.updateMusic(.init(muted: !track.isMuted), track: track.id, in: &$0) }
                }
                Spacer()
                Text(SoundDesk.clock(track.duration)).font(.system(size: 11).monospacedDigit()).foregroundColor(SoundLook.soft)
            }
            slider("Level", value: track.volume, range: 0...1, shown: "\(Int((track.volume * 100).rounded()))%") { level in
                desk.change { try SoundDesk.updateMusic(.init(level: level), track: track.id, in: &$0) }
            }
            .disabled(track.isMuted)
            slider("Starts at", value: track.startTimeOffset, range: 0...max(score.span, track.startTimeOffset, 1),
                   shown: SoundDesk.clock(track.startTimeOffset)) { start in
                desk.change { try SoundDesk.updateMusic(.init(start: start.rounded()), track: track.id, in: &$0) }
            }
            slider("Fade in", value: track.fadeIn, range: 0...10, shown: String(format: "%.1f s", track.fadeIn)) { seconds in
                desk.change { try SoundDesk.updateMusic(.init(fadeIn: (seconds * 2).rounded() / 2), track: track.id, in: &$0) }
            }
            slider("Fade out", value: track.fadeOut, range: 0...10, shown: String(format: "%.1f s", track.fadeOut)) { seconds in
                desk.change { try SoundDesk.updateMusic(.init(fadeOut: (seconds * 2).rounded() / 2), track: track.id, in: &$0) }
            }
            Button("Remove from the film") {
                desk.selection = .none
                desk.change { try SoundDesk.removeMusic(track: track.id, from: &$0) }
            }
            .buttonStyle(SoundButtonStyle())
            hint("The track plays under the film from where it starts, in the Score and in Playback, coming up over its fade in and going down over its fade out. It stays at its second of the film when lines change length. Removing it leaves the file in the project folder.")
        }
    }

    // MARK: - A written sound

    private func note(_ note: SoundDesk.Note) -> some View {
        func update(_ change: SoundDesk.NoteChange) {
            desk.change { try SoundDesk.updateNote(change, note: note.id, in: &$0) }
        }
        return Group {
            SoundLook.label(note.sceneName)
            HStack(spacing: 6) {
                ForEach(SoundDesk.noteKinds, id: \.self) { kind in
                    SoundChip(title: SoundDesk.kindName(kind), isOn: note.kind.lowercased() == kind) { update(.init(kind: kind)) }
                }
            }
            SoundCommitField(prompt: "What is heard, and what it does for the moment", value: note.description,
                             axis: .vertical) { update(.init(description: $0)) }
                .font(.system(size: 16, weight: .medium))
                .lineLimit(1...6)
                .id("note-text-" + note.id)

            if note.hasFile {
                SoundWave(samples: desk.wave(note.file), color: SoundLook.amber)
                    .padding(.horizontal, 12).padding(.vertical, 10)
                    .frame(height: 64)
                    .background(RoundedRectangle(cornerRadius: 10).fill(SoundLook.amber.opacity(0.12)))
                HStack(spacing: 8) {
                    Button(desk.playing == note.file ? "Stop" : "Play") { desk.toggle(note.file) }
                        .buttonStyle(SoundButtonStyle(kind: .solid))
                    Button("Edit") { desk.edit(note: note) }.buttonStyle(SoundButtonStyle())
                    Button("Replace…") { desk.chooseSound { desk.attach($0, toNote: note.id) } }
                        .buttonStyle(SoundButtonStyle())
                    Button("Detach") { update(.init(file: "")) }.buttonStyle(SoundButtonStyle())
                }
            } else {
                Button {
                    desk.chooseSound { desk.attach($0, toNote: note.id) }
                } label: {
                    VStack(spacing: 4) {
                        Image(systemName: "waveform.badge.plus").font(.system(size: 18))
                        Text("Drop a sound file here, or click to choose one").font(.system(size: 11))
                    }
                    .foregroundColor(SoundLook.soft)
                    .frame(maxWidth: .infinity, minHeight: 78)
                    .overlay(RoundedRectangle(cornerRadius: 10)
                        .stroke(Color.white.opacity(0.3), style: StrokeStyle(lineWidth: 1, dash: [4, 3])))
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .noteDrop(desk, note)
            }
            slider("Level", value: Double(note.level), range: 0...100, shown: "\(note.level)%") { update(.init(level: Int($0.rounded()))) }
            slider("Fade in", value: note.fadeIn, range: 0...10, shown: String(format: "%.1f s", note.fadeIn)) {
                update(.init(fadeIn: ($0 * 2).rounded() / 2))
            }
            slider("Fade out", value: note.fadeOut, range: 0...10, shown: String(format: "%.1f s", note.fadeOut)) {
                update(.init(fadeOut: ($0 * 2).rounded() / 2))
            }
            HStack(spacing: 8) {
                SoundChip(title: "Loops", isOn: note.loop) { update(.init(loop: !note.loop)) }
                Spacer()
                Button("Remove") {
                    desk.selection = .scene(note.sceneUUID)
                    desk.change { try SoundDesk.removeNote(note.id, from: &$0) }
                }
                .buttonStyle(SoundButtonStyle())
            }
            // DC-0190: where it sits on the film's clock, which is where it is heard.
            if let cue = (score.beds + score.effects + score.musicCues).first(where: { $0.id == note.id }) {
                hint(note.hasFile
                     ? "Heard in Playback and in the Score from \(FilmSound.clock(cue.start)) for \(String(format: "%.1f s", cue.duration))\(note.loop ? ", looping" : ""), at its level and with its fades. Drag or trim its block on the Timeline to move it or change its length."
                     : "Its place is \(FilmSound.clock(cue.start)). With a sound file it is heard there in Playback.")
            }
        }
    }

    // MARK: - The whole film

    private var film: some View {
        let overview = SoundDesk.overview(of: project)
        return Group {
            VStack(alignment: .leading, spacing: 2) {
                Text(project.name).font(.system(size: 18, weight: .bold))
                Text("\(SoundDesk.clock(score.total)) · \(score.scenes.count) scenes")
                    .font(.system(size: 11).monospacedDigit()).foregroundColor(SoundLook.soft)
            }
            meter("Lines voiced", overview.voiced, overview.lines)
            meter("Lines directed", overview.directed, overview.lines)
            meter("Characters with a voice", overview.charactersWithVoice, overview.characters)
            meter("Sounds with a file", overview.soundNotesWithFile, overview.soundNotes)
            if !overview.gaps.isEmpty {
                SoundLook.label("Still to do")
                ForEach(overview.gaps) { gap in
                    Button { act(on: gap.kind) } label: {
                        HStack(spacing: 8) {
                            Circle().fill(SoundLook.amber).frame(width: 6, height: 6)
                            Text(gap.text).font(.system(size: 12)).multilineTextAlignment(.leading)
                            Spacer()
                            Image(systemName: "chevron.right").font(.system(size: 9, weight: .semibold)).foregroundColor(SoundLook.dim)
                        }
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("sound-gap-\(gap.kind.rawValue)")
                }
            }
            hint("Select a line, a scene, a track or a sound to work on it here.")
        }
    }

    private func act(on kind: SoundDesk.Gap.Kind) {
        switch kind {
        case .cast:
            desk.castFilter = .uncast
            desk.mode = .cast
        case .direct, .voice:
            let wanted = score.clips.first { kind == .voice ? !$0.line.hasTake : !$0.line.hasDirection }
            if let line = wanted?.line { desk.open(scene: line.sceneUUID, in: .read) }
        case .attach:
            if let note = SoundDesk.notes(in: project).first(where: { !$0.hasFile }) {
                desk.sceneID = note.sceneUUID
                desk.selection = .note(note.id)
            }
        case .music:
            desk.mode = .score
            desk.chooseSound { desk.addMusic($0) }
        }
    }

    // MARK: - Parts

    private func meter(_ title: String, _ done: Int, _ total: Int) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            HStack {
                Text(title).font(.system(size: 12))
                Spacer()
                Text(total == 0 ? "none" : "\(done) of \(total)")
                    .font(.system(size: 11).monospacedDigit()).foregroundColor(SoundLook.soft)
            }
            GeometryReader { space in
                ZStack(alignment: .leading) {
                    Capsule().fill(Color.white.opacity(0.14))
                    Capsule().fill(done >= total && total > 0 ? SoundLook.accent : SoundLook.text)
                        .frame(width: total > 0 ? space.size.width * CGFloat(done) / CGFloat(total) : 0)
                }
            }
            .frame(height: 4)
        }
        .accessibilityElement(children: .combine)
    }

    private func slider(_ title: String, value: Double, range: ClosedRange<Double>, shown: String,
                        set: @escaping (Double) -> Void) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack {
                Text(title).font(.system(size: 11)).foregroundColor(SoundLook.soft)
                Spacer()
                Text(shown).font(.system(size: 11).monospacedDigit()).foregroundColor(SoundLook.soft)
            }
            Slider(value: Binding(get: { value }, set: set), in: range)
                .controlSize(.small)
                .accessibilityLabel(title)
        }
    }

    private func hint(_ text: String) -> some View {
        Text(text).font(.system(size: 11)).foregroundColor(SoundLook.dim).lineSpacing(2)
            .fixedSize(horizontal: false, vertical: true)
            .padding(.top, 4)
    }
}
