// DirectorsChairServices/AI/AIProviderSelection.swift
//
// Per-function AI service choice (DC-0056). Three pieces, one file:
//
//  AIFunction        — the app's AI FUNCTIONS (what the user is doing),
//                      as opposed to providers (who does it).
//  AIProviderCatalog — the honest truth table: which services can do each
//                      function ON THIS CLIENT's wire, and which gateway
//                      /health key tells us the server can actually serve
//                      them. Nothing dead is listed (the old preferences
//                      pane still offered Sora/Kling — providers the wire
//                      dropped in July 2026).
//  AIProviderSelection — the ONE place a generation call asks "which
//                      provider?". Reads the same UserDefaults keys the
//                      preferences pane writes, falls back to the shipped
//                      default, and refuses to return a service that
//                      cannot do the function (a stale stored value from
//                      an older build degrades to the default, silently
//                      and safely).

import Foundation

// MARK: - Functions

/// One AI-powered thing the user does in the app. Raw values are the
/// UserDefaults suffix — stable, never rename.
public enum AIFunction: String, CaseIterable, Identifiable, Sendable {
    case chat = "chat"                 // the assistant's agent loop
    case text = "text"                 // one-shot text generation
    case image = "image"               // stills: shots, characters, locations…
    case video = "video"               // Veo shot clips
    case speech = "speech"             // dialogue voices (TTS)
    case voiceReplies = "voiceReplies" // the assistant speaking its replies

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .chat: return "AI Assistant (chat)"
        case .text: return "Text Generation"
        case .image: return "Image Generation"
        case .video: return "Video Generation"
        case .speech: return "Dialogue Voices"
        case .voiceReplies: return "Voice Replies"
        }
    }

    public var systemImage: String {
        switch self {
        case .chat: return "sparkles"
        case .text: return "text.bubble"
        case .image: return "photo"
        case .video: return "film"
        case .speech: return "waveform"
        case .voiceReplies: return "speaker.wave.2"
        }
    }

    /// The preferences key this function's choice lives under. chat/text/
    /// image/video/voiceReplies predate this file — their keys are frozen
    /// (existing users keep their choices); speech is new with DC-0056.
    public var preferenceKey: String {
        switch self {
        case .chat: return "pref.ai.chatProvider"
        case .text: return "pref.ai.textProvider"
        case .image: return "pref.ai.imageProvider"
        case .video: return "pref.ai.videoProvider"
        case .speech: return "pref.ai.speechProvider"
        case .voiceReplies: return "pref.ai.voiceReplyEngine"
        }
    }
}

// MARK: - Catalog

/// One selectable service for a function.
public struct AIServiceOption: Equatable, Identifiable, Sendable {
    /// The wire id sent to the gateway (or "device" for on-device engines).
    public let wireId: String
    public let displayName: String
    /// The gateway /health `providers` key that must be true for this
    /// option to work — nil for on-device options, which need no server.
    public let healthKey: String?
    /// DC-0057: true when the option runs on the bundled local model —
    /// available only while the DC-0055 engine reports READY (weights on
    /// disk, Apple Silicon). Distinct from plain on-device options like
    /// system TTS, which are always available.
    public let requiresLocalModel: Bool
    /// DC-0065: true when the option runs on the STORYBOARD image model —
    /// gated on that engine being able to actually draw (weights on disk
    /// AND the diffusion core present), the same never-assume-fine rule.
    public let requiresStoryboardModel: Bool
    /// DC-0138: true when the option runs on the user's own ComfyUI —
    /// available once a usable workflow is set up in Settings.
    public let requiresComfyUI: Bool

    public var id: String { wireId }

    public init(wireId: String, displayName: String, healthKey: String?,
                requiresLocalModel: Bool = false,
                requiresStoryboardModel: Bool = false,
                requiresComfyUI: Bool = false) {
        self.requiresComfyUI = requiresComfyUI
        self.wireId = wireId
        self.displayName = displayName
        self.healthKey = healthKey
        self.requiresLocalModel = requiresLocalModel
        self.requiresStoryboardModel = requiresStoryboardModel
    }
}

public enum AIProviderCatalog {

