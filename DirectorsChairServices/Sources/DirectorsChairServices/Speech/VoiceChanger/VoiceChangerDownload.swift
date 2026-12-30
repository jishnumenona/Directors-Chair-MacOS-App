// DirectorsChairServices/Speech/VoiceChanger/VoiceChangerDownload.swift
//
// DC-0196 (phase 2): Seed-VC downloaded by the app, so that a Mac with no
// Seed-VC on it gets a working voice changer from one button.
//
// Seed-VC is a GPL-3.0 Python program. The app does not contain it: it
// fetches it from its public source and runs it as a separate program
// (SeedVCWorker). Five things are fetched, in order, into one folder under
// Application Support, each checked before the next begins:
//
//   1. an installer (uv, a single program) with a known checksum;
//   2. Seed-VC's program at one commit, every file checked against a list,
//      then two corrections for Apple silicon applied to it;
//   3. a Python of its own and the packages Seed-VC needs, each package
//      file checked against the checksum it was resolved with;
//   4. the weights of its 44.1 kHz voice model, each checked;
//   5. a test: one short take changed with what was just installed.
//
// Every step leaves a mark when it is finished, so stopping, quitting or a
// lost connection costs only the step in hand: starting again skips what
// is done. Everything that touches the network or starts a program goes
// through a seam, so the tests need neither.

import Foundation

// MARK: - What is fetched

/// One file of the model's weights.
public struct SeedVCWeight: Equatable, Sendable {
    /// The repository it is published in, as "owner/name".
    public var repository: String
    public var file: String
    /// The folder under the Seed-VC folder where that repository is kept.
    public var cache: String
    public var bytes: Int64
    public var sha256: String

    public init(repository: String, file: String, cache: String, bytes: Int64, sha256: String) {
        self.repository = repository
        self.file = file
        self.cache = cache
        self.bytes = bytes
        self.sha256 = sha256
    }

    /// The folder Seed-VC keeps this repository in.
    public var folder: String { "\(cache)/models--\(repository.replacingOccurrences(of: "/", with: "--"))" }
}

/// One correction applied to Seed-VC's program.
public struct SeedVCCorrection: Equatable, Sendable {
    /// The patch file's name among the files shipped with the app.
    public var patch: String
    /// The file it changes, and the SHA-256 that file has afterwards.
    public var file: String
    public var sha256After: String

    public init(patch: String, file: String, sha256After: String) {
        self.patch = patch
        self.file = file
        self.sha256After = sha256After
    }
}

/// Exactly what is downloaded, from where, and what each piece must be.
/// These are the versions of the install that was run and heard on
/// 30 Dec 2026 (macOS 15.0, M3 Max). The sizes and times are those of a
/// real download through the app that day: 2.82 GB fetched, 3.71 GB on
/// disk (never more at any moment), 2 min 52 s at about 45 MB a second
/// (installer 1 s, program 4 s, Python and packages 46 s, weights 55 s,
/// the program's first start and the test take 61 s).
public struct SeedVCRecipe: Equatable, Sendable {
    public var uvVersion: String
    public var uvArchive: URL
    public var uvSHA256: String
    public var uvBytes: Int64

    public var commit: String
    public var sourceArchive: URL
    public var sourceBytes: Int64
    public var corrections: [SeedVCCorrection]

    public var python: String
    public var torch: String
    /// What the Python and its packages are to download (the sum of the
    /// files the package index lists for this Mac, and the Python itself),
    /// and what the environment takes on disk (measured).
    public var environmentDownloadBytes: Int64
    public var environmentDiskBytes: Int64

    public var weights: [SeedVCWeight]

    /// What the finished folder takes on disk, and the most that is on disk at one moment while it is made.
    public var diskBytes: Int64
    public var peakBytes: Int64

    public var weightBytes: Int64 { weights.reduce(0) { $0 + $1.bytes } }
    /// Everything that comes over the network.
    public var downloadBytes: Int64 { uvBytes + sourceBytes + environmentDownloadBytes + weightBytes }

    public static let shipped = SeedVCRecipe(
        uvVersion: "0.13.13",
        uvArchive: URL(string: "https://github.com/astral-sh/uv/releases/download/0.13.13/uv-aarch64-apple-darwin.tar.gz")!,
        uvSHA256: "9e859ab62a9ad9a37ad8f33bb6982fd1529f1d6cd166355b77eb30fec703a5e5",
        uvBytes: 14_775_736,
        commit: "51383efd921027683c89e5348211d93ff12ac2a8",
        sourceArchive: URL(string: "https://github.com/Plachtaa/seed-vc/archive/51383efd921027683c89e5348211d93ff12ac2a8.tar.gz")!,
        sourceBytes: 49_010_096,
        corrections: [
            SeedVCCorrection(patch: "seedvc-inference.patch", file: "inference.py",
                             sha256After: "b5d05eb1fb7838917b9e6f55a2048886eab720963094153d79cdcfff09cf68e2"),
            SeedVCCorrection(patch: "seedvc-bigvgan.patch", file: "modules/bigvgan/bigvgan.py",
                             sha256After: "d91757c1fed6ee4c3c2c055435c43c8dd8fefe2ff5bbb346bb9ecca602161e3f")
        ],
        python: "3.10.22",
        torch: "2.6.0",
        environmentDownloadBytes: 270_000_000,
        environmentDiskBytes: 1_030_000_000,
        weights: [
            SeedVCWeight(repository: "Plachta/Seed-VC", file: "config_dit_mel_seed_uvit_whisper_base_f0_44k.yml", cache: "checkpoints",
                         bytes: 2_408, sha256: "ff86f343b08c2def405f075022eeb10dafba23c4eda36d151010f4ca6d7a1a0a"),
            SeedVCWeight(repository: "Plachta/Seed-VC", file: "DiT_seed_v2_uvit_whisper_base_f0_44k_bigvgan_pruned_ft_ema_v2.pth", cache: "checkpoints",
                         bytes: 820_865_494, sha256: "42aef93ffe65857c840d270252fa040f7ba04514945ec460f3ac1ac2a96de684"),
            SeedVCWeight(repository: "lj1995/VoiceConversionWebUI", file: "rmvpe.pt", cache: "checkpoints",
                         bytes: 181_184_272, sha256: "6d62215f4306e3ca278246188607209f09af3dc77ed4232efdd069798c4ec193"),
            SeedVCWeight(repository: "funasr/campplus", file: "campplus_cn_common.bin", cache: "checkpoints",
                         bytes: 28_036_335, sha256: "3388cf5fd3493c9ac9c69851d8e7a8badcfb4f3dc631020c4961371646d5ada8"),
            SeedVCWeight(repository: "nvidia/bigvgan_v2_44khz_128band_512x", file: "config.json", cache: "checkpoints/hf_cache",
                         bytes: 1_403, sha256: "65b7f487bfaf15256056a75f6667ef5f640214c981922a111927873705ea4ddb"),
            SeedVCWeight(repository: "nvidia/bigvgan_v2_44khz_128band_512x", file: "bigvgan_generator.pt", cache: "checkpoints/hf_cache",
                         bytes: 489_041_291, sha256: "d9fe7ec6bd0b44ed9d66973d5012d8181c1570b01e5c72df51973e241dccd357"),
            SeedVCWeight(repository: "openai/whisper-small", file: "config.json", cache: "checkpoints/hf_cache",
                         bytes: 1_967, sha256: "e6a2b489da1b5aed65a8eb8d1e7466fa867ad5643a8bc138ba708bd56b2875c4"),
            SeedVCWeight(repository: "openai/whisper-small", file: "preprocessor_config.json", cache: "checkpoints/hf_cache",
                         bytes: 184_990, sha256: "9b5cd03a36fbb8a627c64d98a5b5b126ead95a77720723944487311f0110b666"),
            SeedVCWeight(repository: "openai/whisper-small", file: "model.safetensors", cache: "checkpoints/hf_cache",
                         bytes: 966_995_080, sha256: "1d7734884874f1a1513ed9aa760a4f8e97aaa02fd6d93a3a85d27b2ae9ca596b")
        ],
        diskBytes: 3_710_000_000,
        peakBytes: 3_750_000_000)
}

