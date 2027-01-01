//
//  SoundView.swift
//  DirectorsChair-Desktop
//
//  DC-0148 (owner 2026-12-26): the Sound section — everything a film sounds
//  like, shown as the film itself. Three views of the one project:
//
//    Score       the film in time: scene stills over lanes of voice, music,
//                ambience and effects. What is written but not yet heard is
//                a dashed outline, so the picture shows what is missing.
//    Cast        the characters as a wall of portraits, each with a voice
//                to audition and shape.
//    Table Read  a scene as a script page that can be listened to, with the
//                direction under each name and the sounds where they fall.
//
//  An inspector follows the selection, a floating transport plays, lists
//  for the sound team are under Export, and the service choices are behind
//  the gear. Nothing here keeps a second copy of anything; every action is
//  also an agent tool (SoundTools) on the same rules (SoundDesk).
//

import Combine
import SwiftUI
import DirectorsChairCore
import DirectorsChairServices
import DirectorsChairViews

struct SoundView: View {
    @EnvironmentObject var coordinator: AppCoordinator
    @EnvironmentObject var projectViewModel: ProjectViewModel
    /// N-047: what the timeline's playhead is over.
    private var playheadFollower: PlayheadFollower { coordinator.playheadFollower }
    @StateObject private var desk = SoundDeskModel()
    @StateObject private var playback = PlaybackViewModel()
    @AppStorage("sound.mode") private var storedMode = SoundMode.score.rawValue
    @State private var showSettings = false
    @State private var toVoice: [SoundDesk.Line] = []
    @State private var confirmVoicing = false

    private var project: Project { projectViewModel.project }

    var body: some View {
        let score = desk.score(of: project)
        let covered = desk.editor != nil || desk.recording != nil
        ZStack {
            section(score)
                // A cover lies over the section, but the section's tooltips
                // still came up through it wherever the pointer rested: the
                // app finds a tooltip by where the pointer is, whatever is
                // drawn on top. (The owner saw "Record this line yourself…"
                // on top of the recording screen.) So under a cover the
                // section is moved out from under the pointer. It is moved,
                // not removed, so it keeps its zoom and where it was
                // scrolled to.
                .offset(x: covered ? 30_000 : 0)
                .animation(nil, value: covered)
                .allowsHitTesting(!covered)
                .accessibilityHidden(covered)
            // A sound opened on its own covers the section until it is closed.
            if let editor = desk.editor {
                SoundEditorView(desk: desk, editor: editor, project: project)
                    .transition(.opacity)
            }
            // DC-0199: recording a take, or shaping one, covers the section too.
            if let recording = desk.recording {
                SoundRecordTake(desk: desk, recording: recording)
                    .transition(.opacity)
            }
        }
        .animation(.easeInOut(duration: 0.18), value: desk.editor == nil)
        .animation(.easeInOut(duration: 0.18), value: desk.recording == nil)
        .onDisappear { desk.recording?.close() }
        // The space bar. The app reads it before any view does and hands it
        // on by section, so it is answered here and not by a button's shortcut.
        .onReceive(NotificationCenter.default.publisher(for: .toggleSoundPlayback)) { _ in
            if let recording = desk.recording {
                recording.play()
            } else if let editor = desk.editor {
                editor.togglePlay()
            } else if desk.mode != .cast {
                play(score, sceneLines: score.clips.filter { $0.line.sceneUUID == desk.sceneID }.map(\.line))
            }
        }
        .onChange(of: desk.editor == nil) { _, closed in if !closed { playback.pause() } }
        .onChange(of: desk.recording == nil) { _, closed in
            guard !closed else { return }
            // Nothing else sounds while a take is recorded or listened to:
            // the Score's player here, and the film in Playback behind this
            // view (it stops when another player says it has started, N-047).
            playback.pause()
            NotificationCenter.default.post(name: .filmPlayerDidStart, object: desk)
        }
    }

