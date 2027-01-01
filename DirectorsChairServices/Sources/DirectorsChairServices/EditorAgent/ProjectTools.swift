// DirectorsChairServices/EditorAgent/ProjectTools.swift
//
// DC-0172: the project itself as agent tools. An agent connected to the
// app can read the whole project, create and change anything in it
// (sequences, scenes, lines, actions, shots, characters, locations, props,
// costumes, the vision board, the production plan), check it, time it and
// save it. Before this an outside agent could only work on sound and the
// edit.
//
// The tools work on the project as it is stored: the keys are the ones in
// the project file, documented in the manual's chapter "Reference: the
// project file and folder" (manual_read project-file). A change is merged
// into the stored form of the item and the whole project is read back
// through the app's own decoder, so a value the app could not open is
// refused before anything changes.

import DirectorsChairCore
import Foundation

public enum ProjectTools {

    public static let category = "Project"

    // MARK: - What can be addressed

    enum Home { case project, sequence, scene }

    struct Kind {
        let name: String
        /// The key of the list that holds these, in its home.
        let key: String
        let idKey: String
        let home: Home
        /// The fields shown in a listing, besides the id.
        let shown: [String]
        let about: String
    }

    static let kinds: [Kind] = [
        Kind(name: "sequence", key: "sequences", idKey: "uuid", home: .project, shown: ["name", "description"],
             about: "An act or sequence: a named run of scenes."),
        Kind(name: "scene", key: "scenes", idKey: "uuid", home: .sequence,
             shown: ["name", "location", "time_of_day", "weather", "production_status"],
             about: "A scene. `location` must be the exact name of a location for its pictures to be used. Give `sequence` when creating."),
        Kind(name: "dialogue", key: "dialogues", idKey: "uuid", home: .scene,
             shown: ["character", "text", "delivery", "tags", "chronology_number", "audio_file_path", "manual_duration"],
             about: "A line of dialogue. `character` is the speaker's name as on their character; `delivery` is the line's emotion."),
        Kind(name: "action", key: "actions", idKey: "uuid", home: .scene,
             shown: ["description", "characters", "chronology_number", "manual_duration"],
             about: "A line of action (screen business)."),
        Kind(name: "narration", key: "narrations", idKey: "uuid", home: .scene, shown: ["text", "chronology_number", "manual_duration"],
             about: "A narration line."),
        Kind(name: "scene_note", key: "scene_notes", idKey: "uuid", home: .scene, shown: ["title", "content", "note_type", "chronology_number"],
             about: "A note in a scene; it takes no time."),
        Kind(name: "sound_note", key: "sound_notes", idKey: "uuid", home: .scene,
             shown: ["description", "sound_type", "audio_file_path", "chronology_number"],
             about: "An ambience or effect written into a scene. The sound tools (sound_note_add …) attach files."),
        Kind(name: "shot", key: "shots", idKey: "uuid", home: .scene,
             shown: ["shot_id", "description", "shot_type", "camera_angle", "movement", "lens_mm", "duration", "characters",
                     "linked_dialogue_ids", "linked_action_ids", "preview_image"],
             about: "A shot. List who is in it in `characters`, and link it to the lines and actions it covers (`linked_dialogue_ids`, `linked_action_ids`): that is when it is on screen."),
        Kind(name: "character", key: "characters", idKey: "character_id", home: .project,
             shown: ["name", "role", "gender", "age", "voice", "base_image"],
             about: "A character: appearance, biography, traits, relationships, voice."),
        Kind(name: "location", key: "locations", idKey: "uuid", home: .project, shown: ["name", "location_type", "description", "primary_image"],
             about: "A place, with its named camera angles in `angles`."),
        Kind(name: "prop", key: "props", idKey: "id", home: .project, shown: ["name", "category", "description"], about: "A prop."),
        Kind(name: "costume", key: "costumes", idKey: "uuid", home: .project, shown: ["name", "character", "notes", "image"],
             about: "An entry in the project's older costume list. The Costumes department shows each character's OWN costumes: read and set those in the character's `costumes` (project_get kind character). A scene's `costume_assignments` says who wears which."),
        Kind(name: "vision_card", key: "beats", idKey: "id", home: .project, shown: ["title", "card_type", "board_id", "text"],
             about: "A card on the Vision Board."),
        Kind(name: "vision_connector", key: "vision_connectors", idKey: "id", home: .project, shown: ["from_card_id", "to_card_id", "label"],
             about: "A cord between two Vision Board cards."),
        Kind(name: "film_style", key: "film_styles", idKey: "id", home: .project, shown: ["name", "description"],
             about: "A film look that scenes and shots can use."),
        Kind(name: "schedule_item", key: "schedule_items", idKey: "id", home: .project, shown: ["scene_name", "shoot_date", "time_slot", "status", "location"],
             about: "A scheduled shoot of a scene."),
        Kind(name: "gantt_task", key: "gantt_tasks", idKey: "id", home: .project, shown: ["name", "start_date", "duration_days", "status", "category"],
             about: "A task on the production plan."),
        Kind(name: "cast_member", key: "cast_members", idKey: "id", home: .project, shown: ["actor_name", "character_name", "role_type"],
             about: "An actor cast as a character."),
        Kind(name: "crew_member", key: "crew_members", idKey: "id", home: .project, shown: ["name", "role", "department"],
             about: "A member of the crew."),
        Kind(name: "team", key: "teams", idKey: "id", home: .project, shown: ["name", "description"], about: "A unit or team."),
        Kind(name: "equipment", key: "equipment_library", idKey: "id", home: .project, shown: ["name", "category", "quantity_owned"],
             about: "A piece of equipment."),
        Kind(name: "equipment_allocation", key: "equipment_allocations", idKey: "id", home: .project, shown: ["equipment_item_id", "quantity_allocated", "allocated_dates"],
             about: "Equipment given to a scene or a day."),
        Kind(name: "lighting", key: "lighting", idKey: "uuid", home: .project, shown: ["name", "type", "notes"], about: "A lighting set-up in the project's library."),
        Kind(name: "effect", key: "effects", idKey: "uuid", home: .project, shown: ["name", "category", "notes"], about: "A special effect in the project's library.")
    ]

    static func kind(_ name: String, tool: String) throws -> Kind {
        let wanted = name.lowercased().replacingOccurrences(of: " ", with: "_")
        if let found = kinds.first(where: { $0.name == wanted || $0.key == wanted }) { return found }
        throw EditError.invalid("\(tool): there is no kind “\(name)”. Kinds: project, \(kinds.map(\.name).joined(separator: ", ")).")
    }

    /// The project's own fields: everything at the top of the file that is
    /// not one of the lists above.
    static let listKeys = Set(kinds.filter { $0.home == .project }.map(\.key)).union(["soundtracks", "light_cues", "sfx_cues", "support_cues", "vision_boards"])
    /// Written by the app when it saves; not for an agent to set.
    static let stamped: Set<String> = ["uuid", "schema_version", "saved_by_app_version", "saved_by_platform", "saved_at"]

    // MARK: - The tools