/// The files shipped with the app that the download works from.
public struct SeedVCSetupFiles: Equatable, Sendable {
    /// The Python packages, each with its checksums.
    public var requirements: URL
    /// The SHA-256 of every file of Seed-VC's program at the recipe's commit.
    public var manifest: URL
    /// The folder the corrections (patch files) are in.
    public var corrections: URL
    /// The program that fetches the weights.
    public var fetchScript: URL

    public init(requirements: URL, manifest: URL, corrections: URL, fetchScript: URL) {
        self.requirements = requirements
        self.manifest = manifest
        self.corrections = corrections
        self.fetchScript = fetchScript
    }

    /// The files inside the app, nil if they are missing from it.
    public static var shipped: SeedVCSetupFiles? {
        guard let folder = Bundle.module.url(forResource: "Setup", withExtension: nil) else { return nil }
        let files = SeedVCSetupFiles(requirements: folder.appendingPathComponent("seedvc-requirements.txt"),
                                     manifest: folder.appendingPathComponent("seedvc-source.sha256"),
                                     corrections: folder,
                                     fetchScript: folder.appendingPathComponent("seedvc_fetch.py"))
        let all = [files.requirements, files.manifest, files.fetchScript]
        return all.allSatisfy { FileManager.default.fileExists(atPath: $0.path) } ? files : nil
    }
}

// MARK: - Seams

/// Fetches a file from the network.
public protocol VoiceChangerFetching: Sendable {
    /// Downloads `url` to `file`. `progress` is told how many bytes have arrived.
    func fetch(_ url: URL, to file: URL, progress: @escaping @Sendable (Int64) -> Void) async throws
}

/// A program to run, and what it is given.
public struct VoiceChangerCommand: Equatable, Sendable {
    public var executable: URL
    public var arguments: [String]
    /// The folder it runs in.
    public var folder: URL
    public var environment: [String: String]
    /// It is stopped after this many seconds.
    public var limit: Double

    public init(executable: URL, arguments: [String], folder: URL, environment: [String: String], limit: Double) {
        self.executable = executable
        self.arguments = arguments
        self.folder = folder
        self.environment = environment
        self.limit = limit
    }
}

public struct VoiceChangerCommandResult: Equatable, Sendable {
    /// 0 when the program ended well.
    public var status: Int32
    /// The end of what it wrote to standard error.
    public var said: String

    public init(status: Int32, said: String = "") {
        self.status = status
        self.said = said
    }
}

/// Runs a program to its end.
public protocol VoiceChangerCommandRunning: Sendable {
    /// `line` is given each line the program writes to standard output.
    func run(_ command: VoiceChangerCommand, line: @escaping @Sendable (String) -> Void) async throws -> VoiceChangerCommandResult
}

// MARK: - State

public enum VoiceChangerDownloadStep: String, CaseIterable, Sendable {
    case installer, program, environment, weights, test

    /// "Step 3 of 5".
    public var number: Int { (Self.allCases.firstIndex(of: self) ?? 0) + 1 }

    /// What is being done, for a line under a progress bar.
    public var doing: String {
        switch self {
        case .installer: return "Fetching the installer"
        case .program: return "Fetching Seed-VC's program"
        case .environment: return "Installing its Python and packages"
        case .weights: return "Downloading its weights"
        case .test: return "Changing a test take"
        }
    }
}

public struct VoiceChangerDownloadStatus: Equatable, Sendable {
    public enum Phase: Equatable, Sendable {
        /// Nothing of it is on this Mac.
        case notStarted
        case running
        /// Part of it is here; starting again carries on.
        case stopped
        /// The last attempt failed; the sentence says why. Starting again carries on.
        case failed(String)
        /// It is here and its test take worked.
        case done
    }

    public var phase: Phase
    /// The step in hand, or the step that failed.
    public var step: VoiceChangerDownloadStep?
    /// How far the whole download is, 0 to 1.
    public var fraction: Double
    /// One line about the step in hand: "Downloading its weights · 1.2 GB of 2.49 GB".
    public var detail: String
    /// The Seed-VC folder it makes.
    public var folder: String
    /// What the finished download takes on disk.
    public var bytesOnDisk: Int64?
    /// A remark about the finished download (the test take could not be made, …).
    public var remark: String?

    public init(phase: Phase, step: VoiceChangerDownloadStep? = nil, fraction: Double = 0, detail: String = "",
                folder: String = "", bytesOnDisk: Int64? = nil, remark: String? = nil) {
        self.phase = phase
        self.step = step
        self.fraction = fraction
        self.detail = detail
        self.folder = folder
        self.bytesOnDisk = bytesOnDisk
        self.remark = remark
    }

    public var isRunning: Bool { phase == .running }
    public var isDone: Bool { phase == .done }
}

public enum VoiceChangerDownloadError: LocalizedError, Equatable {
    /// It cannot be started at all; nothing was fetched.
    case refused(String)
    /// A step failed; what is finished is kept.
    case failed(String)

    public var errorDescription: String? {
        switch self {
        case .refused(let why), .failed(let why): return why
        }
    }
}

// MARK: - The download

