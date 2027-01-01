//
//  SoundDeskModel.swift
//  DirectorsChair-Desktop
//
//  DC-0148: what the Sound section's three views share — which view and
//  what is selected, what is playing, what is being made — and the actions
//  that reach the project through the bridge.
//

import AppKit
import AVFoundation
import SwiftUI
import UniformTypeIdentifiers
import DirectorsChairCore
import DirectorsChairServices
import DirectorsChairViews

enum SoundMode: String, CaseIterable, Identifiable {
    case score, cast, read
    var id: String { rawValue }

    var title: String {
        switch self {
        case .score: return "Score"
        case .cast: return "Cast"
        case .read: return "Table Read"
        }
    }

    var icon: String {
        switch self {
        case .score: return "waveform"
        case .cast: return "person.2.fill"
        case .read: return "text.bubble.fill"
        }
    }
}

enum SoundSelection: Equatable {
    case none
    case line(String)
    case scene(String)
    case track(String)
    case note(String)
}

enum SoundCastFilter: String, CaseIterable, Identifiable {
    case everyone, speaking, uncast
    var id: String { rawValue }
    var title: String {
        switch self {
        case .everyone: return "Everyone"
        case .speaking: return "Speaking parts"
        case .uncast: return "No voice yet"
        }
    }
}

@MainActor
final class SoundDeskModel: NSObject, ObservableObject, AVAudioPlayerDelegate {
    @Published var mode: SoundMode = .score
    @Published var selection: SoundSelection = .none
    /// The scene the Table Read shows and the Score highlights.
    @Published var sceneID = ""
    /// Cast: the character being cast.
    @Published var castID = ""
    @Published var castFilter: SoundCastFilter = .everyone
    @Published var showInspector = true
    /// Score: points per second of film.
    @Published var zoom: Double = 16

    /// Lines whose take is being made.
    @Published private(set) var busyLines: Set<String> = []
    @Published private(set) var directing = false
    /// The lines whose emotion is being written from their scene right now.
    @Published private(set) var directingLines: Set<String> = []
    /// The character whose voice is being auditioned, and in which voice.
    @Published private(set) var auditioning = ""
    /// What is playing: a project-relative path, or "audition:<voice>".
    @Published private(set) var playing = ""
    @Published var problem: String?
    @Published var notice: String?

    // The table read: takes spoken one after another.
    @Published private(set) var isReading = false
    @Published private(set) var readingLine = ""
    /// N-047: the line to bring into view on the table-read page because
    /// the timeline's playhead reached it.
    @Published var revealLine = ""
    /// 0…1 through the line being read.
    @Published private(set) var readProgress: Double = 0
    private var readQueue: [SoundDesk.Line] = []
    private var readIndex = 0
    private var readTimer: Timer?

    /// Waveforms of sounds in the project, by project-relative path.
    @Published private(set) var waves: [String: [Float]] = [:]
    private var wavesAsked: Set<String> = []

    /// The sound open in the waveform editor, if one is.
    @Published private(set) var editor: SoundEditorModel?
    /// DC-0199: "Record a take" or "Shape the sound", while its screen is open.
    @Published var recording: RecordTakeDesk?
    /// What is asked before one sound goes on a character's other lines.
    @Published var soundForAll: SoundForAll?
    /// The microphone, the player and the rest of what the recording screen
    /// works with. Replaceable, so a test never opens a real microphone.
    var recordingParts: () -> RecordTakeDesk.Parts = { .real() }
    /// Counts sounds changed on disk, so players re-read them.
    @Published private(set) var soundRevision = 0

    /// Opens a line in the Bubble view, on its bubble (set by the section, which knows the app).
    var showInBubble: ((SoundDesk.Line) -> Void)?

    let batch = DialogueVoicingBatch()
    let bridge = AppSoundBridge.shared
    private var player: AVAudioPlayer?
    private var bed: AVAudioPlayer?

    // The film's layout is worked out again only when the script or the
    // music changes, not on every redraw.
    private var scored: (sequences: [DirectorsChairCore.Sequence], music: [SoundtrackTrack], speed: Int?, takes: Int, score: SoundScore)?
    private var takesLooked = Date.distantPast
    private var takesStamp = 0

    func score(of project: Project) -> SoundScore {
        // A line lasts as long as its voice take (DC-0171), and a take can be
        // re-made without the project changing: look at the files, at most
        // once a second.
        let folder = bridge.projectFolder
        if Date().timeIntervalSince(takesLooked) > 1 {
            takesStamp = TakeLengths.shared.stamp(of: project, folder: folder)
            takesLooked = Date()
        }
        if let scored, scored.sequences == project.sequences, scored.music == project.soundtracks,
           scored.speed == project.readingSpeedWPM, scored.takes == takesStamp { return scored.score }
        let made = SoundScore(project: project, folder: folder)
        scored = (project.sequences, project.soundtracks, project.readingSpeedWPM, takesStamp, made)
        return made
    }

