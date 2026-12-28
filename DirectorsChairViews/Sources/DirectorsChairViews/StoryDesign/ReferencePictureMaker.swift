// DirectorsChairViews/StoryDesign/ReferencePictureMaker.swift
//
// DC-0174: the reference pictures of a project, in one place for an agent.
// Which ones a project wants, in the order they depend on each other, and
// the three kinds that had no way in but a person's click: a costume's
// front picture, a prop's concept picture and a named location angle's
// picture. Each is asked for and saved exactly as its own screen does, so
// a picture made here is the picture the screen would have made.
// (A character's base picture and a location's own pictures are made by
// the Assistant's tools; the app's bridge sends those two kinds there.)

import DirectorsChairCore
import DirectorsChairServices
import Foundation

public enum ReferencePictureMaker {

    public enum Problem: LocalizedError, Equatable {
        case gone(String)
        case needsBase(String)
        case needsPrimary(String)
        case noPicture
        public var errorDescription: String? {
            switch self {
            case .gone(let what): return "\(what) is no longer in the project."
            case .needsBase(let who): return "\(who) has no base picture yet. Make the character's picture first: the costume is drawn on it."
            case .needsPrimary(let place): return "\(place) has no primary picture yet. Make the location's picture first: the angle is drawn from it."
            case .noPicture: return "No picture came back."
            }
        }
    }

    /// The times of day a location picture is made for, as the app's own
    /// variation buttons name them.
    static let variations = ["day", "night", "golden_hour", "overcast"]

    // MARK: - What a project wants

    /// Every reference picture of the project, in the order they have to
    /// be made: characters, locations (primary first, then one for each
    /// time of day the scenes set there use), costumes, props, angles.
    /// `all` false leaves out the ones that already have a picture on disk.
    public static func jobs(in project: Project, folder: URL?, all: Bool) -> [ReferencePictureJob] {
        func has(_ path: String?) -> Bool {
            guard let path, !path.isEmpty else { return false }
            guard let folder else { return true }
            return FileManager.default.fileExists(atPath: folder.appendingPathComponent(path).path)
        }
        var jobs: [ReferencePictureJob] = []

        for character in project.characters where all || !has(character.baseImage) {
            jobs.append(ReferencePictureJob(kind: "character", owner: character.id, name: character.name))
        }

        let scenes = project.sequences.flatMap(\.scenes)
        for location in project.locations {
            if all || !has(location.primaryImage) {
                jobs.append(ReferencePictureJob(kind: "location", owner: location.id, item: "primary", name: "\(location.name): primary"))
            }
            let used = Set(scenes
                .filter { ($0.location ?? "").caseInsensitiveCompare(location.name) == .orderedSame }
                .compactMap { $0.timeOfDay?.trimmingCharacters(in: .whitespaces).lowercased().replacingOccurrences(of: " ", with: "_") })
            for variation in variations where used.contains(variation) {
                let file = "assets/locations/\(CharacterReferenceHelper.sanitizeLocationName(location.name))/\(variation).png"
                if all || folder == nil || !has(file) {
                    jobs.append(ReferencePictureJob(kind: "location", owner: location.id, item: variation,
                                                    name: "\(location.name): \(variation.replacingOccurrences(of: "_", with: " "))"))
                }
            }
        }

        for character in project.characters {
            for costume in character.costumes ?? [] where all || !has(costume.imageFront) {
                jobs.append(ReferencePictureJob(kind: "costume", owner: character.id, item: costume.costumeId,
                                                name: "\(character.name): \(costume.name)"))
            }
        }

        for prop in project.props where all || !has(prop.thumbnail) {
            jobs.append(ReferencePictureJob(kind: "prop", owner: prop.id, name: prop.name))
        }

        for location in project.locations {
            for angle in location.angles where all || !has(angle.image) {
                jobs.append(ReferencePictureJob(kind: "angle", owner: location.id, item: angle.id,
                                                name: "\(location.name): \(angle.name)"))
            }
        }
        return jobs
    }

    // MARK: - The words each screen uses

    /// The Costumes tab's words for a costume's front picture.
    public static func costumePrompt(for costume: CharacterCostume, wornBy character: Character) -> String {
        StoryDesignPromptBuilder.costumePrompt(character: character, costume: costume) + ", costume design reference, full body shot"
    }

    /// The Prop Shop's words for a prop's concept picture.
    public static func propPrompt(for prop: Prop) -> String {
        var parts = ["Professional film-production prop concept image: \(prop.name)."]
        if !prop.description.isEmpty { parts.append(prop.description) }
        if !prop.category.isEmpty { parts.append("Prop category: \(prop.category).") }
        if !prop.detailedSpecs.isEmpty { parts.append("Specifications: \(prop.detailedSpecs)") }
        parts.append("Studio product photography on a neutral dark background, high detail, realistic materials, no people, no text.")
        return parts.joined(separator: " ")
    }

    /// The Studio's opening words for a named angle, with the location's
    /// name in place of its mention.
    public static func anglePrompt(for angle: LocationAngle, of location: Location) -> String {
        let detail = angle.description.trimmingCharacters(in: .whitespacesAndNewlines)
        var words = "Establishing view of \(location.name) from the angle \"\(angle.name)\"."
        if !detail.isEmpty { words += " " + detail }
        return words
    }

    /// What the model on this Mac draws for an angle: the place itself,
    /// seen from there.
    static func angleBrief(for angle: LocationAngle, of location: Location) -> VisualBrief {
        let place = location.description.isEmpty ? location.name : "\(location.name): \(location.description)"
        let detail = angle.description.trimmingCharacters(in: .whitespacesAndNewlines)
        return VisualBrief(purpose: .location,
                           subject: "\(place) — seen from the angle \"\(angle.name)\"" + (detail.isEmpty ? "" : ": \(detail)"))
    }