public actor VoiceChangerDownload {

    /// The download the app uses (tests put their own in).
    nonisolated(unsafe) public static var shared = VoiceChangerDownload()

    /// Free space kept beyond what the download itself needs.
    public static let headroomBytes: Int64 = 1_000_000_000

    /// A folder named under this key is used in place of the usual one. No
    /// screen sets it: it is for a trial install, and for keeping the files
    /// on another disk.
    public static let rootKey = "pref.ai.voiceChanger.downloadFolder"

    /// Where the app keeps its own Seed-VC: beside its other downloaded models.
    public static var defaultRoot: URL {
        let named = (UserDefaults.standard.string(forKey: rootKey) ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        if !named.isEmpty { return URL(fileURLWithPath: (named as NSString).expandingTildeInPath, isDirectory: true) }
        return FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("DirectorsChair/VoiceChanger", isDirectory: true)
    }

    public nonisolated let root: URL
    public nonisolated let recipe: SeedVCRecipe
    private let files: @Sendable () -> SeedVCSetupFiles?
    private let fetcher: any VoiceChangerFetching
    private let runner: any VoiceChangerCommandRunning
    private let freeBytes: @Sendable (URL) -> Int64
    private let appleSilicon: Bool
    private let selfTest: @Sendable (URL, URL, any VoiceChangerCommandRunning) async throws -> String?
    private let choose: @Sendable (URL?) async -> Void
    private let pollSeconds: Double

    private var task: Task<Void, Never>?
    private var step: VoiceChangerDownloadStep?
    private var within = 0.0
    private var detail = ""
    private var failure: (step: VoiceChangerDownloadStep?, why: String)?
    private var wasStopped = false

    /// - Parameters:
    ///   - root: the folder everything is kept in.
    ///   - selfTest: changes a short take with the Seed-VC folder it is given, using the scratch folder; returns a remark, or nil.
    ///   - choose: makes a folder the one the voice changer runs from (nil forgets it).
    public init(root: URL? = nil,
                recipe: SeedVCRecipe = .shipped,
                files: @escaping @Sendable () -> SeedVCSetupFiles? = { SeedVCSetupFiles.shipped },
                fetcher: any VoiceChangerFetching = VoiceChangerURLFetcher(),
                runner: any VoiceChangerCommandRunning = VoiceChangerProcessRunner(),
                freeBytes: (@Sendable (URL) -> Int64)? = nil,
                appleSilicon: Bool? = nil,
                selfTest: (@Sendable (URL, URL, any VoiceChangerCommandRunning) async throws -> String?)? = nil,
                choose: (@Sendable (URL?) async -> Void)? = nil,
                pollSeconds: Double = 1.5) {
        self.root = (root ?? Self.defaultRoot).standardizedFileURL
        self.recipe = recipe
        self.files = files
        self.fetcher = fetcher
        self.runner = runner
        self.freeBytes = freeBytes ?? Self.freeDiskBytes
        #if arch(arm64)
        self.appleSilicon = appleSilicon ?? true
        #else
        self.appleSilicon = appleSilicon ?? false
        #endif
        self.selfTest = selfTest ?? Self.changeATestTake
        self.choose = choose ?? { folder in
            await VoiceChanger.stopWhenIdle()
            VoiceChangerInstall.choose(folder)
        }
        self.pollSeconds = pollSeconds
    }

    // MARK: Where things are

    /// The Seed-VC folder this download makes.
    public nonisolated var seedVC: URL { root.appendingPathComponent("seed-vc", isDirectory: true) }
    nonisolated var tools: URL { root.appendingPathComponent("tools", isDirectory: true) }
    nonisolated var uv: URL { tools.appendingPathComponent("uv") }
    nonisolated var downloads: URL { root.appendingPathComponent("downloads", isDirectory: true) }
    nonisolated var work: URL { root.appendingPathComponent("work", isDirectory: true) }
    nonisolated var packageCache: URL { root.appendingPathComponent("cache", isDirectory: true) }
    nonisolated var pythons: URL { root.appendingPathComponent("python", isDirectory: true) }
    nonisolated var hubHome: URL { root.appendingPathComponent("hf-home", isDirectory: true) }
    nonisolated var python: URL { seedVC.appendingPathComponent(".venv/bin/python") }
    /// What each step did and how long it took, for whoever has to find out why one failed.
    public nonisolated var log: URL { root.appendingPathComponent("download.log") }

    /// The `seed-vc` folder is already here and this download did not make
    /// it: a Seed-VC the person set up themselves. It is never written into
    /// and never removed. (The download's own folder carries its marks from
    /// the moment it is made.)
    public nonisolated var holdsAnotherSeedVC: Bool {
        let files = FileManager.default
        guard files.fileExists(atPath: seedVC.path) else { return false }
        if files.fileExists(atPath: VoiceChangerInstall.marks(in: seedVC).path) { return false }
        return ((try? files.contentsOfDirectory(atPath: seedVC.path)) ?? []).contains { $0 != ".DS_Store" }
    }

    /// What is said when that is so.
    nonisolated var anotherSeedVCWords: String {
        "\(seedVC.path) holds a Seed-VC that Directors Chair did not download, so nothing is downloaded over it and it is never removed. It can be used as the Seed-VC folder; move it away to download a new copy."
    }

    private nonisolated func record(_ words: String) {
        let line = "\(ISO8601DateFormatter().string(from: Date())) \(words)\n"
        guard let data = line.data(using: .utf8) else { return }
        if let handle = try? FileHandle(forWritingTo: log) {
            defer { try? handle.close() }
            _ = try? handle.seekToEnd()
            try? handle.write(contentsOf: data)
        } else {
            try? data.write(to: log)
        }
    }

    /// What a finished step leaves behind, and what it must say.
    private nonisolated func mark(_ step: VoiceChangerDownloadStep) -> (file: URL, says: String) {
        switch step {
        case .installer: return (tools.appendingPathComponent(".installer"), recipe.uvVersion)
        case .program: return (VoiceChangerInstall.marks(in: seedVC).appendingPathComponent("program"), recipe.commit)
        case .environment: return (VoiceChangerInstall.marks(in: seedVC).appendingPathComponent("environment"), "\(recipe.python) torch \(recipe.torch)")
        case .weights: return (VoiceChangerInstall.marks(in: seedVC).appendingPathComponent(VoiceChangerInstall.weightsMark), "\(recipe.weightBytes)")
        case .test: return (VoiceChangerInstall.marks(in: seedVC).appendingPathComponent("ready"), recipe.commit)
        }
    }

    private nonisolated func isFinished(_ step: VoiceChangerDownloadStep) -> Bool {
        let mark = mark(step)
        guard let said = try? String(contentsOf: mark.file, encoding: .utf8),
              said.components(separatedBy: "\n").first == mark.says else { return false }
        let files = FileManager.default
        switch step {
        case .installer: return files.isExecutableFile(atPath: uv.path)
        case .program: return files.fileExists(atPath: seedVC.appendingPathComponent(VoiceChangerInstall.program).path)
        case .environment: return files.isExecutableFile(atPath: python.path)
        case .weights, .test: return VoiceChangerInstall(folder: seedVC).missing.isEmpty
        }
    }

    private nonisolated func finish(_ step: VoiceChangerDownloadStep, note: String = "") throws {
        let mark = mark(step)
        try FileManager.default.createDirectory(at: mark.file.deletingLastPathComponent(), withIntermediateDirectories: true)
        try (mark.says + (note.isEmpty ? "" : "\n" + note)).write(to: mark.file, atomically: true, encoding: .utf8)
    }

    /// The share of the whole each step is, by what it fetches.
    private nonisolated func share(of step: VoiceChangerDownloadStep) -> Double {
        let total = Double(max(1, recipe.downloadBytes))
        switch step {
        case .installer: return 0.97 * Double(recipe.uvBytes) / total
        case .program: return 0.97 * Double(recipe.sourceBytes) / total
        case .environment: return 0.97 * Double(recipe.environmentDownloadBytes) / total
        case .weights: return 0.97 * Double(recipe.weightBytes) / total
        case .test: return 0.03
        }
    }

    // MARK: State

    public func status() -> VoiceChangerDownloadStatus {
        let folder = seedVC.path
        if task != nil {
            var before = 0.0
            for earlier in VoiceChangerDownloadStep.allCases {
                if earlier == step { break }
                before += share(of: earlier)
            }
            let fraction = min(0.999, before + (step.map { share(of: $0) } ?? 0) * min(1, max(0, within)))
            return VoiceChangerDownloadStatus(phase: .running, step: step, fraction: fraction, detail: detail, folder: folder)
        }
        // Somebody else's Seed-VC in the folder is no download of ours, however much of it is there.
        if holdsAnotherSeedVC { return VoiceChangerDownloadStatus(phase: .notStarted, fraction: 0, folder: folder) }
        let done = VoiceChangerDownloadStep.allCases.filter(isFinished)
        if done.count == VoiceChangerDownloadStep.allCases.count {
            let lines = ((try? String(contentsOf: mark(.test).file, encoding: .utf8)) ?? "").components(separatedBy: "\n")
            let bytes = lines.count > 1 ? Int64(lines[1]) : nil
            let remark = lines.count > 2 && !lines[2].isEmpty ? lines[2] : nil
            return VoiceChangerDownloadStatus(phase: .done, fraction: 1, folder: folder, bytesOnDisk: bytes, remark: remark)
        }
        var fraction = done.reduce(0) { $0 + share(of: $1) }
        if !done.contains(.weights) {
            // Weights that have arrived are kept, so they count.
            let here = Self.size(of: seedVC.appendingPathComponent("checkpoints", isDirectory: true))
            fraction += share(of: .weights) * min(0.97, Double(here) / Double(max(1, recipe.weightBytes)))
        }
        if let failure {
            return VoiceChangerDownloadStatus(phase: .failed(failure.why), step: failure.step, fraction: fraction, folder: folder)
        }
        let begun = wasStopped || !done.isEmpty || FileManager.default.fileExists(atPath: root.path)
        return VoiceChangerDownloadStatus(phase: begun ? .stopped : .notStarted, fraction: fraction, folder: folder)
    }

    /// Why the download cannot be started now, or nil when it can.
    public func refusal() -> String? {
        guard appleSilicon else {
            return "The voice changer needs a Mac with Apple silicon. Seed-VC's packages are not made for Intel Macs."
        }
        guard files() != nil else { return "The files the download works from are missing from this copy of Directors Chair." }
        if holdsAnotherSeedVC { return anotherSeedVCWords }
        if VoiceChangerDownloadStep.allCases.allSatisfy(isFinished) { return nil }
        let here = Self.size(of: root)
        let needed = max(Self.headroomBytes, recipe.peakBytes - here + Self.headroomBytes)
        let free = freeBytes(root)
        if free < needed {
            return "There is not enough free space for the voice changer: it needs \(Self.size(needed)) free and this Mac has \(Self.size(free)). Nothing was downloaded."
        }
        return nil
    }

    // MARK: Starting, stopping, removing

    /// Starts the download, or carries on with one that was stopped. Returns
    /// false when one is already running or it is already here.
    @discardableResult
    public func start() throws -> Bool {
        if task != nil { return false }
        if VoiceChangerDownloadStep.allCases.allSatisfy(isFinished) { return false }
        if let refusal = refusal() { throw VoiceChangerDownloadError.refused(refusal) }
        failure = nil
        wasStopped = false
        step = nil
        within = 0
        detail = "Starting"
        task = Task { [weak self] in
            guard let self else { return }
            do {
                try await self.run()
                await self.ended(nil, stopped: false)
            } catch is CancellationError {
                await self.ended(nil, stopped: true)
            } catch {
                let cancelled = Task.isCancelled
                await self.ended(cancelled ? nil : ((error as? LocalizedError)?.errorDescription ?? String(describing: error)), stopped: cancelled)
            }
        }
        return true
    }

    private func ended(_ why: String?, stopped: Bool) {
        if let why { failure = (step, why) }
        wasStopped = stopped
        task = nil
        if why == nil, !stopped { step = nil }
        detail = ""
        within = 0
    }

    /// Stops a running download. What is finished is kept.
    public func cancel() {
        task?.cancel()
    }

    /// Waits for a running download to end (tests, and tools that must not answer early).
    public func wait() async {
        await task?.value
    }

    /// Removes everything the download put on this Mac. A folder chosen
    /// elsewhere is never touched.
    public func remove() async throws {
        if task != nil { throw VoiceChangerDownloadError.refused("The voice changer is being downloaded. Stop the download before removing it.") }
        // A Seed-VC the download did not make stays, and stays chosen.
        let another = holdsAnotherSeedVC
        if !another, VoiceChangerInstall.chosen().folder?.standardizedFileURL.path == seedVC.path { await choose(nil) }
        failure = nil
        wasStopped = false
        let files = FileManager.default
        guard files.fileExists(atPath: root.path) else { return }
        // Only what the download itself made is removed, whatever else the folder holds.
        for own in [seedVC, tools, downloads, work, packageCache, pythons, hubHome, log] where files.fileExists(atPath: own.path) {
            if another, own == seedVC { continue }
            do {
                try files.removeItem(at: own)
            } catch {
                throw VoiceChangerDownloadError.failed("The voice changer's files could not be removed from \(own.path): \(error.localizedDescription)")
            }
        }
        let left = ((try? files.contentsOfDirectory(atPath: root.path)) ?? []).filter { $0 != ".DS_Store" }
        if left.isEmpty { try? files.removeItem(at: root) }
    }

    // MARK: The steps

    private func enter(_ next: VoiceChangerDownloadStep, _ words: String) {
        step = next
        within = 0
        detail = words
    }

    private func progress(_ fraction: Double, _ words: String? = nil) {
        within = max(within, min(1, fraction))
        if let words { detail = words }
    }

    private func run() async throws {
        guard let files = files() else {
            throw VoiceChangerDownloadError.failed("The files the download works from are missing from this copy of Directors Chair.")
        }
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        var redone = false
        for next in VoiceChangerDownloadStep.allCases {
            try Task.checkCancellation()
            // The test is run again whenever anything before it had to be done again.
            if isFinished(next), !(next == .test && redone) { continue }
            redone = true
            enter(next, next.doing)
            let began = Date()
            do {
                switch next {
                case .installer: try await fetchInstaller()
                case .program: try await fetchProgram(files)
                case .environment: try await makeEnvironment(files)
                case .weights: try await fetchWeights(files)
                case .test: try await test()
                }
            } catch {
                let seconds = Int(Date().timeIntervalSince(began).rounded())
                let stopped = error is CancellationError || Task.isCancelled
                record("\(next.rawValue) \(stopped ? "stopped" : "failed") after \(seconds) s" + (stopped ? "" : ": \((error as? LocalizedError)?.errorDescription ?? String(describing: error))"))
                throw error
            }
            record("\(next.rawValue) finished in \(Int(Date().timeIntervalSince(began).rounded())) s; \(Self.size(Self.size(of: root))) on disk")
        }
        for scratch in [downloads, work, packageCache, hubHome] { try? FileManager.default.removeItem(at: scratch) }
    }

    /// What a program is given: enough to run, and nothing of the person's
    /// own settings or sign-ins.
    private nonisolated func environment(_ more: [String: String] = [:]) -> [String: String] {
        let own = ProcessInfo.processInfo.environment
        var environment = [
            "PATH": "/usr/bin:/bin:/usr/sbin:/sbin",
            "HOME": NSHomeDirectory(),
            "TMPDIR": NSTemporaryDirectory(),
            "LANG": "en_US.UTF-8",
            "PYTHONUNBUFFERED": "1",
            "PYTHONIOENCODING": "utf-8",
            // The installer keeps what it fetches inside this folder and reads no settings of the person's.
            "UV_NO_CONFIG": "1",
            "UV_NO_PROGRESS": "1",
            "UV_PYTHON_PREFERENCE": "only-managed",
            "UV_PYTHON_INSTALL_DIR": pythons.path,
            "UV_CACHE_DIR": packageCache.path
        ]
        // A network that needs a proxy still needs it.
        for name in ["HTTPS_PROXY", "HTTP_PROXY", "ALL_PROXY", "NO_PROXY", "https_proxy", "http_proxy", "all_proxy", "no_proxy", "SSL_CERT_FILE"] {
            if let value = own[name] { environment[name] = value }
        }
        return environment.merging(more) { $1 }
    }

    private func command(_ executable: URL, _ arguments: [String], in folder: URL? = nil,
                         environment more: [String: String] = [:], limit: Double) -> VoiceChangerCommand {
        VoiceChangerCommand(executable: executable, arguments: arguments, folder: folder ?? root,
                            environment: environment(more), limit: limit)
    }

    /// Runs a program and throws with what it said when it did not end well.
    @discardableResult
    private func must(_ command: VoiceChangerCommand, failing words: String,
                      line: @escaping @Sendable (String) -> Void = { _ in }) async throws -> VoiceChangerCommandResult {
        let result = try await runner.run(command, line: line)
        try Task.checkCancellation()
        guard result.status == 0 else {
            throw VoiceChangerDownloadError.failed(words + (result.said.isEmpty ? "" : " It said: \(result.said)"))
        }
        return result
    }

    private func unpack(_ archive: URL, into folder: URL, failing words: String) async throws {
        try? FileManager.default.removeItem(at: folder)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try await must(command(URL(fileURLWithPath: "/usr/bin/tar"),
                               ["-xzf", archive.path, "-C", folder.path, "--strip-components", "1"], limit: 600),
                       failing: words)
    }

    private func fetch(_ url: URL, named name: String, expecting bytes: Int64, what: String) async throws -> URL {
        try FileManager.default.createDirectory(at: downloads, withIntermediateDirectories: true)
        let file = downloads.appendingPathComponent(name)
        try? FileManager.default.removeItem(at: file)
        let total = Self.size(bytes)
        do {
            try await fetcher.fetch(url, to: file) { [weak self] arrived in
                Task { await self?.progress(Double(arrived) / Double(max(1, bytes)), "\(what) · \(Self.size(arrived)) of \(total)") }
            }
        } catch is CancellationError {
            throw CancellationError()
        } catch {
            if Task.isCancelled { throw CancellationError() }
            throw VoiceChangerDownloadError.failed("\(what) did not finish: \(error.localizedDescription) Check the connection and download again; what is finished is kept.")
        }
        try Task.checkCancellation()
        return file
    }

    /// Step 1: the installer, a single program with a known checksum.
    private func fetchInstaller() async throws {
        let archive = try await fetch(recipe.uvArchive, named: "uv.tar.gz", expecting: recipe.uvBytes, what: "Fetching the installer")
        let found = (try? SeedVCChecksum.sha256(of: archive)) ?? ""
        guard found == recipe.uvSHA256 else {
            try? FileManager.default.removeItem(at: archive)
            throw VoiceChangerDownloadError.failed("The installer that arrived is not the one this version of Directors Chair expects (its checksum differs), so it was not used. Download again; if it happens again, the file has changed at its source.")
        }
        try await unpack(archive, into: tools, failing: "The installer could not be unpacked.")
        guard FileManager.default.isExecutableFile(atPath: uv.path) else {
            throw VoiceChangerDownloadError.failed("The installer was unpacked but its program is not in it.")
        }
        try? FileManager.default.removeItem(at: archive)
        try finish(.installer)
    }

    /// Step 2: Seed-VC's program at one commit, checked file by file, then corrected for this Mac.
    private func fetchProgram(_ files: SeedVCSetupFiles) async throws {
        let archive = try await fetch(recipe.sourceArchive, named: "seed-vc.tar.gz", expecting: recipe.sourceBytes, what: "Fetching Seed-VC's program")
        let fresh = work.appendingPathComponent("seed-vc", isDirectory: true)
        try await unpack(archive, into: fresh, failing: "Seed-VC's program could not be unpacked.")
        progress(1, "Checking Seed-VC's program")

        guard let list = try? String(contentsOf: files.manifest, encoding: .utf8) else {
            throw VoiceChangerDownloadError.failed("The list Seed-VC's program is checked against is missing from this copy of Directors Chair.")
        }
        let manifest = SeedVCChecksum.manifest(list)
        guard !manifest.isEmpty else {
            throw VoiceChangerDownloadError.failed("The list Seed-VC's program is checked against is empty in this copy of Directors Chair.")
        }
        let differing = SeedVCChecksum.differing(from: manifest, in: fresh)
        guard differing.isEmpty else {
            try? FileManager.default.removeItem(at: fresh)
            try? FileManager.default.removeItem(at: archive)
            let named = differing.prefix(3).joined(separator: ", ") + (differing.count > 3 ? " and \(differing.count - 3) more" : "")
            throw VoiceChangerDownloadError.failed("The Seed-VC program that arrived is not the version this copy of Directors Chair was made for (\(named) \(differing.count == 1 ? "differs" : "differ")), so nothing of it was installed. Download again; if it happens again, the program has changed at its source.")
        }
        let extra = SeedVCChecksum.unlisted(in: fresh, by: manifest)
        guard extra.isEmpty else {
            try? FileManager.default.removeItem(at: fresh)
            try? FileManager.default.removeItem(at: archive)
            let named = extra.prefix(3).joined(separator: ", ") + (extra.count > 3 ? " and \(extra.count - 3) more" : "")
            throw VoiceChangerDownloadError.failed("The Seed-VC program that arrived holds \(extra.count == 1 ? "a file that is" : "files that are") not part of the version this copy of Directors Chair was made for (\(named)), so nothing of it was installed. Download again; if it happens again, the program has changed at its source.")
        }
        // The corrections for Apple silicon. Seed-VC is never run without them.
        for correction in recipe.corrections {
            do {
                try SeedVCPatch.apply(files.corrections.appendingPathComponent(correction.patch), in: fresh)
            } catch {
                try? FileManager.default.removeItem(at: fresh)
                let why = (error as? LocalizedError)?.errorDescription ?? String(describing: error)
                throw VoiceChangerDownloadError.failed("Seed-VC's program could not be made ready for this Mac: \(why) Nothing was installed.")
            }
            let after = (try? SeedVCChecksum.sha256(of: fresh.appendingPathComponent(correction.file))) ?? ""
            guard after == correction.sha256After else {
                try? FileManager.default.removeItem(at: fresh)
                throw VoiceChangerDownloadError.failed("Seed-VC's program could not be made ready for this Mac: \(correction.file) is not as expected after its correction. Nothing was installed.")
            }
        }
        // Into place, beside an environment and weights that may already be there.
        guard !holdsAnotherSeedVC else {
            try? FileManager.default.removeItem(at: fresh)
            try? FileManager.default.removeItem(at: archive)
            throw VoiceChangerDownloadError.failed(anotherSeedVCWords)
        }
        let manager = FileManager.default
        // The marks come first, so the folder is known as this download's own from here on.
        try manager.createDirectory(at: VoiceChangerInstall.marks(in: seedVC), withIntermediateDirectories: true)
        for name in try manager.contentsOfDirectory(atPath: fresh.path) {
            let target = seedVC.appendingPathComponent(name)
            try? manager.removeItem(at: target)
            try manager.moveItem(at: fresh.appendingPathComponent(name), to: target)
        }
        try? manager.removeItem(at: fresh)
        try? manager.removeItem(at: archive)
        try finish(.program)
    }

    /// Step 3: a Python of its own, and the packages at the versions Seed-VC was run with.
    private func makeEnvironment(_ files: SeedVCSetupFiles) async throws {
        let environment = seedVC.appendingPathComponent(".venv", isDirectory: true)
        progress(0.02, "Fetching Python \(recipe.python)")
        try await must(command(uv, ["venv", "--clear", "--no-project", "--python", recipe.python, environment.path], limit: 1_800),
                       failing: "Seed-VC's own Python could not be set up.")
        progress(0.08, "Installing its packages")
        let expected = recipe.environmentDiskBytes
        let cache = packageCache
        let watch = Task { [weak self, pollSeconds] in
            while !Task.isCancelled {
                try? await Task.sleep(nanoseconds: UInt64(pollSeconds * 1_000_000_000))
                guard !Task.isCancelled else { return }
                // The packages arrive in the installer's own folder first and are put into the environment at the end.
                let size = min(expected, max(Self.size(of: cache), Self.size(of: environment)))
                await self?.progress(0.08 + 0.9 * Double(size) / Double(max(1, expected)), "Installing its packages · \(Self.size(size)) of about \(Self.size(expected))")
            }
        }
        defer { watch.cancel() }
        try await must(command(uv, ["pip", "install", "--require-hashes", "--python", python.path, "-r", files.requirements.path], limit: 7_200),
                       failing: "Seed-VC's packages could not be installed.")
        watch.cancel()
        progress(0.99, "Checking its packages")
        let said = LineBox()
        try await must(command(python, ["-c", "import torch, torchaudio, transformers, librosa, dac; print(torch.__version__)"], in: seedVC, limit: 600),
                       failing: "Seed-VC's packages were installed but cannot be loaded.") { said.add($0) }
        guard said.lines.contains(where: { $0.trimmingCharacters(in: .whitespaces).hasPrefix(recipe.torch) }) else {
            throw VoiceChangerDownloadError.failed("Seed-VC's packages were installed, but the version that loads is not \(recipe.torch), the one it was run with.")
        }
        // The packages are in the environment now; what they were fetched as is no longer needed.
        try? FileManager.default.removeItem(at: packageCache)
        try finish(.environment)
    }

    /// Step 4: the weights, fetched by the calls Seed-VC itself makes, then checked.
    private func fetchWeights(_ files: SeedVCSetupFiles) async throws {
        let checkpoints = seedVC.appendingPathComponent("checkpoints", isDirectory: true)
        let total = recipe.weightBytes
        let watch = Task { [weak self, pollSeconds] in
            while !Task.isCancelled {
                let size = Self.size(of: checkpoints)
                await self?.progress(0.97 * Double(size) / Double(max(1, total)), "Downloading its weights · \(Self.size(size)) of \(Self.size(total))")
                try? await Task.sleep(nanoseconds: UInt64(pollSeconds * 1_000_000_000))
            }
        }
        defer { watch.cancel() }
        let failed = LineBox()
        let result = try await runner.run(command(python, ["-u", files.fetchScript.path], in: seedVC, environment: [
            // Its files stay in this folder, no sign-in of the person's is used, and nothing is reported.
            "HF_HOME": hubHome.path,
            "HF_HUB_CACHE": "./checkpoints/hf_cache",
            "HF_HUB_DISABLE_IMPLICIT_TOKEN": "1",
            "HF_HUB_DISABLE_TELEMETRY": "1",
            "HF_HUB_DISABLE_PROGRESS_BARS": "1",
            "HF_HUB_DISABLE_XET": "1"
        ], limit: 43_200)) { line in
            guard let data = line.data(using: .utf8),
                  let answer = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any],
                  answer["event"] as? String == "failed", let why = answer["error"] as? String else { return }
            failed.add(why)
        }
        try Task.checkCancellation()
        watch.cancel()
        guard result.status == 0 else {
            let why = failed.lines.last ?? result.said
            throw VoiceChangerDownloadError.failed("The weights did not finish downloading." + (why.isEmpty ? "" : " \(why)") + " Check the connection and download again; what has arrived is kept.")
        }
        progress(0.97, "Checking its weights")
        for weight in recipe.weights {
            try Task.checkCancellation()
            guard let file = Self.file(weight.file, in: seedVC.appendingPathComponent(weight.folder)) else {
                throw VoiceChangerDownloadError.failed("The weights were downloaded, but \(weight.file) is not among them. Download again.")
            }
            let found = (try? SeedVCChecksum.sha256(of: file)) ?? ""
            guard found == weight.sha256 else {
                throw VoiceChangerDownloadError.failed("\(weight.file) is not the file this copy of Directors Chair was made for (its checksum differs), so the voice changer was not set up with it. The weights have changed at their source, or the download was damaged: remove the download and download again.")
            }
        }
        try? FileManager.default.removeItem(at: hubHome)
        try finish(.weights)
    }

    /// Step 5: the folder passes the app's own check, changes one short take, and becomes the chosen folder.
    private func test() async throws {
        if let problem = VoiceChangerInstall(folder: seedVC).problem {
            throw VoiceChangerDownloadError.failed("Everything was downloaded, but the folder does not pass its check. \(problem)")
        }
        let scratch = work.appendingPathComponent("test", isDirectory: true)
        try? FileManager.default.removeItem(at: scratch)
        try FileManager.default.createDirectory(at: scratch, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: scratch) }
        let remark: String?
        do {
            remark = try await selfTest(seedVC, scratch, runner)
        } catch is CancellationError {
            throw CancellationError()
        } catch {
            if Task.isCancelled { throw CancellationError() }
            let why = (error as? LocalizedError)?.errorDescription ?? String(describing: error)
            throw VoiceChangerDownloadError.failed("Seed-VC is downloaded, but its test take failed: \(why) Download again to repeat the test.")
        }
        try Task.checkCancellation()
        progress(1, "Finishing")
        for scratch in [downloads, work, packageCache, hubHome] { try? FileManager.default.removeItem(at: scratch) }
        await choose(seedVC)
        try finish(.test, note: "\(Self.size(of: root))\n\(remark ?? "")")
    }

    // MARK: Helpers

    /// The test take: this Mac's own voice says a sentence, and the folder
    /// just installed changes it into the voice of a second sentence.
    /// Returns a remark when the take could not be made at all.
    public static let changeATestTake: @Sendable (URL, URL, any VoiceChangerCommandRunning) async throws -> String? = { folder, scratch, runner in
        let source = scratch.appendingPathComponent("test-take.wav"), reference = scratch.appendingPathComponent("test-voice.wav")
        let say = URL(fileURLWithPath: "/usr/bin/say")
        for (file, words) in [(source, "This is a test of the voice changer."),
                              (reference, "A few seconds of another sentence, for the voice changer to listen to and copy.")] {
            let spoken = try? await runner.run(VoiceChangerCommand(executable: say, arguments: ["-o", file.path, "--data-format=LEI16@24000", words],
                                                                   folder: scratch, environment: ["PATH": "/usr/bin:/bin"], limit: 60)) { _ in }
            guard spoken?.status == 0, FileManager.default.fileExists(atPath: file.path) else {
                return "The test take was skipped: this Mac's own voice could not make one."
            }
        }
        // The heavy models run one at a time: whatever the changer was running from before is let go,
        // once it is not in the middle of a take.
        await VoiceChanger.stopWhenIdle()
        let worker: any VoiceChanging = SeedVCWorker(install: { VoiceChangerInstall(folder: folder) }, idleSeconds: 0)
        let made: ChangedVoice
        do {
            made = try await VoiceChanger.changed(source: source, reference: reference, using: worker)
        } catch {
            await worker.stop()
            throw error
        }
        await worker.stop()
        guard made.seconds > 0.5 * made.sourceSeconds else {
            throw VoiceChangerError.failed("the changed take came back far shorter than the take it was made from.")
        }
        return nil
    }

    /// A downloaded file in one of the snapshots of the folder Seed-VC keeps a repository in.
    static func file(_ name: String, in cache: URL) -> URL? {
        let snapshots = cache.appendingPathComponent("snapshots", isDirectory: true)
        let names = (try? FileManager.default.contentsOfDirectory(atPath: snapshots.path)) ?? []
        return names.sorted().map { snapshots.appendingPathComponent($0).appendingPathComponent(name) }
            .first { FileManager.default.fileExists(atPath: $0.path) }
    }

    /// What a folder takes on disk. Links are not followed, so a file kept once is counted once.
    public static func size(of folder: URL) -> Int64 {
        let keys: [URLResourceKey] = [.isRegularFileKey, .totalFileAllocatedSizeKey, .fileAllocatedSizeKey]
        guard let walk = FileManager.default.enumerator(at: folder, includingPropertiesForKeys: keys, options: [], errorHandler: { _, _ in true }) else { return 0 }
        var total: Int64 = 0
        for case let file as URL in walk {
            guard let values = try? file.resourceValues(forKeys: Set(keys)), values.isRegularFile == true else { continue }
            total += Int64(values.totalFileAllocatedSize ?? values.fileAllocatedSize ?? 0)
        }
        return total
    }

    /// "2.49 GB".
    public static func size(_ bytes: Int64) -> String {
        ByteCountFormatter.string(fromByteCount: bytes, countStyle: .file)
    }

    static let freeDiskBytes: @Sendable (URL) -> Int64 = { folder in
        var probe = folder
        while !FileManager.default.fileExists(atPath: probe.path), probe.pathComponents.count > 1 {
            probe.deleteLastPathComponent()
        }
        let values = try? probe.resourceValues(forKeys: [.volumeAvailableCapacityForImportantUsageKey])
        return values?.volumeAvailableCapacityForImportantUsage ?? 0
    }
}