    var isBusy: Bool { !busyLines.isEmpty || directing || !auditioning.isEmpty }

    /// Takes being changed into a character's reference voice (DC-0196).
    struct VoiceChangeProgress: Equatable {
        /// The character's id.
        var character: String
        var done: Int
        var all: Int
        /// Asked to stop: the take in hand is finished, no other is started.
        var stopping = false
    }
    @Published private(set) var voiceChange: VoiceChangeProgress?
    private var stopVoiceChange = false

    // MARK: - Changing the project

    /// Applies a change through the bridge; a refusal shows as the problem line.
    func change(_ work: (inout Project) throws -> Void) {
        do {
            try bridge.edit(work)
            problem = nil
        } catch {
            problem = error.localizedDescription
        }
    }

    func select(line: SoundDesk.Line) {
        selection = .line(line.uuid)
        sceneID = line.sceneUUID
    }

    func open(scene id: String, in mode: SoundMode) {
        sceneID = id
        selection = .scene(id)
        self.mode = mode
    }

    // MARK: - The waveform editor

    /// Opens a sound on its own, to look at, play and change.
    func edit(_ target: SoundEditTarget) {
        guard !target.path.isEmpty, let folder = bridge.projectFolder else { return }
        stop()
        do {
            editor = try SoundEditorModel(target: target, folder: folder)
            problem = nil
        } catch {
            problem = "That sound could not be opened: \(error.localizedDescription)"
        }
    }

    func edit(line: SoundDesk.Line, in project: Project) {
        edit(SoundEditTarget(kind: .line(line.uuid), path: line.take,
                             title: "\(line.character) · “\(line.text.prefix(48))\(line.text.count > 48 ? "…" : "")”",
                             subtitle: "Voice take · \(line.sceneName)",
                             tint: project.soundCharacter(named: line.character)?.color ?? "#8a8a8a", text: line.text))
    }

    func edit(track: SoundtrackTrack) {
        edit(SoundEditTarget(kind: .track(track.id), path: track.audioFilePath, title: track.name,
                             subtitle: "Music track", tint: track.color))
    }

    func edit(note: SoundDesk.Note) {
        edit(SoundEditTarget(kind: .note(note.id), path: note.file, title: note.description,
                             subtitle: "\(SoundDesk.kindName(note.kind)) · \(note.sceneName)", tint: "#E8B339"))
    }

    /// Opens a line's take again after it was replaced (a take chosen, a part joined in).
    func reopen(line uuid: String) {
        guard let project = bridge.project, let line = SoundDesk.lines(in: project).first(where: { $0.uuid == uuid }),
              line.hasTake else { closeEditor(); return }
        soundChanged(line.take)
        edit(line: line, in: project)
    }

    func closeEditor() {
        editor?.stop()
        editor = nil
    }

    /// A sound was rewritten on disk: draw and play the new one.
    func soundChanged(_ path: String) {
        forgetWave(path)
        soundRevision += 1
        takesLooked = .distantPast
    }

    // MARK: - Waveforms

    /// The waveform of a sound in the project; nil until it has been read.
    func wave(_ path: String) -> [Float]? {
        guard !path.isEmpty else { return nil }
        if let known = waves[path] { return known }
        guard !wavesAsked.contains(path), let folder = bridge.projectFolder else { return nil }
        wavesAsked.insert(path)
        let url = folder.appendingPathComponent(path)
        Task.detached(priority: .utility) {
            let samples = (try? WaveformExtractor.extract(from: url, sampleCount: 96).samples) ?? []
            await MainActor.run { self.waves[path] = samples }
        }
        return nil
    }

    private func forgetWave(_ path: String) {
        waves[path] = nil
        wavesAsked.remove(path)
        // A sound was made again: who made it is read again too.
        standings.removeAll()
    }

    // MARK: - Who made a take, and who would make the next (DC-0197)

    private var standings: [String: (take: String, looked: Date, standing: TakeMakers.Standing)] = [:]

    /// Who made the take a line plays now, as it was written beside the
    /// sound. Read from the files at most every two seconds a line.
    func standing(of line: SoundDesk.Line) -> TakeMakers.Standing {
        guard line.hasTake else { return .noTake }
        if let known = standings[line.uuid], known.take == line.take, Date().timeIntervalSince(known.looked) < 2 {
            return known.standing
        }
        let standing = TakeMakers.standing(of: line, projectFolder: bridge.projectFolder)
        standings[line.uuid] = (line.take, Date(), standing)
        return standing
    }

