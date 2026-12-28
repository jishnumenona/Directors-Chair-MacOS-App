//
//  AppSoundBridge.swift
//  DirectorsChair-Desktop
//
//  DC-0148: the one door through which sound work changes the open
//  project. The Sound section and the agent's sound tools (SoundTools, over
//  MCP) both go through it, so a voice cast on screen and one cast by an
//  agent are the same change: applied to the live project, marked unsaved,
//  announced to the rest of the app, and mirrored to the Timeline's copy of
//  the music tracks.
//

import Foundation
import DirectorsChairCore
import DirectorsChairServices
import DirectorsChairViews

/// Brings a music file into a project: copies it under
/// `assets/audio/soundtracks/` and reads its length and waveform. Used by
/// the Timeline, the Sound section and the agent's tools, so all three make
/// the same track.
enum SoundtrackImporter {
    static let folder = "assets/audio/soundtracks"
    static let colors = ["#00BCD4", "#E91E63", "#4CAF50", "#FF9800", "#9C27B0", "#03A9F4"]

    static func makeTrack(from url: URL, projectFile: URL, existing: Int) throws -> SoundtrackTrack {
        let accessing = url.startAccessingSecurityScopedResource()
        defer { if accessing { url.stopAccessingSecurityScopedResource() } }

        let waveform = try WaveformExtractor.extract(from: url)
        let directory = projectFile.deletingLastPathComponent().appendingPathComponent(folder)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let id = UUID().uuidString
        let fileName = "\(id).\(url.pathExtension.isEmpty ? "mp3" : url.pathExtension)"
        try FileManager.default.copyItem(at: url, to: directory.appendingPathComponent(fileName))
        return SoundtrackTrack(
            id: id, name: url.deletingPathExtension().lastPathComponent,
            audioFilePath: "\(folder)/\(fileName)", startTimeOffset: 0, duration: waveform.duration,
            volume: 1.0, color: colors[existing % colors.count], isMuted: false,
            waveformSamples: waveform.samples, sortOrder: existing)
    }
}

@MainActor
final class AppSoundBridge: SoundProjectBridge {
    static let shared = AppSoundBridge()

    private weak var projectViewModel: ProjectViewModel?
    private weak var timelineViewModel: TimelineViewModel?
    private weak var coordinator: AppCoordinator?

    /// The voice and text calls, replaceable so tests never touch the network.
    var generate: DialogueVoicer.Generate = { request in
        try await AIServiceClient.shared.generateSpeech(request).audioData
    }
    var write: DialogueDeliveryRunner.Write = DialogueDeliveryRunner.live

    func configure(projectViewModel: ProjectViewModel, timelineViewModel: TimelineViewModel?, coordinator: AppCoordinator?) {
        self.projectViewModel = projectViewModel
        self.timelineViewModel = timelineViewModel
        self.coordinator = coordinator
    }

    var project: Project? {
        guard let projectViewModel, projectViewModel.hasProject else { return nil }
        return projectViewModel.project
    }

    var projectFile: URL? { projectViewModel?.projectPath }
    /// The open project's own model, for steps that cast voices before a voice call.
    var voicingProject: ProjectViewModel? { projectViewModel }
    var projectFolder: URL? { projectFile?.deletingLastPathComponent() }

    func edit(_ change: (inout Project) throws -> Void) throws {
        guard let projectViewModel, projectViewModel.hasProject else {
            throw SoundDesk.Problem("No project is open.")
        }
        var copy = projectViewModel.project
        try change(&copy)
        guard copy != projectViewModel.project else { return }
        let musicChanged = copy.soundtracks != projectViewModel.project.soundtracks
        projectViewModel.project = copy
        projectViewModel.isDirty = true
        if musicChanged { timelineViewModel?.soundtrackTracks = copy.soundtracks }
        coordinator?.notifyProjectChanged(.general)
    }

    func save() async throws {
        guard let projectViewModel, projectViewModel.hasProject else { throw SoundDesk.Problem("No project is open.") }
        projectViewModel.isDirty = true     // a save that fails must not read as saved
        await projectViewModel.saveSilently()
        if projectViewModel.isDirty {
            throw SoundDesk.Problem("The project could not be saved: its file is missing or cannot be written.")
        }
    }

