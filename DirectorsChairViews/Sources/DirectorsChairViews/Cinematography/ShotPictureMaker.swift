// DirectorsChairViews/Cinematography/ShotPictureMaker.swift
//
// DC-0173: making a shot's picture, in one place. The shot's own screen,
// "make the missing pictures" on the Storyboard grid and the agent tool
// all draw a shot here, so every one of them uses the same reference
// pictures, the same words and the same files on disk.

import DirectorsChairCore
import DirectorsChairServices
import Foundation

public enum ShotPictureMaker {

    public enum Problem: LocalizedError {
        case unreachable
        case noPicture
        public var errorDescription: String? {
            switch self {
            case .unreachable: return "Could not connect to AI server. Please ensure the AI Proxy server is running."
            case .noPicture: return "No picture came back."
            }
        }
    }

    /// The words the app writes for a shot when nobody has edited them.
    public static func standardPrompt(for shot: Shot, in scene: DCScene?, locations: [Location], characters: [Character]) -> String {
        ShotPromptBuilder.previewPrompt(shot: shot, scene: scene, locations: locations, characters: characters)
    }

    /// Draws the shot with the image service in use and saves it as the
    /// shot's picture. `prompt` is the words to use when they were edited
    /// by hand; nil means the app's own. Returns the picture's path in the
    /// project ("assets/shots/shot_3/latest.png") and its bytes: storing
    /// the path on the shot is the caller's part.
    /// `service` and `adjusting` are for checks that compare one way of
    /// drawing with another; the app passes neither.
    public static func make(_ shot: Shot, in scene: DCScene?, characters: [Character], locations: [Location], props: [Prop],
                            allShots: [Shot], projectFile: URL, prompt edited: String? = nil, service: AIProvider? = nil,
                            adjusting adjust: (([ReferenceImage]) -> [ReferenceImage])? = nil) async throws -> (path: String, png: Data) {
        let client = AIServiceClient.shared
        let provider = service ?? AIProviderSelection.shared.provider(for: .image)
        if !provider.runsLocally {
            guard await client.imageServiceReachable() else { throw Problem.unreachable }
        }
        let folder = projectFile.deletingLastPathComponent()
        let standard = standardPrompt(for: shot, in: scene, locations: locations, characters: characters)
        let prompt = edited ?? standard

        // The place, the people, their costumes and props; other shots' finished frames first.
        var references: [ReferenceImage] = []
        if let scene {
            references = CharacterReferenceHelper.collectReferenceImages(
                forShot: shot, in: scene, characters: characters, locations: locations, props: props, projectDirectory: folder)
        }
        let continuity = ContinuityReferences.referenceImages(for: shot, allShots: allShots, projectDirectory: folder)
        references = ContinuityReferences.merged(continuity: continuity, others: references, onDevice: provider.runsLocally)
        if let adjust { references = adjust(references) }

        let words = references.isEmpty ? prompt : CharacterReferenceHelper.buildReferenceImagePromptPrefix(for: references) + prompt
        // The engine on this Mac draws from the shot's own facts (or the
        // edited words, cleaned), never from the photoreal wording.
        let subject = prompt == standard
            ? StoryboardSubjects.subject(for: shot, in: scene, locations: locations, characters: characters)
            : StoryboardSubjects.plainSubject(from: prompt)
        let request = ImageGenerationRequest(
            prompt: words, provider: provider, aspectRatio: "16:9", numberOfImages: 1,
            referenceImages: references.isEmpty ? nil : references,
            brief: VisualBrief(purpose: .shot, subject: subject, framing: StoryboardSubjects.notes(for: shot)),
            targetSize: .projectPreview)
        guard let png = try await client.generateImage(request).images.first else { throw Problem.noPicture }

        // assets/shots/shot_<n>/: a dated copy, the picture in use, and the words.
        let shotFolder = folder.appendingPathComponent("assets/shots/shot_\(shot.shotId)", isDirectory: true)
        try FileManager.default.createDirectory(at: shotFolder, withIntermediateDirectories: true)
        let formatter = DateFormatter()
        formatter.dateFormat = "yyyyMMdd_HHmmss"
        let stamp = formatter.string(from: Date())
        try png.write(to: shotFolder.appendingPathComponent("preview_\(stamp).png"))
        try prompt.write(to: shotFolder.appendingPathComponent("prompt.txt"), atomically: true, encoding: .utf8)
        try prompt.write(to: shotFolder.appendingPathComponent("prompt_\(stamp).txt"), atomically: true, encoding: .utf8)
        let latest = shotFolder.appendingPathComponent("latest.png")
        try? FileManager.default.removeItem(at: latest)
        try png.write(to: latest)
        return ("assets/shots/shot_\(shot.shotId)/latest.png", png)
    }

    /// The shots that still need a picture: none stored, or the stored one gone from disk.
    public static func missing(in shots: [Shot], projectFile: URL?) -> [Shot] {
        let folder = projectFile?.deletingLastPathComponent()
        return shots.filter { shot in
            guard let path = shot.previewImage, !path.isEmpty else { return true }
            guard let folder else { return false }
            return !FileManager.default.fileExists(atPath: folder.appendingPathComponent(path).path)
        }
    }
}
