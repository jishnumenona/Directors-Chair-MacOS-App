// DirectorsChairServices/Sources/DirectorsChairServices/AI/AIServiceClient.swift
//
// Multi-provider AI Service Client for DirectorsChair
// Supports OpenAI, Anthropic, Google, Stability, DeepSeek

import Foundation
import DirectorsChairCore

// MARK: - AI Provider

/// Available AI providers
public enum AIProvider: String, Sendable, CaseIterable {
    case openai = "openai"
    case anthropic = "anthropic"
    case google = "google"
    case googleGemini = "google_gemini"
    case googleImagen = "google_imagen"
    case stability = "stability"
    case deepseek = "deepseek"
    case elevenlabs = "elevenlabs"
    case googleVeo = "google_veo"
    /// DC-0057: the bundled local model (Qwen 3B via MLX). Never sent to
    /// the wire — generateText routes it to the on-device engine before
    /// any network code runs.
    case onDevice = "device"
    /// DC-0138: the user's own ComfyUI on this Mac. Never sent to the
    /// gateway — generateImage routes it to the ComfyUI engine.
    case comfyUI = "comfyui"

    /// True for services that run on this Mac and need no gateway.
    public var runsLocally: Bool { self == .onDevice || self == .comfyUI }

    /// Default provider for text generation
    public static var defaultTextProvider: AIProvider { .deepseek }

    /// Default provider for image generation
    public static var defaultImageProvider: AIProvider { .googleImagen }

    /// Default provider for video generation
    public static var defaultVideoProvider: AIProvider { .googleVeo }
}

// MARK: - AI Service Error

/// Errors specific to the AI service client
public enum AIClientError: LocalizedError, Sendable {
    case serverUnavailable(String)
    case providerNotAvailable(String)
    case requestFailed(String)
    case invalidResponse(String)
    case generationFailed(String)
    case timeout
    case networkError(String)
    case invalidConfiguration(String)
    case authenticationRequired
    case quotaExceeded(String)
    case rateLimited(retryAfter: Int)
    /// The user reviewed the prompt and chose not to send it (DC-0093).
    case cancelled

    public var errorDescription: String? {
        switch self {
        case .serverUnavailable(let url):
            return "AI server unavailable at \(url). Please ensure the server is running."
        case .providerNotAvailable(let provider):
            return "AI provider '\(provider)' is not available. Please configure API key."
        case .requestFailed(let reason):
            return "AI request failed: \(reason)"
        case .invalidResponse(let reason):
            return "Invalid AI response: \(reason)"
        case .generationFailed(let reason):
            return "AI generation failed: \(reason)"
        case .timeout:
            return "AI request timed out. AI operations can take time."
        case .networkError(let message):
            return "Network error: \(message)"
        case .invalidConfiguration(let reason):
            return "Invalid configuration: \(reason)"
        case .authenticationRequired:
            return "Your session has expired. Please sign out and sign back in from the account menu to continue using AI features."
        case .quotaExceeded(let detail):
            return "Usage quota exceeded: \(detail)"
        case .rateLimited(let retryAfter):
            return "Rate limited. Please wait \(retryAfter) seconds."
        case .cancelled:
            return "Generation cancelled."
        }
    }
}

// MARK: - AI Generation Type

/// Types of AI content generation
public enum AIGenerationType: String, Sendable {
    case text
    case image
    case audio
    case video
    case characterAnalysis
    case sceneDescription
    case dialogueEnhancement
}

// MARK: - Text Generation Request

/// Request for text generation
public struct TextGenerationRequest: Sendable {
    public var prompt: String
    public var provider: AIProvider
    public var model: String?
    public var maxTokens: Int
    public var temperature: Double
    public var systemPrompt: String?
    public var imageBase64: String?
    public var imageMimeType: String
    
    public init(
        prompt: String,
        provider: AIProvider = .deepseek,
        model: String? = nil,
        maxTokens: Int = 1000,
        temperature: Double = 0.7,
        systemPrompt: String? = nil,
        imageBase64: String? = nil,
        imageMimeType: String = "image/png"
    ) {
        self.prompt = prompt
        self.provider = provider
        self.model = model
        self.maxTokens = maxTokens
        self.temperature = temperature
        self.systemPrompt = systemPrompt
        self.imageBase64 = imageBase64
        self.imageMimeType = imageMimeType
    }
}

// MARK: - Text Generation Response

/// Response from text generation
public struct TextGenerationResponse: Sendable {
    public var text: String
    public var provider: AIProvider
    public var model: String
    public var usage: TokenUsage
    
    public init(text: String, provider: AIProvider, model: String, usage: TokenUsage) {
        self.text = text
        self.provider = provider
        self.model = model
        self.usage = usage
    }
}

/// Token usage information
public struct TokenUsage: Sendable {
    public var promptTokens: Int
    public var completionTokens: Int
    public var totalTokens: Int
    
    public init(promptTokens: Int = 0, completionTokens: Int = 0, totalTokens: Int = 0) {
        self.promptTokens = promptTokens
        self.completionTokens = completionTokens
        self.totalTokens = totalTokens
    }
}

// MARK: - Image Generation Request

/// A labeled reference image sent alongside the generation prompt.
public struct ReferenceImage: Sendable, Equatable {
    public var base64: String
    public var mimeType: String
    public var label: String

    public init(base64: String, mimeType: String = "image/png", label: String) {
        self.base64 = base64
        self.mimeType = mimeType
        self.label = label
    }
}

/// Request for image generation
public struct ImageGenerationRequest: Sendable {
    public var prompt: String
    public var provider: AIProvider
    public var model: String?
    public var aspectRatio: String
    public var numberOfImages: Int
    public var referenceImageBase64: String?
    public var referenceMimeType: String?
    /// Multiple labeled reference images (location, character, costume).
    public var referenceImages: [ReferenceImage]?
    /// DC-0066: the provider-neutral description of the picture. The
    /// on-device engine draws from THIS (purpose + plain subject +
    /// framing); `prompt` stays the cloud providers' photoreal text.
    /// nil = the on-device route recovers a subject from `prompt`.
    public var brief: VisualBrief?
    /// DC-0069: marked spots of an annotation edit — the on-device
    /// engine repaints only these; cloud providers read the positions
    /// from the prompt text as before.
    public var editRegions: [EditRegion]
    /// DC-0073: the request says it is an edit of an existing picture
    /// (set by `AnnotationEditComposer`) — no more reading the prompt's
    /// first words to find out. Not part of the cloud body.
    public var isEdit: Bool
    /// DC-0090: the exact size the picture must be delivered at (a shot,
    /// scene or location preview = the project's preview resolution). nil =
    /// the provider's own size (character studies, props, posters).
    public var targetSize: ImageTargetSize?

    public init(
        prompt: String,
        provider: AIProvider = .googleImagen,
        model: String? = nil,
        aspectRatio: String = "16:9",
        numberOfImages: Int = 1,
        referenceImageBase64: String? = nil,
        referenceMimeType: String? = nil,
        referenceImages: [ReferenceImage]? = nil,
        brief: VisualBrief? = nil,
        editRegions: [EditRegion] = [],
        isEdit: Bool = false,
        targetSize: ImageTargetSize? = nil
    ) {
        self.prompt = prompt
        self.provider = provider
        self.model = model
        self.aspectRatio = aspectRatio
        self.numberOfImages = numberOfImages
        self.referenceImageBase64 = referenceImageBase64
        self.referenceMimeType = referenceMimeType
        self.referenceImages = referenceImages
        self.brief = brief
        self.editRegions = editRegions
        self.isEdit = isEdit
        self.targetSize = targetSize
    }

    /// True for "change this existing picture" asks (annotation edits,
    /// vision-board redraws): they only make sense with a provider that
    /// takes the picture as input.
    public var isEditOfExistingImage: Bool {
        // "Edit this image…", "Edit this scene preview…", "Edit this shot preview…"
        isEdit || prompt.lowercased().hasPrefix("edit this ")
    }
}