    /// The services that can genuinely do each function on this client's
    /// wire. This list IS the preferences UI — adding a provider here is
    /// the whole client-side story once the gateway serves it.
    public static func options(for function: AIFunction) -> [AIServiceOption] {
        switch function {
        case .chat:
            return [
                AIServiceOption(wireId: "google", displayName: "Google Gemini", healthKey: "google"),
                AIServiceOption(wireId: "anthropic", displayName: "Anthropic Claude", healthKey: "anthropic"),
                AIServiceOption(wireId: "deepseek", displayName: "DeepSeek", healthKey: "deepseek"),
                // DC-0059: conversation-only on-device chat — the local
                // model answers questions but cannot run project actions
                // (a 3B model can't drive the tool-call loop honestly).
                AIServiceOption(wireId: "device", displayName: "On-device (chat only)",
                                healthKey: nil, requiresLocalModel: true),
            ]
        case .text:
            return [
                AIServiceOption(wireId: "google", displayName: "Google Gemini", healthKey: "google"),
                AIServiceOption(wireId: "deepseek", displayName: "DeepSeek", healthKey: "deepseek"),
                AIServiceOption(wireId: "openai", displayName: "OpenAI", healthKey: "openai"),
                AIServiceOption(wireId: "anthropic", displayName: "Anthropic Claude", healthKey: "anthropic"),
                // DC-0057: the bundled local model (DC-0055's engine)
                // serves one-shot text — free, offline, selectable only
                // while its weights are actually on disk.
                AIServiceOption(wireId: "device", displayName: "On-device (local model)",
                                healthKey: nil, requiresLocalModel: true),
            ]
        case .image:
            return [
                AIServiceOption(wireId: "google_imagen", displayName: "Google Imagen", healthKey: "google"),
                AIServiceOption(wireId: "stability", displayName: "Stability AI", healthKey: "stability"),
                // DC-0065: the downloaded Storyboard model serves image
                // generation as ink-sketch frames — free and offline, and
                // deliberately sketch-only (Product-Versions v1.8 §3.7).
                AIServiceOption(wireId: "device", displayName: "On-device",
                                healthKey: nil, requiresStoryboardModel: true),
                // DC-0138: the user's own ComfyUI and the models they
                // installed for it — free, on this Mac, set up in the
                // ComfyUI card of Settings.
                AIServiceOption(wireId: "comfyui", displayName: "ComfyUI",
                                healthKey: nil, requiresComfyUI: true),
            ]
        case .video:
            // Veo is the only provider the wire can address (server spec
            // §19 decision) — the old Sora/Kling chips were dead options.
            return [
                AIServiceOption(wireId: "google_veo", displayName: "Google Veo", healthKey: "google_veo"),
            ]
        case .speech:
            return [
                AIServiceOption(wireId: "google", displayName: "Google Gemini", healthKey: "google"),
                AIServiceOption(wireId: "elevenlabs", displayName: "ElevenLabs", healthKey: "elevenlabs"),
                // DC-0158: a downloaded voice model (Qwen3-TTS or
                // svara-TTS) speaking the line on this Mac.
                AIServiceOption(wireId: "device", displayName: "On this Mac", healthKey: nil),
            ]
        case .voiceReplies:
            return [
                AIServiceOption(wireId: "gemini", displayName: "Gemini (~1¢/reply)", healthKey: "google"),
                AIServiceOption(wireId: "device", displayName: "On-device (free)", healthKey: nil),
            ]
        }
    }

    /// The shipped default — always the FIRST catalog entry, so the
    /// default can never be a service the function doesn't offer.
    public static func defaultOption(for function: AIFunction) -> AIServiceOption {
        options(for: function)[0]
    }
}

// MARK: - Selection

/// The single resolution point between "the user picked services in
/// preferences" and "this call needs a provider". Reads the pane's
/// UserDefaults keys directly, so package call sites need no app types.
public final class AIProviderSelection: @unchecked Sendable {

    public static let shared = AIProviderSelection()

    let defaults: UserDefaults

    public init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
    }

    /// The chosen wire id for a function — the stored choice when it is
    /// one of the function's real options, else the shipped default (a
    /// stale value from an older build must degrade safely, never reach
    /// the wire).
    public func wireId(for function: AIFunction) -> String {
        let stored = defaults.string(forKey: function.preferenceKey)
        let options = AIProviderCatalog.options(for: function)
        if let stored, options.contains(where: { $0.wireId == stored }) {
            return stored
        }
        return AIProviderCatalog.defaultOption(for: function).wireId
    }

    /// The same choice as a typed AIProvider for AIServiceClient requests.
    /// (voiceReplies' "device"/"gemini" ids are engine names, not wire
    /// providers — callers there use `wireId(for:)` directly.)
    public func provider(for function: AIFunction) -> AIProvider {
        if function == .image, let chosen = projectImageProvider { return chosen }
        return AIProvider(rawValue: wireId(for: function))
            ?? AIProvider(rawValue: AIProviderCatalog.defaultOption(for: function).wireId)
            ?? .google
    }
}