// MARK: - What Settings says

/// What the voice changer's row in Settings says about the download, and
/// what can be done from it, in each of its states.
public struct VoiceChangerDownloadRow: Equatable, Sendable {
    public enum Action: String, Equatable, Sendable {
        case download, carryOn, tryAgain, stop, use, remove
    }

    /// What the row's pill says while the download decides it; nil leaves the pill to the folder.
    public var pill: String?
    public var text: String
    /// The text is a reason something cannot go on.
    public var isProblem: Bool
    /// How far a running download is, 0 to 1.
    public var fraction: Double?
    public var actions: [Action]

    public init(pill: String? = nil, text: String, isProblem: Bool = false, fraction: Double? = nil, actions: [Action] = []) {
        self.pill = pill
        self.text = text
        self.isProblem = isProblem
        self.fraction = fraction
        self.actions = actions
    }
}

public extension VoiceChangerDownload {

    /// How long the whole download took where it was measured.
    static let timeWords = "It took 3 minutes on a connection of about 45 MB a second, a third of that for its first start and a test take; a slower connection takes longer in step with the size"

    /// What the download costs, in one sentence.
    static func cost(_ recipe: SeedVCRecipe = .shipped) -> String {
        "\(size(recipe.downloadBytes)) comes over the network and it takes \(size(recipe.diskBytes)) on this Mac (\(size(recipe.peakBytes + headroomBytes)) free while it works). \(timeWords). The network is needed until it has finished, and not after."
    }