    private var engine: (key: String, looked: Date, engine: VoiceEngineInUse)?

    /// Which voice engine would speak the film's lines now. `key` is the
    /// settings it depends on; it is counted again when they change, and
    /// at most every two seconds otherwise.
    func engineInUse(lines: [SoundDesk.Line], project: Project, key: String, onTheServer: [String]?) -> VoiceEngineInUse {
        let whole = "\(key)|\(lines.count)"
        if let engine, engine.key == whole, Date().timeIntervalSince(engine.looked) < 2 { return engine.engine }
        let counted = SoundDesk.engineInUse(for: lines, in: project, onTheServer: onTheServer)
        engine = (whole, Date(), counted)
        return counted
    }

    // MARK: - Listening

    func toggle(_ relativePath: String) {
        if playing == relativePath { stop(); return }
        guard !relativePath.isEmpty, let folder = bridge.projectFolder else { return }
        stop()
        do {
            try start(AVAudioPlayer(contentsOf: folder.appendingPathComponent(relativePath)), as: relativePath)
        } catch {
            problem = "That sound could not be played: \(error.localizedDescription)"
        }
    }

    private func start(_ made: AVAudioPlayer, as name: String) {
        made.delegate = self
        made.play()
        player = made
        playing = name
    }

    /// Stops whatever this section is playing, the table read included.
    func stop() {
        readTimer?.invalidate()
        readTimer = nil
        isReading = false
        readingLine = ""
        readProgress = 0
        readQueue = []
        player?.stop()
        player = nil
        bed?.stop()
        bed = nil
        playing = ""
    }

    nonisolated func audioPlayerDidFinishPlaying(_ player: AVAudioPlayer, successfully flag: Bool) {
        Task { @MainActor in
            if self.isReading {
                self.readNext(after: self.readIndex)
            } else {
                self.playing = ""
            }
        }
    }

    // MARK: - The table read

    /// Reads lines aloud in order from one of them, skipping lines without a
    /// take. A looping sound file (an ambience) can run underneath.
    func read(_ lines: [SoundDesk.Line], from uuid: String? = nil, under ambience: SoundDesk.Note? = nil) {
        stop()
        guard lines.contains(where: \.hasTake) else {
            problem = "None of these lines has a voice yet."
            return
        }
        readQueue = lines
        isReading = true
        if let ambience, ambience.hasFile, let folder = bridge.projectFolder,
           let loop = try? AVAudioPlayer(contentsOf: folder.appendingPathComponent(ambience.file)) {
            loop.numberOfLoops = -1
            loop.volume = Float(ambience.level) / 100 * 0.35
            loop.play()
            bed = loop
        }
        let first = uuid.flatMap { id in lines.firstIndex { $0.uuid == id } } ?? 0
        readNext(after: first - 1)
        readTimer = Timer.scheduledTimer(withTimeInterval: 0.05, repeats: true) { [weak self] _ in
            Task { @MainActor in
                guard let self, let player = self.player, player.duration > 0 else { return }
                self.readProgress = player.currentTime / player.duration
            }
        }
    }

    private func readNext(after index: Int) {
        guard isReading, let folder = bridge.projectFolder else { return }
        var next = index + 1
        while next < readQueue.count {
            let line = readQueue[next]
            if line.hasTake, let made = try? AVAudioPlayer(contentsOf: folder.appendingPathComponent(line.take)) {
                readIndex = next
                readingLine = line.uuid
                readProgress = 0
                selection = .line(line.uuid)
                start(made, as: line.take)
                return
            }
            next += 1
        }
        stop()
    }

    /// Moves the read one voiced line back or forward.
    func step(_ direction: Int) {
        guard isReading else { return }
        var next = readIndex + direction
        while next >= 0, next < readQueue.count, !readQueue[next].hasTake { next += direction }
        guard next >= 0, next < readQueue.count else { return }
        player?.stop()
        readNext(after: next - 1)
    }

    // MARK: - Making