    private func section(_ score: SoundScore) -> some View {
        VStack(spacing: 0) {
            toolbar(score)
            Rectangle().fill(SoundLook.hairline).frame(height: 1)
            // DC-0197: the voice engine in use for this film, in every tab.
            SoundEngineStrip(desk: desk, project: project, lines: score.clips.map(\.line))
            Rectangle().fill(SoundLook.hairline).frame(height: 1)
            HStack(spacing: 0) {
                ZStack(alignment: .bottom) {
                    content(score)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                    VStack(spacing: 10) {
                        toast
                        if desk.mode != .cast { transport(score) }
                    }
                    .padding(.bottom, 20)
                    // In the Table Read the transport sits under the page, clear of the scene list.
                    .padding(.leading, desk.mode == .read ? 250 : 0)
                }
                if desk.showInspector, desk.mode != .cast {
                    Rectangle().fill(SoundLook.hairline).frame(width: 1)
                    SoundInspector(desk: desk, project: project, score: score, askToVoice: ask)
                        .frame(width: 336)
                }
            }
        }
        .background(SoundLook.stage)
        .foregroundColor(SoundLook.text)
        .preferredColorScheme(.dark)
        .accessibilityIdentifier("sound-view")
        .onAppear {
            desk.mode = SoundMode(rawValue: storedMode) ?? .score
            if desk.sceneID.isEmpty {
                desk.sceneID = coordinator.selectedScene?.uuid ?? score.scenes.first(where: { $0.lines > 0 })?.id
                    ?? score.scenes.first?.id ?? ""
            }
            // Start on the scene, so the inspector has something to show.
            if desk.selection == .none, !desk.sceneID.isEmpty { desk.selection = .scene(desk.sceneID) }
            if desk.castID.isEmpty { desk.castID = project.characters.first?.characterId ?? "" }
            playback.volume = 0.9
            // From a line here straight to its bubble: the scene is opened and the bubble lit.
            desk.showInBubble = { [weak coordinator] line in
                guard let coordinator else { return }
                if let scene = SoundDesk.scene(line.sceneUUID, in: projectViewModel.project) { coordinator.selectScene(scene) }
                coordinator.navigateTo(.bubble)
                coordinator.highlightBubbleItem(id: line.uuid, type: "dialogue", sceneName: line.sceneName)
            }
            // An agent editing a sound file over MCP: draw and play the new one.
            desk.bridge.onSoundChanged = { [weak desk] path in desk?.soundChanged(path) }
        }
        // DC-0167: while the Score plays, the side panel shows the line being spoken.
        .onChange(of: playback.currentTime) { _, time in
            guard playback.isPlaying, desk.mode == .score, desk.editor == nil,
                  let clip = score.clip(at: Double(time)), desk.selection != .line(clip.line.uuid) else { return }
            desk.select(line: clip.line)
        }
        // N-047: the line under the timeline's playhead is the line shown
        // here (when the film is played from Playback, or the playhead is
        // dragged in the timeline); and a line chosen here moves the
        // playhead to it.
        .onPlayheadMoment { moment in follow(moment, in: score) }
        .onChange(of: coordinator.selectedView) { _, view in
            if view == .sound { follow(playheadFollower.moment, in: score) }
        }
        .onChange(of: desk.selection) { _, selection in
            guard coordinator.selectedView == .sound, !playback.isPlaying, !desk.isReading,
                  case .line(let id) = selection, id != playheadFollower.moment.dialogueId else { return }
            playheadFollower.seek(toItem: id)
        }
        // A click on the timeline's ruler moves this section's player too
        // (silently when it is not playing), so the Score's playhead and
        // the timeline's are the same place.
        .onReceive(playheadSeeks) { time in
            guard desk.mode == .score, desk.editor == nil, abs(playback.currentTime - time) > 0.01 else { return }
            playback.seekTo(time: time)
        }
        // While the Score plays it stays alive behind whichever view is on
        // screen, so those views can show what is playing.
        .onChange(of: playback.isPlaying) { _, playing in
            coordinator.setTransport(.sound, engaged: playing)
            // The Score's player holds the timeline only while it plays.
            // Stopped, it must not be able to move the playhead: a rebuild
            // after a new take would send it back to where this player
            // last was, under whoever is using it now.
            if !playing { playback.timelineViewModel = nil }
        }
        // Playback's film started: a table read here stops (the Score's
        // player stops by itself).
        .onReceive(NotificationCenter.default.publisher(for: .filmPlayerDidStart)) { note in
            if (note.object as AnyObject?) !== playback, (note.object as AnyObject?) !== desk { desk.stop() }
        }
        .onChange(of: desk.mode) { _, mode in
            storedMode = mode.rawValue
            playback.pause()
            desk.stop()
        }
        .task(id: clock(score)) {
            // The Score plays through Playback's own engine; give it the film as it is now.
            let wasAt = playback.currentTime
            playback.pause()
            playback.buildPlaylist(from: project, basePath: projectViewModel.projectPath?.deletingLastPathComponent())
            playback.seekTo(time: min(wasAt, playback.totalDuration))
        }
        .task(id: soundsKey(score)) {
            // DC-0190: a sound note given a file, a level, a loop or a fade is
            // heard the next time the Score passes it, without stopping the film.
            playback.refreshSounds(from: project, basePath: projectViewModel.projectPath?.deletingLastPathComponent())
        }
        .onDisappear {
            coordinator.setTransport(.sound, engaged: false)
            // Let go of the timeline first: stopping would send its playhead to the start.
            playback.timelineViewModel = nil
            playback.stop()
            desk.stop()
        }
        .alert("Voice \(toVoice.count) line\(toVoice.count == 1 ? "" : "s")?", isPresented: $confirmVoicing) {
            Button("Voice") { let lines = toVoice; Task { await desk.voice(lines) } }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("\(SoundDesk.voicedOnThisMac ? "Free: the lines are spoken by the voice model on this Mac." : "About $\(String(format: "%.2f", max(0.01, SoundDesk.voicingCost(of: toVoice)))) with the dialogue voice service.") Each line is spoken in its character's voice, following its direction. Characters without a voice are given one first.")
        }
    }

