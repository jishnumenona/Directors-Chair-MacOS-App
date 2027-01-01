// DirectorsChairServices/Speech/LocalVoiceEngine.swift
//
// DC-0158: dialogue voiced on this Mac. One engine holds the downloads
// (one folder and one "ready" marker per model, the LocalImageEngine
// pattern), decides which model speaks a line, and hands the line to that
// model's runner. The runners are seams: real MLX only works inside the
// app bundle (the metallib rule), so tests put scripted runners in.

import Foundation
#if arch(arm64)
import Hub
#endif

/// Speech made on this Mac: a WAV file's bytes for a request.
public protocol OnDeviceSpeechGenerating: Sendable {
    func speak(_ request: SpeechGenerationRequest) async throws -> Data
}

/// What a runner hands back: samples between -1 and 1.
public struct LocalVoiceAudio: Sendable {
    public var samples: [Float]
    public var sampleRate: Int
    public init(samples: [Float], sampleRate: Int) {
        self.samples = samples
        self.sampleRate = sampleRate
    }
}

/// Runs Qwen3-TTS Voice Design from a folder of weights.
public protocol QwenVoiceRunning: Sendable {
    func speak(text: String, language: String, instruct: String, seed: UInt64?,
               weightsDirectory: URL) async throws -> LocalVoiceAudio
    func unload() async
}

/// Runs Qwen3-TTS voice copying from a folder of weights: the line in the
/// voice of a reference take.
public protocol QwenVoiceCopying: Sendable {
    func speak(text: String, language: String, referenceSamples: [Float], referenceSampleRate: Int,
               referenceText: String, instruct: String?, seed: UInt64,
               weightsDirectory: URL) async throws -> LocalVoiceAudio
    func unload() async
}

/// Runs svara-TTS from a folder of weights and its sound decoder's folder.
public protocol SvaraVoiceRunning: Sendable {
    func speak(text: String, voice: String, seed: UInt64?,
               weightsDirectory: URL, codecDirectory: URL) async throws -> LocalVoiceAudio
    func unload() async
}

public final class LocalVoiceEngine: OnDeviceSpeechGenerating, @unchecked Sendable {

    public static let shared = LocalVoiceEngine()

    /// The model runners. nil means this build cannot run that model, and
    /// the settings say so instead of offering a broken choice.
    nonisolated(unsafe) public static var qwenRunner: (any QwenVoiceRunning)? = LocalVoiceRunners.qwen
    nonisolated(unsafe) public static var svaraRunner: (any SvaraVoiceRunning)? = LocalVoiceRunners.svara
    nonisolated(unsafe) public static var qwenCopyRunner: (any QwenVoiceCopying)? = LocalVoiceRunners.qwenCopy

    /// Whether a copied voice is also told the line's emotion. The model
    /// was not trained to take one this way; measured, it keeps the voice.
    nonisolated(unsafe) public static var copiedVoiceIsToldTheEmotion = true

    /// Called before a voice model is loaded: other heavy programs on this
    /// Mac let go of their memory first (the voice changer's, DC-0196).
    nonisolated(unsafe) public static var makeRoom: @Sendable () async -> Void = {
        await SeedVCWorker.shared.stopUnlessBusy()
    }

    /// Reads a reference take: mono samples between -1 and 1, and their rate.
    nonisolated(unsafe) public static var readReference: @Sendable (URL) throws -> LocalVoiceAudio = LocalVoiceSound.read

    /// Free space kept beyond the download itself.
    public static let downloadHeadroomBytes: Int64 = 2_000_000_000

    private let lock = NSLock()
    private var progress: [String: Double] = [:]
    private var downloads: [String: Task<Void, Error>] = [:]
    private var tail: Task<Void, Never>?
    private var resident: LocalVoiceModel.Kind?
    private let storageRoot: URL
    private let defaults: UserDefaults
    private var idle: LocalModelIdleRelease!

    public init(storageRoot: URL? = nil, defaults: UserDefaults = .standard) {
        self.storageRoot = storageRoot ?? FileManager.default
            .urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("DirectorsChair/VoiceModels", isDirectory: true)
        self.defaults = defaults
        self.idle = LocalModelIdleRelease { [weak self] token in
            await self?.releaseIfIdle(token)
        }
    }

    private func withLock<T>(_ body: () -> T) -> T {
        lock.lock(); defer { lock.unlock() }
        return body()
    }

    // MARK: - On disk

    private func marker(_ model: LocalVoiceModel) -> URL {
        storageRoot.appendingPathComponent(".ready-\(model.id.replacingOccurrences(of: "/", with: "_"))")
    }

    /// Where a repository's files are once downloaded (the Hub's layout).
    public func directory(of repository: String) -> URL {
        storageRoot.appendingPathComponent("models", isDirectory: true)
            .appendingPathComponent(repository, isDirectory: true)
            .resolvingSymlinksInPath()
    }