    public static let specs: [EditToolSpec] = {
        let kindNames = ["project"] + kinds.map(\.name)
        return [
            EditToolSpec(id: "project_overview", category: category, title: "The project at a glance",
                         summary: "The open project: its name and settings, every sequence and scene in story order with ids and counts of lines, actions and shots, and the names and ids of its characters, locations, props and costumes. Call this first.",
                         symbol: "doc.text.magnifyingglass", readOnly: true),
            EditToolSpec(id: "project_list", category: category, title: "List items of one kind",
                         summary: "Every item of one kind with its id and its main fields. For things inside scenes (dialogue, action, narration, shot, sound_note, scene_note) give a scene to list only that scene's.",
                         params: [
                            EditParamSpec("kind", .choice, "What to list.", required: true, options: kinds.map(\.name)),
                            EditParamSpec("scene", .string, "A scene, by id or name: only its items."),
                            EditParamSpec("sequence", .string, "A sequence, by id or name: only its scenes."),
                            EditParamSpec("limit", .integer, "How many at most.", default: 300, min: 1, max: 2000)
                         ], symbol: "list.bullet", readOnly: true),
            EditToolSpec(id: "project_get", category: category, title: "Read one item in full",
                         summary: "One item with every field, as it is stored in the project file (keys as in the manual chapter project-file). kind project returns the project's own fields. A scene comes without its lines and shots unless full is true.",
                         params: [
                            EditParamSpec("kind", .choice, "The kind of item.", required: true, options: kindNames),
                            EditParamSpec("id", .string, "Its id, or its name when the name is unique. Not needed for kind project."),
                            EditParamSpec("full", .boolean, "For a sequence or scene: include everything inside it.", default: false)
                         ], symbol: "doc.plaintext", readOnly: true),
            EditToolSpec(id: "project_put", category: category, title: "Create or change items",
                         summary: "Creates items or changes fields of existing ones. Give one item (kind, id, value) or many in items; they are applied in order and all or none are kept. With an id the fields in value are merged into that item (a field you leave out is untouched; null clears it). Without an id a new item is made and its id returned. New lines, actions and narration go at the end of their scene unless chronology_number is given; a new shot gets the next shot number. The result is refused if the app could not open it. Changes take effect at once and are saved by project_save or the app's autosave.",
                         params: [
                            EditParamSpec("kind", .choice, "The kind of item.", options: kindNames),
                            EditParamSpec("id", .string, "The item to change, by id or unique name. Leave out to create."),
                            EditParamSpec("scene", .string, "For a new dialogue, action, narration, shot, sound_note or scene_note: the scene it goes in, by id or name."),
                            EditParamSpec("sequence", .string, "For a new scene: the sequence it goes in, by id or name."),
                            EditParamSpec("index", .integer, "Where to put a new item in its list, 0 for first. Default: last.", min: 0),
                            EditParamSpec("value", .object, "The fields to set, with the project file's keys."),
                            EditParamSpec("items", .list, "Several changes at once: a list of {kind, id?, scene?, sequence?, index?, value}.")
                         ], symbol: "square.and.pencil"),
            EditToolSpec(id: "project_delete", category: category, title: "Delete an item",
                         summary: "Removes one item from the project. Deleting a sequence or a scene removes everything in it. Files on disk are left alone. This cannot be undone by a tool: read the item first.",
                         params: [
                            EditParamSpec("kind", .choice, "The kind of item.", required: true, options: kinds.map(\.name)),
                            EditParamSpec("id", .string, "Its id, or its name when the name is unique.", required: true)
                         ], symbol: "trash"),
            EditToolSpec(id: "project_move", category: category, title: "Move an item",
                         summary: "Moves an item to another place in its list, or to another scene (lines, actions, narration, shots, notes) or sequence (scenes).",
                         params: [
                            EditParamSpec("kind", .choice, "The kind of item.", required: true, options: kinds.map(\.name)),
                            EditParamSpec("id", .string, "Its id, or its name when the name is unique.", required: true),
                            EditParamSpec("index", .integer, "Its new place in the list, 0 for first. Default: last.", min: 0),
                            EditParamSpec("scene", .string, "Move it into this scene."),
                            EditParamSpec("sequence", .string, "Move the scene into this sequence.")
                         ], symbol: "arrow.up.arrow.down"),
            EditToolSpec(id: "project_check", category: category, title: "Check the project",
                         summary: "Looks for what would spoil pictures, sound or timing: scenes whose location matches no location, speakers with no character, shots with no cast, no link or no picture, characters with no gender, voice or reference picture, lines with no emotion or take, takes whose file is missing, shots that are never shown. Each finding says where it is and how to fix it.",
                         params: [EditParamSpec("scene", .string, "Check only this scene, by id or name.")],
                         symbol: "checklist", readOnly: true),
            EditToolSpec(id: "project_timing", category: category, title: "How long everything lasts",
                         summary: "The film's length on the app's one clock, and for each scene (or the lines and shots of one scene) when everything plays and why: a line lasts its hand-set length, else its voice take plus 0.15 s, else an estimate from its words; a shot is on screen with the lines and actions it is linked to.",
                         params: [EditParamSpec("scene", .string, "A scene, by id or name: its lines, actions and shots with their times.")],
                         symbol: "timer", readOnly: true),
            EditToolSpec(id: "project_shot_pictures", category: category, title: "Make shot pictures",
                         summary: "Makes the picture (the shot preview) of each shot that has none, one after another, exactly as the app's own Generate does: with the project's pictures of the place, the people and the props as references, by the image service chosen in Settings › AI Services, saved in the shot's folder and stored on the shot. Give a scene or shots; with neither, the whole project. Online it SPENDS about $0.04 a picture; on this Mac it is free and takes about a minute a picture. At most limit pictures per call: the answer says how many remain, so call again. Make the character and location pictures first, and run project_check, or the shots have nothing to match.",
                         params: [
                            EditParamSpec("scene", .string, "Only this scene's shots, by id or name."),
                            EditParamSpec("shots", .list, "Only these shots, by id or shot number."),
                            EditParamSpec("regenerate", .boolean, "Make the picture again for shots that already have one.", default: false),
                            EditParamSpec("limit", .integer, "How many pictures at most in this call.", default: 4, min: 1, max: 12)
                         ], symbol: "photo.stack"),
            EditToolSpec(id: "project_reference_pictures", category: category, title: "Make reference pictures",
                         summary: "Makes the reference pictures the project still lacks, one after another, as the app's own buttons do: each character's base picture, each location's primary picture and one for every time of day its scenes use (Day, Night, Golden Hour, Overcast), each costume's front picture (from its wearer's base picture), each prop's concept picture and each named location angle's picture (from the location's primary picture). They are made in that order, because the later ones are drawn from the earlier ones, and each is stored on its owner. Shots are matched to these pictures, so make them before project_shot_pictures. By the image service chosen in Settings › AI Services: online it SPENDS about $0.04 a picture; on this Mac it is free and takes about a minute a picture. At most limit pictures per call: the answer says how many remain, so call again. With list true it makes nothing and only lists what is missing.",
                         params: [
                            EditParamSpec("kinds", .list, "Only these kinds: character, location, costume, prop, angle. Default: all."),
                            EditParamSpec("names", .list, "Only pictures of these: character, location or prop names (a character's name covers their costumes, a location's name its angles)."),
                            EditParamSpec("regenerate", .boolean, "Make them again where a picture already exists. Give kinds or names with it.", default: false),
                            EditParamSpec("list", .boolean, "Make nothing: list the pictures that would be made.", default: false),
                            EditParamSpec("limit", .integer, "How many pictures at most in this call.", default: 4, min: 1, max: 12)
                         ], symbol: "person.crop.rectangle.stack"),
            EditToolSpec(id: "assistant_tools", category: category, title: "The in-app Assistant's tools",
                         summary: "The tools the app's own Assistant has, each with what it does, whether it reads, changes or spends, and its arguments. They cover things the other tools here do not: pictures made and attached to a character, a location, a scene or the Vision Board, the pictures a project is missing, video for a shot, importing a screenplay, the schedule, plan, budget and people. Run one with assistant_run.",
                         symbol: "sparkles", readOnly: true),
            EditToolSpec(id: "assistant_run", category: category, title: "Run one of the Assistant's tools",
                         summary: "Runs one tool from assistant_tools with the arguments it lists, at once: there is no approval card as there is in the app's chat, so a tool that spends, spends. These tools name things by their name (scene, character, location), not by id. The answer is what the tool reports.",
                         params: [
                            EditParamSpec("tool", .string, "The tool's name from assistant_tools.", required: true),
                            EditParamSpec("arguments", .object, "Its arguments, as its entry in assistant_tools describes them.")
                         ], symbol: "play.circle"),
            EditToolSpec(id: "project_save", category: category, title: "Save the project",
                         summary: "Saves the open project to its file now, and says so only when the file was written.", symbol: "square.and.arrow.down")
        ]
    }()