extension AIServiceClient {
    /// The wire body every CLOUD provider receives for an image ask — the
    /// contract the Gemini/Imagen adapters were built against. Pure so a
    /// test can pin that on-device-only fields (brief, edit regions) never
    /// change a byte of it.
    static func cloudImageBody(for request: ImageGenerationRequest,
                               preferredModel: String?) -> [String: Any] {
        var body: [String: Any] = [
            "prompt": request.prompt,
            "provider": request.provider.rawValue,
            "aspect_ratio": request.aspectRatio,
            "n": request.numberOfImages
        ]
        // DC-0059: call-site model wins; else the preferences choice; else
        // the server default (field omitted).
        if let model = request.model ?? preferredModel {
            body["model"] = model
        }
        // DC-0090: the size class for models that honour it; the shape rides
        // in aspect_ratio as before (the gateway forwards both to Gemini).
        if let target = request.targetSize {
            body["image_size"] = target.cloudSizeClass
        }
        if let refs = request.referenceImages, !refs.isEmpty {
            body["reference_images"] = refs.map { ref in
                ["base64": ref.base64, "mime_type": ref.mimeType, "label": ref.label]
            }
        } else if let refImage = request.referenceImageBase64 {
            body["reference_image_base64"] = refImage
            body["reference_mime_type"] = request.referenceMimeType ?? "image/png"
        }
        return body
    }

    /// The request's pictures as raw bytes with their labels: the single
    /// reference first (the picture being edited, or the scene's one
    /// reference), then the labelled set ordered by what a composition
    /// needs most — location, characters, props, costumes — capped at
    /// klein's practical four.
    /// The order kinds of picture are given to the engine in, lowest
    /// first; anything else comes last, a location's named angle among
    /// them. DC-0173 tried the angle first, as the place, with a sentence
    /// of its own: on the real model, across three rounds, that cost the
    /// people their likeness (a cap lost in 8 of 9 pictures, a person
    /// drawn twice) while the pictures made the old way kept it in 7 of
    /// 7, so the old way stands. A variable so a side-by-side check can
    /// try another order.
    nonisolated(unsafe) static var onDeviceReferenceOrder: [String: Int] = ["location": 0, "character": 1, "prop": 2, "costume": 3]

    static func onDeviceReferences(for request: ImageGenerationRequest) -> (pictures: [Data], labels: [String]) {
        var pictures: [Data] = []
        var labels: [String] = []
        if let single = request.referenceImageBase64, let data = Data(base64Encoded: single) {
            pictures.append(data); labels.append("")
        }
        let kindOf: (String) -> String = { $0.split(separator: ":").first.map(String.init)?.lowercased() ?? "" }
        let rank: (String) -> Int = { Self.onDeviceReferenceOrder[kindOf($0)] ?? 4 }
        // Composing a shot or scene: full-body costume sheets make the model
        // reproduce a sheet of panels (owner-reported collage); wardrobe
        // reaches it through the face picture and the subject text instead.
        let composing = [.shot, .scene, .moodboard].contains(request.brief?.purpose ?? .moodboard)
        // A shot draws the people the shot names (DC-0071: an insert of
        // Noor's hand drew all three of the scene's characters because every
        // scene reference rode along). When the shot's subject names at
        // least one character, only those characters' pictures go in.
        let named = Self.charactersNamed(in: request.brief?.subject ?? "",
                                         among: (request.referenceImages ?? []).map(\.label))
        let shotScoped = request.brief?.purpose == .shot && !named.isEmpty
        // An edit repaints the FIRST picture the surface sent; re-ranking by
        // kind moved a scene's location plate ahead of the preview being
        // edited (annotation review, 2026-08-28) — edits keep their order.
        let editing = request.brief?.purpose == .edit || request.isEditOfExistingImage
        let kept = (request.referenceImages ?? []).enumerated()
            .filter { !(composing && kindOf($0.element.label) == "costume") }
            .filter { !(shotScoped && kindOf($0.element.label) == "character" && !named.contains($0.element.label)) }
        // DC-0173: a prop's picture as the fourth picture makes the model
        // draw a person twice (real-model check, 28 Dec 2026: place + two
        // people + a lantern drew a third man in 3 of 3 pictures; without
        // the lantern's picture, 3 of 3 had the two people and one lantern,
        // drawn from its words). So prop pictures go only while three or
        // fewer pictures are going in all.
        let others = kept.filter { kindOf($0.element.label) != "prop" }.count
        let ordered = kept
            .filter { !(composing && !editing && kindOf($0.element.label) == "prop" && others >= 3) }
            .sorted { editing ? $0.offset < $1.offset
                              : (rank($0.element.label), $0.offset) < (rank($1.element.label), $1.offset) }
        for (_, reference) in ordered {
            if let data = Data(base64Encoded: reference.base64) {
                pictures.append(data); labels.append(reference.label)
            }
        }
        return (Array(pictures.prefix(4)), Array(labels.prefix(4)))
    }

    /// The "character:<name>" labels whose name (or its first word) appears
    /// in the subject text, whole-word and case-insensitive.
    static func charactersNamed(in subject: String, among labels: [String]) -> Set<String> {
        // Only the shot's own description counts — the subject goes on to
        // list "People in the frame", which would name everyone it lists.
        let description = StoryboardSubjects.description(before: subject)
        var found: Set<String> = []
        for label in labels {
            let parts = label.split(separator: ":", maxSplits: 1).map(String.init)
            guard parts.count == 2, parts[0].lowercased() == "character" else { continue }
            if StoryboardSubjects.mentions(description, name: parts[1]) { found.insert(label) }
        }
        return found
    }
}

// MARK: - Image Generation Response

/// Response from image generation
public struct ImageGenerationResponse: Sendable {
    public var images: [Data]
    public var provider: AIProvider
    public var model: String
    
    public init(images: [Data], provider: AIProvider, model: String) {
        self.images = images
        self.provider = provider
        self.model = model
    }
}

// MARK: - Video Generation Request

/// Request for video generation
public struct VideoGenerationRequest: Sendable {
    public var prompt: String
    public var provider: AIProvider
    public var durationSeconds: Double
    public var quality: String              // "Standard", "High", "Ultra"
    public var aspectRatio: String           // "16:9", "9:16", "1:1"
    public var fps: Int
    public var cameraMotion: String          // "Static", "Pan", "Zoom", "Tracking"
    public var subjectMotion: String         // "Static", "Walking", "Running"
    public var negativePrompt: String?
    public var startFrameBase64: String?     // Base64 of start keyframe
    public var endFrameBase64: String?       // Base64 of end keyframe
    /// Mid-shot keyframes sent as provider reference images for subject/scene
    /// consistency. The gateway forwards at most 3.
    public var referenceFrames: [ReferenceImage]?
    public var resolution: String?           // "720p", "1080p"
    public var shotId: String?
    public var projectId: String?

    public init(
        prompt: String,
        provider: AIProvider = .googleVeo,
        durationSeconds: Double = 5.0,
        quality: String = "High",
        aspectRatio: String = "16:9",
        fps: Int = 24,
        cameraMotion: String = "Static",
        subjectMotion: String = "Static",
        negativePrompt: String? = nil,
        startFrameBase64: String? = nil,
        endFrameBase64: String? = nil,
        referenceFrames: [ReferenceImage]? = nil,
        resolution: String? = nil,
        shotId: String? = nil,
        projectId: String? = nil
    ) {
        self.prompt = prompt
        self.provider = provider
        self.durationSeconds = durationSeconds
        self.quality = quality
        self.aspectRatio = aspectRatio
        self.fps = fps
        self.cameraMotion = cameraMotion
        self.subjectMotion = subjectMotion
        self.negativePrompt = negativePrompt
        self.startFrameBase64 = startFrameBase64
        self.endFrameBase64 = endFrameBase64
        self.referenceFrames = referenceFrames
        self.resolution = resolution
        self.shotId = shotId
        self.projectId = projectId
    }
}

// MARK: - Video Generation Response

/// Response from video generation
public struct VideoGenerationResponse: Sendable {
    public var jobId: String
    public var status: VideoJobStatus
    public var videoURL: String?
    public var thumbnailURL: String?
    public var progress: Double?             // 0-100
    public var estimatedTimeSeconds: Int?
    public var errorMessage: String?
    public var cost: Double?