    public func isDownloaded(_ model: LocalVoiceModel) -> Bool {
        FileManager.default.fileExists(atPath: marker(model).path)
    }

    public var downloadedModels: Set<String> {
        Set(LocalVoiceCatalog.options.filter(isDownloaded).map(\.id))
    }

    public func freeDiskBytes() -> Int64 {
        var probe = storageRoot
        while !FileManager.default.fileExists(atPath: probe.path), probe.pathComponents.count > 1 {
            probe.deleteLastPathComponent()
        }
        let values = try? probe.resourceValues(forKeys: [.volumeAvailableCapacityForImportantUsageKey])
        return values?.volumeAvailableCapacityForImportantUsage ?? 0
    }

    // MARK: - State

    /// Whether this build can run the model at all.
    public static func canRun(_ model: LocalVoiceModel) -> Bool {
        switch model.kind {
        case .qwenVoiceDesign: return qwenRunner != nil
        case .svara: return svaraRunner != nil
        case .qwenVoiceCopy: return qwenCopyRunner != nil
        }
    }

    /// Whether a line with a chosen voice would be spoken in it: the
    /// copying model is here and can run.
    public var copiesVoices: Bool { Self.canRun(LocalVoiceCatalog.qwenCopy) && isDownloaded(LocalVoiceCatalog.qwenCopy) }

    public func availability(of model: LocalVoiceModel) -> InsightAvailability {
        #if arch(arm64)
        guard Self.canRun(model) else {
            return .unavailable(reason: "\(model.displayName) cannot run in this version of the app.")
        }
        if isDownloaded(model) { return .ready }
        if let progress = withLock({ progress[model.id] }) { return .downloading(progress: progress) }
        return .needsDownload(expectedBytes: model.approxBytes)
        #else
        return .unavailable(reason: "Voices on this Mac need Apple silicon.")
        #endif
    }

    /// Ready when any model is: that is enough to voice some lines.
    public func availability() -> InsightAvailability {
        let states = LocalVoiceCatalog.options.map(availability(of:))
        if states.contains(.ready) { return .ready }
        for state in states { if case .downloading = state { return state } }
        return states.first ?? .unavailable(reason: "No voice model.")
    }

    // MARK: - Download and removal

    /// Downloads a model and what it needs. Safe to call again: a model
    /// already here returns at once, a download in flight is joined.
    public func prepare(_ model: LocalVoiceModel) async throws {
        #if arch(arm64)
        if isDownloaded(model) { return }
        let needed = model.approxBytes + Self.downloadHeadroomBytes
        let free = freeDiskBytes()
        if free < needed { throw StoryboardEngineError.insufficientDisk(neededBytes: needed, freeBytes: free) }

        let task: Task<Void, Error> = withLock {
            if let running = downloads[model.id] { return running }
            progress[model.id] = 0
            let started = Task { [weak self] in
                guard let self else { return }
                let hub = HubApi(downloadBase: self.storageRoot)
                let total = Double(max(1, model.approxBytes))
                var before = 0.0
                for repository in model.repositories {
                    let share = Double(repository.approxBytes) / total
                    let done = before
                    _ = try await hub.snapshot(from: repository.id, matching: ["*"]) { [weak self] step in
                        self?.withLock { self?.progress[model.id] = min(1, done + step.fractionCompleted * share) }
                    }
                    try Task.checkCancellation()
                    before += share
                }
                try FileManager.default.createDirectory(at: self.storageRoot, withIntermediateDirectories: true)
                try Data().write(to: self.marker(model))
            }
            downloads[model.id] = started
            return started
        }
        defer { withLock { downloads[model.id] = nil; progress[model.id] = nil } }
        do {
            try await task.value
        } catch is CancellationError {
            throw StoryboardEngineError.cancelled
        } catch let error as StoryboardEngineError {
            throw error
        } catch {
            if task.isCancelled { throw StoryboardEngineError.cancelled }
            throw StoryboardEngineError.downloadFailed(String(describing: error))
        }
        #else
        throw LocalVoiceError.notOnThisMac
        #endif
    }

    /// Stops a download in flight. What has arrived stays, so starting
    /// again carries on from there.
    public func cancelDownload(of model: LocalVoiceModel) {
        withLock { downloads[model.id] }?.cancel()
    }

    /// Removes a model's files from this Mac. The marker goes first, so a
    /// half-removed model never reads as ready.
    public func remove(_ model: LocalVoiceModel) async {
        cancelDownload(of: model)
        let files = FileManager.default
        try? files.removeItem(at: marker(model))
        await unload(model.kind)
        for repository in model.repositories {
            let folder = directory(of: repository.id)
            try? files.removeItem(at: folder)
            let owner = folder.deletingLastPathComponent()
            if let left = try? files.contentsOfDirectory(atPath: owner.path), left.isEmpty {
                try? files.removeItem(at: owner)
            }
        }
    }