    public static let ids = Set(specs.map(\.id))

    // MARK: - The project as it is stored

    public typealias Tree = [String: Any]

    static func encoder() -> JSONEncoder {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        return encoder
    }

    static func decoder() -> JSONDecoder {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return decoder
    }

    public static func tree(of project: Project) throws -> Tree {
        guard let tree = try JSONSerialization.jsonObject(with: encoder().encode(project)) as? Tree else {
            throw EditError.conflict("The project could not be read.")
        }
        return tree
    }

    /// The project a changed tree makes, read by the app's own decoder.
    public static func project(from tree: Tree, keeping old: Project, tool: String) throws -> Project {
        do {
            var made = try decoder().decode(Project.self, from: JSONSerialization.data(withJSONObject: tree))
            made.basePath = old.basePath
            return made
        } catch let DecodingError.typeMismatch(_, context) {
            throw EditError.invalid("\(tool): \(place(context.codingPath)) has the wrong kind of value. \(context.debugDescription)")
        } catch let DecodingError.dataCorrupted(context) {
            throw EditError.invalid("\(tool): \(place(context.codingPath)) has a value the app does not accept. \(context.debugDescription)")
        } catch let DecodingError.keyNotFound(key, context) {
            throw EditError.invalid("\(tool): \(place(context.codingPath)) needs “\(key.stringValue)”.")
        } catch let DecodingError.valueNotFound(_, context) {
            throw EditError.invalid("\(tool): \(place(context.codingPath)) must not be empty.")
        }
    }

    private static func place(_ path: [CodingKey]) -> String {
        let text = path.map { $0.intValue.map { "[\($0)]" } ?? $0.stringValue }.joined(separator: ".").replacingOccurrences(of: ".[", with: "[")
        return text.isEmpty ? "the project" : "“\(text)”"
    }

    static func value(_ any: Any) -> EditValue {
        if let data = try? JSONSerialization.data(withJSONObject: any, options: [.fragmentsAllowed]), let parsed = try? EditValue.parse(data) {
            return parsed
        }
        return .null
    }

    static func any(_ value: EditValue) -> Any {
        (try? JSONSerialization.jsonObject(with: value.data(), options: [.fragmentsAllowed])) ?? NSNull()
    }

    // MARK: - Finding things

    /// Where an item is: the keys and indexes down from the top of the tree.
    struct Place {
        var sequence: Int?
        var scene: Int?
        var index: Int
    }

    private static func list(_ tree: Tree, _ key: String) -> [Tree] { tree[key] as? [Tree] ?? [] }

    private static func label(_ item: Tree) -> String {
        for key in ["name", "title", "character", "scene_name", "actor_name", "description", "text", "content"] {
            if let text = item[key] as? String, !text.isEmpty { return text }
        }
        return ""
    }

    private static func matches(_ item: Tree, _ kind: Kind, _ wanted: String) -> Bool {
        if let id = item[kind.idKey] as? String, id == wanted { return true }
        if kind.name == "shot", let number = item["shot_id"] as? Int, String(number) == wanted { return true }
        return false
    }

    static func sceneRefs(in tree: Tree) -> [(sequence: Int, scene: Int, item: Tree)] {
        var found: [(Int, Int, Tree)] = []
        for (s, sequence) in list(tree, "sequences").enumerated() {
            for (c, scene) in list(sequence, "scenes").enumerated() { found.append((s, c, scene)) }
        }
        return found
    }

    static func findScene(_ wanted: String, in tree: Tree, tool: String) throws -> (sequence: Int, scene: Int) {
        let scenes = sceneRefs(in: tree)
        if let byId = scenes.first(where: { ($0.item["uuid"] as? String) == wanted }) { return (byId.sequence, byId.scene) }
        let named = scenes.filter { ($0.item["name"] as? String)?.caseInsensitiveCompare(wanted) == .orderedSame }
        if named.count == 1 { return (named[0].sequence, named[0].scene) }
        if named.count > 1 { throw EditError.conflict("\(tool): \(named.count) scenes are called “\(wanted)”. Use the scene's id from project_overview.") }
        throw EditError.notFound("\(tool): there is no scene “\(wanted)”. Call project_overview for the scenes and their ids.")
    }

    static func findSequence(_ wanted: String, in tree: Tree, tool: String) throws -> Int {
        let sequences = list(tree, "sequences")
        if let index = sequences.firstIndex(where: { ($0["uuid"] as? String) == wanted }) { return index }
        let named = sequences.indices.filter { (sequences[$0]["name"] as? String)?.caseInsensitiveCompare(wanted) == .orderedSame }
        if named.count == 1 { return named[0] }
        throw EditError.notFound("\(tool): there is no sequence “\(wanted)”. Call project_overview for the sequences and their ids.")
    }

    /// Every item of a kind with where it is.
    static func all(_ kind: Kind, in tree: Tree) -> [(place: Place, item: Tree)] {
        switch kind.home {
        case .project:
            return list(tree, kind.key).enumerated().map { (Place(index: $0.offset), $0.element) }
        case .sequence:
            return sceneRefs(in: tree).map { (Place(sequence: $0.sequence, index: $0.scene), $0.item) }
        case .scene:
            return sceneRefs(in: tree).flatMap { ref in
                list(ref.item, kind.key).enumerated().map { (Place(sequence: ref.sequence, scene: ref.scene, index: $0.offset), $0.element) }
            }
        }
    }

    static func find(_ kind: Kind, _ wanted: String, in tree: Tree, tool: String) throws -> (place: Place, item: Tree) {
        let everything = all(kind, in: tree)
        if let exact = everything.first(where: { matches($0.item, kind, wanted) }) { return exact }
        let named = everything.filter { label($0.item).caseInsensitiveCompare(wanted) == .orderedSame }
        if named.count == 1 { return named[0] }
        if named.count > 1 {
            throw EditError.conflict("\(tool): \(named.count) \(kind.name) items are called “\(wanted)”. Use the id from project_list.")
        }
        throw EditError.notFound("\(tool): there is no \(kind.name) “\(wanted)”. Call project_list for the ids.")
    }

    // MARK: - Reading and writing lists in place

    private static func read(_ kind: Kind, at place: Place, in tree: Tree) -> [Tree] {
        switch kind.home {
        case .project: return list(tree, kind.key)
        case .sequence:
            return list(list(tree, "sequences")[place.sequence ?? 0], "scenes")
        case .scene:
            let scenes = list(list(tree, "sequences")[place.sequence ?? 0], "scenes")
            return list(scenes[place.scene ?? 0], kind.key)
        }
    }

    private static func write(_ items: [Tree], _ kind: Kind, at place: Place, in tree: inout Tree) {
        switch kind.home {
        case .project:
            tree[kind.key] = items
        case .sequence:
            var sequences = list(tree, "sequences")
            sequences[place.sequence ?? 0]["scenes"] = items
            tree["sequences"] = sequences
        case .scene:
            var sequences = list(tree, "sequences")
            var scenes = list(sequences[place.sequence ?? 0], "scenes")
            scenes[place.scene ?? 0][kind.key] = items
            sequences[place.sequence ?? 0]["scenes"] = scenes
            tree["sequences"] = sequences
        }
    }