    static func title(of action: VoiceChangerDownloadRow.Action, recipe: SeedVCRecipe = .shipped) -> String {
        switch action {
        case .download: return "Download Seed-VC · \(size(recipe.downloadBytes))"
        case .carryOn: return "Carry On"
        case .tryAgain: return "Try Again"
        case .stop: return "Stop"
        case .use: return "Use It"
        case .remove: return "Remove"
        }
    }

    /// - Parameters:
    ///   - chosenFolder: the folder the voice changer runs from now ("" when none is chosen).
    ///   - refusal: why a download cannot be started now, if it cannot.
    static func row(for status: VoiceChangerDownloadStatus, recipe: SeedVCRecipe = .shipped,
                    chosenFolder: String, refusal: String? = nil) -> VoiceChangerDownloadRow {
        let chosen = chosenFolder.isEmpty ? "" : URL(fileURLWithPath: chosenFolder).standardizedFileURL.path
        let percent = Int((status.fraction * 100).rounded(.down))
        switch status.phase {
        case .notStarted:
            let offer = chosen.isEmpty
                ? "Directors Chair can download Seed-VC and set it up for you."
                : "Directors Chair can also download its own copy of Seed-VC, which then becomes the folder in use."
            if let refusal {
                return VoiceChangerDownloadRow(pill: chosen.isEmpty ? "Not set up" : nil, text: refusal, isProblem: true)
            }
            return VoiceChangerDownloadRow(pill: chosen.isEmpty ? "Not downloaded · \(size(recipe.downloadBytes))" : nil,
                                           text: "\(offer) \(cost(recipe))", actions: [.download])
        case .running:
            let step = status.step.map { "Step \($0.number) of \(VoiceChangerDownloadStep.allCases.count) · " } ?? ""
            return VoiceChangerDownloadRow(pill: "Downloading \(percent)%", text: step + (status.detail.isEmpty ? "Starting" : status.detail),
                                           fraction: status.fraction, actions: [.stop])
        case .stopped:
            let kept = "The download was stopped at \(percent)%. What has arrived is kept, and carrying on starts from there."
            if let refusal {
                return VoiceChangerDownloadRow(pill: chosen.isEmpty ? "Download stopped" : nil, text: "\(kept) \(refusal)", isProblem: true, actions: [.remove])
            }
            return VoiceChangerDownloadRow(pill: chosen.isEmpty ? "Download stopped" : nil, text: kept, actions: [.carryOn, .remove])
        case .failed(let why):
            return VoiceChangerDownloadRow(pill: chosen.isEmpty ? "Download failed" : nil,
                                           text: "The download stopped at \(percent)%. \(why)", isProblem: true,
                                           actions: refusal == nil ? [.tryAgain, .remove] : [.remove])
        case .done:
            let bytes = size(status.bytesOnDisk ?? recipe.diskBytes)
            let remark = status.remark.map { " \($0)" } ?? ""
            if chosen == status.folder {
                return VoiceChangerDownloadRow(text: "Downloaded by Directors Chair: \(bytes) on this Mac. Removing it gives that back; it can be downloaded again.\(remark)", actions: [.remove])
            }
            return VoiceChangerDownloadRow(text: "Directors Chair's own copy of Seed-VC is downloaded (\(bytes)), but \(chosen.isEmpty ? "no folder is chosen" : "another folder is in use").\(remark)", actions: [.use, .remove])
        }
    }
}