    public init(
        jobId: String,
        status: VideoJobStatus = .pending,
        videoURL: String? = nil,
        thumbnailURL: String? = nil,
        progress: Double? = nil,
        estimatedTimeSeconds: Int? = nil,
        errorMessage: String? = nil,
        cost: Double? = nil
    ) {
        self.jobId = jobId
        self.status = status
        self.videoURL = videoURL
        self.thumbnailURL = thumbnailURL
        self.progress = progress
        self.estimatedTimeSeconds = estimatedTimeSeconds
        self.errorMessage = errorMessage
        self.cost = cost
    }
}

/// Video generation job status
public enum VideoJobStatus: String, Sendable {
    case pending
    case processing
    case completed
    case failed
}

// MARK: - Speech Generation Request

/// Request for speech generation via TTS
public struct SpeechGenerationRequest: Sendable {
    public var text: String
    public var provider: AIProvider
    public var voiceName: String?
    public var emotion: String?
    public var characterName: String?
    public var voiceTone: String?
    public var voicePersonality: String?
    public var voicePace: String?
    public var voiceAccent: String?
    public var voiceAge: String?
    // DC-0158: what a voice model on this Mac is told besides the fields
    // above. A model that builds the voice from a description needs the
    // speaker stated outright; the server's voices do not, so none of
    // these is sent over the wire.
    /// "male", "female", or nil when not known.
    public var voiceGender: String?
    /// The character's age in years, or nil.
    public var characterAge: Int?
    /// How the character always sounds ("calm and authoritative").
    public var voiceStyle: String?
    /// How THIS line is spoken, without the character's standing style.
    public var lineEmotion: String?
    /// DC-0165: the character's chosen voice, copied on this Mac when the
    /// voice-copying model is downloaded. nil: the voice is made from the
    /// description.
    public var voiceReference: LocalVoiceReference?
    /// Where the model starts from when it makes a voice. nil: the same
    /// place for the same character every time. Set to hear other voices
    /// from one description.
    public var voiceSeed: UInt64?
    /// The model on this Mac that must speak it (a `LocalVoiceModel` id),
    /// whatever the chosen model is. nil: the usual choice.
    public var localVoiceModel: String?
    /// DC-0195: the online model asked for by name, one of the server's
    /// `speech_models`. nil: the server's own.
    public var model: String?

    public init(
        text: String,
        provider: AIProvider = .google,
        voiceName: String? = nil,
        emotion: String? = nil,
        characterName: String? = nil,
        voiceTone: String? = nil,
        voicePersonality: String? = nil,
        voicePace: String? = nil,
        voiceAccent: String? = nil,
        voiceAge: String? = nil
    ) {
        self.text = text
        self.provider = provider
        self.voiceName = voiceName
        self.emotion = emotion
        self.characterName = characterName
        self.voiceTone = voiceTone
        self.voicePersonality = voicePersonality
        self.voicePace = voicePace
        self.voiceAccent = voiceAccent
        self.voiceAge = voiceAge
    }

    /// The one voice instruction sent with the line: who the character
    /// sounds like, then how this line is spoken. The server wraps it as
    /// "Say in a <instruction> voice: <line>".
    public var styleInstruction: String? {
        var parts: [String] = []
        func add(_ value: String?, _ shape: (String) -> String = { $0 }) {
            let text = value?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            if !text.isEmpty, !["none", "normal", "neutral", "default", "n/a"].contains(text.lowercased()) {
                parts.append(shape(text))
            }
        }
        // DC-0164: who speaks, stated outright. An online voice is a fixed
        // person, so this cannot change who is heard; it tells the
        // performance how old and who the character is.
        let person = ["male": "man's", "female": "woman's"][voiceGender?.lowercased() ?? ""]
        if let years = characterAge, years > 0 {
            parts.append(person.map { "\(years)-year-old \($0)" } ?? "\(years)-year-old's")
        } else if let person {
            parts.append(person)
        }
        add(voiceAge) { $0.lowercased() }
        add(voiceTone) { "\($0.lowercased()) tone" }
        add(voicePersonality) { $0.lowercased() }
        add(voicePace) { "\($0.lowercased()) pace" }
        add(voiceAccent) { "\($0) accent" }
        add(emotion) { text in
            for lead in ["Say ", "Speak "] where text.hasPrefix(lead) { return String(text.dropFirst(lead.count)) }
            return text
        }
        parts.removeAll(where: \.isEmpty)
        return parts.isEmpty ? nil : parts.joined(separator: ", ")
    }

    /// DC-0195: how the line is spoken, for a model that takes the
    /// direction beside the words and not inside one sentence: this line's
    /// own direction first, then who is speaking. The same attributes as
    /// `styleInstruction`, in an order a direction reads in.
    public var styleDirection: String? {
        func clean(_ value: String?) -> String? {
            let text = value?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            return text.isEmpty || ["none", "normal", "neutral", "default", "n/a"].contains(text.lowercased()) ? nil : text
        }
        guard lineEmotion != nil || voiceStyle != nil || voiceGender != nil || characterAge != nil else {
            // Not built from a character: the one instruction is all there is.
            return styleInstruction
        }
        var how: [String] = []
        if let line = clean(lineEmotion) { how.append(line) }
        if let standing = clean(voiceStyle) { how.append(standing) }
        var who: [String] = []
        let person = ["male": "man", "female": "woman"][voiceGender?.lowercased() ?? ""]
        if let years = characterAge, years > 0 {
            who.append("a \(years)-year-old\(person.map { " " + $0 } ?? "")")
        } else if let person {
            who.append("a \(person)")
        }
        if let age = clean(voiceAge) { who.append("\(age.lowercased()) voice") }
        if let tone = clean(voiceTone) { who.append("\(tone.lowercased()) tone") }
        if let personality = clean(voicePersonality) { who.append(personality.lowercased()) }
        if let pace = clean(voicePace) { who.append("\(pace.lowercased()) pace") }
        if let accent = clean(voiceAccent) { who.append("\(accent) accent") }
        var parts: [String] = []
        if !how.isEmpty { parts.append(how.joined(separator: ", ")) }
        if !who.isEmpty { parts.append("Speaker: " + who.joined(separator: ", ")) }
        return parts.isEmpty ? nil : parts.joined(separator: ". ")
    }

    /// DC-0164: THE request for one line of dialogue. Every place that
    /// voices a line builds it here, so every attribute on the
    /// character's Voice page, and the line's own emotion, is in every
    /// prompt: gender, age in years, the voice, tone, personality, pace,
    /// voice age, accent and style, then how this line is spoken.
    /// `suggestedVoice` is the voice the project's casting rule gives a
    /// character who has none.
    /// `projectFolder` is where the project's files are: with it, a
    /// character's chosen voice (DC-0165) travels with the line.
    /// `marked` is the line's words with momentary sounds marked in them
    /// (DC-0195); it is what is read only by a model that reads such
    /// marks, and only while it still holds the line's words. `model` is
    /// the online model asked for by name; nil takes the one chosen in
    /// Settings for the provider.
    public static func line(text: String, characterName: String, character: Character?, tags: [String] = [],
                            delivery: String? = nil, marked: String? = nil, provider: AIProvider,
                            model: String? = nil, suggestedVoice: String? = nil,
                            projectFolder: URL? = VoiceChoice.openProjectFolder()) -> SpeechGenerationRequest {
        let model = provider == .google ? (model ?? OnlineVoiceModel.chosen(for: provider)) : nil
        let text = InlineSounds.transcript(of: text, marked: marked, model: model)
        let cast = character.flatMap { VoiceCasting.isCast($0) ? $0.voice : nil }
        let voice = cast ?? suggestedVoice ?? (character?.gender.lowercased() == "female" ? "Kore" : "Charon")
        var said: [String] = []
        if let style = character?.voiceStyle?.trimmingCharacters(in: .whitespacesAndNewlines), !style.isEmpty { said.append(style) }
        if let emotion = LocalVoicePrompt.lineEmotion(delivery: delivery, tags: tags) { said.append(emotion) }
        return SpeechGenerationRequest(text: text, provider: provider, voiceName: voice,
                                       emotion: said.isEmpty ? nil : "Say \(said.joined(separator: ", "))",
                                       characterName: characterName, voiceTone: character?.voiceTone,
                                       voicePersonality: character?.voicePersonality, voicePace: character?.voicePace,
                                       voiceAccent: character?.voiceAccent, voiceAge: character?.voiceAge)
            .describing(character, delivery: delivery, tags: tags)
            .copying(VoiceChoice.reference(for: character, projectFolder: projectFolder))
            .spoken(by: model)
    }