    func importMusic(from file: URL) throws -> SoundtrackTrack {
        guard let projectFile else { throw SoundDesk.Problem("The project has not been saved yet.") }
        return try SoundtrackImporter.makeTrack(from: file, projectFile: projectFile,
                                                existing: project?.soundtracks.count ?? 0)
    }

    func direct(lines: Set<String>, replacing: Bool) async -> SoundDirectingResult {
        guard let projectViewModel else { return SoundDirectingResult(written: 0, scenes: 0, problem: "No project is open.") }
        let provider = DialogueDeliveryDirector.provider(chosen: AIProviderSelection.shared.provider(for: .text))
        let outcome = await DialogueDeliveryRunner.direct(lines: lines, in: projectViewModel, provider: provider,
                                                          replacing: replacing, write: write)
        if outcome.written > 0 {
            projectViewModel.isDirty = true
            coordinator?.notifyProjectChanged(.script)
        }
        return SoundDirectingResult(written: outcome.written, scenes: outcome.scenes, problem: outcome.firstError)
    }

    /// Before voicing: a direction for each of these lines that has none,
    /// unless the user turned that off. Nil when nothing was asked for.
    func directMissing(lines: [String]) async -> SoundDirectingResult? {
        guard let projectViewModel,
              let outcome = await DialogueVoicer.directIfNeeded(Set(lines), in: projectViewModel, write: write),
              outcome.scenes > 0 else { return nil }
        if outcome.written > 0 {
            projectViewModel.isDirty = true
            coordinator?.notifyProjectChanged(.script)
        }
        return SoundDirectingResult(written: outcome.written, scenes: outcome.scenes, problem: outcome.firstError)
    }

    func perform(line: String, phrase: String?, direction: String, count: Int) async throws -> [SoundTake] {
        var words: Range<Int>?
        if let phrase, !phrase.trimmingCharacters(in: .whitespaces).isEmpty {
            guard let text = project.flatMap({ SoundDesk.lines(in: $0).first { $0.uuid == line }?.text }),
                  let found = SoundWords.find(phrase, in: text) else {
                throw SoundDesk.Problem("The words “\(phrase)” are not in that line.")
            }
            words = found
        }
        return try await SoundDirector.perform(line: line, words: words, direction: direction,
                                               note: phrase.map { "\(direction) on “\($0)”" } ?? direction,
                                               count: count, bridge: self)
    }

    func useTake(_ take: String, line: String, phrase: String?) throws -> String {
        var words: Range<Int>?
        if let phrase, !phrase.trimmingCharacters(in: .whitespaces).isEmpty {
            guard let text = project.flatMap({ SoundDesk.lines(in: $0).first { $0.uuid == line }?.text }),
                  let found = SoundWords.find(phrase, in: text) else {
                throw SoundDesk.Problem("The words “\(phrase)” are not in that line.")
            }
            words = found
        }
        return try SoundDirector.use(take: take, line: line, words: words, bridge: self)
    }

    /// Told to the Sound section when it is on screen (set by it).
    var onSoundChanged: ((String) -> Void)?

    func soundChanged(_ path: String) { onSoundChanged?(path) }

    func voice(lines: [String]) async -> SoundVoicingResult {
        await voice(lines: lines, batch: DialogueVoicingBatch())
    }

    /// Voices lines through a batch the caller can watch and cancel.
    func voice(lines: [String], batch: DialogueVoicingBatch) async -> SoundVoicingResult {
        guard let projectViewModel else { return SoundVoicingResult(voiced: 0, failed: 0, skipped: lines.count, problem: "No project is open.") }
        let known = Dictionary(uniqueKeysWithValues: SoundDesk.lines(in: projectViewModel.project).map { ($0.uuid, $0) })
        let plan = DialogueVoicingPlan(
            lines: lines.compactMap { known[$0] }.map {
                DialogueVoicingLine(uuid: $0.uuid, character: $0.character, text: $0.text, hasAudio: $0.hasTake)
            },
            alreadyVoiced: 0)
        let summary = await batch.run(plan: plan, projectViewModel: projectViewModel,
                                      provider: AIProviderSelection.shared.provider(for: .speech), generate: generate)
        if summary.generated > 0 {
            projectViewModel.isDirty = true
            coordinator?.notifyProjectChanged(.script)
        }
        return SoundVoicingResult(voiced: summary.generated, failed: summary.failed,
                                  skipped: summary.skipped + (lines.count - plan.lines.count), problem: summary.firstError)
    }
}