/// Lines collected from a program while it runs.
final class LineBox: @unchecked Sendable {
    private let lock = NSLock()
    private var kept: [String] = []

    func add(_ line: String) {
        lock.lock()
        kept.append(line)
        lock.unlock()
    }

    var lines: [String] {
        lock.lock()
        defer { lock.unlock() }
        return kept
    }
}

// MARK: - The real network and the real programs

/// Downloads over HTTPS, saying how far it is. It sends nothing about the
/// person, the app or the project: no cookies, no cache, a plain name.
public struct VoiceChangerURLFetcher: VoiceChangerFetching {
    public init() {}

    public func fetch(_ url: URL, to file: URL, progress: @escaping @Sendable (Int64) -> Void) async throws {
        try Task.checkCancellation()
        var request = URLRequest(url: url)
        request.setValue("voice-changer-setup", forHTTPHeaderField: "User-Agent")
        request.timeoutInterval = 60
        try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        let watcher = DownloadWatcher(to: file, progress: progress)
        let session = URLSession(configuration: .ephemeral, delegate: watcher, delegateQueue: nil)
        defer { session.finishTasksAndInvalidate() }
        let task = session.downloadTask(with: request)
        try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
                watcher.begin(continuation)
                task.resume()
            }
        } onCancel: {
            task.cancel()
        }
    }
}