    // MARK: - Speaking

    public func speak(_ request: SpeechGenerationRequest) async throws -> Data {
        #if arch(arm64)
        let model: LocalVoiceModel
        let usable = downloadedModels.filter { id in LocalVoiceCatalog.download(id: id).map(Self.canRun) ?? false }
        if let wanted = request.localVoiceModel, let asked = LocalVoiceCatalog.download(id: wanted) {
            // The caller named the model: choosing a voice is done with the describing one.
            guard usable.contains(asked.id) else {
                throw LocalVoiceError.failed("\(asked.displayName) is not downloaded. Download it in Settings › AI Services, under On this Mac.")
            }
            model = asked
        } else if request.voiceReference != nil, copiesVoices, LocalVoiceScript.indianLanguage(of: request.text) == nil {
            // DC-0165: a character with a chosen voice is spoken in it,
            // whichever model is set for everyone else. (A line in an
            // Indian script still goes to the model that speaks it.)
            model = LocalVoiceCatalog.qwenCopy
        } else {
            switch LocalVoiceCatalog.model(for: request.text, preferred: LocalVoiceCatalog.selected(in: defaults),
                                           downloaded: usable.filter { LocalVoiceCatalog.option(id: $0) != nil }) {
            case .success(let chosen): model = chosen
            case .failure(let refusal): throw refusal
            }
        }
        // One line at a time: two models in memory at once, or two jobs on
        // one, is how a Mac runs out of memory.
        return try await inTurn { [self] in
            idle.begin()
            defer { idle.end() }
            let loaded = withLock({ resident })
            if let loaded, loaded != model.kind { await unload(loaded) }
            // A model is about to be loaded: the voice changer's program lets go first (DC-0196).
            if loaded != model.kind { await Self.makeRoom() }
            withLock { resident = model.kind }
            let audio: LocalVoiceAudio
            do {
                audio = try await LocalModelActivity.perform("Voicing dialogue on this Mac") {
                    switch model.kind {
                    case .qwenVoiceDesign:
                        guard let runner = Self.qwenRunner else { throw LocalVoiceError.notOnThisMac }
                        return try await runner.speak(
                            text: request.text.trimmingCharacters(in: .whitespacesAndNewlines),
                            language: LocalVoiceScript.qwenLanguage(of: request.text),
                            instruct: LocalVoicePrompt.qwenInstruct(for: request),
                            seed: LocalVoicePrompt.seed(for: request),
                            weightsDirectory: directory(of: model.id))
                    case .qwenVoiceCopy:
                        guard let runner = Self.qwenCopyRunner, let reference = request.voiceReference else {
                            throw LocalVoiceError.notOnThisMac
                        }
                        let take: LocalVoiceAudio
                        do { take = try Self.readReference(reference.file) } catch {
                            throw LocalVoiceError.failed("the character's chosen voice could not be read (\(reference.file.lastPathComponent))")
                        }
                        let seconds = Double(take.samples.count) / Double(max(1, take.sampleRate))
                        guard seconds <= LocalVoiceReference.longestSeconds + 0.05 else {
                            throw LocalVoiceError.failed("the character's chosen voice is \(Int(seconds)) seconds long; the most that can be copied is \(Int(LocalVoiceReference.longestSeconds))")
                        }
                        let emotion = Self.copiedVoiceIsToldTheEmotion ? LocalVoicePrompt.emotion(for: request) : nil
                        return try await runner.speak(
                            text: request.text.trimmingCharacters(in: .whitespacesAndNewlines),
                            language: LocalVoiceScript.qwenLanguage(of: request.text),
                            referenceSamples: take.samples, referenceSampleRate: take.sampleRate,
                            referenceText: reference.text,
                            instruct: emotion.map { "This line is spoken: \($0)." },
                            seed: LocalVoicePrompt.seed(for: request),
                            weightsDirectory: directory(of: model.id))
                    case .svara:
                        guard let runner = Self.svaraRunner else { throw LocalVoiceError.notOnThisMac }
                        return try await runner.speak(
                            text: LocalVoicePrompt.svaraText(for: request),
                            voice: LocalVoicePrompt.svaraVoice(for: request),
                            seed: LocalVoicePrompt.seed(for: request),
                            weightsDirectory: directory(of: model.id),
                            codecDirectory: directory(of: LocalVoiceCatalog.svaraCodec))
                    }
                }
            } catch let error as LocalVoiceError {
                throw error
            } catch {
                throw LocalVoiceError.failed(String(describing: error))
            }
            guard audio.samples.contains(where: { abs($0) > 0.001 }) else { throw LocalVoiceError.empty }
            let spoken = LocalVoiceSound.trimmed(audio.samples, sampleRate: audio.sampleRate)
            let sound = LocalVoiceSound.wav(samples: LocalVoiceSound.audible(spoken), sampleRate: audio.sampleRate)
            // DC-0197: this is the one place that knows which model spoke.
            TakeMakers.remember(TakeMakers.onThisMac(model, request: request), for: sound)
            return sound
        }
        #else
        throw LocalVoiceError.notOnThisMac
        #endif
    }