// MARK: - Model choice (DC-0059)

/// One selectable model within a provider. `id` is the wire value the
/// gateway forwards verbatim to the provider ("" = the server's default —
/// the request omits the field entirely).
public struct AIModelOption: Equatable, Identifiable, Sendable {
    public let id: String
    public let displayName: String

    public init(id: String, displayName: String) {
        self.id = id
        self.displayName = displayName
    }

    public static let serverDefault = AIModelOption(id: "", displayName: "Server default")
}

public enum AIModelCatalog {

    /// Models a provider genuinely accepts for a function, verified against
    /// the gateway adapters (every list starts with Server default — the
    /// adapter's own documented fallback). Functions absent here have no
    /// client model choice: VIDEO because the Veo adapter ignores request
    /// models (adapter-pinned), speech because only ElevenLabs would honor
    /// it. The local "device" service has its own catalog below.
    public static func options(for function: AIFunction,
                               wireId: String) -> [AIModelOption] {
        // DC-0195: dialogue spoken by Google can ask for a Gemini 3.8 voice
        // model by name. "Server default" is the model the server speaks
        // with when a request names none.
        if function == .speech {
            guard wireId == "google" else { return [] }
            return [.serverDefault] + OnlineVoiceModel.named.map {
                AIModelOption(id: $0, displayName: OnlineVoiceModel.displayName($0))
            }
        }
        guard function == .text || function == .chat || function == .image else {
            return []
        }
        switch wireId {
        case "google" where function != .image:
            return [.serverDefault,
                    AIModelOption(id: "gemini-2.5-flash", displayName: "Gemini 2.5 Flash (server default)"),
                    AIModelOption(id: "gemini-2.5-pro", displayName: "Gemini 2.5 Pro")]
        case "deepseek":
            return [.serverDefault,
                    AIModelOption(id: "deepseek-chat", displayName: "DeepSeek Chat (server default)"),
                    AIModelOption(id: "deepseek-reasoner", displayName: "DeepSeek Reasoner")]
        case "openai":
            return [.serverDefault,
                    AIModelOption(id: "gpt-4o", displayName: "GPT-4o (server default)"),
                    AIModelOption(id: "gpt-4o-mini", displayName: "GPT-4o mini")]
        case "anthropic":
            return [.serverDefault,
                    AIModelOption(id: "claude-sonnet-5", displayName: "Claude Sonnet 5 (server default)"),
                    AIModelOption(id: "claude-opus-5", displayName: "Claude Opus 5"),
                    AIModelOption(id: "claude-haiku-4-5-20251001", displayName: "Claude Haiku 4.5")]
        case "google_imagen":
            return [.serverDefault,
                    AIModelOption(id: "gemini-2.5-flash-image", displayName: "Gemini 2.5 Flash Image (server default)"),
                    // DC-0090: the Gemini 3 image models honour the size class
                    // (2K/4K), so Full HD previews come out sharp instead of
                    // upscaled from 1344×768.
                    AIModelOption(id: "gemini-3.1-flash-image", displayName: "Gemini 3.1 Flash Image (true 2K/4K)"),
                    AIModelOption(id: "gemini-3-pro-image-preview", displayName: "Gemini 3 Pro Image (highest quality)")]
        case "stability":
            return [.serverDefault]
        default:
            return []
        }
    }

    /// Whether the pane should render a model picker for this pairing.
    public static func hasChoice(for function: AIFunction, wireId: String) -> Bool {
        options(for: function, wireId: wireId).count > 1
    }
}

/// The curated LOCAL models (DC-0059): one family, three sizes, all
/// ungated mlx-community 4-bit conversions — the 3B is the proven
/// original. Bigger sizes are for Macs with the memory to enjoy them.
public struct LocalModelOption: Equatable, Identifiable, Sendable {
    public let id: String            // Hugging Face repo id
    public let displayName: String
    public let approxBytes: Int64
    public let detail: String

