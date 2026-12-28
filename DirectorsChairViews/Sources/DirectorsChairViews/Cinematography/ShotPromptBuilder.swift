// DirectorsChairViews/Sources/DirectorsChairViews/Cinematography/ShotPromptBuilder.swift
//
// WS6.2 — shot image-generation prompt construction as PURE functions,
// extracted from CinematographyView+ShotPreview so the prompt text is
// unit-testable and views hold no prompt strings.

import Foundation
import DirectorsChairCore
import DirectorsChairServices

public enum ShotPromptBuilder {

    static func previewPrompt(shot: Shot, scene: DCScene?, locations: [Location], characters: [Character]) -> String {
        PromptSections.assemble(previewSections(shot: shot, scene: scene, locations: locations, characters: characters))
    }

    /// The preview prompt as parts with their sources (owner 2026-08-29:
    /// one long text hid how the prompt was built). `previewPrompt` is these
    /// parts joined with ". " — the exact text the surfaces always sent.
    static func previewSections(shot: Shot, scene: DCScene?, locations: [Location], characters: [Character]) -> [PromptSection] {
        var sections: [PromptSection] = []
        func add(_ id: String, _ title: String, _ source: String, _ parts: [String], fixed: Bool = false, included: Bool = true) {
            let text = parts.filter { !$0.isEmpty }.joined(separator: ". ")
            guard !text.isEmpty else { return }
            sections.append(PromptSection(id: id, title: title, source: source, text: text, isIncluded: included, isFixed: fixed))
        }

        add("style", "Style", "App default", ["Cinematic film still, professional cinematography"], fixed: true)

        // Framing — the camera chips
        // DC-0173: the placeholders a new shot starts with are not framings.
        var framing: [String] = []
        let shotType = StoryboardSubjects.chosen(shot.shotType, unless: "Standard")
        if !shotType.isEmpty { framing.append("\(shotType) shot") }
        let cameraAngle = StoryboardSubjects.chosen(shot.cameraAngle, unless: "Medium")
        if !cameraAngle.isEmpty { framing.append("\(cameraAngle) angle") }
        if let lens = shot.lensMm {
            if lens <= 24 {
                framing.append("wide angle lens, expansive view")
            } else if lens >= 85 {
                framing.append("telephoto lens, compressed perspective, shallow depth of field")
            } else if lens >= 50 {
                framing.append("natural perspective, cinematic depth")
            }
        }
        if shot.aperture.contains("1.") || shot.aperture.contains("2.") {
            framing.append("shallow depth of field, bokeh background")
        } else if shot.aperture.contains("8") || shot.aperture.contains("11") || shot.aperture.contains("16") {
            framing.append("deep focus, sharp throughout")
        }
        if shot.movement != "Static" {
            framing.append("sense of \(shot.movement.lowercased()) movement")
        }
        add("framing", "Framing", "Camera chips", framing)

        let cameraWords = shot.cameraDescription.trimmingCharacters(in: .whitespacesAndNewlines)
        if !cameraWords.isEmpty {
            add("camera", "Camera in your own words", "Camera section", ["camera: \(cameraWords)"])
        }

        add("description", "Description", "Shot description", [shot.description])

        if let scene = scene {
            if let locationName = scene.location, !locationName.isEmpty {
                if let location = locations.first(where: { $0.name.lowercased() == locationName.lowercased() }) {
                    var locDesc = "Location: \(location.name)"
                    if !location.locationType.isEmpty {
                        locDesc += " (\(location.locationType))"
                    }
                    if !location.description.isEmpty {
                        locDesc += " — \(location.description.prefix(200))"
                    }
                    locDesc += LocationAngles.promptClause(for: shot, location: location)
                    add("location", "Location", "Location: \(location.name)", [locDesc])
                } else {
                    add("location", "Location", "Scene heading", ["set in \(locationName)"])
                }
            }

            if !scene.description.isEmpty {
                // Owner 2026-08-29: the scene's prose is off by default — it belongs to
                // the scene, not to this shot; switch it on in the editor when wanted.
                add("scene", "Scene", "Scene: \(scene.name)", [scene.description.prefix(200).description], included: false)
            }

            // Owner rule 2026-08-29: only the shot's own people (its cast list and
            // its description's mentions) — never the scene's speakers.
            let shotCast = StoryboardSubjects.cast(for: shot, in: scene, characters: characters)
            if !shotCast.isEmpty {
                let charDescriptions = shotCast.prefix(4).map { char -> String in
                    var desc = char.name
                    let physicalDesc = characterDescription(char)
                    if !physicalDesc.isEmpty {
                        desc += " (\(physicalDesc.prefix(150)))"
                    }
                    // DC-0173: the costume worn in THIS scene, the one whose picture is sent.
                    if let costume = assignedCostume(for: char, in: scene) {
                        desc += ", wearing \(costume.name)"
                    }
                    return desc
                }
                add("characters", "Characters & wardrobe", "Shot cast", ["Characters: \(charDescriptions.joined(separator: "; "))"])
            }
        }

        // DC-0173: the scene's time of day and weather and the shot's key
        // light reach the picture in words, as they always did for video.
        if let atmosphere = atmosphereClause(scene: scene, lightingStyle: shot.lightingStyle) {
            add("atmosphere", "Atmosphere", "Scene time of day and weather, shot lighting",
                [atmosphere.trimmingCharacters(in: CharacterSet(charactersIn: "."))])
        }

        add("look", "Look", "App default", ["Dramatic lighting, film grain, cinematic color grading, 35mm film aesthetic, photorealistic"], fixed: true)
        add("format", "Format", "App default", ["Widescreen 16:9 landscape composition, full frame edge-to-edge, no black bars or letterboxing"], fixed: true)
        return sections
    }