    /// The same request, spoken by an online model asked for by name.
    public func spoken(by model: String?) -> SpeechGenerationRequest {
        var request = self
        request.model = (model ?? "").isEmpty ? nil : model
        return request
    }

    /// The same request, voiced by copying a chosen voice when there is one.
    public func copying(_ reference: LocalVoiceReference?) -> SpeechGenerationRequest {
        var request = self
        request.voiceReference = reference
        return request
    }

    /// What is sent to the server. The character's voice fields travel
    /// inside the one instruction and NOT as separate fields: the server
    /// drops the instruction — and with it the line's own direction —
    /// whenever a separate voice field is present (DC-0147).
    /// The same request with the speaker and the line's own emotion
    /// stated for a voice model on this Mac: the character's gender, age
    /// and standing style, and how this line is spoken (its delivery, else
    /// its tags that describe a sound).
    public func describing(_ character: Character?, delivery: String?, tags: [String]) -> SpeechGenerationRequest {
        var request = self
        if let character {
            let gender = character.gender.lowercased()
            request.voiceGender = ["male", "female"].contains(gender) ? gender : nil
            request.characterAge = character.age > 0 ? character.age : nil
            request.voiceStyle = character.voiceStyle
        }
        request.lineEmotion = LocalVoicePrompt.lineEmotion(delivery: delivery, tags: tags)
        return request
    }

    public var wireFields: [String: String] {
        var body = ["text": text, "provider": provider.rawValue]
        if let voiceName { body["voice_name"] = voiceName }
        if let styleInstruction { body["emotion"] = styleInstruction }
        if let characterName { body["character_name"] = characterName }
        // DC-0195: a model asked for by name, and for one that takes the
        // direction beside the words, that direction. `emotion` still
        // travels: a server without the model speaks with its own.
        if let model, !model.isEmpty, provider == .google {
            body["model"] = model
            if OnlineVoiceModel.readsInlineSounds(model), let direction = styleDirection { body["style"] = direction }
        }
        return body
    }
}

/// What the server said it can speak with, asked once and kept for ten
/// minutes. An answer that lists no model is kept for half a minute only,
/// so a server that has just been updated is noticed without a relaunch.
actor SpeechModelsMemo {
    static let shared = SpeechModelsMemo()
    private var kept: [URL: (models: [String: [String]], at: Date)] = [:]

    func models(baseURL: URL, session: URLSession) async -> [String: [String]]? {
        if let memo = kept[baseURL], Date().timeIntervalSince(memo.at) < (memo.models.isEmpty ? 30 : 600) { return memo.models }
        guard let health = await AIProviderHealthClient(baseURL: baseURL, session: session).fetch() else { return nil }
        kept[baseURL] = (health.speechModels, Date())
        return health.speechModels
    }
}

// MARK: - Speech Generation Response

/// Response from speech generation
public struct SpeechGenerationResponse: Sendable {
    public var audioData: Data
    public var mimeType: String

    public init(audioData: Data, mimeType: String) {
        self.audioData = audioData
        self.mimeType = mimeType
    }
}

// MARK: - Server Health Response

/// Health check response from AI server
public struct AIServerHealth: Sendable {
    public var status: String
    public var service: String
    public var timestamp: Date
    public var providers: [String: Bool]
    
    public var isHealthy: Bool {
        status == "healthy"
    }
    
    public func isProviderAvailable(_ provider: AIProvider) -> Bool {
        // Normalize provider names
        let normalizedKey: String
        switch provider {
        case .googleGemini, .googleImagen:
            normalizedKey = "google"
        default:
            normalizedKey = provider.rawValue
        }
        return providers[normalizedKey] ?? false
    }
}

// MARK: - AI Service Client Actor

/// Thread-safe AI service client
/// Handles all communication with the AI Proxy server
/// DC-0093: a chance to SEE (and change) every image prompt before it is
/// sent — the app installs one reviewer; every surface goes through it.
/// Return nil to cancel the generation.
public protocol ImagePromptReviewing: Sendable {
    func review(_ request: ImageGenerationRequest) async -> ImageGenerationRequest?
}