    public init(id: String, displayName: String, approxBytes: Int64, detail: String) {
        self.id = id
        self.displayName = displayName
        self.approxBytes = approxBytes
        self.detail = detail
    }
}

public enum LocalModelCatalog {
    public static let options: [LocalModelOption] = [
        LocalModelOption(id: "mlx-community/Qwen2.5-3B-Instruct-4bit",
                         displayName: "Qwen 2.5 3B (balanced)",
                         approxBytes: 1_900_000_000,
                         detail: "The default — good quality, comfortable on 8GB Macs"),
        LocalModelOption(id: "mlx-community/Qwen2.5-1.5B-Instruct-4bit",
                         displayName: "Qwen 2.5 1.5B (fast)",
                         approxBytes: 1_000_000_000,
                         detail: "Snappiest, lighter answers"),
        LocalModelOption(id: "mlx-community/Qwen2.5-7B-Instruct-4bit",
                         displayName: "Qwen 2.5 7B (best quality)",
                         approxBytes: 4_400_000_000,
                         detail: "Needs a 16GB+ Mac"),
    ]

    public static let preferenceKey = "pref.ai.localModel"

    public static var selected: LocalModelOption {
        selected(in: .standard)
    }

    /// The stored choice, degraded to the default when the stored id is
    /// unknown (same fail-safe rule as provider selection).
    public static func selected(in defaults: UserDefaults) -> LocalModelOption {
        let stored = defaults.string(forKey: preferenceKey)
        return options.first { $0.id == stored } ?? options[0]
    }
}

extension AIProviderSelection {

    /// The chosen model for the function's CURRENT service, nil when the
    /// user left "Server default" (the request then omits the field and
    /// the adapter's documented fallback applies). Unknown stored values
    /// pass through deliberately — Custom entries are power-user wire ids.
    public func modelId(for function: AIFunction) -> String? {
        let stored = defaults.string(forKey: Self.modelKey(
            function: function, wireId: wireId(for: function)))
        guard let stored, !stored.isEmpty else { return nil }
        return stored
    }

    public static func modelKey(function: AIFunction, wireId: String) -> String {
        "pref.ai.model.\(function.rawValue).\(wireId)"
    }
}

// MARK: - Server availability

/// What the gateway can actually serve right now — the /health `providers`
/// map (spec §8.2: an adapter registers only when its key is configured).
public struct AIProviderHealth: Equatable, Sendable {
    public let providers: [String: Bool]
    /// DC-0195: the voice models each speech provider can be asked for by
    /// name, the server's own first. Empty from a server that speaks with
    /// one fixed model.
    public let speechModels: [String: [String]]
    public let checkedAt: Date

    public init(providers: [String: Bool], speechModels: [String: [String]] = [:], checkedAt: Date) {
        self.providers = providers
        self.speechModels = speechModels
        self.checkedAt = checkedAt
    }

    /// Whether the server can be asked for this voice model by name.
    public func speaks(_ model: String, provider: String = "google") -> Bool {
        speechModels[provider]?.contains(model) ?? false
    }

    /// nil healthKey = on-device = always available.
    public func isAvailable(_ option: AIServiceOption) -> Bool {
        guard let key = option.healthKey else { return true }
        return providers[key] ?? false
    }
}

/// Fetches the availability map. One call, tolerant decode: a degraded
/// gateway (503) still reports its providers, so preferences stay honest
/// even mid-incident.
public struct AIProviderHealthClient: Sendable {
    private let baseURL: URL
    private let session: URLSession

    public init(baseURL: URL = ServiceEnvironment.aiProxyURL,
                session: URLSession = .shared) {
        self.baseURL = baseURL
        self.session = session
    }

    public func fetch() async -> AIProviderHealth? {
        let url = baseURL.appendingPathComponent("health")
        var request = URLRequest(url: url)
        request.timeoutInterval = 10
        guard let (data, _) = try? await session.data(for: request),
              let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let providers = object["providers"] as? [String: Bool] else {
            return nil
        }
        let speechModels = object["speech_models"] as? [String: [String]] ?? [:]
        if baseURL == ServiceEnvironment.aiProxyURL { OnlineVoiceModel.learn(speechModels) }
        return AIProviderHealth(providers: providers, speechModels: speechModels, checkedAt: Date())
    }
}

// MARK: - On-device visual style (DC-0066)

extension AIProviderSelection {