    static func promptSummary(shot: Shot, scene: DCScene?) -> String {
        var summary: [String] = []
        summary.append("\(shot.shotType) • \(shot.cameraAngle)")
        if let scene = scene {
            summary.append(scene.name)
        }
        return summary.joined(separator: " • ")
    }

    static func charactersInScene(_ scene: DCScene, from characters: [Character]) -> [Character] {
        let characterNames = Set(scene.dialogues.map { $0.character })
        return characters.filter { characterNames.contains($0.name) }
    }

    /// Build a brief physical description from character attributes
    static func characterDescription(_ char: Character) -> String {
        var parts: [String] = []

        // Use about field if available
        if !char.about.isEmpty {
            return char.about
        }

        // Otherwise build from physical attributes
        if char.age > 0 {
            parts.append("\(char.age) year old")
        }

        if !char.gender.isEmpty && char.gender != "neutral" {
            parts.append(char.gender)
        }

        if !char.build.isEmpty && char.build != "Average" {
            parts.append(char.build.lowercased())
        }

        if !char.hairColor.isEmpty && !char.hairColor.hasPrefix("#") {
            parts.append("\(char.hairColor) hair")
        } else if !char.hairStyle.isEmpty {
            parts.append("\(char.hairStyle) hair")
        }

        if !char.distinguishingFeatures.isEmpty {
            parts.append(char.distinguishingFeatures)
        }

        return parts.joined(separator: ", ")
    }
    // MARK: - Film style (look bible)

    /// Resolve the effective FilmStyle for a shot: shot override → scene
    /// override → project default, each looked up in the project's styles
    /// first and the built-in presets second.
    public static func resolveFilmStyle(shot: Shot, scene: DCScene?,
                                        projectStyles: [FilmStyle],
                                        defaultStyleId: String?) -> FilmStyle? {
        for id in [shot.styleOverride, scene?.styleOverride, defaultStyleId] {
            if let id, !id.isEmpty, let style = FilmStyle.resolve(id: id, in: projectStyles) {
                return style
            }
        }
        return nil
    }

    /// Prompt clause for a FilmStyle. A hand-written `aiStylePrompt` wins;
    /// otherwise the clause is derived from the structured fields.
    public static func styleClause(for style: FilmStyle) -> String {
        var bits: [String] = []
        if !style.aiStylePrompt.isEmpty {
            bits.append(style.aiStylePrompt)
        } else {
            if style.renderingStyle != "realistic" { bits.append("\(style.renderingStyle) rendering") }
            if style.colorGrading != "neutral" { bits.append("\(style.colorGrading) color grading") }
            if style.contrastLevel != "medium" { bits.append("\(style.contrastLevel) contrast") }
            if style.filmGrain { bits.append("film grain") }
            if style.vignette { bits.append("subtle vignette") }
            if bits.isEmpty { bits.append("cinematic quality, professional filmmaking") }
        }
        if !style.colorPalette.isEmpty {
            bits.append("color palette anchored to \(style.colorPalette.joined(separator: ", "))")
        }
        return "Style: \(bits.joined(separator: ", "))."
    }

    /// Scene atmosphere clause from slug-line facts (time of day, weather).
    static func atmosphereClause(scene: DCScene?, lightingStyle: String?) -> String? {
        var bits: [String] = []
        if let tod = scene?.timeOfDay, !tod.isEmpty { bits.append(tod.lowercased() + " light") }
        if let weather = scene?.weather, !weather.isEmpty { bits.append(weather.lowercased()) }
        if let lighting = lightingStyle, !lighting.isEmpty { bits.append("\(lighting.lowercased()) lighting") }
        guard !bits.isEmpty else { return nil }
        return "Atmosphere: \(bits.joined(separator: ", "))."
    }