    /// Merges fields into an item: a key that is left out is untouched,
    /// null removes it, an object is merged key by key.
    static func merged(_ item: Tree, with fields: Tree) -> Tree {
        var out = item
        for (key, value) in fields {
            if value is NSNull {
                out.removeValue(forKey: key)
            } else if let inner = value as? Tree, let existing = out[key] as? Tree {
                out[key] = merged(existing, with: inner)
            } else {
                out[key] = value
            }
        }
        return out
    }

    // MARK: - Was it taken?

    /// Whether what was asked for is what the app now holds. The app's
    /// reader is forgiving: a field it does not know, or a value of the
    /// wrong kind, is dropped without complaint. An agent must be told.
    static func same(_ asked: Any, _ held: Any?) -> Bool {
        guard let held else { return false }
        if let asked = asked as? Tree {
            guard let held = held as? Tree else { return false }
            return asked.allSatisfy { $0.value is NSNull || same($0.value, held[$0.key]) }
        }
        if let asked = asked as? [Any] {
            guard let held = held as? [Any], held.count == asked.count else { return false }
            return zip(asked, held).allSatisfy { same($0, $1) }
        }
        if let asked = asked as? NSNumber, let held = held as? NSNumber { return asked.doubleValue == held.doubleValue }
        if let asked = asked as? String, let held = held as? String { return asked == held }
        return (asked as? NSObject)?.isEqual(held) ?? false
    }

    /// The fields of a change the app did not keep as given, each with why.
    static func notTaken(_ fields: Tree, in held: Tree) -> [String] {
        fields.keys.sorted().compactMap { key in
            guard let asked = fields[key], !(asked is NSNull) else { return nil }
            if held[key] == nil { return "“\(key)” is not a field the app has here" }
            return same(asked, held[key]) ? nil : "“\(key)” was not accepted as given (the app holds \(value(held[key] as Any).jsonString()))"
        }
    }

    /// Checks every change against the project it made.
    static func confirm(_ changes: [(kind: String, id: String?, fields: Tree)], in made: Project, tool: String) throws {
        let tree = try tree(of: made)
        for (index, change) in changes.enumerated() {
            let held: Tree
            if change.kind == "project" {
                held = tree
            } else {
                let kind = try kind(change.kind, tool: tool)
                guard let id = change.id, let found = all(kind, in: tree).first(where: { ($0.item[kind.idKey] as? String) == id }) else { continue }
                held = found.item
            }
            let problems = notTaken(change.fields, in: held)
            guard problems.isEmpty else {
                let which = changes.count > 1 ? "change \(index + 1) of \(changes.count): " : ""
                throw EditError.invalid("\(tool): \(which)\(problems.joined(separator: "; ")). Nothing was changed. The fields and their allowed values are in the manual chapter project-file (manual_search).")
            }
        }
    }

    // MARK: - One change

    struct Change {
        var kind: String
        var id: String?
        var scene: String?
        var sequence: String?
        var index: Int?
        var value: Tree
    }

    static func change(from value: EditValue?, tool: String) throws -> Change {
        guard let object = value?.objectValue, let kind = object["kind"]?.stringValue else {
            throw EditError.invalid("\(tool): each change needs a kind.")
        }
        let fields = object["value"].map(any) as? Tree ?? [:]
        return Change(kind: kind, id: object["id"]?.stringValue, scene: object["scene"]?.stringValue,
                      sequence: object["sequence"]?.stringValue, index: object["index"]?.intValue, value: fields)
    }

    /// Applies one change to the tree and says what it did.
    static func apply(_ change: Change, to tree: inout Tree, tool: String) throws -> EditValue {
        if change.kind.lowercased() == "project" {
            let refused = Set(change.value.keys).intersection(listKeys.union(stamped))
            guard refused.isEmpty else {
                throw EditError.invalid("\(tool): kind project sets the project's own fields. \(refused.sorted().joined(separator: ", ")) \(refused.count == 1 ? "is" : "are") not among them; use the kind for that list.")
            }
            guard !change.value.isEmpty else { throw EditError.invalid("\(tool): give the fields to set in value.") }
            tree = merged(tree, with: change.value)
            return ["kind": "project", "changed": .array(change.value.keys.sorted().map { .string($0) })]
        }
        let kind = try kind(change.kind, tool: tool)
        var fields = change.value
        if let given = fields[kind.idKey] as? String, let id = change.id, given != id, !given.isEmpty {
            throw EditError.invalid("\(tool): value carries a different \(kind.idKey) from id. An item's id cannot be changed.")
        }

        if let wanted = change.id {
            let found = try find(kind, wanted, in: tree, tool: tool)
            guard !fields.isEmpty else { throw EditError.invalid("\(tool): give the fields to set in value.") }
            fields.removeValue(forKey: kind.idKey)
            var items = read(kind, at: found.place, in: tree)
            items[found.place.index] = merged(found.item, with: fields)
            write(items, kind, at: found.place, in: &tree)
            return ["kind": .string(kind.name), "id": .string(found.item[kind.idKey] as? String ?? wanted), "changed": true]
        }

        // A new item.
        var place = Place(index: 0)
        switch kind.home {
        case .project: break
        case .sequence:
            guard let sequence = change.sequence else {
                let sequences = list(tree, "sequences")
                guard sequences.count == 1 else {
                    throw EditError.invalid("\(tool): a new scene needs sequence, the sequence it goes in. Sequences: \(sequences.compactMap { $0["name"] as? String }.joined(separator: ", ")).")
                }
                place.sequence = 0
                break
            }
            place.sequence = try findSequence(sequence, in: tree, tool: tool)
        case .scene:
            guard let scene = change.scene else { throw EditError.invalid("\(tool): a new \(kind.name) needs scene, the scene it goes in.") }
            let at = try findScene(scene, in: tree, tool: tool)
            place.sequence = at.sequence
            place.scene = at.scene
        }
        var items = read(kind, at: place, in: tree)
        let id = (fields[kind.idKey] as? String).flatMap { $0.isEmpty ? nil : $0 } ?? UUID().uuidString
        guard !all(kind, in: tree).contains(where: { ($0.item[kind.idKey] as? String) == id }) else {
            throw EditError.conflict("\(tool): a \(kind.name) with the id \(id) is already in the project. Give id to change it.")
        }
        fields[kind.idKey] = id
        var extra: [String: EditValue] = [:]
        if ["dialogue", "action", "narration", "scene_note", "sound_note"].contains(kind.name), fields["chronology_number"] == nil {
            // After everything already in the scene, whatever its kind.
            let scene = list(list(tree, "sequences")[place.sequence ?? 0], "scenes")[place.scene ?? 0]
            let last = ["dialogues", "actions", "narrations", "scene_notes", "sound_notes"]
                .flatMap { list(scene, $0) }.compactMap { $0["chronology_number"] as? Int }.max() ?? 0
            fields["chronology_number"] = last + 1
            extra["chronology_number"] = .number(Double(last + 1))
        }
        if kind.name == "shot", fields["shot_id"] == nil {
            let next = (all(kind, in: tree).compactMap { $0.item["shot_id"] as? Int }.max() ?? 0) + 1
            fields["shot_id"] = next
            extra["shot_id"] = .number(Double(next))
        }
        let index = min(max(0, change.index ?? items.count), items.count)
        items.insert(fields, at: index)
        write(items, kind, at: place, in: &tree)
        var answer: [String: EditValue] = ["kind": .string(kind.name), "id": .string(id), "created": true]
        answer.merge(extra) { first, _ in first }
        return .object(answer)
    }

    static func remove(kind name: String, id: String, from tree: inout Tree, tool: String) throws -> EditValue {
        let kind = try kind(name, tool: tool)
        let found = try find(kind, id, in: tree, tool: tool)
        var items = read(kind, at: found.place, in: tree)
        items.remove(at: found.place.index)
        write(items, kind, at: found.place, in: &tree)
        return ["kind": .string(kind.name), "id": .string(found.item[kind.idKey] as? String ?? id), "deleted": true,
                "was": .string(label(found.item))]
    }