    /// UserDefaults key for the on-device look — stable, never rename.
    public static let visualStyleKey = "pref.ai.onDeviceVisualStyle"
    /// DC-0093: show every image prompt for review before it is sent.
    public static let reviewImagePromptsKey = "pref.ai.reviewImagePrompts"

    /// The look every on-device drawing uses (Settings → Storyboard
    /// Model). Unknown stored values degrade to Sketch, the classic
    /// storyboard look — the same fail-safe rule as provider selection.
    public var visualStyle: VisualStyle {
        get {
            VisualStyle(rawValue: defaults.string(forKey: Self.visualStyleKey) ?? "") ?? .sketch
        }
        set {
            defaults.set(newValue.rawValue, forKey: Self.visualStyleKey)
        }
    }

    /// N-046 (owner, 28 Dec 2026: "The local image generation model on
    /// comfy UI … is capable of realistic images. Include that also in the
    /// image generation settings"). A project's look for its pictures:
    /// the two drawn looks, or photographs.
    public static let realisticLook = "realistic"

    /// Whether the user's own ComfyUI has been pointed at.
    public var comfyUIIsSetUp: Bool {
        !(defaults.string(forKey: ComfySettings.Key.workflowsFolder) ?? "").trimmingCharacters(in: .whitespaces).isEmpty
    }

    /// Who draws the open project's pictures when the project has a look of
    /// its own, because the look decides it: the model inside the app draws
    /// only Sketch and Comic, and photographs come from the user's ComfyUI.
    /// nil = the project follows Settings › AI Services (it has no look of
    /// its own, or asks for photographs on a Mac with no ComfyUI set up).
    public var projectImageProvider: AIProvider? {
        switch ProjectImageDefaults.shared.look ?? "" {
        case Self.realisticLook: return comfyUIIsSetUp ? .comfyUI : nil
        case VisualStyle.sketch.rawValue, VisualStyle.comic.rawValue: return .onDevice
        default: return nil
        }
    }

    /// The look a drawing made now is given: the open project's own
    /// (DC-0173), else the app's setting.
    public var lookForDrawing: VisualStyle {
        VisualStyle(rawValue: ProjectImageDefaults.shared.look ?? "") ?? visualStyle
    }
}

// MARK: - A project's picture look (DC-0173, N-046)

/// One choice in Project Settings › the look of this project's pictures.
public struct PictureLookChoice: Equatable, Sendable {
    /// What is stored on the project: "" (follow the app), "sketch",
    /// "comic" or "realistic".
    public let value: String
    public let name: String
    public let detail: String
    /// False when the choice cannot be drawn on this Mac as it is set up.
    public let available: Bool
}

public enum PictureLooks {
    /// The choices, in the order shown. `appService` is the name of the
    /// picture service chosen in Settings › AI Services and `appLook` the
    /// look chosen there for the model inside the app; `comfyModel` is the
    /// model of the ComfyUI workflow that would draw a new picture, nil
    /// when ComfyUI is not set up or has no workflow that can.
    public static func choices(appService: String, appServiceIsInApp: Bool, appLook: VisualStyle,
                               comfyModel: String?) -> [PictureLookChoice] {
        let followed = appServiceIsInApp ? "\(appService), \(appLook.displayName)" : appService
        var all = [PictureLookChoice(value: "", name: "Same as the app",
                                     detail: "Settings › AI Services: \(followed)", available: true)]
        all += VisualStyle.allCases.map {
            PictureLookChoice(value: $0.rawValue, name: $0.displayName, detail: $0.detail, available: true)
        }
        all.append(PictureLookChoice(
            value: AIProviderSelection.realisticLook, name: "Realistic",
            detail: comfyModel.map { "Photographs, drawn by \(modelLabel($0)) in your ComfyUI. Minutes a picture." }
                ?? "Photographs. Needs your own ComfyUI: set it up in Settings › AI Services.",
            available: comfyModel != nil))
        return all
    }

    /// "flux3-image-klein-bf16" → "FLUX 3 (flux3-image-klein-bf16)", so the
    /// family is said in the words people use for it; other models are
    /// named by their file.
    public static func modelLabel(_ file: String) -> String {
        let plain = file.lowercased().replacingOccurrences(of: "-", with: "").replacingOccurrences(of: "_", with: "").replacingOccurrences(of: ".", with: "")
        if plain.contains("flux3") { return "FLUX 3 (\(file))" }
        if plain.contains("flux2") { return "FLUX 2 (\(file))" }
        return file
    }
}