    /// N-047: shows the line the timeline's playhead is over. Not while this
    /// section is playing by itself (DC-0167 follows its own player, and a
    /// table read chooses its own line), and never by moving a player: the
    /// film may be playing from Playback, and a second player would speak
    /// over it.
    private func follow(_ moment: PlayheadMoment, in score: SoundScore) {
        guard coordinator.selectedView == .sound, desk.mode != .cast, desk.editor == nil,
              !playback.isPlaying, !desk.isReading, !PlayheadFollower.userIsTyping,
              let id = moment.dialogueId, desk.selection != .line(id),
              let clip = score.clips.first(where: { $0.id == id }) else { return }
        desk.select(line: clip.line)
        desk.revealLine = id
        // The Score's own playhead goes to the line too (silently: this player is not playing).
        if desk.mode == .score { playback.seekTo(time: CGFloat(clip.start)) }
    }

    /// Clicks and drags on the timeline's ruler, and choices made in other views.
    private var playheadSeeks: AnyPublisher<CGFloat, Never> {
        playheadFollower.timeline?.playheadSeeks.eraseToAnyPublisher() ?? Empty().eraseToAnyPublisher()
    }

    /// Changes when what Playback would play changes: takes, lengths, music.
    private func clock(_ score: SoundScore) -> String {
        let takes = score.clips.map { $0.line.hasTake ? "1" : "0" }.joined()
        let music = project.soundtracks.map { "\($0.id)\($0.startTimeOffset)\($0.volume)\($0.isMuted)" }.joined()
        return "\(score.total)|\(takes)|\(music)|\(desk.soundRevision)"
    }

    /// Changes when a sound note or a music fade changes what is heard.
    private func soundsKey(_ score: SoundScore) -> String {
        let notes = (score.beds + score.effects + score.musicCues).map {
            "\($0.id)\($0.start)\($0.duration)\($0.note.file)\($0.note.level)\($0.note.loop)\($0.note.fadeIn)\($0.note.fadeOut)"
        }.joined(separator: "|")
        let fades = project.soundtracks.map { "\($0.id)\($0.fadeIn)\($0.fadeOut)" }.joined()
        return "\(notes)|\(fades)|\(desk.soundRevision)"
    }

    private func ask(_ lines: [SoundDesk.Line]) {
        toVoice = lines.filter { !$0.hasTake }
        if !toVoice.isEmpty { confirmVoicing = true }
    }

    // MARK: - Toolbar

