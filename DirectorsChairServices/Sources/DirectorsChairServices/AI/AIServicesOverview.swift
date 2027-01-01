// DirectorsChairServices/AI/AIServicesOverview.swift
//
// DC-0140: the facts the AI Services pane is laid out from — which
// services run on this Mac and which in the cloud, which local engine
// stands behind each local choice, what this Mac has to run them with, and
// the one-click "use this Mac" / "use the cloud" choices. Pure, so the
// pane's rules are pinned by tests.

import Foundation

extension AIServiceOption {
    /// True for a choice that needs no server: it runs on this Mac.
    public var runsOnThisMac: Bool { healthKey == nil }
}

extension AIFunction {
    /// What the function is used for, in the app's own terms.
    public var purpose: String {
        switch self {
        case .chat: return "The assistant: answers questions and carries out project actions"
        case .text: return "Scene descriptions, script help, insights and other written text"
        case .image: return "Shot and scene previews, characters, costumes, locations, props"
        case .video: return "Moving clips generated from a shot"
        case .speech: return "Spoken dialogue for table reads and animatics"
        case .voiceReplies: return "The assistant reading its replies aloud"
        }
    }
}

/// An engine that makes AI results on this Mac.
public enum AILocalEngine: String, CaseIterable, Identifiable, Sendable {
    /// The downloadable text model (Qwen via MLX).
    case localText
    /// The downloadable image model (FLUX.2 klein via MLX).
    case storyboard
    /// The user's own ComfyUI and the models installed for it.
    case comfyUI
    /// The downloadable voice models that speak dialogue (Qwen3-TTS, svara-TTS via MLX).
    case localVoice
    /// Seed-VC in a folder of the user's own: changes a voiced take into a
    /// reference voice (DC-0196). Not one of the six tasks: it is used from
    /// Sound › Cast and by agents.
    case voiceChanger
    /// The voice built into macOS.
    case systemVoice

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .localText: return "Built-in text model"
        case .storyboard: return "Built-in picture model"
        case .comfyUI: return "Your ComfyUI"
        case .localVoice: return "Dialogue voices"
        case .voiceChanger: return "Voice changer"
        case .systemVoice: return "System voice"
        }
    }

    public var systemImage: String {
        switch self {
        case .localText: return "brain"
        case .storyboard: return "pencil.and.outline"
        case .comfyUI: return "square.stack.3d.up"
        case .localVoice: return "waveform"
        case .voiceChanger: return "person.wave.2"
        case .systemVoice: return "speaker.wave.2"
        }
    }

    public var purpose: String {
        switch self {
        case .localText: return "Writes text and answers questions. Downloaded once, then works offline."
        case .storyboard: return "Draws sketch and comic frames, edits pictures and uses references. Downloaded once, then works offline."
        case .comfyUI: return "Makes pictures with the models and workflows you installed yourself."
        case .localVoice: return "Speaks dialogue in each character's voice, with the line's emotion. Downloaded once, then works offline and costs nothing per line."
        case .voiceChanger: return "Changes takes that are already voiced into the voice of a character's recording: the same words and timing, in any language. Runs Seed-VC, downloaded here or installed by you, as a separate program."
        case .systemVoice: return "Reads the assistant's replies aloud. Built into macOS."
        }
    }

    /// The engine behind a local choice for a function; nil for a cloud choice.
    public static func engine(for function: AIFunction, wireId: String) -> AILocalEngine? {
        switch (function, wireId) {
        case (.chat, "device"), (.text, "device"): return .localText
        case (.image, "device"): return .storyboard
        case (.image, "comfyui"): return .comfyUI
        case (.speech, "device"): return .localVoice
        case (.voiceReplies, "device"): return .systemVoice
        default: return nil
        }
    }

    /// The functions currently set to use this engine.
    public func functionsInUse(selection: (AIFunction) -> String) -> [AIFunction] {
        AIFunction.allCases.filter { Self.engine(for: $0, wireId: selection($0)) == self }
    }
}

/// Which local engines can do work right now.
public struct AILocalReadiness: Equatable, Sendable {
    public var localText: Bool
    public var storyboard: Bool
    public var comfyUI: Bool
    public var localVoice: Bool

    public init(localText: Bool, storyboard: Bool, comfyUI: Bool, localVoice: Bool = false) {
        self.localText = localText
        self.storyboard = storyboard
        self.comfyUI = comfyUI
        self.localVoice = localVoice
    }