    // MARK: - The requests

    static func request(for job: ReferencePictureJob, in project: Project, folder: URL, service: AIProvider) throws -> ImageGenerationRequest {
        func picture(_ path: String?) -> Data? {
            guard let path, !path.isEmpty else { return nil }
            return try? Data(contentsOf: folder.appendingPathComponent(path))
        }
        switch job.kind {
        case "costume":
            guard let character = project.characters.first(where: { $0.id == job.owner }),
                  let costume = character.costumes?.first(where: { $0.costumeId == job.item }) else { throw Problem.gone(job.name) }
            guard let base = picture(character.baseImage) ?? picture(character.imageFront) else { throw Problem.needsBase(character.name) }
            let prompt = costumePrompt(for: costume, wornBy: character)
            return ImageGenerationRequest(
                prompt: prompt, provider: service, aspectRatio: "1:1", numberOfImages: 1,
                referenceImageBase64: base.base64EncodedString(), referenceMimeType: "image/png",
                brief: VisualBrief(purpose: .costume, subject: StoryboardSubjects.plainSubject(from: prompt),
                                   framing: StoryboardSubjects.costumeFraming(angle: "front")))
        case "prop":
            guard let prop = project.props.first(where: { $0.id == job.owner }) else { throw Problem.gone(job.name) }
            let references = prop.referencePhotos.compactMap { path in
                picture(path).map { ReferenceImage(base64: $0.base64EncodedString(), label: "reference:\(prop.name)") }
            }
            return ImageGenerationRequest(prompt: propPrompt(for: prop), provider: service, aspectRatio: "1:1",
                                          referenceImages: references.isEmpty ? nil : references)
        case "angle":
            guard let location = project.locations.first(where: { $0.id == job.owner }),
                  let angle = location.angles.first(where: { $0.id == job.item }) else { throw Problem.gone(job.name) }
            guard let primary = picture(location.primaryImage) else { throw Problem.needsPrimary(location.name) }
            return ImageGenerationRequest(
                prompt: anglePrompt(for: angle, of: location), provider: service, aspectRatio: "16:9", numberOfImages: 1,
                referenceImages: [ReferenceImage(base64: primary.base64EncodedString(), mimeType: "image/png", label: "location:\(location.name)")],
                brief: angleBrief(for: angle, of: location), targetSize: .projectPreview)
        default:
            throw Problem.gone(job.name)
        }
    }

    // MARK: - Making one

    /// Makes a costume's front picture, a prop's concept picture or an
    /// angle's picture, and saves it where its own screen saves it. Returns
    /// the picture's path in the project and the change that stores it on
    /// its owner: applying that to the open project is the caller's part.
    public static func make(_ job: ReferencePictureJob, in project: Project, projectFile: URL,
                            service: AIProvider? = nil) async throws -> (path: String, store: @Sendable (inout Project) -> Void) {
        let folder = projectFile.deletingLastPathComponent()
        let provider = service ?? AIProviderSelection.shared.provider(for: .image)
        let request = try request(for: job, in: project, folder: folder, service: provider)
        guard let png = try await AIServiceClient.shared.generateImage(request).images.first else { throw Problem.noPicture }
        let path = try save(png, for: job, in: project, folder: folder)
        return (path, { project in store(path, for: job, in: &project) })
    }

    static func save(_ png: Data, for job: ReferencePictureJob, in project: Project, folder: URL) throws -> String {
        let directory: String, filename: String
        switch job.kind {
        case "costume":
            guard let character = project.characters.first(where: { $0.id == job.owner }),
                  let costume = character.costumes?.first(where: { $0.costumeId == job.item }) else { throw Problem.gone(job.name) }
            directory = "assets/characters/\(CharacterReferenceHelper.sanitizeLocationName(character.name))/costumes/\(CharacterReferenceHelper.sanitizeLocationName(costume.name))"
            filename = "front.png"
        case "prop":
            guard let prop = project.props.first(where: { $0.id == job.owner }) else { throw Problem.gone(job.name) }
            directory = "assets/props/\(CharacterReferenceHelper.sanitizeLocationName(prop.name.isEmpty ? prop.id : prop.name))"
            filename = "concept_\(Int(Date().timeIntervalSince1970)).png"
        case "angle":
            guard let location = project.locations.first(where: { $0.id == job.owner }) else { throw Problem.gone(job.name) }
            directory = "assets/locations/\(DiscoveredLocationImages.sanitizeName(location.name))/angles/\(job.item)"
            filename = "preview_\(UploadedImage.historyTimestamp()).png"
        default:
            throw Problem.gone(job.name)
        }
        let target = folder.appendingPathComponent(directory, isDirectory: true)
        try FileManager.default.createDirectory(at: target, withIntermediateDirectories: true)
        try png.write(to: target.appendingPathComponent(filename))
        return "\(directory)/\(filename)"
    }

    static func store(_ path: String, for job: ReferencePictureJob, in project: inout Project) {
        switch job.kind {
        case "costume":
            guard let c = project.characters.firstIndex(where: { $0.id == job.owner }),
                  var costumes = project.characters[c].costumes,
                  let k = costumes.firstIndex(where: { $0.costumeId == job.item }) else { return }
            costumes[k].imageFront = path
            project.characters[c].costumes = costumes
        case "prop":
            guard let p = project.props.firstIndex(where: { $0.id == job.owner }) else { return }
            project.props[p].thumbnail = path
        case "angle":
            guard let l = project.locations.firstIndex(where: { $0.id == job.owner }),
                  let a = project.locations[l].angles.firstIndex(where: { $0.id == job.item }) else { return }
            project.locations[l].angles[a].image = path
        default:
            break
        }
    }
}