    private func toolbar(_ score: SoundScore) -> some View {
        let voiced = score.clips.filter { $0.line.hasTake }.count
        return HStack(spacing: 14) {
                // The same tabs as every other section: icon and name, the chosen one underlined.
                HStack(spacing: 0) {
                    ForEach(SoundMode.allCases) { mode in
                        Button {
                            desk.mode = mode
                        } label: {
                            HStack(spacing: 6) {
                                Image(systemName: mode.icon)
                                Text(mode.title)
                            }
                            .font(.subheadline)
                            .fontWeight(desk.mode == mode ? .semibold : .regular)
                            .padding(.horizontal, 20)
                            .frame(maxHeight: .infinity)
                            .background(desk.mode == mode ? Color.accentColor.opacity(0.1) : Color.clear)
                            .foregroundColor(desk.mode == mode ? .accentColor : .primary)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .overlay(alignment: .bottom) {
                            if desk.mode == mode {
                                Rectangle().fill(Color.accentColor).frame(height: 2)
                            }
                        }
                        .accessibilityIdentifier("sound-mode-\(mode.rawValue)")
                        .accessibilityAddTraits(desk.mode == mode ? [.isSelected] : [])
                    }
                }
                Spacer()
                HStack(spacing: 8) {
                    ZStack {
                        Circle().stroke(Color.white.opacity(0.14), lineWidth: 3)
                        Circle().trim(from: 0, to: score.clips.isEmpty ? 0 : CGFloat(voiced) / CGFloat(score.clips.count))
                            .stroke(SoundLook.accent, style: StrokeStyle(lineWidth: 3, lineCap: .round))
                            .rotationEffect(.degrees(-90))
                    }
                    .frame(width: 18, height: 18)
                    Text(score.clips.isEmpty ? "No dialogue yet" : "\(voiced) of \(score.clips.count) lines voiced")
                        .font(.system(size: 11).monospacedDigit())
                        .foregroundColor(SoundLook.soft)
                }
                .accessibilityElement(children: .combine)
                .accessibilityIdentifier("sound-coverage")
                Menu {
                    ForEach(SoundDesk.Report.allCases) { report in
                        Button("\(report.title)…") { desk.save(report, for: project) }
                    }
                } label: {
                    Text("Export")
                }
                .menuStyle(.borderlessButton)
                .menuIndicator(.hidden)
                .fixedSize()
                .buttonStyle(SoundButtonStyle())
                .soundTip("Lists for the sound team, as CSV: dialogue list, voice cast, music cue sheet, sound cue list")
                .accessibilityIdentifier("sound-export")
                Button { showSettings.toggle() } label: { Image(systemName: "gearshape").font(.system(size: 13)) }
                    .buttonStyle(.plain)
                    .foregroundColor(SoundLook.soft)
                    .soundTip("Which services speak, the narrator's voice, how lines are directed")
                    .accessibilityLabel("Sound settings")
                    .accessibilityIdentifier("sound-settings")
                    .popover(isPresented: $showSettings, arrowEdge: .bottom) { SoundSettingsPopover() }
                if desk.mode != .cast {
                    Button {
                        withAnimation(.easeInOut(duration: 0.2)) { desk.showInspector.toggle() }
                    } label: {
                        Image(systemName: "sidebar.right").font(.system(size: 13))
                    }
                    .buttonStyle(.plain)
                    .foregroundColor(desk.showInspector ? SoundLook.text : SoundLook.soft)
                    .soundTip(desk.showInspector ? "Hide the inspector" : "Show the inspector")
                    .accessibilityLabel("Inspector")
                }
        }
        .padding(.trailing, 20)
        .frame(height: 38)
        .background(Color(NSColor.controlBackgroundColor))
    }

    // MARK: - Content

    @ViewBuilder
    private func content(_ score: SoundScore) -> some View {
        switch desk.mode {
        case .score: SoundScoreView(desk: desk, playback: playback, project: project, score: score)
        case .cast: SoundCastView(desk: desk, project: project)
        case .read: SoundTableReadView(desk: desk, project: project, score: score, askToVoice: ask)
        }
    }

    @ViewBuilder
    private var toast: some View {
        if let text = desk.problem ?? desk.notice {
            let isProblem = desk.problem != nil
            HStack(spacing: 8) {
                Image(systemName: isProblem ? "exclamationmark.triangle.fill" : "checkmark.circle.fill")
                    .foregroundColor(isProblem ? SoundLook.amber : SoundLook.accent)
                Text(text).font(.system(size: 12)).lineLimit(3).fixedSize(horizontal: false, vertical: true)
                Button {
                    desk.problem = nil
                    desk.notice = nil
                } label: {
                    Image(systemName: "xmark").font(.system(size: 9, weight: .bold))
                }
                .buttonStyle(.plain)
                .foregroundColor(SoundLook.soft)
                .accessibilityLabel("Dismiss")
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 9)
            .frame(maxWidth: 560)
            .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 12))
            .overlay(RoundedRectangle(cornerRadius: 12).stroke(Color.white.opacity(0.14), lineWidth: 1))
            .accessibilityIdentifier(isProblem ? "sound-problem" : "sound-notice")
        }
    }

    // MARK: - Transport

    private func transport(_ score: SoundScore) -> some View {
        let sceneLines = score.clips.filter { $0.line.sceneUUID == desk.sceneID }.map(\.line)
        let missing = (desk.mode == .read || !desk.sceneID.isEmpty ? sceneLines : score.clips.map(\.line)).filter { !$0.hasTake }
        return HStack(spacing: 12) {
            if desk.mode == .read {
                Button { desk.step(-1) } label: { Image(systemName: "backward.end.fill").font(.system(size: 13)) }
                    .buttonStyle(.plain).disabled(!desk.isReading).accessibilityLabel("Previous line")
            }
            Button {
                play(score, sceneLines: sceneLines)
            } label: {
                Image(systemName: isPlaying ? "pause.fill" : "play.fill")
                    .font(.system(size: 15))
                    .foregroundColor(SoundLook.stage)
                    .frame(width: 40, height: 40)
                    .background(Circle().fill(SoundLook.text))
            }
            .buttonStyle(.plain)
            .soundTip("Play or pause (Space)")
            .accessibilityLabel(isPlaying ? "Pause" : "Play")
            .accessibilityIdentifier("sound-play")
            if desk.mode == .read {
                Button { desk.step(1) } label: { Image(systemName: "forward.end.fill").font(.system(size: 13)) }
                    .buttonStyle(.plain).disabled(!desk.isReading).accessibilityLabel("Next line")
            }
            VStack(alignment: .leading, spacing: 2) {
                Text(transportTitle(score, sceneLines: sceneLines))
                    .font(.system(size: 12, weight: .semibold)).lineLimit(1)
                Text(transportDetail(score, sceneLines: sceneLines))
                    .font(.system(size: 10).monospacedDigit()).foregroundColor(SoundLook.soft).lineLimit(1)
            }
            .frame(minWidth: 170, alignment: .leading)
            Spacer(minLength: 8)
            if desk.directing || !desk.busyLines.isEmpty {
                ProgressView().controlSize(.small)
                Text(progressText).font(.system(size: 11)).foregroundColor(SoundLook.soft)
                if !desk.busyLines.isEmpty {
                    Button("Stop") { desk.batch.cancel() }.buttonStyle(SoundButtonStyle(round: true))
                }
            } else if !missing.isEmpty {
                Button("Voice \(missing.count) missing line\(missing.count == 1 ? "" : "s") · \(SoundDesk.price(of: missing))") {
                    ask(missing)
                }
                .buttonStyle(SoundButtonStyle(kind: .tinted, round: true))
                .requiresTier(.creator, feature: "Voice all dialogue")
                .accessibilityIdentifier("sound-voice-missing")
            }
        }
        .padding(.leading, 8)
        .padding(.trailing, 10)
        .frame(width: 640, height: 56)
        .background(.ultraThinMaterial, in: Capsule())
        .overlay(Capsule().stroke(Color.white.opacity(0.14), lineWidth: 1))
        .shadow(color: .black.opacity(0.5), radius: 20, y: 12)
    }

    private var isPlaying: Bool { desk.mode == .score ? (playback.isPlaying || desk.isReading) : desk.isReading }

    private func play(_ score: SoundScore, sceneLines: [SoundDesk.Line]) {
        if isPlaying {
            playback.pause()
            desk.stop()
            return
        }
        if desk.mode == .score, !playback.playlistItems.isEmpty {
            desk.stop()
            // N-047: the Score's player moves the timeline's playhead too, so
            // every other view can show what is playing.
            playback.timelineViewModel = playheadFollower.timeline
            playheadFollower.timeline?.playheadActive = true
            playback.play()
        } else {
            // The read: this scene's lines one after another, its ambience underneath.
            let ambience = SoundDesk.notes(in: project, scene: desk.sceneID, kind: "ambient").first(where: \.hasFile)
            var from: String?
            if case .line(let id) = desk.selection { from = id }
            // A table read and the film never sound together (N-047).
            NotificationCenter.default.post(name: .filmPlayerDidStart, object: desk)
            desk.read(sceneLines, from: from, under: ambience)
        }
    }

    private func transportTitle(_ score: SoundScore, sceneLines: [SoundDesk.Line]) -> String {
        if desk.isReading, let index = sceneLines.firstIndex(where: { $0.uuid == desk.readingLine }) {
            return "Line \(index + 1) of \(sceneLines.count) · \(sceneLines[index].character)"
        }
        if desk.mode == .score { return score.scene(at: Double(playback.currentTime))?.name ?? project.name }
        return score.scenes.first { $0.id == desk.sceneID }?.name ?? "Choose a scene"
    }

    private func transportDetail(_ score: SoundScore, sceneLines: [SoundDesk.Line]) -> String {
        if desk.mode == .score, !desk.isReading {
            return "\(SoundDesk.clock(Double(playback.currentTime))) of \(SoundDesk.clock(score.total))"
        }
        let voiced = sceneLines.filter(\.hasTake).count
        return desk.isReading ? "Lines without a voice are skipped" : "\(voiced) of \(sceneLines.count) lines voiced"
    }

    private var progressText: String {
        if desk.directing { return "Reading the scene…" }
        if case .running(let done, let total, let character) = desk.batch.state {
            return "Voicing \(done + 1) of \(total) · \(character)"
        }
        return "Voicing…"
    }
}