/// Follows one download: how far it is, where its file goes, how it ended.
final class DownloadWatcher: NSObject, URLSessionDownloadDelegate, @unchecked Sendable {
    private let file: URL
    private let progress: @Sendable (Int64) -> Void
    private let lock = NSLock()
    private var continuation: CheckedContinuation<Void, Error>?
    private var problem: Error?

    init(to file: URL, progress: @escaping @Sendable (Int64) -> Void) {
        self.file = file
        self.progress = progress
    }

    func begin(_ continuation: CheckedContinuation<Void, Error>) {
        lock.lock()
        self.continuation = continuation
        lock.unlock()
    }

    func urlSession(_ session: URLSession, downloadTask: URLSessionDownloadTask, didWriteData bytesWritten: Int64,
                    totalBytesWritten: Int64, totalBytesExpectedToWrite: Int64) {
        progress(totalBytesWritten)
    }

    func urlSession(_ session: URLSession, downloadTask: URLSessionDownloadTask, didFinishDownloadingTo location: URL) {
        // The file is only here until this returns, so it is moved now.
        var failure: Error?
        let code = (downloadTask.response as? HTTPURLResponse)?.statusCode ?? 0
        if code != 200 {
            failure = VoiceChangerDownloadError.failed("the server answered \(code) for \(file.lastPathComponent).")
        } else {
            do {
                try? FileManager.default.removeItem(at: file)
                try FileManager.default.moveItem(at: location, to: file)
                let size = (try? file.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0
                progress(Int64(size))
            } catch {
                failure = error
            }
        }
        lock.lock()
        problem = failure
        lock.unlock()
    }

    func urlSession(_ session: URLSession, task: URLSessionTask, didCompleteWithError error: Error?) {
        lock.lock()
        let waiting = continuation
        continuation = nil
        let failure = error ?? problem
        lock.unlock()
        guard let waiting else { return }
        if let failure = failure as? URLError, failure.code == .cancelled {
            waiting.resume(throwing: CancellationError())
        } else if let failure {
            waiting.resume(throwing: failure)
        } else {
            waiting.resume()
        }
    }
}

/// The programs a download has running, so that the app's quit can stop them.
final class RunningChildren: @unchecked Sendable {
    private let lock = NSLock()
    private var children: [ObjectIdentifier: WorkerChild] = [:]

