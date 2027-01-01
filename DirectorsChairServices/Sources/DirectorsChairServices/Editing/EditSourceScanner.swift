// DirectorsChairServices/Editing/EditSourceScanner.swift
//
// DC-0137 Editor: what a project already holds, offered to the edit as
// sources — takes shot on set, generated shot videos, shot previews and
// keyframes, scene and location pictures, recorded or synthesised dialogue,
// soundtracks and the script itself. Each source carries its story context
// (scene, shot, take, rating, character) so a person browsing the Sources
// tab — or an agent choosing a clip — knows what it is, not just its file name.

import DirectorsChairCore
import Foundation

public enum EditSourceScanner {
    /// A file the project refers to, before it has been opened.
    public struct Candidate: Equatable, Sendable {
        public var path: String
        public var role: String
        public var origin: String
        public var name: String
        public var context: [String: String]
        public var text: String = ""
    }

    /// Every media file the project refers to, with its context. Pure: reads no files.
    public static func candidates(in project: Project) -> [Candidate] {
        var found: [Candidate] = []
        var seen: Set<String> = []
        func add(_ path: String?, role: String, origin: String, name: String, context: [String: String], text: String = "") {
            guard let path, !path.isEmpty, !seen.contains(path) else { return }
            seen.insert(path)
            found.append(Candidate(path: path, role: role, origin: origin, name: name,
                                   context: context.filter { !$0.value.isEmpty }, text: text))
        }

        var sceneNumber = 0
        for sequence in project.sequences {
            for scene in sequence.scenes {
                sceneNumber += 1
                let sceneLabel = scene.lockedNumber ?? String(sceneNumber)
                let sceneContext: [String: String] = ["scene": scene.name, "sceneNumber": sceneLabel, "sequence": sequence.name,
                                                      "location": scene.location ?? ""]
                add(scene.sceneOverviewImage, role: "still", origin: "scene", name: "Scene \(sceneLabel) overview", context: sceneContext)
                add(scene.sceneStoryboardImage, role: "still", origin: "scene", name: "Scene \(sceneLabel) storyboard", context: sceneContext)
                for image in scene.locationImages {
                    add(image.imagePath, role: "still", origin: "location", name: "Scene \(sceneLabel) location", context: sceneContext)
                }
                for dialogue in scene.dialogues {
                    var context = sceneContext
                    context["character"] = dialogue.character
                    add(dialogue.audioFilePath, role: "voice", origin: "dialogue",
                        name: "\(dialogue.character): \(dialogue.text.prefix(40))", context: context, text: dialogue.text)
                }
                for shot in scene.shots {
                    var context = sceneContext
                    context["shot"] = String(shot.shotId)
                    context["shotType"] = shot.shotType
                    context["description"] = shot.description
                    context["characters"] = shot.characters.joined(separator: ", ")
                    let label = "Sc \(sceneLabel) Sh \(shot.shotId)"
                    add(shot.videoPath, role: "generated", origin: "shot", name: "\(label) generated", context: context)
                    for take in shot.takes {
                        var takeContext = context
                        takeContext["take"] = String(take.takeNumber)
                        takeContext["rating"] = take.rating == .none ? "" : take.rating.rawValue
                        takeContext["notes"] = take.notes
                        takeContext["camera"] = take.cameraClipName ?? ""
                        add(take.capturedVideoPath, role: "footage", origin: "take", name: "\(label) Take \(take.takeNumber)", context: takeContext)
                    }
                    add(shot.previewImage, role: "still", origin: "shot", name: "\(label) preview", context: context)
                    add(shot.storyboardImage, role: "still", origin: "shot", name: "\(label) storyboard", context: context)
                    for keyframe in shot.videoKeyframes ?? [] {
                        add(keyframe.imagePath, role: "still", origin: "keyframe", name: "\(label) keyframe \(keyframe.label)", context: context)
                    }
                }
            }
        }
        for location in project.locations {
            for image in location.images {
                add(image, role: "still", origin: "location", name: location.name, context: ["location": location.name])
            }
        }
        // DC-0141: Story Design pictures — what a person or a thing looks
        // like. They are references for generating a missing picture
        // (picture_generate), and can be cut in like any still.
        for character in project.characters {
            add(character.representativeImage, role: "reference", origin: "character", name: character.name,
                context: ["character": character.name])
        }
        for prop in project.props {
            add(prop.thumbnail, role: "reference", origin: "prop", name: prop.name, context: ["prop": prop.name])
        }
        for track in project.soundtracks {
            add(track.audioFilePath, role: "music", origin: "soundtrack", name: track.name, context: [:])
        }
        return found
    }

    /// The script, scene by scene, as text sources (for titles, captions and the agent's understanding).
    public static func scriptSources(in project: Project) -> [EditSource] {
        var sources: [EditSource] = []
        var sceneNumber = 0
        for sequence in project.sequences {
            for scene in sequence.scenes {
                sceneNumber += 1
                var lines: [(Int, String)] = []
                for dialogue in scene.dialogues { lines.append((dialogue.chronologyNumber, "\(dialogue.character.uppercased()): \(dialogue.text)")) }
                for action in scene.actions { lines.append((action.chronologyNumber, action.description)) }
                for narration in scene.narrations { lines.append((narration.chronologyNumber, "NARRATOR: \(narration.text)")) }
                var text = scene.description.isEmpty ? "" : scene.description + "\n\n"
                text += lines.sorted { $0.0 < $1.0 }.map(\.1).joined(separator: "\n")
                guard !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { continue }
                let label = scene.lockedNumber ?? String(sceneNumber)
                sources.append(EditSource(id: "txt_\(scene.uuid.prefix(12).lowercased())", kind: .text, name: "Scene \(label): \(scene.name)",
                                          role: "script", origin: "scene",
                                          context: ["scene": scene.name, "sceneNumber": label, "sequence": sequence.name,
                                                    "location": scene.location ?? ""].filter { !$0.value.isEmpty },
                                          text: text))
            }
        }
        return sources
    }

    /// Opens each referenced file and returns ready sources, missing files included (flagged).
    public static func scan(project: Project, projectFolder: URL) async -> [EditSource] {
        var sources: [EditSource] = []
        for candidate in candidates(in: project) {
            let url = candidate.path.hasPrefix("/") ? URL(fileURLWithPath: candidate.path) : projectFolder.appendingPathComponent(candidate.path)
            guard var source = await EditMediaProbe.source(for: url, projectFolder: projectFolder, role: candidate.role,
                                                           origin: candidate.origin, name: candidate.name, context: candidate.context) else { continue }
            source.text = candidate.text
            sources.append(source)
        }
        return sources + scriptSources(in: project)
    }
}