    static func move(kind name: String, id: String, index: Int?, scene: String?, sequence: String?,
                     in tree: inout Tree, tool: String) throws -> EditValue {
        let kind = try kind(name, tool: tool)
        let found = try find(kind, id, in: tree, tool: tool)
        var from = read(kind, at: found.place, in: tree)
        from.remove(at: found.place.index)
        write(from, kind, at: found.place, in: &tree)
        var target = found.place
        if kind.home == .scene, let scene {
            let at = try findScene(scene, in: tree, tool: tool)
            target.sequence = at.sequence
            target.scene = at.scene
        } else if kind.home == .sequence, let sequence {
            target.sequence = try findSequence(sequence, in: tree, tool: tool)
        }
        var into = read(kind, at: target, in: tree)
        let place = min(max(0, index ?? into.count), into.count)
        into.insert(found.item, at: place)
        write(into, kind, at: target, in: &tree)
        return ["kind": .string(kind.name), "id": .string(found.item[kind.idKey] as? String ?? id), "index": .number(Double(place)), "moved": true]
    }

    // MARK: - Reading

    static func overview(of project: Project, folder: URL?) throws -> EditValue {
        let tree = try tree(of: project)
        func names(_ kind: String) -> EditValue {
            let found = kinds.first { $0.name == kind }!
            return .array(list(tree, found.key).map { ["id": .string($0[found.idKey] as? String ?? ""), "name": .string(label($0))] })
        }
        let wpm = FilmClock.wpm(of: project)
        var sequences: [EditValue] = []
        for sequence in project.sequences {
            sequences.append([
                "id": .string(sequence.uuid), "name": .string(sequence.name),
                "scenes": .array(sequence.scenes.map { scene -> EditValue in
                    var row: [String: EditValue] = ["id": .string(scene.uuid), "name": .string(scene.name)]
                    row["location"] = .string(scene.location ?? "")
                    row["lines"] = .number(Double(scene.dialogues.count))
                    row["actions"] = .number(Double(scene.actions.count))
                    row["narrations"] = .number(Double(scene.narrations.count))
                    row["shots"] = .number(Double(scene.shots.count))
                    row["seconds"] = .number((FilmClock.seconds(of: scene, wpm: wpm, folder: folder) * 10).rounded() / 10)
                    return .object(row)
                })
            ])
        }
        let scenes = project.sequences.flatMap(\.scenes)
        func count(_ number: Int) -> EditValue { .number(Double(number)) }
        var counts: [String: EditValue] = [:]
        counts["sequences"] = count(project.sequences.count)
        counts["scenes"] = count(scenes.count)
        counts["lines"] = count(scenes.reduce(0) { $0 + $1.dialogues.count })
        counts["actions"] = count(scenes.reduce(0) { $0 + $1.actions.count })
        counts["shots"] = count(scenes.reduce(0) { $0 + $1.shots.count })
        counts["characters"] = count(project.characters.count)
        counts["locations"] = count(project.locations.count)
        counts["props"] = count(project.props.count)
        counts["costumes"] = count(project.costumes.count)
        counts["visionCards"] = count(project.beats.count)
        counts["scheduleItems"] = count(project.scheduleItems.count)
        counts["ganttTasks"] = count(project.ganttTasks.count)
        var answer: [String: EditValue] = [:]
        answer["project"] = .string(project.name)
        // Two copies of a project have the same name: the folder says which one is open.
        if let folder { answer["folder"] = .string(folder.standardizedFileURL.path) }
        answer["genre"] = .string(project.genre)
        answer["type"] = .string(project.projectType)
        answer["languages"] = .array(project.languages.map { .string($0) })
        answer["previewResolution"] = value((tree["preview_resolution"] as Any?) ?? NSNull())
        answer["readingSpeedWPM"] = count(wpm)
        answer["filmSeconds"] = .number(FilmClock.seconds(of: project, folder: folder).rounded())
        answer["counts"] = .object(counts)
        answer["sequences"] = .array(sequences)
        answer["characters"] = names("character")
        answer["locations"] = names("location")
        answer["props"] = names("prop")
        answer["costumes"] = names("costume")
        answer["note"] = "Read the manual chapter project-file (manual_read) for every key. project_list and project_get read more; project_put changes things; project_check finds what is missing."
        return .object(answer)
    }

    static func listing(kind name: String, scene: String?, sequence: String?, limit: Int, in tree: Tree, tool: String) throws -> EditValue {
        let kind = try kind(name, tool: tool)
        var rows = all(kind, in: tree)
        if let scene {
            let at = try findScene(scene, in: tree, tool: tool)
            rows = kind.home == .scene ? rows.filter { $0.place.sequence == at.sequence && $0.place.scene == at.scene }
                : kind.home == .sequence ? rows.filter { $0.place.sequence == at.sequence && $0.place.index == at.scene } : rows
        }
        if let sequence {
            let index = try findSequence(sequence, in: tree, tool: tool)
            if kind.home != .project { rows = rows.filter { $0.place.sequence == index } }
        }
        let scenes = sceneRefs(in: tree)
        let shown = rows.prefix(limit).map { row -> EditValue in
            var out: [String: EditValue] = ["id": .string(row.item[kind.idKey] as? String ?? "")]
            for key in kind.shown {
                guard let found = row.item[key], !(found is NSNull) else { continue }
                if let text = found as? String {
                    if !text.isEmpty { out[key] = .string(text.count > 400 ? String(text.prefix(400)) + "…" : text) }
                } else if let items = found as? [Any], items.isEmpty {
                    continue
                } else {
                    out[key] = value(found)
                }
            }
            if kind.home == .scene, let sequence = row.place.sequence, let scene = row.place.scene,
               let name = scenes.first(where: { $0.sequence == sequence && $0.scene == scene })?.item["name"] as? String {
                out["scene"] = .string(name)
            }
            return .object(out)
        }
        return ["kind": .string(kind.name), "about": .string(kind.about), "total": .number(Double(rows.count)), "items": .array(Array(shown))]
    }

    static func item(kind name: String, id: String?, full: Bool, in tree: Tree, tool: String) throws -> EditValue {
        if name.lowercased() == "project" {
            return value(tree.filter { !listKeys.contains($0.key) && $0.key != "sequences" })
        }
        let kind = try kind(name, tool: tool)
        guard let id else { throw EditError.invalid("\(tool): give the id of the \(kind.name).") }
        var found = try find(kind, id, in: tree, tool: tool).item
        if !full {
            // What is inside comes as counts: read it with project_list.
            for inner in kinds where (kind.name == "scene" && inner.home == .scene) || (kind.name == "sequence" && inner.name == "scene") {
                if let items = found[inner.key] as? [Any] { found[inner.key] = "\(items.count) (project_list kind \(inner.name))" }
            }
        }
        return value(found)
    }

    // MARK: - Checking

    struct Finding {
        let about: String
        let place: String
        let problem: String
        let fix: String
    }