/// Behind the gear: which services speak, the narrator, how lines are directed.
struct SoundSettingsPopover: View {
    @AppStorage(AIFunction.speech.preferenceKey) private var speechService = "google"
    @AppStorage(AIFunction.voiceReplies.preferenceKey) private var replyVoice = "gemini"
    @AppStorage(AIFunction.text.preferenceKey) private var textService = "google"
    @AppStorage("pref.voice.directFromScene") private var directFirst = true
    @AppStorage(StorytellerVoice.voiceKey) private var narrator = ""

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Sound settings").font(.system(size: 13, weight: .semibold))
            row("Dialogue voices", "Speaks every character's lines") {
                Picker("Dialogue voices", selection: $speechService) {
                    ForEach(AIProviderCatalog.options(for: .speech)) { Text($0.displayName).tag($0.wireId) }
                }
                .accessibilityIdentifier("sound-speech-service")
            }
            row("Narrator", "Tells the story in Playback's Storyteller mode") {
                Picker("Narrator", selection: $narrator) {
                    Text("\(VoiceCasting.label(StorytellerVoice.defaultVoice)) (standard)").tag("")
                    Section("Women") {
                        ForEach(VoiceCasting.femaleVoices.filter { $0 != StorytellerVoice.defaultVoice }, id: \.self) {
                            Text(VoiceCasting.label($0)).tag($0)
                        }
                    }
                    Section("Men") { ForEach(VoiceCasting.maleVoices, id: \.self) { Text(VoiceCasting.label($0)).tag($0) } }
                }
                .accessibilityIdentifier("sound-narrator")
            }
            row("Assistant replies", "Reads the assistant's answers aloud") {
                Picker("Assistant replies", selection: $replyVoice) {
                    ForEach(AIProviderCatalog.options(for: .voiceReplies)) { Text($0.displayName).tag($0.wireId) }
                }
                .accessibilityIdentifier("sound-reply-voice")
            }
            Divider()
            Toggle(isOn: $directFirst) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Direct each line from its scene before voicing").font(.system(size: 12))
                    Text(directionLine).font(.system(size: 11)).foregroundColor(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .toggleStyle(.switch)
            .controlSize(.small)
            .accessibilityIdentifier("sound-direct-first")
        }
        .padding(18)
        .frame(width: 420)
    }

    /// Who writes the directions, and why it is not the model on this Mac.
    private var directionLine: String {
        let chosen = AIProvider(rawValue: textService) ?? .google
        let writer = DialogueDeliveryDirector.provider(chosen: chosen)
        let name = AIProviderCatalog.options(for: .text).first { $0.wireId == writer.rawValue }?.displayName
            ?? writer.rawValue.capitalized
        let base = "\(name) reads the scene and decides how every line is spoken. A direction already on a line is kept."
        return chosen == .onDevice ? base + " The text model on this Mac is not used for this." : base
    }

    private func row<Content: View>(_ title: String, _ detail: String, @ViewBuilder _ control: () -> Content) -> some View {
        HStack(spacing: 10) {
            VStack(alignment: .leading, spacing: 1) {
                Text(title).font(.system(size: 12, weight: .medium))
                Text(detail).font(.system(size: 11)).foregroundColor(.secondary)
            }
            Spacer()
            control().labelsHidden().frame(width: 170)
        }
    }
}

extension Notification.Name {
    /// The space bar was pressed while the Sound section is showing.
    static let toggleSoundPlayback = Notification.Name("toggleSoundPlayback")
}