extension SoundDesk {
    /// Whether dialogue is voiced by a downloaded model on this Mac (DC-0158).
    static var voicedOnThisMac: Bool { AIProviderSelection.shared.provider(for: .speech) == .onDevice }

    /// "about $0.06" or "free on this Mac", for the voice service in use.
    static func price(of lines: [Line], takes: Int = 1) -> String {
        voicingPrice(of: lines, takes: takes, onThisMac: voicedOnThisMac)
    }

    /// The model that will speak a line with the settings as they are.
    static func voiceSource(of line: Line) -> LocalVoiceSource {
        let engine = LocalVoiceEngine.shared
        return LocalVoiceSource.of(
            text: line.text, service: AIProviderSelection.shared.wireId(for: .speech),
            price: voicingPrice(of: [line], onThisMac: false),
            preferred: LocalVoiceCatalog.selected(),
            downloaded: engine.downloadedModels.filter { LocalVoiceCatalog.option(id: $0).map(LocalVoiceEngine.canRun) ?? false })
    }

    private static var localModels: Set<String> {
        LocalVoiceEngine.shared.downloadedModels.filter { LocalVoiceCatalog.option(id: $0).map(LocalVoiceEngine.canRun) ?? false }
    }

    /// What the model on this Mac will be told for a line: the voice built
    /// from the character and the line's emotion (Qwen3-TTS), or the
    /// language voice and emotion tag (svara-TTS). nil when the line is
    /// voiced online or cannot be voiced here yet.
    static func told(for line: Line, in project: Project) -> String? {
        guard voicedOnThisMac,
              case .success(let model) = LocalVoiceCatalog.model(for: line.text, preferred: LocalVoiceCatalog.selected(),
                                                                 downloaded: localModels) else { return nil }
        let request = SoundTools.localRequest(for: line, in: project)
        switch model.kind {
        case .qwenVoiceDesign: return LocalVoicePrompt.qwenInstruct(for: request)
        case .svara:
            let tag = LocalVoicePrompt.svaraTag(for: LocalVoicePrompt.emotion(for: request))
            return LocalVoicePrompt.svaraVoice(for: request) + (tag.map { " · emotion \($0)" } ?? " · no emotion tag")
        case .qwenVoiceCopy: return nil
        }
    }

    /// How a character's voice is described to Qwen3-TTS, before any
    /// line's emotion is added.
    static func voiceDescription(of person: Character, in project: Project) -> String {
        let line = Line(uuid: "", sceneUUID: "", sceneName: "", character: person.name, text: "", tags: [], delivery: "", take: "")
        return LocalVoicePrompt.qwenInstruct(for: SoundTools.localRequest(for: line, in: project))
    }

    /// The line under a character's name: their cast voice online, or how
    /// the model on this Mac makes it.
    static func voiceCaption(of person: Character) -> String {
        guard voicedOnThisMac else {
            return VoiceCasting.isCast(person) ? "Voice: \(VoiceCasting.label(VoiceCasting.catalogName(person.voice ?? "")))" : "No voice yet"
        }
        let model = LocalVoiceCatalog.selected()
        return model.kind == .qwenVoiceDesign ? "Voice: \(model.displayName), from their description"
                                              : "Voice: \(model.displayName), a \(person.gender.lowercased() == "male" ? "man's" : "woman's") voice"
    }

    /// "One paid voice call" or "Spoken on this Mac, free".
    static var callNote: String { voicedOnThisMac ? "Spoken on this Mac, free" : "One paid voice call" }
}