public actor AIServiceClient {
    /// DC-0093: installed by the app; nil = send as composed.
    public var promptReviewer: (any ImagePromptReviewing)?

    public func setPromptReviewer(_ reviewer: (any ImagePromptReviewing)?) {
        promptReviewer = reviewer
    }
    
    // MARK: - Properties
    
    private let baseURL: URL
    private let timeout: TimeInterval
    private let session: URLSession
    private var projectName: String

    /// Auth token for authenticated API requests.
    /// Set by AuthManager on login/refresh/logout.
    private var authToken: String?

    /// Optional closure that provides the current access token dynamically.
    /// When set, this is called before each request to get the freshest token,
    /// so token refreshes in AuthManager are automatically picked up.
    public var tokenProvider: (() -> String?)?

    /// Optional async closure that attempts to refresh the auth token.
    /// Called automatically when a 401 is received. Should refresh the token
    /// and return the new access token, or nil if refresh failed.
    public var tokenRefresher: (() async -> String?)?

    /// Shared instance with default configuration
    public static let shared = AIServiceClient()

    /// DC-0057: the engine behind `.onDevice` text requests. A seam, not
    /// a convenience — real MLX aborts under SPM test runners (its
    /// metallib only ships inside app bundles), so tests MUST be able to
    /// substitute a stub. Production never touches this.
    nonisolated(unsafe) public static var onDeviceTextEngine: any OnDeviceTextResponding
        = MLXInsightEngine.shared

    /// DC-0065: the engine behind `.onDevice` IMAGE requests — the same
    /// seam discipline as text (tests substitute a scripted engine; the
    /// real one only draws inside app bundles).
    nonisolated(unsafe) public static var onDeviceImageEngine: any StoryboardEngine
        = LocalImageEngine.shared

    /// DC-0158: the engine behind `.onDevice` SPEECH requests: a
    /// downloaded voice model on this Mac (tests substitute a scripted one).
    nonisolated(unsafe) public static var onDeviceSpeechEngine: any OnDeviceSpeechGenerating
        = LocalVoiceEngine.shared

    /// DC-0138: the engine behind `.comfyUI` image requests (tests
    /// substitute a scripted one).
    nonisolated(unsafe) public static var comfyImageEngine: any ComfyImageGenerating
        = ComfyImageEngine.shared

    /// DC-0090: the picture at the request's target size. A local repaint
    /// of a marked-up source keeps the source's untouched pixels exactly
    /// (DC-0069) by merging the repaint into the source inside the marks;
    /// everything else is resampled to the target. No target = untouched.
    static func delivered(_ picture: Data, for request: ImageGenerationRequest, source: Data?) -> Data {
        guard let target = request.targetSize else { return picture }
        if request.provider == .onDevice, request.isEditOfExistingImage,
           !request.editRegions.isEmpty, let source,
           let merged = ImageResampler.merge(edited: picture, ontoSource: source, regions: request.editRegions) {
            return ImageResampler.resample(merged, to: target) ?? merged
        }
        return ImageResampler.resample(picture, to: target) ?? picture
    }

    static func onDeviceImageSize(for aspectRatio: String) -> (width: Int, height: Int) {
        switch aspectRatio {
        case "9:16": return (432, 768)
        case "1:1": return (640, 640)
        case "4:3": return (704, 528)
        case "3:4": return (528, 704)
        default: return (768, 432)   // 16:9 and anything unrecognized
        }
    }

    // MARK: - Initialization

    /// Initialize with custom configuration
    /// - Parameters:
    ///   - baseURL: AI Proxy server URL (default: https://directorschair.app/ai)
    ///   - timeout: Request timeout in seconds (default: 120)
    ///   - projectName: Current project name for usage tracking
    public init(
        baseURL: String = ServiceEnvironment.aiProxyURLString,
        timeout: TimeInterval = 120,
        projectName: String = ""
    ) {
        // baseURL can come from a user-editable preference, so fall back to the
        // known-good default rather than force-unwrapping (a bad string would
        // otherwise crash the app on first AI call).
        let trimmed = baseURL.trimmingCharacters(in: CharacterSet(charactersIn: "/"))
        self.baseURL = URL(string: trimmed) ?? ServiceEnvironment.aiProxyURL
        self.timeout = timeout
        self.projectName = projectName

        let config = URLSessionConfiguration.default
        config.timeoutIntervalForRequest = timeout
        config.timeoutIntervalForResource = timeout * 2
        self.session = URLSession(configuration: config)
    }

    // MARK: - Configuration

    /// Update the project name for usage tracking
    public func setProjectName(_ name: String) {
        self.projectName = name
    }

    /// Update the auth token (called by AuthManager on login/refresh/logout).
    public func setAuthToken(_ token: String?) {
        self.authToken = token
    }

    /// Apply auth header to a URLRequest if a token is available.
    /// Prefers the dynamic tokenProvider over the static authToken.
    private func applyAuthHeader(to request: inout URLRequest) {
        let token = tokenProvider?() ?? authToken
        if let token {
            request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        }
    }

    /// Perform a URLRequest with automatic token refresh on 401.
    /// If the first attempt returns 401 and a tokenRefresher is available,
    /// refreshes the token, updates the auth header, and retries once.
    private func performWithAutoRefresh(_ request: URLRequest) async throws -> (Data, HTTPURLResponse) {
        var req = request

        let (data, response) = try await session.data(for: req)
        guard let httpResponse = response as? HTTPURLResponse else {
            throw AIClientError.invalidResponse("Not an HTTP response")
        }

        if httpResponse.statusCode == 401, let refresher = tokenRefresher {
            // Attempt token refresh
            if let newToken = await refresher() {
                self.authToken = newToken
                req.setValue("Bearer \(newToken)", forHTTPHeaderField: "Authorization")
                let (retryData, retryResponse) = try await session.data(for: req)
                guard let retryHttp = retryResponse as? HTTPURLResponse else {
                    throw AIClientError.invalidResponse("Not an HTTP response")
                }
                return (retryData, retryHttp)
            }
        }

        return (data, httpResponse)
    }
    
    // MARK: - Health & Status
    
    /// Check AI server health and available providers
    public func checkHealth() async throws -> AIServerHealth {
        let url = baseURL.appendingPathComponent("health")
        
        let (data, response) = try await session.data(from: url)
        
        guard let httpResponse = response as? HTTPURLResponse else {
            throw AIClientError.invalidResponse("Not an HTTP response")
        }
        
        guard httpResponse.statusCode == 200 else {
            throw AIClientError.serverUnavailable(baseURL.absoluteString)
        }
        
        let json = try JSONSerialization.jsonObject(with: data) as? [String: Any]
        
        let status = json?["status"] as? String ?? "unknown"
        let service = json?["service"] as? String ?? "unknown"
        let timestampString = json?["timestamp"] as? String
        let providersDict = json?["providers"] as? [String: Bool] ?? [:]
        
        let timestamp: Date
        if let ts = timestampString {
            let formatter = ISO8601DateFormatter()
            timestamp = formatter.date(from: ts) ?? Date()
        } else {
            timestamp = Date()
        }
        
        return AIServerHealth(
            status: status,
            service: service,
            timestamp: timestamp,
            providers: providersDict
        )
    }
    
    /// Check if a specific provider is available
    public func isProviderAvailable(_ provider: AIProvider) async -> Bool {
        do {
            let health = try await checkHealth()
            return health.isProviderAvailable(provider)
        } catch {
            return false
        }
    }
    
    /// Test connection to AI server
    public func testConnection() async -> Bool {
        do {
            let health = try await checkHealth()
            return health.isHealthy
        } catch {
            return false
        }
    }
    
    // MARK: - Text Generation
    
    /// Generate text using AI
    public func generateText(_ request: TextGenerationRequest) async throws -> TextGenerationResponse {
        // DC-0057: the local model never touches the network — route it to
        // the on-device engine BEFORE the server availability guard (which
        // would otherwise ask /health about a provider the server has
        // never heard of).
        if request.provider == .onDevice {
            let text = try await Self.onDeviceTextEngine.respond(
                prompt: request.prompt,
                systemPrompt: request.systemPrompt,
                maxTokens: request.maxTokens,
                temperature: request.temperature)
            return TextGenerationResponse(
                text: text, provider: .onDevice,
                model: MLXInsightEngine.shared.modelId,
                usage: TokenUsage())   // on-device = $0, no metering
        }
        // Verify provider availability
        guard await isProviderAvailable(request.provider) else {
            throw AIClientError.providerNotAvailable(request.provider.rawValue)
        }
        
        let url = baseURL.appendingPathComponent("generate/text")
        var urlRequest = URLRequest(url: url)
        urlRequest.httpMethod = "POST"
        urlRequest.setValue("application/json", forHTTPHeaderField: "Content-Type")
        urlRequest.setValue("application/json", forHTTPHeaderField: "Accept")
        applyAuthHeader(to: &urlRequest)

        var body: [String: Any] = [
            "prompt": request.prompt,
            "provider": request.provider.rawValue,
            "max_tokens": request.maxTokens,
            "temperature": request.temperature
        ]

        // DC-0059: an explicit model from the call site wins; otherwise the
        // preferences' per-provider choice; otherwise omit the field and the
        // adapter's documented default applies.
        if let model = request.model
            ?? AIProviderSelection.shared.modelId(for: .text) {
            body["model"] = model
        }
        if let systemPrompt = request.systemPrompt {
            body["system_prompt"] = systemPrompt
        }
        if let imageBase64 = request.imageBase64 {
            body["image_base64"] = imageBase64
            body["image_mime_type"] = request.imageMimeType
        }
        
        urlRequest.httpBody = try JSONSerialization.data(withJSONObject: body)

        let (data, httpResponse) = try await performWithAutoRefresh(urlRequest)

        // Handle auth/quota/rate-limit errors
        switch httpResponse.statusCode {
        case 401:
            throw AIClientError.authenticationRequired
        case 429:
            let retryAfter = Int(httpResponse.value(forHTTPHeaderField: "Retry-After") ?? "60") ?? 60
            let errorBody = String(data: data, encoding: .utf8) ?? ""
            if errorBody.contains("quota") {
                throw AIClientError.quotaExceeded(errorBody)
            }
            throw AIClientError.rateLimited(retryAfter: retryAfter)
        case 200:
            break
        default:
            let errorMessage = String(data: data, encoding: .utf8) ?? "Unknown error"
            throw AIClientError.requestFailed("HTTP \(httpResponse.statusCode): \(errorMessage)")
        }

        guard let json = try JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            throw AIClientError.invalidResponse("Invalid JSON response")
        }

        guard json["success"] as? Bool == true else {
            let error = json["error"] as? String ?? "Unknown error"
            throw AIClientError.generationFailed(error)
        }

        guard let dataDict = json["data"] as? [String: Any],
              let text = dataDict["text"] as? String else {
            throw AIClientError.invalidResponse("Missing text in response")
        }
        
        let model = dataDict["model"] as? String ?? request.model ?? "unknown"
        
        let usageDict = json["usage"] as? [String: Int] ?? [:]
        let usage = TokenUsage(
            promptTokens: usageDict["prompt_tokens"] ?? 0,
            completionTokens: usageDict["completion_tokens"] ?? 0,
            totalTokens: usageDict["total_tokens"] ?? 0
        )
        
        let textResponse = TextGenerationResponse(
            text: text,
            provider: request.provider,
            model: model,
            usage: usage
        )

        // Track usage
        let finalUsage = usage
        let finalProvider = request.provider.rawValue
        let finalModel = model
        await MainActor.run {
            AIUsageTracker.shared.recordTextUsage(
                provider: finalProvider,
                model: finalModel,
                promptTokens: finalUsage.promptTokens,
                completionTokens: finalUsage.completionTokens
            )
        }

        return textResponse
    }
    
    /// Whether an image ask can be served right now: the on-device
    /// engine needs no server at all (DC-0066 — a sketch must work on a
    /// train), every other provider needs the gateway reachable.
    public func imageServiceReachable() async -> Bool {
        if AIProviderSelection.shared.provider(for: .image).runsLocally { return true }
        return await testConnection()
    }

    /// DC-0073: the one entry point for an annotation edit. Every surface
    /// hands over an `AnnotationEdit`; the composer builds the one request
    /// shape for the selected provider; what cannot be done is said, never
    /// quietly replaced by a fresh generation.
    public func editImage(_ edit: AnnotationEdit, provider: AIProvider? = nil) async throws -> Data {
        guard !edit.pins.isEmpty else {
            throw AIClientError.invalidConfiguration("Add a mark and say what to change there.")
        }
        guard !edit.source.isEmpty else {
            throw AIClientError.invalidConfiguration("There is no picture to edit — generate one first, then mark it up.")
        }
        let chosen = provider ?? AIProviderSelection.shared.provider(for: .image)
        if !chosen.runsLocally, !(await imageServiceReachable()) {
            throw AIClientError.serverUnavailable("Could not reach the image service — check the connection and try again.")
        }
        // DC-0075: on-device, several pins are several passes — each pin's
        // circle with that pin's instruction alone, the previous pass's
        // picture as the source — so every change lands where it was marked.
        // (One list of instructions over N free circles left the pairing to
        // the model.) The cloud model reads the positions from the prompt,
        // so it keeps the single request.
        let passes: [AnnotationEdit] = chosen == .onDevice && edit.pins.count > 1
            ? edit.pins.sorted { $0.number < $1.number }.map { pin in
                var single = edit
                single.pins = [pin]
                return single
            }
            : [edit]
        var picture = edit.source
        for var pass in passes {
            pass.source = picture
            let response = try await generateImage(AnnotationEditComposer.request(for: pass, provider: chosen))
            guard let drawn = response.images.first else {
                throw AIClientError.invalidResponse("The image service returned no picture.")
            }
            picture = drawn
        }
        return picture
    }

    // MARK: - Image Generation
    
    /// Generate images using AI
    public func generateImage(_ request: ImageGenerationRequest) async throws -> ImageGenerationResponse {
        // DC-0093: the reviewer sees the final composed ask — prompt,
        // references, size — and may change or cancel it.
        var request = request
        if let reviewer = promptReviewer {
            guard let approved = await reviewer.review(request) else { throw AIClientError.cancelled }
            request = approved
        }
        // DC-0065: the on-device sketch engine never touches the network —
        // route it BEFORE the availability guard (the text-generation
        // precedent). One frame per call: the engine draws sequentially,
        // and reference images don't apply to the sketch surface.
        if request.provider == .onDevice {
            // DC-0068: the klein engine takes pictures in. Every reference
            // the request carries (the picture to edit, characters, garments,
            // a place) rides along in order — the first is "the reference
            // picture" in prompt language. klein's practical limit is four.
            let (references, labels) = Self.onDeviceReferences(for: request)
            // DC-0090: a target size draws the same shape at a RAM-safe
            // scale and is resampled to the exact target below.
            let size = request.targetSize.map { $0.onDeviceFrame(maxArea: ImageTargetSize.onDeviceMaxArea) }
                ?? Self.onDeviceImageSize(for: request.aspectRatio)
            let brief: VisualBrief
            if request.isEditOfExistingImage {
                // DC-0073: an edit is an edit whatever brief a surface
                // attached (a location surface once sent `.location` and
                // got a fresh plate instead of its repaint).
                guard !references.isEmpty else {
                    throw StoryboardEngineError.generationFailed(
                        "There is no picture to edit — generate one first, then mark it up.")
                }
                brief = request.brief?.purpose == .edit
                    ? request.brief!
                    : VisualBrief(purpose: .edit,
                                  subject: StoryboardSubjects.editInstruction(from: request.prompt))
            } else if let requested = request.brief {
                brief = requested
            } else {
                brief = VisualBrief(purpose: StoryboardSubjects.inferredPurpose(fromPrompt: request.prompt),
                                    subject: StoryboardSubjects.plainSubject(from: request.prompt))
            }
            let frame = try await Self.onDeviceImageEngine.generateFrame(
                StoryboardFrameSpec(brief: brief, width: size.width, height: size.height,
                                    references: references, editRegions: request.editRegions,
                                    referenceLabels: brief.purpose == .edit ? [] : labels))
            return ImageGenerationResponse(
                images: [Self.delivered(frame, for: request, source: references.first)],
                provider: .onDevice,
                model: LocalImageEngine.model.id)   // on-device = $0
        }
        // DC-0138: the user's own ComfyUI — also local, also free, and the
        // picture is whatever their workflow makes from the cloud wording.
        if request.provider == .comfyUI {
            let drawn: (picture: Data, model: String)
            do {
                drawn = try await Self.comfyImageEngine.generate(request)
            } catch let error as ComfyError {
                throw AIClientError.generationFailed(error.localizedDescription)
            }
            return ImageGenerationResponse(
                images: [Self.delivered(drawn.picture, for: request, source: nil)],
                provider: .comfyUI, model: drawn.model)
        }
        let url = baseURL.appendingPathComponent("generate/image")
        var urlRequest = URLRequest(url: url)
        urlRequest.httpMethod = "POST"
        urlRequest.setValue("application/json", forHTTPHeaderField: "Content-Type")
        urlRequest.setValue("application/json", forHTTPHeaderField: "Accept")
        applyAuthHeader(to: &urlRequest)

        let body = Self.cloudImageBody(
            for: request, preferredModel: AIProviderSelection.shared.modelId(for: .image))
        urlRequest.httpBody = try JSONSerialization.data(withJSONObject: body)

        let (data, httpResponse) = try await performWithAutoRefresh(urlRequest)

        guard httpResponse.statusCode == 200 else {
            if httpResponse.statusCode == 401 {
                throw AIClientError.authenticationRequired
            }
            let errorMessage = String(data: data, encoding: .utf8) ?? "Unknown error"
            throw AIClientError.requestFailed("HTTP \(httpResponse.statusCode): \(errorMessage)")
        }

        guard let json = try JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            throw AIClientError.invalidResponse("Invalid JSON response")
        }

        guard json["success"] as? Bool == true else {
            let error = json["error"] as? String ?? "Unknown error"
            throw AIClientError.generationFailed(error)
        }

        guard let dataDict = json["data"] as? [String: Any],
              let imagesBase64 = dataDict["images"] as? [String] else {
            throw AIClientError.invalidResponse("Missing images in response")
        }
        
        let model = dataDict["model"] as? String ?? request.model ?? "unknown"
        
        // Decode base64 images
        var images: [Data] = []
        for base64String in imagesBase64 {
            if let imageData = Data(base64Encoded: base64String) {
                images.append(Self.delivered(imageData, for: request, source: nil))
            }
        }
        
        let imageResponse = ImageGenerationResponse(
            images: images,
            provider: request.provider,
            model: model
        )

        // Track usage
        let imageCount = images.count
        let finalProvider = request.provider.rawValue
        let finalModel = model
        await MainActor.run {
            AIUsageTracker.shared.recordImageUsage(
                provider: finalProvider,
                model: finalModel,
                imageCount: imageCount
            )
        }

        return imageResponse
    }
    
    // MARK: - Specialized DirectorsChair Features
    
    /// Generate a scene description
    public func generateSceneDescription(
        sceneNumber: Int,
        sceneHeading: String,
        characters: [String],
        location: String,
        timeOfDay: String,
        brief: String = "",
        dialogue: [[String: String]]? = nil,
        actions: [[String: String]]? = nil,
        narrations: [String]? = nil,
        genre: String = "",
        provider: AIProvider = .deepseek
    ) async throws -> String {
        
        let systemPrompt = """
        You are a professional screenwriter with extensive experience in crafting vivid, cinematic scene descriptions for film scripts. Your descriptions:
        
        1. Establish location and atmosphere using sensory details
        2. Describe what characters are doing (actions, positioning, body language)
        3. Set the emotional tone of the scene
        4. Use proper screenplay formatting and present tense
        5. Are concise yet evocative (2-3 paragraphs, 150-250 words)
        6. Avoid including actual dialogue or camera directions
        7. Focus on what can be SEEN and FELT on screen
        
        When dialogue is provided:
        - Use dialogue to inform WHEN specific actions happen
        - Show how conversation affects body language and positioning
        - Reflect emotional shifts that the dialogue reveals
        - DO NOT repeat or paraphrase the actual dialogue
        - Focus on what the CAMERA captures beyond the words
        """
        
        var promptParts = ["Write a detailed scene description for:\n\nSCENE \(sceneNumber) - \(sceneHeading). \(location) - \(timeOfDay)"]
        
        if !genre.isEmpty {
            promptParts.append("Genre: \(genre)")
        }
        
        promptParts.append("Characters present: \(characters.joined(separator: ", "))")
        
        if !brief.isEmpty {
            promptParts.append("Context: \(brief)")
        }
        
        if let dialogue = dialogue, !dialogue.isEmpty {
            promptParts.append("\nScene Dialogue (for context - DO NOT include in description):")
            for line in dialogue {
                let character = line["character"] ?? "Unknown"
                let text = line["text"] ?? ""
                promptParts.append("\(character): \(text)")
            }
        }
        
        if let actions = actions, !actions.isEmpty {
            promptParts.append("\nExisting Actions:")
            for action in actions {
                let character = action["character"] ?? "Unknown"
                let actionText = action["action"] ?? ""
                promptParts.append("- \(character): \(actionText)")
            }
        }
        
        if let narrations = narrations, !narrations.isEmpty {
            promptParts.append("\nNarration notes:")
            for narration in narrations {
                promptParts.append("- \(narration)")
            }
        }
        
        promptParts.append("\nWrite a 2-3 paragraph scene description.")
        
        let prompt = promptParts.joined(separator: "\n")
        
        let request = TextGenerationRequest(
            prompt: prompt,
            provider: provider,
            maxTokens: 500,
            temperature: 0.8,
            systemPrompt: systemPrompt
        )
        
        let response = try await generateText(request)
        return response.text
    }
    
    /// Enhance dialogue with alternatives
    public func enhanceDialogue(
        characterName: String,
        dialogue: String,
        characterTraits: String = "",
        sceneContext: String = "",
        provider: AIProvider = .deepseek
    ) async throws -> [String] {
        
        let systemPrompt = """
        You are a professional screenwriter and dialogue coach. Generate alternative dialogue that maintains character voice while exploring different emotional tones and word choices.
        """
        
        var prompt = "Character: \(characterName)\n"
        if !characterTraits.isEmpty {
            prompt += "Traits: \(characterTraits)\n"
        }
        if !sceneContext.isEmpty {
            prompt += "Scene context: \(sceneContext)\n"
        }
        prompt += """
        
        Original dialogue: "\(dialogue)"
        
        Provide 3 alternative versions of this dialogue that:
        1. Maintain the character's voice and personality
        2. Explore different emotional approaches
        3. Are natural and cinematic
        
        Format each alternative on a new line starting with "1.", "2.", "3."
        """
        
        let request = TextGenerationRequest(
            prompt: prompt,
            provider: provider,
            maxTokens: 300,
            temperature: 0.9,
            systemPrompt: systemPrompt
        )
        
        let response = try await generateText(request)
        
        // Parse alternatives
        var alternatives: [String] = []
        for line in response.text.split(separator: "\n") {
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            if trimmed.hasPrefix("1.") || trimmed.hasPrefix("2.") || trimmed.hasPrefix("3.") {
                var alt = String(trimmed.dropFirst(2)).trimmingCharacters(in: .whitespaces)
                alt = alt.trimmingCharacters(in: CharacterSet(charactersIn: "\"'"))
                if !alt.isEmpty {
                    alternatives.append(alt)
                }
            }
        }
        
        // Fallback if parsing fails
        if alternatives.isEmpty {
            alternatives = [response.text]
        }
        
        return Array(alternatives.prefix(3))
    }
    
    // MARK: - Video Generation

    /// Wire body for POST /generate/video. Static so tests can assert the
    /// exact JSON contract without a network layer.
    static func videoSubmissionBody(for request: VideoGenerationRequest) -> [String: Any] {
        var body: [String: Any] = [
            "prompt": request.prompt,
            "provider": request.provider.rawValue,
            "duration_seconds": request.durationSeconds,
            "quality": request.quality,
            "aspect_ratio": request.aspectRatio,
            "fps": request.fps,
            "camera_motion": request.cameraMotion,
            "subject_motion": request.subjectMotion
        ]

        if let negativePrompt = request.negativePrompt {
            body["negative_prompt"] = negativePrompt
        }
        if let startFrame = request.startFrameBase64 {
            body["start_frame_base64"] = startFrame
        }
        if let endFrame = request.endFrameBase64 {
            body["end_frame_base64"] = endFrame
        }
        if let refs = request.referenceFrames, !refs.isEmpty {
            // The gateway forwards at most 3 to the provider as reference images.
            body["reference_frames"] = refs.prefix(3).map { ref in
                ["base64": ref.base64, "mime_type": ref.mimeType, "label": ref.label]
            }
        }
        if let resolution = request.resolution {
            body["resolution"] = resolution
        }
        if let shotId = request.shotId {
            body["shot_id"] = shotId
        }
        if let projectId = request.projectId {
            body["project_id"] = projectId
        }
        return body
    }

    /// Submit a video generation job
    public func submitVideoGeneration(_ request: VideoGenerationRequest) async throws -> VideoGenerationResponse {
        let url = baseURL.appendingPathComponent("generate/video")
        var urlRequest = URLRequest(url: url)
        urlRequest.httpMethod = "POST"
        urlRequest.setValue("application/json", forHTTPHeaderField: "Content-Type")
        urlRequest.setValue("application/json", forHTTPHeaderField: "Accept")
        applyAuthHeader(to: &urlRequest)

        urlRequest.httpBody = try JSONSerialization.data(withJSONObject: Self.videoSubmissionBody(for: request))

        let (data, response) = try await session.data(for: urlRequest)

        guard let httpResponse = response as? HTTPURLResponse else {
            throw AIClientError.invalidResponse("Not an HTTP response")
        }

        guard httpResponse.statusCode == 200 else {
            let errorMessage = String(data: data, encoding: .utf8) ?? "Unknown error"
            throw AIClientError.requestFailed("HTTP \(httpResponse.statusCode): \(errorMessage)")
        }

        guard let json = try JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            throw AIClientError.invalidResponse("Invalid JSON response")
        }

        // Server returns video fields at top level (not wrapped in success/data)
        if let errorMsg = json["error_message"] as? String, !errorMsg.isEmpty {
            throw AIClientError.generationFailed(errorMsg)
        }

        return VideoGenerationResponse(
            jobId: json["job_id"] as? String ?? "",
            status: VideoJobStatus(rawValue: json["status"] as? String ?? "pending") ?? .pending,
            videoURL: json["video_url"] as? String,
            thumbnailURL: json["thumbnail_url"] as? String,
            progress: json["progress"] as? Double,
            estimatedTimeSeconds: json["estimated_time_seconds"] as? Int,
            errorMessage: json["error_message"] as? String,
            cost: json["cost"] as? Double
        )
    }

    /// Poll video generation status
    public func checkVideoStatus(jobId: String, provider: AIProvider) async throws -> VideoGenerationResponse {
        var components = URLComponents(url: baseURL.appendingPathComponent("generate/video/\(jobId)/status"), resolvingAgainstBaseURL: false)!
        components.queryItems = [URLQueryItem(name: "provider", value: provider.rawValue)]

        var urlRequest = URLRequest(url: components.url!)
        urlRequest.httpMethod = "GET"
        urlRequest.setValue("application/json", forHTTPHeaderField: "Accept")
        applyAuthHeader(to: &urlRequest)

        let (data, response) = try await session.data(for: urlRequest)

        guard let httpResponse = response as? HTTPURLResponse else {
            throw AIClientError.invalidResponse("Not an HTTP response")
        }

        guard httpResponse.statusCode == 200 else {
            let errorMessage = String(data: data, encoding: .utf8) ?? "Unknown error"
            throw AIClientError.requestFailed("HTTP \(httpResponse.statusCode): \(errorMessage)")
        }

        guard let json = try JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            throw AIClientError.invalidResponse("Invalid JSON response")
        }

        return VideoGenerationResponse(
            jobId: json["job_id"] as? String ?? jobId,
            status: VideoJobStatus(rawValue: json["status"] as? String ?? "pending") ?? .pending,
            videoURL: json["video_url"] as? String,
            thumbnailURL: json["thumbnail_url"] as? String,
            progress: json["progress"] as? Double,
            estimatedTimeSeconds: json["estimated_time_seconds"] as? Int,
            errorMessage: json["error_message"] as? String,
            cost: json["cost"] as? Double
        )
    }

    /// Cancel a video generation job
    public func cancelVideoGeneration(jobId: String, provider: AIProvider) async throws -> Bool {
        var components = URLComponents(url: baseURL.appendingPathComponent("generate/video/\(jobId)"), resolvingAgainstBaseURL: false)!
        components.queryItems = [URLQueryItem(name: "provider", value: provider.rawValue)]

        var urlRequest = URLRequest(url: components.url!)
        urlRequest.httpMethod = "DELETE"
        urlRequest.setValue("application/json", forHTTPHeaderField: "Accept")
        applyAuthHeader(to: &urlRequest)

        let (data, response) = try await session.data(for: urlRequest)

        guard let httpResponse = response as? HTTPURLResponse else {
            throw AIClientError.invalidResponse("Not an HTTP response")
        }

        return httpResponse.statusCode == 200
    }

    /// Download completed video to local path via proxy
    public func downloadVideo(jobId: String, provider: AIProvider, to localPath: URL) async throws {
        var components = URLComponents(url: baseURL.appendingPathComponent("generate/video/\(jobId)/download"), resolvingAgainstBaseURL: false)!
        components.queryItems = [URLQueryItem(name: "provider", value: provider.rawValue)]

        guard let url = components.url else {
            throw AIClientError.invalidConfiguration("Invalid download URL")
        }

        var urlRequest = URLRequest(url: url)
        urlRequest.httpMethod = "GET"
        urlRequest.timeoutInterval = 120
        applyAuthHeader(to: &urlRequest)

        let (data, response) = try await session.data(for: urlRequest)

        guard let httpResponse = response as? HTTPURLResponse, httpResponse.statusCode == 200 else {
            let errorText = String(data: data, encoding: .utf8) ?? "Unknown error"
            throw AIClientError.requestFailed("Failed to download video: \(errorText)")
        }

        try FileManager.default.createDirectory(at: localPath.deletingLastPathComponent(), withIntermediateDirectories: true)
        try data.write(to: localPath)
    }

    // MARK: - Speech Generation

    static let speechAttempts = 3

    /// The voice models the server can be asked for by name, from its
    /// /health answer (DC-0195), or nil when the server could not be asked:
    /// the line is then sent and the server answers for itself. Tests put
    /// their own in.
    nonisolated(unsafe) public static var speechModels: @Sendable (URL, URLSession) async -> [String: [String]]? = { baseURL, session in
        await SpeechModelsMemo.shared.models(baseURL: baseURL, session: session)
    }

    /// The server's error message when a "successful" speech answer is not
    /// audio but a JSON failure; nil when the answer is audio.
    static func speechFailure(in data: Data, contentType: String?) -> String? {
        let looksLikeJSON = (contentType ?? "").lowercased().contains("json") || data.first == UInt8(ascii: "{")
        guard looksLikeJSON else { return data.isEmpty ? "The voice service returned nothing." : nil }
        guard let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            return "The voice service returned no audio."
        }
        return (object["error"] as? String) ?? "The voice service returned no audio."
    }

    /// Generate speech audio from text using TTS
    public func generateSpeech(_ request: SpeechGenerationRequest) async throws -> SpeechGenerationResponse {
        // DC-0158: a line voiced on this Mac never reaches the server and
        // is not metered: it costs nothing.
        if request.provider == .onDevice {
            let audio = try await Self.onDeviceSpeechEngine.speak(request)
            return SpeechGenerationResponse(audioData: audio, mimeType: "audio/wav")
        }
        // DC-0195: a line written for a model that reads inline sounds is
        // only sent to a server that has that model. An older server would
        // speak it with its own model, which reads the tags aloud.
        if let model = request.model, OnlineVoiceModel.readsInlineSounds(model),
           let known = await Self.speechModels(baseURL, session),
           !(known[request.provider.rawValue] ?? []).contains(model) {
            throw AIClientError.requestFailed("The server cannot speak with \(OnlineVoiceModel.displayName(model)) yet. Choose Server default as the model for Dialogue Voices in Settings › AI Services, or try again once the server has been updated.")
        }
        let url = baseURL.appendingPathComponent("generate/speech")
        var urlRequest = URLRequest(url: url)
        urlRequest.httpMethod = "POST"
        urlRequest.setValue("application/json", forHTTPHeaderField: "Content-Type")
        applyAuthHeader(to: &urlRequest)

        let body = request.wireFields

        urlRequest.httpBody = try JSONSerialization.data(withJSONObject: body)

        // The server answers 200 with a JSON error when the voice model
        // returns nothing, which it does now and then for short lines.
        // That is never a take: ask again, then report it (DC-0147).
        var data = Data()
        var httpResponse = HTTPURLResponse()
        for attempt in 1...Self.speechAttempts {
            (data, httpResponse) = try await performWithAutoRefresh(urlRequest)
            guard httpResponse.statusCode == 200,
                  let problem = Self.speechFailure(in: data,
                                                   contentType: httpResponse.value(forHTTPHeaderField: "Content-Type"))
            else { break }
            if attempt == Self.speechAttempts || !problem.lowercased().contains("no audio") {
                throw AIClientError.requestFailed(problem)
            }
        }


        switch httpResponse.statusCode {
        case 401:
            throw AIClientError.authenticationRequired
        case 429:
            let retryAfter = Int(httpResponse.value(forHTTPHeaderField: "Retry-After") ?? "60") ?? 60
            throw AIClientError.rateLimited(retryAfter: retryAfter)
        case 200:
            break
        default:
            let errorMessage = String(data: data, encoding: .utf8) ?? "Unknown error"
            throw AIClientError.requestFailed("HTTP \(httpResponse.statusCode): \(errorMessage)")
        }

        let mimeType = httpResponse.value(forHTTPHeaderField: "Content-Type") ?? "audio/wav"

        // Track usage/cost for the toolbar meter (TTS is billed per character).
        let speechChars = request.text.count
        let speechProvider = request.provider.rawValue
        let speechModel = request.model ?? speechProvider
        await MainActor.run {
            AIUsageTracker.shared.recordSpeechUsage(
                provider: speechProvider,
                model: speechModel,
                characterCount: speechChars
            )
        }

        // The gateway labels Gemini TTS output audio/wav but passes the
        // raw headerless PCM through (16-bit mono 24kHz) — AVAudioPlayer
        // can't decode that, which made every consumer silently fail.
        // Wrap when needed; already-containerized audio passes through.
        let audio = mimeType.contains("wav")
            ? PCMWAVWrapper.wrapIfNeeded(data)
            : data
        // DC-0197: who spoke these bytes, for whoever keeps them as a take.
        // A request that names no model is spoken by the server's own,
        // which is named only when the server has said which that is.
        let listed = OnlineVoiceModel.onTheServer
        TakeMakers.remember(TakeMakers.online(request, serverModels: listed.isEmpty ? nil : listed), for: audio)
        return SpeechGenerationResponse(audioData: audio, mimeType: mimeType)
    }

    /// Generate character backstory
    public func generateCharacterBackstory(
        characterName: String,
        age: String = "",
        occupation: String = "",
        keyTraits: [String] = [],
        storyContext: String = "",
        provider: AIProvider = .deepseek
    ) async throws -> String {
        
        let systemPrompt = """
        You are a professional screenwriter specializing in character development. Create compelling, believable character backstories that inform their present-day motivations and behaviors.
        """
        
        let traitsStr = keyTraits.isEmpty ? "to be determined" : keyTraits.joined(separator: ", ")
        
        var prompt = "Create a character backstory for:\n\nName: \(characterName)\n"
        if !age.isEmpty {
            prompt += "Age: \(age)\n"
        }
        if !occupation.isEmpty {
            prompt += "Occupation: \(occupation)\n"
        }
        prompt += """
        Key traits: \(traitsStr)
        \(storyContext.isEmpty ? "" : "Story context: \(storyContext)\n")
        
        Write a 3-4 paragraph backstory that:
        1. Explains how they became who they are
        2. Includes a formative experience or trauma
        3. Establishes their primary motivation
        4. Connects to the present-day story
        """
        
        let request = TextGenerationRequest(
            prompt: prompt,
            provider: provider,
            maxTokens: 600,
            temperature: 0.8,
            systemPrompt: systemPrompt
        )
        
        let response = try await generateText(request)
        return response.text
    }
}
