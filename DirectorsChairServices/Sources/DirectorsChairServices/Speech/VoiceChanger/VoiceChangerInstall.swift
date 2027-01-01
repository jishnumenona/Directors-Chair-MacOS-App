// DirectorsChairServices/Speech/VoiceChanger/VoiceChangerInstall.swift
//
// DC-0196: the Seed-VC folder on this Mac. It is either a folder the
// person points the app at, where Seed-VC already works (its program, its
// own Python environment and its weights), the way they point it at their
// ComfyUI; or the folder the app downloads itself (VoiceChangerDownload).
// The check below says exactly what a folder lacks, so "not set up" is
// never a guess.

import Foundation

public struct VoiceChangerInstall: Equatable, Sendable {

    /// Where the chosen folder is remembered.
    public static let folderKey = "pref.ai.voiceChanger.seedVCFolder"

    /// The settings the folder is read from and written to (tests put their own in).
    nonisolated(unsafe) public static var defaults: UserDefaults = .standard

    /// The folder, nil when none is chosen.
    public var folder: URL?

    public init(folder: URL?) { self.folder = folder }

    /// The folder chosen in Settings.
    public static func chosen() -> VoiceChangerInstall {
        let path = (defaults.string(forKey: folderKey) ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        return VoiceChangerInstall(folder: path.isEmpty ? nil : URL(fileURLWithPath: (path as NSString).expandingTildeInPath, isDirectory: true))
    }

    /// Remembers a folder, or forgets it with nil.
    public static func choose(_ folder: URL?) {
        if let folder { defaults.set(folder.standardizedFileURL.path, forKey: folderKey) } else { defaults.removeObject(forKey: folderKey) }
    }

    // MARK: - What a working folder holds

    /// The program the worker runs.
    public static let program = "inference.py"
    /// Where Seed-VC's own Python is looked for, in order.
    public static let pythons = [".venv/bin/python", "venv/bin/python", ".venv/bin/python3", "venv/bin/python3"]

    /// The weights of the 44.1 kHz model, as Seed-VC keeps them after its first run.
    public static let weights: [(what: String, folder: String, file: String)] = [
        ("the voice model", "checkpoints/models--Plachta--Seed-VC", "DiT_seed_v2_uvit_whisper_base_f0_44k_bigvgan_pruned_ft_ema_v2.pth"),
        ("the speaker model", "checkpoints/models--funasr--campplus", "campplus_cn_common.bin"),
        ("the pitch model", "checkpoints/models--lj1995--VoiceConversionWebUI", "rmvpe.pt"),
        ("the 44.1 kHz vocoder", "checkpoints/hf_cache/models--nvidia--bigvgan_v2_44khz_128band_512x", "bigvgan_generator.pt"),
        ("the speech model", "checkpoints/hf_cache/models--openai--whisper-small", "model.safetensors")
    ]

    // MARK: - A folder the app downloaded itself

    /// Where the app's own download keeps its marks inside a Seed-VC folder.
    public static func marks(in folder: URL) -> URL { folder.appendingPathComponent(".directorschair", isDirectory: true) }
    /// The mark left once the weights are all here and each has been checked.
    public static let weightsMark = "weights"

    /// Whether this folder was downloaded by the app and its weights were
    /// checked. Such a folder is complete, so its program is run without
    /// the network: it cannot fetch anything else, and nothing leaves this Mac.
    public var isDownloadedByApp: Bool {
        guard let folder else { return false }
        return FileManager.default.fileExists(atPath: Self.marks(in: folder).appendingPathComponent(Self.weightsMark).path)
    }

    /// Seed-VC's own Python, when the folder has one.
    public var python: URL? {
        guard let folder else { return nil }
        return Self.pythons.map { folder.appendingPathComponent($0) }
            .first { FileManager.default.isExecutableFile(atPath: $0.path) }
    }

    /// Whether a downloaded file is in one of the snapshots of a Hugging Face cache folder.
    private static func holds(_ file: String, in cache: URL) -> Bool {
        let snapshots = cache.appendingPathComponent("snapshots", isDirectory: true)
        let names = (try? FileManager.default.contentsOfDirectory(atPath: snapshots.path)) ?? []
        return names.contains { FileManager.default.fileExists(atPath: snapshots.appendingPathComponent($0).appendingPathComponent(file).path) }
    }

    /// What the folder lacks, each as a few plain words. Empty when it can run.
    public var missing: [String] {
        guard let folder else { return ["a Seed-VC folder (none is chosen)"] }
        var isFolder: ObjCBool = false
        guard FileManager.default.fileExists(atPath: folder.path, isDirectory: &isFolder), isFolder.boolValue else {
            return ["the folder itself (there is none at \(folder.path))"]
        }
        var lacks: [String] = []
        if !FileManager.default.fileExists(atPath: folder.appendingPathComponent(Self.program).path) {
            lacks.append("Seed-VC's program (\(Self.program))")
        }
        if python == nil { lacks.append("its Python environment (\(Self.pythons[0]))") }
        if !FileManager.default.fileExists(atPath: folder.appendingPathComponent("checkpoints").path) {
            lacks.append("its weights (the checkpoints folder)")
        } else {
            for weight in Self.weights where !Self.holds(weight.file, in: folder.appendingPathComponent(weight.folder)) {
                lacks.append("\(weight.what) (\(weight.file))")
            }
        }
        return lacks
    }

    /// One sentence saying why the voice changer cannot run, or nil when it can.
    public var problem: String? {
        guard let folder else {
            return "The voice changer is not set up. Download it, or choose the folder where Seed-VC is installed, in Settings › AI Services, under On this Mac."
        }
        let lacks = missing
        guard !lacks.isEmpty else { return nil }
        if lacks.count == 1, lacks[0].hasPrefix("the folder itself") {
            return "The voice changer's folder is gone: there is no folder at \(folder.path). Choose it again in Settings › AI Services."
        }
        // In a folder of the person's own, the weights are fetched by Seed-VC itself.
        let weights = Self.weights.contains { weight in lacks.contains { $0.contains(weight.file) } }
        return "\(folder.path) is not a working Seed-VC folder. It lacks \(Self.list(lacks))."
            + (weights ? " Seed-VC fetches its weights the first time its own \(Self.program) is run with the 44.1 kHz settings." : "")
    }

    public var isReady: Bool { problem == nil }

    /// "a, b and c".
    static func list(_ items: [String]) -> String {
        guard items.count > 1 else { return items.first ?? "" }
        return items.dropLast().joined(separator: ", ") + " and " + items[items.count - 1]
    }
}