    /// The costume a character wears in a given scene: the scene's explicit
    /// assignment first, then the character's active costume, then the first.
    public static func assignedCostume(for character: Character, in scene: DCScene?) -> CharacterCostume? {
        guard let costumes = character.costumes, !costumes.isEmpty else { return nil }
        if let assignedId = scene?.costumeAssignments?[character.name],
           let assigned = costumes.first(where: { $0.costumeId == assignedId }) {
            return assigned
        }
        if let activeIdx = character.activeCostumeIndex, costumes.indices.contains(activeIdx) {
            return costumes[activeIdx]
        }
        return costumes.first
    }

    /// Character names appearing in a scene, resolved from both dialogues and
    /// actions (a character who only acts, never speaks, still appears).
    public static func characterNames(in scene: DCScene) -> [String] {
        var names = Set<String>()
        for dialogue in scene.dialogues { names.insert(dialogue.character) }
        for action in scene.actions {
            for char in action.characters { names.insert(char) }
        }
        return Array(names).sorted()
    }

    /// Video generation prompt for a shot. Every user-editable shot attribute
    /// with visual meaning is stated explicitly: shot type, camera angle, lens,
    /// aperture, description, plus full scene context (location record, scene
    /// description, character appearances, costumes, props, linked dialogue and
    /// action, sound) and the chosen camera motion. `shot.movement` reaches the
    /// prompt through `cameraMotion` (the video UI seeds its motion control
    /// from it); `duration` is nil for start→end interpolation, where the
    /// provider fixes the clip length itself.
    public static func videoPrompt(shot: Shot, scene: DCScene?, characters: [Character],
                                   locations: [Location], cameraMotion: String,
                                   duration: Double?,
                                   filmStyle: FilmStyle? = nil,
                                   lightingStyle: String? = nil) -> String {
        var parts: [String] = []
        parts.append("Cinematic video shot. \(shot.shotType) shot, \(shot.cameraAngle) angle")
        if let lens = shot.lensMm {
            parts.append("\(lens)mm lens, \(shot.aperture)")
        } else {
            parts.append("\(shot.aperture) aperture")
        }
        if !shot.description.isEmpty {
            parts.append(shot.description)
        }
        if let currentScene = scene {
            let sceneCharNames = characterNames(in: currentScene)
            if !sceneCharNames.isEmpty {
                let charDescriptions = sceneCharNames.compactMap { name -> String? in
                    guard let char = characters.first(where: { $0.name == name }) else { return name }
                    var desc = name
                    let physical = characterDescription(char)
                    if !physical.isEmpty {
                        desc += " (\(physical.prefix(150)))"
                    }
                    return desc
                }
                parts.append("Characters: \(charDescriptions.joined(separator: "; "))")
            }
            // Wardrobe continuity: the scene's assigned costume, not the whole closet.
            let costumeDescriptions = sceneCharNames.compactMap { name -> String? in
                guard let char = characters.first(where: { $0.name == name }),
                      let costume = assignedCostume(for: char, in: currentScene) else { return nil }
                var desc = "\(name) wears \(costume.name)"
                if let palette = costume.colorPalette, !palette.isEmpty {
                    desc += " (\(palette.prefix(2).joined(separator: "/")))"
                }
                return desc
            }
            if !costumeDescriptions.isEmpty {
                parts.append("Costumes: \(costumeDescriptions.joined(separator: "; "))")
            }
            if let loc = currentScene.location, !loc.isEmpty {
                if let location = locations.first(where: { $0.name.lowercased() == loc.lowercased() }) {
                    var locDesc = "Location: \(location.name)"
                    if !location.locationType.isEmpty { locDesc += " (\(location.locationType))" }
                    if !location.description.isEmpty { locDesc += " — \(location.description.prefix(200))" }
                    locDesc += LocationAngles.promptClause(for: shot, location: location)
                    parts.append(locDesc)
                } else {
                    parts.append("Location: \(loc)")
                }
            }
            if !currentScene.description.isEmpty {
                parts.append("Scene: \(currentScene.description.prefix(200))")
            }
            if !currentScene.props.isEmpty {
                parts.append("Props: \(currentScene.props.joined(separator: ", "))")
            }
            let dialogueTexts = shot.linkedDialogueIds.prefix(3).compactMap { dialogueId -> String? in
                guard let dialogue = currentScene.dialogues.first(where: { $0.id == dialogueId }) else { return nil }
                return "\(dialogue.character): \"\(dialogue.text)\""
            }
            if !dialogueTexts.isEmpty {
                parts.append("Dialogue: \(dialogueTexts.joined(separator: " "))")
            }
            let actionTexts = shot.linkedActionIds.prefix(2).compactMap { actionId -> String? in
                guard let action = currentScene.actions.first(where: { $0.id == actionId }) else { return nil }
                return action.description
            }
            if !actionTexts.isEmpty {
                parts.append("Action: \(actionTexts.joined(separator: ". "))")
            }
            if !currentScene.soundNotes.isEmpty {
                let sounds = currentScene.soundNotes.prefix(3).map { $0.description }
                parts.append("Sound atmosphere: \(sounds.joined(separator: ", "))")
            }
        }
        if let atmosphere = atmosphereClause(scene: scene, lightingStyle: lightingStyle) {
            parts.append(atmosphere)
        }
        if let duration {
            parts.append("Camera motion: \(cameraMotion). Duration: \(String(format: "%.1f", duration))s.")
        } else {
            parts.append("Camera motion: \(cameraMotion).")
        }
        if let style = filmStyle {
            parts.append(styleClause(for: style))
        } else {
            parts.append("Dramatic lighting, cinematic quality, professional filmmaking.")
        }
        return parts.joined(separator: "\n")
    }