    public func isReady(_ engine: AILocalEngine) -> Bool {
        switch engine {
        case .localText: return localText
        case .storyboard: return storyboard
        case .comfyUI: return comfyUI
        case .localVoice: return localVoice
        case .voiceChanger: return VoiceChangerInstall.chosen().isReady
        case .systemVoice: return true
        }
    }

    /// Whether a catalog choice can be used: a local one when its engine is
    /// ready, a cloud one when the server offers it (unknown = not blocked).
    public func isAvailable(_ option: AIServiceOption, for function: AIFunction, health: AIProviderHealth?) -> Bool {
        if let engine = AILocalEngine.engine(for: function, wireId: option.wireId) { return isReady(engine) }
        guard let health else { return true }
        return health.isAvailable(option)
    }
}

/// One click that sets several functions at once.
public enum AIServicePreset: String, Sendable {
    case thisMac, cloud

    /// The choices the preset makes, as function → wire id. Only functions
    /// it changes are listed.
    ///
    /// This Mac: text, pictures and voice replies move to a local engine
    /// that is ready (your ComfyUI before the built-in picture model).
    /// The assistant stays where it is: the local model can talk but
    /// cannot carry out project actions. Dialogue voices move once a voice
    /// model is downloaded. Video has no local engine.
    ///
    /// Cloud: every function goes to its first cloud service.
    public func choices(readiness: AILocalReadiness) -> [AIFunction: String] {
        switch self {
        case .thisMac:
            var result: [AIFunction: String] = [.voiceReplies: "device"]
            if readiness.localText { result[.text] = "device" }
            if readiness.localVoice { result[.speech] = "device" }
            if readiness.comfyUI {
                result[.image] = "comfyui"
            } else if readiness.storyboard {
                result[.image] = "device"
            }
            return result
        case .cloud:
            var result: [AIFunction: String] = [:]
            for function in AIFunction.allCases {
                if let cloud = AIProviderCatalog.options(for: function).first(where: { !$0.runsOnThisMac }) {
                    result[function] = cloud.wireId
                }
            }
            return result
        }
    }
}

/// What this Mac has to run local models with.
public struct MacFacts: Equatable, Sendable {
    public var chip: String
    public var memoryBytes: UInt64
    public var freeDiskBytes: Int64
    public var isAppleSilicon: Bool

    public init(chip: String, memoryBytes: UInt64, freeDiskBytes: Int64, isAppleSilicon: Bool) {
        self.chip = chip
        self.memoryBytes = memoryBytes
        self.freeDiskBytes = freeDiskBytes
        self.isAppleSilicon = isAppleSilicon
    }

    public static var current: MacFacts {
        var size = 0
        sysctlbyname("machdep.cpu.brand_string", nil, &size, nil, 0)
        var name = [CChar](repeating: 0, count: max(size, 1))
        sysctlbyname("machdep.cpu.brand_string", &name, &size, nil, 0)
        let chip = String(cString: name).trimmingCharacters(in: .whitespaces)
        let home = URL(fileURLWithPath: NSHomeDirectory())
        let free = (try? home.resourceValues(forKeys: [.volumeAvailableCapacityForImportantUsageKey]))?
            .volumeAvailableCapacityForImportantUsage ?? 0
        #if arch(arm64)
        let silicon = true
        #else
        let silicon = false
        #endif
        return MacFacts(chip: chip.isEmpty ? "This Mac" : chip, memoryBytes: ProcessInfo.processInfo.physicalMemory,
                        freeDiskBytes: free, isAppleSilicon: silicon)
    }

    /// "Apple M3 Max · 36 GB memory · 179 GB free".
    public var summary: String {
        let memory = Int((Double(memoryBytes) / 1_073_741_824).rounded())
        let gigabyte = 1_000_000_000.0
        let space = Double(freeDiskBytes) / gigabyte
        let free = space >= 10 ? "\(Int(space.rounded())) GB" : String(format: "%.1f GB", space)
        return "\(chip) · \(memory) GB memory · \(free) free"
    }

    /// Whether a download of this size fits with working room to spare.
    public func hasRoom(for bytes: Int64) -> Bool {
        freeDiskBytes >= bytes + bytes / 5
    }
}