    /// Voices lines one after another, each in its character's voice.
    func voice(_ lines: [SoundDesk.Line]) async {
        guard !lines.isEmpty else { return }
        stop()
        let ids = lines.map(\.uuid)
        busyLines.formUnion(ids)
        // A line is voiced with its emotion: one that has no direction gets one from its scene first.
        directing = true
        let directed = await bridge.directMissing(lines: ids)
        directing = false
        let result = await bridge.voice(lines: ids, batch: batch)
        busyLines.subtract(ids)
        batch.reset()
        for line in lines { forgetWave(SoundDesk.takeFolder + "/\(line.uuid).wav") }
        if result.failed > 0 || result.voiced == 0 {
            problem = result.problem ?? "No line could be voiced."
        } else {
            problem = nil
            let wrote = directed?.written ?? 0
            notice = "\(result.voiced) line\(result.voiced == 1 ? "" : "s") voiced"
                + (wrote > 0 ? ", \(wrote) direction\(wrote == 1 ? "" : "s") written first" : "")
        }
    }

    // MARK: - Changing voices (DC-0196)

    /// Changes a character's takes into their reference voice, one after
    /// another. Each take it was made from is kept in the line's takes.
    /// With `again`, takes already in the voice are changed once more.
    func changeVoice(of person: Character, in project: Project, again: Bool = false) async {
        guard voiceChange == nil, let folder = bridge.projectFolder else { return }
        let lines = VoiceChangerTakes.linesToChange(of: person, in: project, projectFolder: folder, again: again)
        guard !lines.isEmpty else {
            notice = "Every take of \(person.name)'s is already in the reference voice."
            return
        }
        stop()
        stopVoiceChange = false
        let ids = lines.map(\.uuid)
        busyLines.formUnion(ids)
        voiceChange = VoiceChangeProgress(character: person.characterId, done: 0, all: lines.count)
        let result = await VoiceChangeRun.change(
            lines: lines, of: person, bridge: bridge,
            progress: { [weak self] done, _ in self?.voiceChange?.done = done },
            shouldStop: { [weak self] in self?.stopVoiceChange ?? true })
        busyLines.subtract(ids)
        voiceChange = nil
        if result.changed == 0 {
            problem = result.problem ?? "No take could be changed."
        } else {
            problem = result.failed > 0 ? result.problem : nil
            notice = "\(result.summary) to \(person.name)'s reference voice"
        }
    }

    /// The take in hand is finished; no other is started.
    func stopChangingVoice() {
        stopVoiceChange = true
        voiceChange?.stopping = true
    }

    /// Makes the take each of a character's lines had before its voice was
    /// changed the take in use again.
    func restoreVoice(of person: Character, in project: Project) {
        guard voiceChange == nil else { return }
        stop()
        let result = VoiceChangeRun.restore(lines: SoundDesk.lines(in: project, character: person.name, filter: .voiced), bridge: bridge)
        if let trouble = result.problem, result.restored == 0 {
            problem = trouble
        } else {
            problem = result.problem
            notice = result.restored == 0 ? "None of \(person.name)'s lines plays a changed take."
                : "\(result.restored) take\(result.restored == 1 ? "" : "s") of \(person.name)'s put back as \(result.restored == 1 ? "it was" : "they were")"
        }
    }

    func direct(_ lines: [SoundDesk.Line], replacing: Bool) async {
        guard !lines.isEmpty else { return }
        directing = true
        directingLines = Set(lines.map(\.uuid))
        let result = await bridge.direct(lines: Set(lines.map(\.uuid)), replacing: replacing)
        directing = false
        directingLines = []
        if result.written == 0 {
            problem = result.problem ?? "No direction was written: these lines already have one."
        } else {
            problem = result.problem
            notice = "\(result.written) direction\(result.written == 1 ? "" : "s") written"
        }
    }

    /// Speaks one of the character's own lines in a voice, without keeping it.
    func audition(_ character: Character, voice: String, project: Project) async {
        stop()
        let sample = SoundDesk.lines(in: project, character: character.name).first
        var candidate = character
        candidate.voice = voice.isEmpty ? nil : voice
        let request = DialogueVoicer.request(
            text: sample?.text ?? "Hello. My name is \(character.name).", characterName: character.name,
            tags: sample?.tags ?? [], delivery: sample?.delivery, character: candidate,
            provider: AIProviderSelection.shared.provider(for: .speech))
        let name = "audition:\(character.characterId):\(voice)"
        auditioning = name
        defer { auditioning = "" }
        do {
            try start(AVAudioPlayer(data: await bridge.generate(request)), as: name)
            problem = nil
        } catch {
            problem = "The audition could not be made: \(error.localizedDescription)"
        }
    }

    // MARK: - Files

    func addMusic(_ file: URL) {
        do {
            let track = try bridge.importMusic(from: file)
            change { SoundDesk.addMusic(track, to: &$0) }
            selection = .track(track.id)
        } catch {
            problem = "“\(file.lastPathComponent)” could not be added: \(error.localizedDescription)"
        }
    }