    /// What would spoil pictures, sound or timing, from the project alone.
    static func findings(in project: Project, folder: URL?, scene only: String? = nil) -> [Finding] {
        var found: [Finding] = []
        let locations = Set(project.locations.map { $0.name.lowercased() })
        let people = Dictionary(project.characters.map { ($0.name.lowercased(), $0) }, uniquingKeysWith: { first, _ in first })
        let wpm = FilmClock.wpm(of: project)
        let fileManager = FileManager.default
        func exists(_ path: String?) -> Bool {
            guard let path, !path.isEmpty else { return false }
            guard let folder else { return true }
            return fileManager.fileExists(atPath: path.hasPrefix("/") ? path : folder.appendingPathComponent(path).path)
        }

        if only == nil {
            for person in project.characters {
                let gender = person.gender.lowercased()
                if !["male", "female"].contains(gender) {
                    found.append(Finding(about: "character", place: person.name, problem: "gender is “\(person.gender)”",
                                         fix: "Set gender to male or female: a voice made on this Mac and the choice of an online voice both depend on it."))
                }
                if person.representativeImage == nil {
                    found.append(Finding(about: "character", place: person.name, problem: "no reference picture",
                                         fix: "Generate the character's base picture before any shot picture, so shots can match it."))
                } else if !exists(person.representativeImage) {
                    found.append(Finding(about: "character", place: person.name, problem: "its reference picture's file is missing",
                                         fix: "Generate it again, or correct the path."))
                }
                if !VoiceCasting.isCast(person) {
                    found.append(Finding(about: "character", place: person.name, problem: "no voice chosen",
                                         fix: "Cast one (sound_voices_cast or sound_voice_set)."))
                }
            }
            for location in project.locations where (location.primaryImage ?? "").isEmpty {
                found.append(Finding(about: "location", place: location.name, problem: "no picture",
                                     fix: "Generate the location's picture before shot pictures set there."))
            }
        }

        // Where each scene starts in the film: a shot dragged on the Timeline
        // is kept in seconds of the whole film, so shots are placed on the
        // film's clock, not from zero in each scene.
        var filmAt = 0.0
        for sequence in project.sequences {
            for scene in sequence.scenes {
                let sceneStart = filmAt
                filmAt += FilmClock.seconds(of: scene, wpm: FilmClock.wpm(of: project), folder: folder)
                if let only, scene.uuid != only, scene.name.caseInsensitiveCompare(only) != .orderedSame { continue }
                let place = scene.name
                let sceneLocation = scene.location ?? ""
                if sceneLocation.trimmingCharacters(in: .whitespaces).isEmpty {
                    found.append(Finding(about: "scene", place: place, problem: "no location",
                                         fix: "Set location to the exact name of a location."))
                } else if !locations.contains(sceneLocation.lowercased()) {
                    found.append(Finding(about: "scene", place: place, problem: "location “\(sceneLocation)” matches no location's name",
                                         fix: "Set it to the exact name of a location (project_list kind location), or create that location. Until it matches, the place's picture is not used for this scene's shots."))
                }
                if scene.shots.isEmpty {
                    found.append(Finding(about: "scene", place: place, problem: "no shots", fix: "Add shots that cover its lines and actions."))
                }
                for line in scene.dialogues {
                    let words = String(FilmClock.plainText(line.text).prefix(60))
                    if people[line.character.lowercased()] == nil {
                        found.append(Finding(about: "dialogue", place: "\(place): \(line.character): “\(words)”",
                                             problem: "speaker “\(line.character)” is not a character",
                                             fix: "Create the character, or correct the name to match one exactly."))
                    }
                    if (line.delivery ?? "").trimmingCharacters(in: .whitespaces).isEmpty {
                        found.append(Finding(about: "dialogue", place: "\(place): \(line.character): “\(words)”", problem: "no emotion",
                                             fix: "Write its delivery (sound_line_direct, or sound_lines_direct for the scene)."))
                    }
                    if let path = line.audioFilePath, !path.isEmpty {
                        if !exists(path) {
                            found.append(Finding(about: "dialogue", place: "\(place): \(line.character): “\(words)”",
                                                 problem: "its voice take's file is missing", fix: "Voice the line again (sound_lines_voice)."))
                        } else if let manual = line.manualDuration, manual > 0,
                                  let take = TakeLengths.shared.seconds(of: path, in: folder), take > manual + 0.05 {
                            found.append(Finding(about: "dialogue", place: "\(place): \(line.character): “\(words)”",
                                                 problem: String(format: "its hand-set length (%.1f s) is shorter than its take (%.1f s), so the take is cut off", manual, take),
                                                 fix: "Clear manual_duration (project_put with manual_duration null) so the take decides."))
                        }
                    } else {
                        found.append(Finding(about: "dialogue", place: "\(place): \(line.character): “\(words)”", problem: "not voiced",
                                             fix: "Voice it (sound_lines_voice)."))
                    }
                }
                // When each thing plays, for the shots.
                var spans: [String: FilmClock.Span] = [:]
                var items: [(order: Int, id: String, seconds: Double)] = []
                for line in scene.dialogues { items.append((line.chronologyNumber, line.id, FilmClock.seconds(of: line, wpm: wpm, folder: folder))) }
                for action in scene.actions where action.parentDialogueId == nil { items.append((action.chronologyNumber, action.id, FilmClock.seconds(of: action))) }
                for narration in scene.narrations where narration.parentDialogueId == nil {
                    items.append((narration.chronologyNumber, narration.id, FilmClock.seconds(of: narration, wpm: wpm)))
                }
                var t = sceneStart
                for item in items.enumerated().sorted(by: { ($0.element.order, $0.offset) < ($1.element.order, $1.offset) }).map(\.element) {
                    spans[item.id] = FilmClock.Span(start: t, duration: item.seconds)
                    t += item.seconds
                }
                let shown = FilmClock.shotSpans(for: scene.shots, sceneStart: sceneStart,
                                                sceneLength: max(t - sceneStart, FilmClock.minSceneSeconds), items: spans)
                let known = Set(spans.keys)
                for (index, shot) in scene.shots.enumerated() {
                    let name = "\(place): shot \(shot.shotId)"
                    let links = shot.linkedDialogueIds + shot.linkedActionIds + shot.linkedNarrationIds
                    if links.isEmpty {
                        found.append(Finding(about: "shot", place: name, problem: "linked to no line or action",
                                             fix: "Set linked_dialogue_ids and linked_action_ids to what it covers; until then it only shares the time left over."))
                    } else if !links.contains(where: known.contains) {
                        found.append(Finding(about: "shot", place: name, problem: "its links point at lines or actions that are not in this scene",
                                             fix: "Set its links to ids from this scene (project_list kind dialogue, scene …)."))
                    }
                    if shown[index].duration < 0.05 {
                        found.append(Finding(about: "shot", place: name, problem: "is never shown: there is no time for it",
                                             fix: "Link it to a line or action, or remove it."))
                    }
                    if index > 0, shown[index].start < shown[index - 1].start - 0.001 {
                        found.append(Finding(about: "shot", place: name, problem: "starts before the shot listed ahead of it",
                                             fix: "Reorder the shots (project_move) or correct their links, so shot order and story order agree."))
                    }
                    if shot.characters.isEmpty, shot.description.isEmpty == false {
                        found.append(Finding(about: "shot", place: name, problem: "lists nobody in characters",
                                             fix: "List who is in the shot by name; their reference pictures are only sent for people listed (leave it empty only for a shot with nobody in it)."))
                    }
                    for person in shot.characters where people[person.lowercased()] == nil {
                        found.append(Finding(about: "shot", place: name, problem: "lists “\(person)”, who is not a character",
                                             fix: "Correct the name to match a character exactly."))
                    }
                    if (shot.previewImage ?? "").isEmpty {
                        found.append(Finding(about: "shot", place: name, problem: "no picture", fix: "Generate its shot preview after the references exist."))
                    } else if !exists(shot.previewImage) {
                        found.append(Finding(about: "shot", place: name, problem: "its picture's file is missing", fix: "Generate it again."))
                    }
                    if shot.description.trimmingCharacters(in: .whitespaces).isEmpty {
                        found.append(Finding(about: "shot", place: name, problem: "no description", fix: "Describe what the camera sees."))
                    }
                }
            }
        }
        return found
    }

