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
        // One undo step of its own, named, whatever screen is in front.
        projectViewModel.commit(copy, undoName: "Agent Change")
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

    // MARK: - Pictures and the Assistant's tools for agents (DC-0173)

    func makeShotPicture(_ shot: String) async throws -> String {
        guard let projectViewModel, projectViewModel.hasProject, let file = projectFile else {
            throw SoundDesk.Problem("No project is open.")
        }
        let project = projectViewModel.project
        let scenes = project.sequences.flatMap(\.scenes)
        guard let scene = scenes.first(where: { $0.shots.contains { $0.uuid == shot } }),
              let found = scene.shots.first(where: { $0.uuid == shot }) else {
            throw SoundDesk.Problem("There is no shot with the id “\(shot)”.")
        }
        let made = try await ShotPictureMaker.make(
            found, in: scene, characters: project.characters, locations: project.locations, props: project.props,
            allShots: scenes.flatMap(\.shots), projectFile: file)
        try edit { project in
            for s in project.sequences.indices {
                for c in project.sequences[s].scenes.indices {
                    for i in project.sequences[s].scenes[c].shots.indices where project.sequences[s].scenes[c].shots[i].uuid == shot {
                        project.sequences[s].scenes[c].shots[i].previewImage = made.path
                    }
                }
            }
        }
        return made.path
    }

    // MARK: - Reference pictures for agents (DC-0174)

    func referencePictures(all: Bool) -> [ReferencePictureJob] {
        guard let project else { return [] }
        return ReferencePictureMaker.jobs(in: project, folder: projectFolder, all: all)
    }

    func makeReferencePicture(_ job: ReferencePictureJob) async throws -> String {
        guard let projectViewModel, projectViewModel.hasProject, let file = projectFile else {
            throw SoundDesk.Problem("No project is open.")
        }
        let project = projectViewModel.project
        switch job.kind {
        case "character":
            // The Assistant's tool is the app's one way to draw a base picture.
            guard let character = project.characters.first(where: { $0.id == job.owner }) else {
                throw SoundDesk.Problem("\(job.name) is no longer in the project.")
            }
            let arguments = try JSONSerialization.data(withJSONObject: [
                "character": character.name, "angles": ["base"], "regenerate": true] as [String: Any])
            _ = try await runAssistantTool("generate_character_images", arguments: arguments)
            return projectViewModel.project.characters.first(where: { $0.id == job.owner })?.baseImage ?? ""
        case "location":
            guard let location = project.locations.first(where: { $0.id == job.owner }) else {
                throw SoundDesk.Problem("\(job.name) is no longer in the project.")
            }
            if job.item != "primary", (location.primaryImage ?? "").isEmpty {
                throw SoundDesk.Problem("\(location.name) has no primary picture yet. Make that first: the others are drawn from it.")
            }
            let arguments = try JSONSerialization.data(withJSONObject: [
                "location": location.name, "variations": [job.item]] as [String: Any])
            _ = try await runAssistantTool("generate_location_images", arguments: arguments)
            let now = projectViewModel.project.locations.first(where: { $0.id == job.owner })
            return job.item == "primary" ? (now?.primaryImage ?? "")
                : (now?.images.last(where: { $0.hasSuffix("/\(job.item).png") }) ?? "")
        default:
            do {
                let made = try await ReferencePictureMaker.make(job, in: project, projectFile: file)
                try edit { made.store(&$0) }
                return made.path
            } catch let problem as ReferencePictureMaker.Problem {
                throw SoundDesk.Problem(problem.errorDescription ?? "The picture could not be made.")
            }
        }
    }

    func assistantTools() -> [AssistantToolInfo] {
        let registry = AssistantActionFactory.makeRegistry(projectViewModel: projectViewModel, coordinator: coordinator)
        return registry.toolDefinitions.compactMap { definition in
            guard let action = registry.action(named: definition.name) else { return nil }
            let does: String
            switch action.risk {
            case .readOnly: does = "reads"
            case .mutating: does = "changes"
            case .spending: does = "spends"
            }
            let parameters = (try? JSONEncoder().encode(definition.parameters)).flatMap { try? EditValue.parse($0) } ?? .object([:])
            return AssistantToolInfo(name: definition.name, summary: definition.description, does: does,
                                     plan: action.minimumTier.rawValue, parameters: parameters)
        }
    }

    func runAssistantTool(_ name: String, arguments: Data) async throws -> String {
        guard let projectViewModel, projectViewModel.hasProject else { throw SoundDesk.Problem("No project is open.") }
        let registry = AssistantActionFactory.makeRegistry(projectViewModel: projectViewModel, coordinator: coordinator)
        guard let action = registry.action(named: name) else { throw SoundDesk.Problem("The Assistant has no tool “\(name)”.") }
        // The same two steps the app's chat takes, without the approval card between them.
        _ = try action.validate(argumentsData: arguments)
        // What it changes is one named undo step, like every other change an agent makes.
        return try await projectViewModel.namingCommits("Agent Change") {
            try await action.execute(argumentsData: arguments).resultForModel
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

    func soundChanged(_ path: String) {
        onSoundChanged?(path)
        // DC-0198: a line's take was rewritten where it stood, so the
        // project itself did not change. Playback stays alive behind the
        // other views while the film is on and holds the takes it loaded:
        // it takes in a change made while it was away only when told of
        // one. The quietest event says so (Script and Bubble do not redraw).
        if path.hasPrefix(SoundDesk.takeFolder + "/") { coordinator?.notifyProjectChanged(.shots) }
    }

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
    static func voiceSource(of line: Line, in project: Project? = nil) -> LocalVoiceSource {
        let engine = LocalVoiceEngine.shared
        return LocalVoiceSource.of(
            text: line.text, service: AIProviderSelection.shared.wireId(for: .speech),
            price: voicingPrice(of: [line], onThisMac: false),
            preferred: LocalVoiceCatalog.selected(),
            downloaded: engine.downloadedModels.filter { LocalVoiceCatalog.option(id: $0).map(LocalVoiceEngine.canRun) ?? false },
            copying: project.map { isCopied(line, in: $0) } ?? false,
            online: OnlineVoiceModel.chosen(for: .google))
    }

    /// DC-0197: which voice engine would speak these lines now, counted
    /// from them. `onTheServer`: Google's voice models as the server
    /// lists them, nil when it has not answered.
    static func engineInUse(for lines: [Line], in project: Project, onTheServer: [String]?) -> VoiceEngineInUse {
        let service = AIProviderSelection.shared.wireId(for: .speech)
        let preferred = LocalVoiceCatalog.selected()
        let downloaded = localModels
        let online = OnlineVoiceModel.chosen(for: .google)
        let sources = lines.map { line in
            LocalVoiceSource.of(text: line.text, service: service, price: "", preferred: preferred, downloaded: downloaded,
                                copying: service == "device" && isCopied(line, in: project), online: online)
        }
        return VoiceEngineInUse.of(sources: sources, service: service,
                                   downloaded: LocalVoiceCatalog.options.filter { downloaded.contains($0.id) },
                                   online: online, onTheServer: onTheServer)
    }

    /// DC-0195: what one of Google's Gemini 3.8 voice models is given for
    /// a line: the direction beside the words, and the words with any
    /// sounds marked in them. nil when another model speaks.
    static func toldOnline(for line: Line, in project: Project) -> String? {
        guard AIProviderSelection.shared.wireId(for: .speech) == "google",
              let model = OnlineVoiceModel.chosen(for: .google), OnlineVoiceModel.readsInlineSounds(model) else { return nil }
        let request = SoundTools.onlineRequest(for: line, in: project, model: model)
        let voice = request.voiceName.map { "voice \($0)" }
        let direction = request.styleDirection.map { "direction: \($0)" } ?? "no direction"
        let sounds = InlineSounds.sounds(in: request.text)
        let marks = sounds.isEmpty ? nil : "sounds: " + sounds.map { "<\($0)>" }.joined(separator: " ")
        return [voice, direction, marks].compactMap { $0 }.joined(separator: " · ")
    }

    /// DC-0165: whether this line would be spoken by copying its character's chosen voice.
    static func isCopied(_ line: Line, in project: Project) -> Bool {
        guard voicedOnThisMac else { return false }
        let person = characterIndex(line.character, in: project).map { project.characters[$0] }
        return VoiceChoice.isCopied(person, text: line.text, projectFolder: VoiceChoice.openProjectFolder(),
                                    copies: LocalVoiceEngine.shared.copiesVoices)
    }

    private static var localModels: Set<String> {
        LocalVoiceEngine.shared.downloadedModels.filter { LocalVoiceCatalog.option(id: $0).map(LocalVoiceEngine.canRun) ?? false }
    }

    /// What the model on this Mac will be told for a line: the voice built
    /// from the character and the line's emotion (Qwen3-TTS), or the
    /// language voice and emotion tag (svara-TTS). nil when the line is
    /// voiced online or cannot be voiced here yet.
    static func told(for line: Line, in project: Project) -> String? {
        if let online = toldOnline(for: line, in: project) { return online }
        if isCopied(line, in: project) {
            let emotion = LocalVoicePrompt.emotion(for: SoundTools.localRequest(for: line, in: project))
            return "Copies \(line.character)'s chosen voice." + (emotion.map { " This line is spoken: \($0)." } ?? "")
        }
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