    func add(_ child: WorkerChild) { lock.lock(); children[ObjectIdentifier(child)] = child; lock.unlock() }
    func remove(_ child: WorkerChild) { lock.lock(); children[ObjectIdentifier(child)] = nil; lock.unlock() }

    func terminateAll() {
        lock.lock()
        let all = Array(children.values)
        lock.unlock()
        for child in all { child.terminate() }
    }
}

/// Runs a program to its end; stopping the task stops the program.
public struct VoiceChangerProcessRunner: VoiceChangerCommandRunning {
    public init() {}

    private static let running = RunningChildren()

    /// For the app's quit: an installer or a download left running would go
    /// on without the app. What is finished is kept, and the download
    /// carries on when it is started again.
    public static func stopAtQuit() { running.terminateAll() }

    public func run(_ command: VoiceChangerCommand, line: @escaping @Sendable (String) -> Void) async throws -> VoiceChangerCommandResult {
        try Task.checkCancellation()
        let lines = WorkerLines(), noise = WorkerNoise(), child = WorkerChild()
        let process = Process()
        process.executableURL = command.executable
        process.arguments = command.arguments
        process.currentDirectoryURL = command.folder
        process.environment = command.environment
        let stdout = Pipe(), stderr = Pipe()
        process.standardInput = FileHandle.nullDevice
        process.standardOutput = stdout
        process.standardError = stderr
        stdout.fileHandleForReading.readabilityHandler = { handle in
            let data = handle.availableData
            lines.feed(data)
            if data.isEmpty { handle.readabilityHandler = nil }
        }
        stderr.fileHandleForReading.readabilityHandler = { handle in
            let data = handle.availableData
            noise.feed(data)
            if data.isEmpty { handle.readabilityHandler = nil }
        }
        let reader = Task {
            while let text = await lines.next() { line(text) }
        }
        // A program that runs far past its time is stopped.
        let watchdog = Task {
            try? await Task.sleep(nanoseconds: UInt64(max(1, command.limit) * 1_000_000_000))
            if !Task.isCancelled { child.terminate(outOfTime: true) }
        }
        let problem = LineBox()
        let status: Int32 = await withTaskCancellationHandler {
            await withCheckedContinuation { (continuation: CheckedContinuation<Int32, Never>) in
                process.terminationHandler = { ended in
                    // Should the pipe not close with the program, its end still ends the reading.
                    DispatchQueue.global().asyncAfter(deadline: .now() + 0.3) { lines.feed(Data()) }
                    continuation.resume(returning: ended.terminationStatus)
                }
                do {
                    try process.run()
                    child.set(process)
                    Self.running.add(child)
                    if Task.isCancelled { child.terminate() }
                } catch {
                    process.terminationHandler = nil
                    problem.add(error.localizedDescription)
                    lines.feed(Data())
                    continuation.resume(returning: -1)
                }
            }
        } onCancel: {
            child.terminate()
        }
        watchdog.cancel()
        Self.running.remove(child)
        await reader.value
        if let why = problem.lines.first {
            throw VoiceChangerDownloadError.failed("\(command.executable.lastPathComponent) could not be started: \(why)")
        }
        try Task.checkCancellation()
        if child.ranOutOfTime {
            throw VoiceChangerDownloadError.failed("\(command.executable.lastPathComponent) did not finish within \(Int(command.limit)) seconds and was stopped.")
        }
        return VoiceChangerCommandResult(status: status, said: noise.tail())
    }
}