    static func check(_ project: Project, folder: URL?, scene: String?) -> EditValue {
        let all = findings(in: project, folder: folder, scene: scene)
        var counts: [String: Int] = [:]
        for finding in all { counts["\(finding.about): \(finding.problem.prefix(while: { $0 != "“" && $0 != "(" }).trimmingCharacters(in: .whitespaces))", default: 0] += 1 }
        let limit = 150
        return [
            "findings": .number(Double(all.count)),
            "summary": .object(counts.mapValues { .number(Double($0)) }),
            "items": .array(all.prefix(limit).map { ["about": .string($0.about), "where": .string($0.place), "problem": .string($0.problem), "fix": .string($0.fix)] }),
            "note": .string(all.isEmpty ? "Nothing found that would spoil pictures, sound or timing."
                            : all.count > limit ? "The first \(limit) of \(all.count) are listed; fix those or check one scene at a time." : "\(all.count) to look at.")
        ]
    }

    // MARK: - Timing

    static func timing(of project: Project, folder: URL?, scene only: String?, tool: String) throws -> EditValue {
        let wpm = FilmClock.wpm(of: project)
        func round(_ seconds: Double) -> EditValue { .number((seconds * 100).rounded() / 100) }
        var t = 0.0
        var scenes: [EditValue] = []
        var detail: EditValue?
        for sequence in project.sequences {
            for scene in sequence.scenes {
                let start = t
                var rows: [(order: Int, row: [String: EditValue], id: String, seconds: Double)] = []
                var bases: [FilmClock.Basis: Int] = [:]
                for line in scene.dialogues {
                    let seconds = FilmClock.seconds(of: line, wpm: wpm, folder: folder), basis = FilmClock.basis(of: line, folder: folder)
                    bases[basis, default: 0] += 1
                    var row: [String: EditValue] = ["kind": "dialogue", "id": .string(line.uuid), "who": .string(line.character),
                                                    "text": .string(String(FilmClock.plainText(line.text).prefix(80))), "by": .string(basis.rawValue)]
                    if let take = TakeLengths.shared.seconds(of: line.audioFilePath, in: folder) { row["takeSeconds"] = round(take) }
                    rows.append((line.chronologyNumber, row, line.id, seconds))
                }
                for action in scene.actions where action.parentDialogueId == nil {
                    rows.append((action.chronologyNumber, ["kind": "action", "id": .string(action.uuid),
                                                           "text": .string(String(action.description.prefix(80))),
                                                           "by": .string((action.manualDuration ?? 0) > 0 ? "hand" : "words")], action.id, FilmClock.seconds(of: action)))
                }
                for narration in scene.narrations where narration.parentDialogueId == nil {
                    rows.append((narration.chronologyNumber, ["kind": "narration", "id": .string(narration.uuid),
                                                              "text": .string(String(FilmClock.plainText(narration.text).prefix(80)))],
                                 narration.id, FilmClock.seconds(of: narration, wpm: wpm)))
                }
                var spans: [String: FilmClock.Span] = [:]
                var items: [EditValue] = []
                for item in rows.enumerated().sorted(by: { ($0.element.order, $0.offset) < ($1.element.order, $1.offset) }).map(\.element) {
                    spans[item.id] = FilmClock.Span(start: t, duration: item.seconds)
                    var row = item.row
                    row["start"] = round(t - start)
                    row["seconds"] = round(item.seconds)
                    items.append(.object(row))
                    t += item.seconds
                }
                if rows.isEmpty { t += FilmClock.minSceneSeconds }
                let length = max(t - start, FilmClock.minSceneSeconds)
                let shown = FilmClock.shotSpans(for: scene.shots, sceneStart: start, sceneLength: length, items: spans)
                scenes.append(["id": .string(scene.uuid), "name": .string(scene.name), "start": round(start), "seconds": round(length),
                               "linesByTake": .number(Double(bases[.take] ?? 0)), "linesByWords": .number(Double(bases[.estimate] ?? 0)),
                               "linesByHand": .number(Double(bases[.hand] ?? 0)), "shots": .number(Double(scene.shots.count)),
                               "shotsNeverShown": .number(Double(shown.filter { $0.duration < 0.05 }.count))])
                if let only, scene.uuid == only || scene.name.caseInsensitiveCompare(only) == .orderedSame {
                    detail = ["scene": .string(scene.name), "start": round(start), "seconds": round(length), "items": .array(items),
                              "shots": .array(zip(scene.shots, shown).map { shot, span in
                                  ["shot": .number(Double(shot.shotId)), "id": .string(shot.uuid), "start": round(span.start - start),
                                   "seconds": round(span.duration), "plannedSeconds": shot.duration.map(round) ?? .null,
                                   "linked": .bool(!(shot.linkedDialogueIds + shot.linkedActionIds + shot.linkedNarrationIds).isEmpty)]
                              })]
                }
            }
        }
        if let only {
            guard let detail else { throw EditError.notFound("\(tool): there is no scene “\(only)”.") }
            return detail
        }
        return ["filmSeconds": round(t), "readingSpeedWPM": .number(Double(wpm)), "scenes": .array(scenes),
                "note": "Times are in seconds. by: hand = a length set by hand, take = the voice take plus 0.15 s, estimate or words = from the words. Give scene for its lines, actions and shots."]
    }
}

// MARK: - Running them

extension EditorToolHost {