    /// Gives a sound note the file that realises it.
    func attach(_ file: URL, toNote id: String) {
        bringIn(file, named: id, folder: SoundDesk.noteFolder) { path in
            self.forgetWave(path)
            self.change { try SoundDesk.updateNote(.init(file: path), note: id, in: &$0) }
        }
    }

    /// DC-0198: a sound file of the owner's own (an actor's recording, a
    /// take made elsewhere) becomes the take a line plays. The take it had
    /// is kept among the line's takes; the file given is only read.
    func useRecording(_ file: URL, forLine id: String) {
        let accessing = file.startAccessingSecurityScopedResource()
        defer { if accessing { file.stopAccessingSecurityScopedResource() } }
        stop()
        do {
            let used = try LineFileRun.use(file, line: id, bridge: bridge)
            soundChanged(used.path)
            problem = nil
            notice = "“\(file.lastPathComponent)” is this line's take now."
                + (used.kept == nil ? "" : " The take it had is kept in the line's takes.")
        } catch {
            problem = error.localizedDescription
        }
    }

    /// Asks for a sound file for a line and uses it as the take (DC-0198).
    func chooseFile(forLine id: String) {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = LineFile.kinds.compactMap { UTType(filenameExtension: $0) }
        panel.allowsMultipleSelection = false
        panel.canChooseDirectories = false
        panel.message = "Choose a sound file to use as this line's take. The take it has now is kept."
        panel.prompt = "Use File"
        if panel.runModal() == .OK, let url = panel.url { useRecording(url, forLine: id) }
    }

    // MARK: - The voice changer, from one line (DC-0197)

    /// Changes this one line's take into its character's reference voice:
    /// the same path the Cast uses, so the take it is made from is kept.
    func changeTake(of line: SoundDesk.Line, by person: Character) async {
        guard voiceChange == nil else { return }
        stop()
        stopVoiceChange = false
        busyLines.insert(line.uuid)
        voiceChange = VoiceChangeProgress(character: person.characterId, done: 0, all: 1)
        let result = await VoiceChangeRun.change(
            lines: [line], of: person, bridge: bridge,
            progress: { [weak self] done, _ in self?.voiceChange?.done = done },
            shouldStop: { [weak self] in self?.stopVoiceChange ?? true })
        busyLines.remove(line.uuid)
        voiceChange = nil
        standings.removeAll()
        if result.changed == 0 {
            problem = result.problem ?? "The take could not be changed."
        } else {
            problem = nil
            notice = "This take is in \(person.name)'s reference voice now. The take it was made from is kept."
        }
    }

    /// Makes the take this line had before its voice was changed the take in use again.
    func restoreTake(of line: SoundDesk.Line) {
        guard voiceChange == nil else { return }
        stop()
        let result = VoiceChangeRun.restore(lines: [line], bridge: bridge)
        standings.removeAll()
        if result.restored == 0 {
            problem = result.problem ?? "This line does not play a changed take."
        } else {
            problem = nil
            notice = "The take from before the voice change is in use again."
        }
    }

    private func bringIn(_ file: URL, named name: String, folder: String, then use: (String) -> Void) {
        guard let project = bridge.projectFolder else {
            problem = "Save the project first, so the sound file has somewhere to go."
            return
        }
        let accessing = file.startAccessingSecurityScopedResource()
        defer { if accessing { file.stopAccessingSecurityScopedResource() } }
        do {
            use(try SoundDesk.bringIn(file, named: name, folder: folder, projectFolder: project))
        } catch {
            problem = "“\(file.lastPathComponent)” could not be used: \(error.localizedDescription)"
        }
    }

    /// Asks for a sound file and hands it over.
    func chooseSound(_ use: (URL) -> Void) {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.audio]
        panel.allowsMultipleSelection = false
        if panel.runModal() == .OK, let url = panel.url { use(url) }
    }

    /// Asks where to save a list and writes it there.
    func save(_ report: SoundDesk.Report, for project: Project) {
        let panel = NSSavePanel()
        panel.nameFieldStringValue = "\(project.name) - \(report.fileName)"
        panel.allowedContentTypes = [.commaSeparatedText]
        if let folder = bridge.projectFolder {
            panel.directoryURL = folder.appendingPathComponent("exports", isDirectory: true)
        }
        guard panel.runModal() == .OK, let url = panel.url else { return }
        do {
            try SoundDesk.report(report, for: project).write(to: url, atomically: true, encoding: .utf8)
            notice = "Saved \(url.lastPathComponent)"
            problem = nil
        } catch {
            problem = "The list could not be saved: \(error.localizedDescription)"
        }
    }
}