    /// Video keyframe prompt for a position within a shot (0 = opening frame,
    /// 1 = final frame).
    public static func keyframePrompt(shot: Shot, scene: DCScene?, characterNames: [String],
                                      characters: [Character], locations: [Location],
                                      position: Double,
                                      filmStyle: FilmStyle? = nil,
                                      lightingStyle: String? = nil) -> String {
        var parts: [String] = []
        parts.append("A single cinematic film frame. \(shot.shotType) shot, \(shot.cameraAngle) angle.")
        if let lens = shot.lensMm {
            parts.append("\(lens)mm lens, \(shot.aperture).")
        }
        if !shot.description.isEmpty {
            parts.append(shot.description)
        }
        if let currentScene = scene {
            if !characterNames.isEmpty {
                let charDescs = characterNames.compactMap { name -> String? in
                    guard let char = characters.first(where: { $0.name == name }) else { return name }
                    var desc = name
                    desc += ", age \(char.age)"
                    if !char.gender.isEmpty { desc += ", \(char.gender)" }
                    if !char.about.isEmpty {
                        desc += ", \(String(char.about.prefix(100)))"
                    } else {
                        if !char.build.isEmpty && char.build != "Average" { desc += ", \(char.build.lowercased())" }
                        if !char.hairColor.isEmpty && !char.hairColor.hasPrefix("#") { desc += ", \(char.hairColor) hair" }
                        else if !char.hairStyle.isEmpty { desc += ", \(char.hairStyle) hair" }
                        if !char.distinguishingFeatures.isEmpty { desc += ", \(char.distinguishingFeatures)" }
                    }
                    if let costume = assignedCostume(for: char, in: currentScene) {
                        desc += ", wearing \(costume.name)"
                    }
                    return desc
                }
                parts.append("Characters: \(charDescs.joined(separator: "; "))")
            }
            if let loc = currentScene.location, !loc.isEmpty {
                if let location = locations.first(where: { $0.name.lowercased() == loc.lowercased() }) {
                    var locDesc = "Location: \(location.name)"
                    if !location.locationType.isEmpty { locDesc += " (\(location.locationType))" }
                    if !location.description.isEmpty { locDesc += " — \(location.description.prefix(200))" }
                    locDesc += LocationAngles.promptClause(for: shot, location: location)
                    parts.append(locDesc)
                } else {
                    parts.append("Location: \(loc)")
                }
            }
            if !currentScene.props.isEmpty {
                parts.append("Props: \(currentScene.props.joined(separator: ", "))")
            }
        }
        if position == 0.0 {
            parts.append("This is the opening frame of the shot.")
        } else if position == 1.0 {
            parts.append("This is the final frame of the shot.")
        } else {
            parts.append("This frame is at \(String(format: "%.0f%%", position * 100)) through the shot.")
        }
        if let atmosphere = atmosphereClause(scene: scene, lightingStyle: lightingStyle) {
            parts.append(atmosphere)
        }
        // Keyframes must match the video's look — same style clause as videoPrompt.
        if let style = filmStyle {
            parts.append(styleClause(for: style))
        } else {
            parts.append("Dramatic lighting, cinematic quality, professional filmmaking, photorealistic.")
        }
        return parts.joined(separator: "\n")
    }

    /// Emotion-tag inference prompt for a dialogue line (TTS delivery hints).
    public static func dialogueEmotionPrompt(characterName: String, text: String) -> String {
        """
        Analyze the emotion/tone of this dialogue line spoken by \(characterName):

        "\(text)"

        Return ONLY a comma-separated list of 1-3 emotion tags (single words, lowercase).
        Examples: angry, sarcastic, tender, fearful, joyful, melancholic, anxious, determined, playful, bitter, hopeful, resigned, threatening, pleading, nostalgic, disgusted, confused, amused, defiant, vulnerable
        Do not include any other text, explanation, or formatting.
        """
    }

}