    func runProject(_ name: String, _ args: EditArguments) async throws -> EditValue {
        guard let bridge = sound, let project = bridge.project else {
            throw EditError.conflict("\(name): no project is open in the app.")
        }
        let folder = bridge.projectFolder
        switch name {
        case "project_overview":
            return try ProjectTools.overview(of: project, folder: folder)

        case "project_list":
            return try ProjectTools.listing(kind: try args.requireString("kind"), scene: args.string("scene"), sequence: args.string("sequence"),
                                            limit: min(2_000, max(1, args.int("limit") ?? 300)), in: ProjectTools.tree(of: project), tool: name)

        case "project_get":
            return try ProjectTools.item(kind: try args.requireString("kind"), id: args.string("id"), full: args.bool("full") ?? false,
                                         in: ProjectTools.tree(of: project), tool: name)

        case "project_put":
            var changes: [ProjectTools.Change] = []
            if let items = args.value("items")?.arrayValue {
                changes = try items.map { try ProjectTools.change(from: $0, tool: name) }
            } else if args.has("kind") {
                changes = [ProjectTools.Change(kind: try args.requireString("kind"), id: args.string("id"), scene: args.string("scene"),
                                               sequence: args.string("sequence"), index: args.int("index"),
                                               value: args.value("value").map(ProjectTools.any) as? ProjectTools.Tree ?? [:])]
            }
            guard !changes.isEmpty else { throw EditError.invalid("project_put: give kind and value, or a list of changes in items.") }
            var tree = try ProjectTools.tree(of: project)
            var results: [EditValue] = []
            var asked: [(kind: String, id: String?, fields: ProjectTools.Tree)] = []
            for (index, change) in changes.enumerated() {
                do {
                    let result = try ProjectTools.apply(change, to: &tree, tool: name)
                    results.append(result)
                    asked.append((result["kind"]?.stringValue ?? change.kind, result["id"]?.stringValue, change.value))
                } catch let problem as EditError where changes.count > 1 {
                    throw EditError.invalid("project_put: change \(index + 1) of \(changes.count) was refused, so nothing was changed. \(problem.message)")
                }
            }
            let made = try ProjectTools.project(from: tree, keeping: project, tool: name)
            try ProjectTools.confirm(asked, in: made, tool: name)
            try bridge.edit { $0 = made }
            return ["ok": true, "results": .array(results),
                    "note": .string("\(results.count) change\(results.count == 1 ? "" : "s") made. project_save writes the file.")]

        case "project_delete":
            var tree = try ProjectTools.tree(of: project)
            let result = try ProjectTools.remove(kind: try args.requireString("kind"), id: try args.requireString("id"), from: &tree, tool: name)
            let made = try ProjectTools.project(from: tree, keeping: project, tool: name)
            try bridge.edit { $0 = made }
            return result

        case "project_move":
            var tree = try ProjectTools.tree(of: project)
            let result = try ProjectTools.move(kind: try args.requireString("kind"), id: try args.requireString("id"), index: args.int("index"),
                                               scene: args.string("scene"), sequence: args.string("sequence"), in: &tree, tool: name)
            let made = try ProjectTools.project(from: tree, keeping: project, tool: name)
            try bridge.edit { $0 = made }
            return result

        case "project_check":
            return ProjectTools.check(project, folder: folder, scene: args.string("scene"))

        case "project_timing":
            return try ProjectTools.timing(of: project, folder: folder, scene: args.string("scene"), tool: name)

        case "project_shot_pictures":
            let tree = try ProjectTools.tree(of: project)
            let shotKind = try ProjectTools.kind("shot", tool: name)
            var rows = ProjectTools.all(shotKind, in: tree)
            if let scene = args.string("scene") {
                let at = try ProjectTools.findScene(scene, in: tree, tool: name)
                rows = rows.filter { $0.place.sequence == at.sequence && $0.place.scene == at.scene }
            }
            let wanted = args.strings("shots") + (args.value("shots")?.arrayValue?.compactMap { $0.stringValue == nil ? $0.intValue.map(String.init) : nil } ?? [])
            if !wanted.isEmpty {
                var chosen: [(place: ProjectTools.Place, item: ProjectTools.Tree)] = []
                for one in wanted { chosen.append(try ProjectTools.find(shotKind, one, in: tree, tool: name)) }
                rows = chosen
            }
            let again = args.bool("regenerate") ?? false
            let files = FileManager.default
            let todo = rows.filter { row in
                if again { return true }
                guard let path = row.item["preview_image"] as? String, !path.isEmpty else { return true }
                guard let folder else { return false }
                return !files.fileExists(atPath: folder.appendingPathComponent(path).path)
            }
            let limit = min(12, max(1, args.int("limit") ?? 4))
            let provider = AIProviderSelection.shared.provider(for: .image)
            var made: [EditValue] = [], failed: [EditValue] = []
            for row in todo.prefix(limit) {
                let id = row.item["uuid"] as? String ?? ""
                let number = EditValue.number(Double(row.item["shot_id"] as? Int ?? 0))
                do {
                    let path = try await bridge.makeShotPicture(id)
                    made.append(["shot": number, "id": .string(id), "picture": .string(path)])
                } catch {
                    let message = (error as? SoundDesk.Problem)?.message ?? error.localizedDescription
                    failed.append(["shot": number, "id": .string(id), "problem": .string(message)])
                }
            }
            let remaining = max(0, todo.count - limit)
            return ["made": .array(made), "failed": .array(failed), "remaining": .number(Double(remaining)),
                    "service": .string(provider.rawValue), "onThisMac": .bool(provider.runsLocally),
                    "estimatedCost": .number(provider.runsLocally ? 0 : Double(made.count) * 0.04),
                    "note": .string(todo.isEmpty ? "Every shot asked for already has a picture. Give regenerate to make them again."
                                    : "\(made.count) made" + (failed.isEmpty ? "" : ", \(failed.count) failed")
                                      + (remaining > 0 ? "; \(remaining) remain: call again." : "."))]

        case "project_reference_pictures":
            let kinds = Set(args.strings("kinds").map { $0.lowercased() })
            let known: Set<String> = ["character", "location", "costume", "prop", "angle"]
            if let odd = kinds.subtracting(known).sorted().first {
                throw EditError.invalid("\(name): there is no kind “\(odd)”. Use character, location, costume, prop or angle.")
            }
            let names = args.strings("names").map { $0.lowercased() }
            let again = args.bool("regenerate") ?? false
            if again, kinds.isEmpty, names.isEmpty {
                throw EditError.invalid("\(name): regenerate makes pictures again that people may have chosen. Say which with kinds or names.")
            }
            let todo = bridge.referencePictures(all: again).filter { job in
                guard kinds.isEmpty || kinds.contains(job.kind) else { return false }
                guard !names.isEmpty else { return true }
                // "Iris Rao: Audit Whites" belongs to "Iris Rao".
                let owner = job.name.components(separatedBy: ": ").first?.lowercased() ?? ""
                return names.contains(owner) || names.contains(job.name.lowercased())
            }
            func row(_ job: ReferencePictureJob) -> [String: EditValue] { ["kind": .string(job.kind), "of": .string(job.name)] }
            let provider = AIProviderSelection.shared.provider(for: .image)
            if args.bool("list") ?? false {
                return ["wanted": .array(todo.map { .object(row($0)) }), "count": .number(Double(todo.count)),
                        "service": .string(provider.rawValue), "onThisMac": .bool(provider.runsLocally),
                        "estimatedCost": .number(provider.runsLocally ? 0 : Double(todo.count) * 0.04),
                        "note": .string(todo.isEmpty ? "No reference picture is missing." : "Nothing was made. Call again without list to make them.")]
            }
            let limit = min(12, max(1, args.int("limit") ?? 4))
            var made: [EditValue] = [], failed: [EditValue] = []
            // A picture that cannot be made does not use up the limit, so
            // one that keeps failing cannot hold back the ones after it.
            for job in todo {
                if made.count >= limit || failed.count >= 12 { break }
                do {
                    var one = row(job)
                    one["picture"] = .string(try await bridge.makeReferencePicture(job))
                    made.append(.object(one))
                } catch {
                    var one = row(job)
                    one["problem"] = .string((error as? SoundDesk.Problem)?.message ?? error.localizedDescription)
                    failed.append(.object(one))
                }
            }
            let remaining = max(0, todo.count - made.count - failed.count)
            return ["made": .array(made), "failed": .array(failed), "remaining": .number(Double(remaining)),
                    "service": .string(provider.rawValue), "onThisMac": .bool(provider.runsLocally),
                    "estimatedCost": .number(provider.runsLocally ? 0 : Double(made.count) * 0.04),
                    "note": .string(todo.isEmpty ? "No reference picture asked for is missing. Give regenerate with kinds or names to make some again."
                                    : "\(made.count) made" + (failed.isEmpty ? "" : ", \(failed.count) failed")
                                      + (remaining > 0 ? "; \(remaining) remain: call again." : "."))]

        case "assistant_tools":
            let tools = bridge.assistantTools()
            return ["tools": .array(tools.map { ["name": .string($0.name), "summary": .string($0.summary), "does": .string($0.does),
                                                   "plan": .string($0.plan), "arguments": $0.parameters] }),
                    "note": "Run one with assistant_run (tool, arguments). Nothing asks the person first: a tool that spends, spends."]

        case "assistant_run":
            let tool = try args.requireString("tool")
            guard bridge.assistantTools().contains(where: { $0.name == tool }) else {
                throw EditError.notFound("assistant_run: the Assistant has no tool “\(tool)”. Call assistant_tools for the names.")
            }
            let arguments = args.value("arguments") ?? .object([:])
            do {
                let answer = try await bridge.runAssistantTool(tool, arguments: arguments.data())
                if let parsed = try? EditValue.parse(Data(answer.utf8)), parsed.objectValue != nil { return ["tool": .string(tool), "result": parsed] }
                return ["tool": .string(tool), "result": .string(answer)]
            } catch let problem as ActionError {
                throw EditError.invalid("assistant_run \(tool): \(problem.message)")
            } catch let problem as SoundDesk.Problem {
                throw EditError.conflict("assistant_run \(tool): \(problem.message)")
            }

        case "project_save":
            do {
                try await bridge.save()
            } catch let problem as SoundDesk.Problem {
                throw EditError.conflict("project_save: \(problem.message)")
            }
            return ["ok": true, "note": "The project is saved."]

        default:
            throw EditError.notFound("\(name) is not a project tool.")
        }
    }
}