    /// Lets go of the model in memory, after any line being spoken. It is
    /// loaded again when the next line needs it.
    public func release() async {
        _ = try? await inTurn { [self] in
            if let loaded = withLock({ resident }) { await unload(loaded) }
        }
    }

    /// Runs jobs one after another, in the order they were asked for.
    private func inTurn<T: Sendable>(_ job: @escaping @Sendable () async throws -> T) async throws -> T {
        let task: Task<T, Error> = withLock {
            let previous = tail
            let mine = Task<T, Error> {
                await previous?.value
                return try await job()
            }
            tail = Task { _ = try? await mine.value }
            return mine
        }
        return try await task.value
    }

    private func unload(_ kind: LocalVoiceModel.Kind) async {
        switch kind {
        case .qwenVoiceDesign: await Self.qwenRunner?.unload()
        case .svara: await Self.svaraRunner?.unload()
        case .qwenVoiceCopy: await Self.qwenCopyRunner?.unload()
        }
        withLock { if resident == kind { resident = nil } }
    }

    private func releaseIfIdle(_ token: LocalModelIdleRelease.Token) async {
        guard idle.isCurrent(token), let loaded = withLock({ resident }) else { return }
        await unload(loaded)
    }
}

/// The runners this build ships. Filled in where the model code lives.
enum LocalVoiceRunners {
    static var qwen: (any QwenVoiceRunning)? {
        #if arch(arm64)
        return QwenVoiceRunner()
        #else
        return nil
        #endif
    }
    static var qwenCopy: (any QwenVoiceCopying)? {
        #if arch(arm64)
        return QwenVoiceCopyRunner()
        #else
        return nil
        #endif
    }
    static var svara: (any SvaraVoiceRunning)? {
        #if arch(arm64)
        return SvaraVoiceRunner()
        #else
        return nil
        #endif
    }
}

#if arch(arm64)
/// Qwen3-TTS Voice Design on MLX. Making one touches no MLX state.
struct QwenVoiceRunner: QwenVoiceRunning {
    private let core = QwenVoiceCore()

    func speak(text: String, language: String, instruct: String, seed: UInt64?,
               weightsDirectory: URL) async throws -> LocalVoiceAudio {
        // The app's cache limit: without it the footprint runs 1-1.5 GB higher.
        MLXMemoryPolicy.apply()
        let spoken = try await core.speak(text: text, language: language, instruct: instruct,
                                          seed: seed, weightsDirectory: weightsDirectory)
        MLXMemoryPolicy.releaseCache()
        return LocalVoiceAudio(samples: spoken.samples, sampleRate: spoken.sampleRate)
    }

    func unload() async { await core.unload() }
}

/// Qwen3-TTS voice copying on MLX, with its own model in memory. Making
/// one touches no MLX state.
struct QwenVoiceCopyRunner: QwenVoiceCopying {
    private let core = QwenVoiceCore()

    func speak(text: String, language: String, referenceSamples: [Float], referenceSampleRate: Int,
               referenceText: String, instruct: String?, seed: UInt64,
               weightsDirectory: URL) async throws -> LocalVoiceAudio {
        MLXMemoryPolicy.apply()
        let samples = try await core.speak(text: text, language: language, referenceSamples: referenceSamples,
                                           referenceSampleRate: referenceSampleRate, referenceText: referenceText,
                                           instruct: instruct, seed: seed, modelDirectory: weightsDirectory)
        MLXMemoryPolicy.releaseCache()
        return LocalVoiceAudio(samples: samples, sampleRate: 24_000)
    }

    func unload() async { await core.unload() }
}

/// svara-TTS on MLX. Making one touches no MLX state (the metallib rule).
struct SvaraVoiceRunner: SvaraVoiceRunning {
    private let core = SvaraVoiceCore()

    func speak(text: String, voice: String, seed: UInt64?,
               weightsDirectory: URL, codecDirectory: URL) async throws -> LocalVoiceAudio {
        MLXMemoryPolicy.apply()
        let spoken = try await core.speak(text: text, voice: voice, seed: seed,
                                          weightsDirectory: weightsDirectory, codecDirectory: codecDirectory)
        return LocalVoiceAudio(samples: spoken.samples, sampleRate: spoken.sampleRate)
    }

    func unload() async { await core.unload() }
}
#endif
