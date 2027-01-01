// DirectorsChairServices/EditorAgent/StageTools.swift
//
// DC-0180: the Stage view's 3D models as agent tools. An agent brings a
// model file into the project, reads what it holds in words and in real
// sizes, looks at a picture of it that names its parts, measures between
// parts, and reads the app's check report. The app, not the agent, keeps
// the model the right way up, at its real size and on the floor.

import DirectorsChairCore
import Foundation
import simd

public enum StageTools {

    public static let category = "Stage"

    /// Turns a file into a model. Tests put their own in.
    nonisolated(unsafe) public static var reader: StageLibrary.Reader = StageLibrary.fileReader

    public static let specs: [EditToolSpec] = [
        EditToolSpec(id: "stage_read", category: category, title: "Read the 3D models",
                     summary: "The project's 3D models in the Stage view, in words. With no model: every set, prop and figure with its real size in metres, its weight and where its file is. With a model: its named parts, each with its size, where it is and what it is made of. Y is up, the floor is height 0, the front is +Z. Changes nothing.",
                     params: [
                        EditParamSpec("model", .string, "A model's name or id. Leave out to list every model."),
                        EditParamSpec("detail", .choice, "outline gives the model's own facts; parts adds every named part.",
                                      default: "parts", options: ["outline", "parts"])
                     ], symbol: "cube", readOnly: true),
        EditToolSpec(id: "stage_import", category: category, title: "Bring in a 3D model",
                     summary: "Brings a model file into the project as a set, a prop or a figure and shows it in the Stage view. Opens GLB, glTF, USDZ, USD, OBJ, STL and PLY directly, and a Blender (.blend) or FBX file through the Blender installed on this Mac. The model is kept as made, upright and in metres, with its parts named. Answers with the model and the app's check report; a wrong unit or a model off the floor is put right with stage_adjust.",
                     params: [
                        EditParamSpec("path", .string, "The file's full path on this Mac.", required: true),
                        EditParamSpec("kind", .choice, "What the model is for.", default: "prop", options: ["set", "prop", "figure"]),
                        EditParamSpec("name", .string, "What to call it. Default: the file's name, tidied.")
                     ], symbol: "square.and.arrow.down"),
        EditToolSpec(id: "stage_adjust", category: category, title: "Adjust a 3D model",
                     summary: "Changes how a model stands in the project without touching its file: a new name, a different kind, its size multiplied (0.01 for a model made in centimetres), set down on the floor, or read again from the file it came from. Answers with the model and its check report.",
                     params: [
                        EditParamSpec("model", .string, "The model's name or id.", required: true),
                        EditParamSpec("name", .string, "A new name."),
                        EditParamSpec("kind", .choice, "A different kind.", options: ["set", "prop", "figure"]),
                        EditParamSpec("scale", .number, "Multiply the model's present size by this.", min: 0.000001, max: 1_000_000),
                        EditParamSpec("on_floor", .boolean, "true moves the model up or down so its lowest point is on the floor."),
                        EditParamSpec("update_from_file", .boolean, "true reads the model again from the file it was brought in from."),
                        EditParamSpec("file", .string, "With update_from_file: another file to read it from, by its full path.")
                     ], symbol: "slider.horizontal.3"),
        EditToolSpec(id: "stage_look", category: category, title: "Look at a 3D model",
                     summary: "A picture of a model for a purpose, with its parts named on it and a legend in words: the units, the view direction and the named parts with their sizes. Ask for the one view that answers the question; sheet gives four views in one picture. Changes nothing.",
                     params: [
                        EditParamSpec("model", .string, "The model's name or id.", required: true),
                        EditParamSpec("purpose", .choice, "three_quarter: the whole model from a raised front corner. plan: from above. front and side: flat on. sheet: those four in one picture.",
                                      default: "three_quarter", options: StagePictures.Purpose.allCases.map(\.rawValue)),
                        EditParamSpec("look", .choice, "clay shows the shape alone, colour the model's own colours, outline its edges, depth near as white and far as black.",
                                      default: "clay", options: StageLook.allCases.map(\.rawValue)),
                        EditParamSpec("part", .string, "One part to come close on, by name. The rest of the model stays in the picture."),
                        EditParamSpec("width", .integer, "The picture's width in pixels.", default: 1024, min: 256, max: 2048),
                        EditParamSpec("labels", .boolean, "false leaves the names off the picture.", default: true)
                     ], symbol: "eye", readOnly: true),
        EditToolSpec(id: "stage_measure", category: category, title: "Measure a 3D model",
                     summary: "Sizes and distances in metres. With only a model: its size and where its lowest and highest points are. With from: that part. With from and to: how far apart the two parts are, the gap between them along each direction, and which is higher. Measured on the boxes that hold the parts. Changes nothing.",
                     params: [
                        EditParamSpec("model", .string, "The model's name or id.", required: true),
                        EditParamSpec("from", .string, "A part's name."),
                        EditParamSpec("to", .string, "A second part's name.")
                     ], symbol: "ruler", readOnly: true),
        EditToolSpec(id: "stage_check", category: category, title: "Check the 3D models",
                     summary: "The app's report on one model or on every model: whether it is a believable size for its kind, stands on the floor and is light enough to draw. Each problem is in words with the stage_adjust call that puts it right. Changes nothing.",
                     params: [
                        EditParamSpec("model", .string, "A model's name or id. Leave out to check every model.")
                     ], symbol: "checkmark.seal", readOnly: true)
    ]

    public static let ids = Set(specs.map(\.id))

    /// The most parts one answer lists.
    static let mostParts = 200

    static func metres(_ value: Float) -> EditValue {
        .number((Double(value) * 1000).rounded() / 1000)
    }

    static func point(_ value: SIMD3<Float>) -> EditValue {
        ["x": metres(value.x), "y": metres(value.y), "z": metres(value.z)]
    }

    static func size(_ value: SIMD3<Float>) -> EditValue {
        ["wide": metres(value.x), "deep": metres(value.z), "tall": metres(value.y)]
    }

    static func outline(_ item: StageItem) -> EditValue {
        var value: [String: EditValue] = [
            "id": .string(item.id), "name": .string(item.name), "kind": .string(item.kind.rawValue), "file": .string(item.file)
        ]
        if let size = item.size, size.count == 3 {
            value["size"] = StageTools.size(SIMD3(size[0], size[1], size[2]))
            value["size_in_words"] = .string(StageWords.size(SIMD3(size[0], size[1], size[2])))
        }
        if let triangles = item.triangles { value["triangles"] = .number(Double(triangles)) }
        if let parts = item.parts { value["parts"] = .number(Double(parts)) }
        if let source = item.source { value["from"] = .string(source) }
        if let scale = item.scale, scale != 1 { value["scale"] = .number(Double(scale)) }
        if let lift = item.lift, lift != 0 { value["raised"] = metres(lift) }
        return .object(value)
    }

    static func lines(_ check: StageCheck) -> EditValue {
        .array(check.lines.map { line in
            var value: [String: EditValue] = ["good": .bool(line.isGood), "about": .string(line.id), "text": .string(line.text)]
            switch line.fix {
            case .scale(let factor)?:
                value["fix"] = .string("stage_adjust with scale \(StageWords.number(factor, places: 6))")
            case .lift?:
                value["fix"] = "stage_adjust with on_floor true"
            case nil:
                break
            }
            return .object(value)
        })
    }

    /// The gap between two boxes along one direction: positive when apart, negative when they overlap.
    static func gap(_ a: StageBounds, _ b: StageBounds, _ axis: Int) -> Float {
        max(a.low[axis] - b.high[axis], b.low[axis] - a.high[axis])
    }
}

extension EditorToolHost {

    private func stageFolder(_ name: String) throws -> URL {
        guard let folder = sound?.projectFolder else {
            throw EditError.conflict("\(name): no project with a folder is open in the app. Open or save a project first; a model is kept in the project's folder.")
        }
        return folder
    }

    private func stageItem(_ name: String, _ args: EditArguments, in book: StageBook) throws -> StageItem {
        let wanted = try args.requireString("model")
        if let item = book.find(wanted) { return item }
        if book.items.isEmpty {
            throw EditError.notFound("\(name): the project has no 3D models yet. Bring one in with stage_import.")
        }
        let same = book.items.filter { $0.name.compare(wanted, options: .caseInsensitive) == .orderedSame }
        if same.count > 1 {
            throw EditError.conflict("\(name): \(same.count) models are called \"\(wanted)\". Use an id: \(same.map(\.id).joined(separator: ", ")).")
        }
        throw EditError.notFound("\(name): no model is called \"\(wanted)\". The models are: \(book.items.map(\.name).joined(separator: ", ")).")
    }

    private func stageGeometry(_ item: StageItem, folder: URL) async throws -> StageGeometry {
        let reader = StageTools.reader
        return try await Task.detached(priority: .userInitiated) {
            try StageLibrary.geometry(for: item, projectFolder: folder, reader: reader)
        }.value
    }

    private func stagePart(_ name: String, _ wanted: String, in geometry: StageGeometry) throws -> (index: Int, bounds: StageBounds) {
        guard let index = StagePictures.partIndex(named: wanted, in: geometry), let bounds = geometry.parts[index].bounds else {
            let names = geometry.parts.prefix(40).map(\.name).joined(separator: ", ")
            throw EditError.notFound("\(name): the model has no part called \"\(wanted)\". Its parts are: \(names)\(geometry.parts.count > 40 ? ", and more (stage_read lists them)" : "").")
        }
        return (index, bounds)
    }

    private func stageThumb(_ item: StageItem, _ geometry: StageGeometry, folder: URL) {
        let url = folder.appendingPathComponent(item.thumb)
        Task.detached(priority: .utility) {
            guard let image = StagePictures.thumb(of: geometry), let data = StagePictures.jpeg(image, quality: 0.8) else { return }
            try? data.write(to: url, options: .atomic)
            StageLibrary.announce(folder)
        }
    }

    func runStage(_ name: String, _ args: EditArguments, images: inout [Data]) async throws -> EditValue {
        let folder = try stageFolder(name)
        let book = StageLibrary.book(projectFolder: folder)
        switch name {

        case "stage_read":
            guard args.has("model") else {
                return [
                    "models": .array(book.items.map(StageTools.outline)),
                    "count": .number(Double(book.items.count)),
                    "units": "metres; Y is up, the floor is height 0, a model's front is +Z and its right is +X",
                    "opens": .array(StageFileReader.readable.map { .string($0) }),
                    "blender_on_this_mac": .bool(StageBlenderConverter.blenderApp() != nil),
                    "note": .string(book.items.isEmpty
                                    ? "The project has no 3D models yet. Bring one in with stage_import."
                                    : "\(book.items.count) model\(book.items.count == 1 ? "" : "s"). Read one with stage_read and its name; look at it with stage_look.")
                ]
            }
            let item = try stageItem(name, args, in: book)
            var value = StageTools.outline(item).objectValue ?? [:]
            let geometry = try await stageGeometry(item, folder: folder)
            if let bounds = geometry.bounds {
                value["size"] = StageTools.size(bounds.size)
                value["size_in_words"] = .string(StageWords.size(bounds.size))
                value["lowest"] = StageTools.metres(bounds.low.y)
                value["highest"] = StageTools.metres(bounds.high.y)
                value["centre"] = StageTools.point(bounds.centre)
            }
            value["triangles"] = .number(Double(geometry.triangles))
            value["draw_calls"] = .number(Double(geometry.drawCalls))
            value["materials"] = .array(geometry.materials.map { .string($0.name) })
            let check = StageCheck.report(on: geometry, kind: item.kind, name: item.name, bytes: item.bytes)
            value["check"] = .string(check.summary)
            if (args.string("detail") ?? "parts") != "outline" {
                value["parts"] = .array(geometry.parts.prefix(StageTools.mostParts).map { part in
                    var entry: [String: EditValue] = ["name": .string(part.name), "triangles": .number(Double(part.triangles))]
                    if let bounds = part.bounds {
                        entry["size"] = StageTools.size(bounds.size)
                        entry["centre"] = StageTools.point(bounds.centre)
                        entry["lowest"] = StageTools.metres(bounds.low.y)
                        entry["highest"] = StageTools.metres(bounds.high.y)
                    }
                    let made = part.pieces.compactMap { $0.material.flatMap { geometry.materials.indices.contains($0) ? geometry.materials[$0].name : nil } }
                    if !made.isEmpty { entry["materials"] = .array(Array(Set(made)).sorted().map { .string($0) }) }
                    return .object(entry)
                })
                if geometry.parts.count > StageTools.mostParts {
                    value["parts_not_listed"] = .number(Double(geometry.parts.count - StageTools.mostParts))
                }
            } else {
                value["parts"] = .number(Double(geometry.parts.count))
            }
            value["note"] = .string("\(item.name), a \(item.kind.title.lowercased()): \(geometry.bounds.map { StageWords.size($0.size) } ?? "no size") (width × depth × height), \(geometry.parts.count) part\(geometry.parts.count == 1 ? "" : "s"). \(check.summary)")
            return .object(value)

        case "stage_import":
            let raw = try args.requireString("path")
            let file = URL(fileURLWithPath: (raw as NSString).expandingTildeInPath)
            let ending = file.pathExtension.lowercased()
            guard StageFileReader.readable.contains(ending) else {
                throw EditError.unsupported("stage_import: Stage cannot open .\(ending.isEmpty ? "?" : ending) files. It opens: \(StageFileReader.readable.joined(separator: ", ")).")
            }
            guard let kind = StageKind(word: args.string("kind") ?? "prop") else {
                throw EditError.invalid("stage_import: kind is set, prop or figure.")
            }
            let wantedName = args.string("name")
            let reader = StageTools.reader
            let made = try await Task.detached(priority: .userInitiated) {
                try StageLibrary.bringIn(file, kind: kind, name: wantedName, projectFolder: folder, reader: reader)
            }.value
            stageThumb(made.item, made.geometry, folder: folder)
            let check = StageCheck.report(on: made.geometry, kind: kind, name: made.item.name, bytes: made.item.bytes)
            return [
                "ok": true,
                "model": StageTools.outline(made.item),
                "check": StageTools.lines(check),
                "note": .string("\(made.item.name) is in the project as a \(kind.title.lowercased()): \(made.geometry.bounds.map { StageWords.size($0.size) } ?? "") (width × depth × height), \(made.geometry.parts.count) part\(made.geometry.parts.count == 1 ? "" : "s"). \(check.summary)")
            ]

        case "stage_adjust":
            let item = try stageItem(name, args, in: book)
            var did: [String] = []
            var current = item
            if args.bool("update_from_file") == true {
                let other = args.string("file").map { URL(fileURLWithPath: ($0 as NSString).expandingTildeInPath) }
                let reader = StageTools.reader
                let id = item.id
                current = try await Task.detached(priority: .userInitiated) {
                    try StageLibrary.update(id, from: other, projectFolder: folder, reader: reader).item
                }.value
                did.append("read again from \(URL(fileURLWithPath: current.source ?? "its file").lastPathComponent)")
            } else if args.has("file") {
                throw EditError.invalid("stage_adjust: file is only read with update_from_file true.")
            }
            var newKind: StageKind?
            if let word = args.string("kind") {
                guard let kind = StageKind(word: word) else { throw EditError.invalid("stage_adjust: kind is set, prop or figure.") }
                newKind = kind
            }
            let factor = args.double("scale").map { Float($0) }
            if let factor, !(factor.isFinite && factor > 0) {
                throw EditError.invalid("stage_adjust: scale is a number above 0, such as 0.01.")
            }
            let newName = args.string("name")
            if newName != nil || newKind != nil || factor != nil {
                current = try StageLibrary.change(item.id, projectFolder: folder) { entry in
                    if let newName { entry.name = newName }
                    if let newKind { entry.kind = newKind }
                    if let factor {
                        entry.scale = (entry.scale ?? 1) * factor
                        entry.lift = entry.lift.map { $0 * factor }
                    }
                }
                if newName != nil { did.append("named \(current.name)") }
                if let newKind { did.append("made a \(newKind.title.lowercased())") }
                if let factor { did.append("size multiplied by \(StageWords.number(factor, places: 6))") }
            }
            var geometry = try await stageGeometry(current, folder: folder)
            if args.bool("on_floor") == true, let low = geometry.bounds?.low.y, abs(low) > 0.0005 {
                current = try StageLibrary.change(item.id, projectFolder: folder) { $0.lift = ($0.lift ?? 0) - low }
                geometry = try await stageGeometry(current, folder: folder)
                did.append(low > 0 ? "lowered \(StageWords.metres(low)) onto the floor" : "raised \(StageWords.metres(-low)) onto the floor")
            } else if args.bool("on_floor") == true {
                did.append("already on the floor")
            }
            guard !did.isEmpty else {
                throw EditError.invalid("stage_adjust: say what to change: name, kind, scale, on_floor or update_from_file.")
            }
            stageThumb(current, geometry, folder: folder)
            let check = StageCheck.report(on: geometry, kind: current.kind, name: current.name, bytes: current.bytes)
            return [
                "ok": true,
                "model": StageTools.outline(current),
                "check": StageTools.lines(check),
                "note": .string("\(current.name): \(did.joined(separator: "; ")). Now \(geometry.bounds.map { StageWords.size($0.size) } ?? "") (width × depth × height). \(check.summary) The model's file is not changed.")
            ]

        case "stage_look":
            let item = try stageItem(name, args, in: book)
            guard let purpose = StagePictures.Purpose(rawValue: args.string("purpose") ?? "three_quarter") else {
                throw EditError.invalid("stage_look: purpose is one of \(StagePictures.Purpose.allCases.map(\.rawValue).joined(separator: ", ")).")
            }
            guard let look = StageLook(rawValue: args.string("look") ?? "clay") else {
                throw EditError.invalid("stage_look: look is one of \(StageLook.allCases.map(\.rawValue).joined(separator: ", ")).")
            }
            let geometry = try await stageGeometry(item, folder: folder)
            let part = args.string("part")
            if let part { _ = try stagePart(name, part, in: geometry) }
            let width = args.int("width") ?? 1024
            let labels = args.bool("labels") ?? true
            let itemName = item.name, kind = item.kind
            let made = await Task.detached(priority: .userInitiated) {
                StagePictures.look(at: geometry, name: itemName, kind: kind, purpose: purpose, look: look, part: part,
                                   width: width, labels: labels)
            }.value
            guard let made, let jpeg = StagePictures.jpeg(made.image) else {
                throw EditError.unsupported("stage_look: this Mac could not draw the picture.")
            }
            images.append(jpeg)
            return [
                "model": .string(item.name), "purpose": .string(purpose.rawValue), "look": .string(look.rawValue),
                "width": .number(Double(made.image.width)), "height": .number(Double(made.image.height)),
                "legend": .string(made.legend),
                "note": .string("\(item.name), \(purpose.title.lowercased()) view, \(look.title.lowercased()) look")
            ]

        case "stage_measure":
            let item = try stageItem(name, args, in: book)
            let geometry = try await stageGeometry(item, folder: folder)
            guard let whole = geometry.bounds else { throw EditError.conflict("stage_measure: \(item.name) holds no surfaces.") }
            guard let fromName = args.string("from") else {
                if args.has("to") { throw EditError.invalid("stage_measure: give from as well as to.") }
                return [
                    "model": .string(item.name), "size": StageTools.size(whole.size), "centre": StageTools.point(whole.centre),
                    "lowest": StageTools.metres(whole.low.y), "highest": StageTools.metres(whole.high.y),
                    "note": .string("\(item.name) is \(StageWords.metres(whole.size.x)) wide, \(StageWords.metres(whole.size.z)) deep and \(StageWords.metres(whole.size.y)) tall. Its lowest point is at height \(StageWords.metres(whole.low.y)).")
                ]
            }
            let from = try stagePart(name, fromName, in: geometry)
            let fromPart = geometry.parts[from.index]
            guard let toName = args.string("to") else {
                return [
                    "model": .string(item.name), "part": .string(fromPart.name), "size": StageTools.size(from.bounds.size),
                    "centre": StageTools.point(from.bounds.centre), "lowest": StageTools.metres(from.bounds.low.y),
                    "highest": StageTools.metres(from.bounds.high.y),
                    "above_model_lowest": StageTools.metres(from.bounds.low.y - whole.low.y),
                    "note": .string("\(fromPart.name) is \(StageWords.metres(from.bounds.size.x)) wide, \(StageWords.metres(from.bounds.size.z)) deep and \(StageWords.metres(from.bounds.size.y)) tall. It runs from height \(StageWords.metres(from.bounds.low.y)) to \(StageWords.metres(from.bounds.high.y)).")
                ]
            }
            let to = try stagePart(name, toName, in: geometry)
            let toPart = geometry.parts[to.index]
            let gaps = SIMD3<Float>(StageTools.gap(from.bounds, to.bounds, 0), StageTools.gap(from.bounds, to.bounds, 1),
                                    StageTools.gap(from.bounds, to.bounds, 2))
            let apart = simd_length(simd_max(gaps, SIMD3(repeating: 0)))
            let overlaps = gaps.x < 0 && gaps.y < 0 && gaps.z < 0
            let centres = simd_distance(from.bounds.centre, to.bounds.centre)
            let rise = from.bounds.centre.y - to.bounds.centre.y
            let level = abs(rise) < 0.005 ? "level with" : rise > 0 ? "above" : "below"
            var sentence = "\(fromPart.name) and \(toPart.name): their middles are \(StageWords.metres(centres)) apart. "
            if overlaps {
                sentence += "Their boxes overlap, by \(StageWords.metres(-max(gaps.x, gaps.y, gaps.z))) at the least."
            } else if apart < 0.001 {
                sentence += "Their boxes touch."
            } else {
                sentence += "The nearest their boxes come is \(StageWords.metres(apart))."
            }
            sentence += " \(fromPart.name)'s middle is \(level) \(toPart.name)'s."
            return [
                "model": .string(item.name), "from": .string(fromPart.name), "to": .string(toPart.name),
                "between_middles": StageTools.metres(centres),
                "clearance": StageTools.metres(apart),
                "gap": ["x": StageTools.metres(gaps.x), "y": StageTools.metres(gaps.y), "z": StageTools.metres(gaps.z)],
                "boxes_overlap": .bool(overlaps),
                "from_is": .string(level),
                "measured_on": "the boxes that hold each part; a negative gap means the boxes overlap along that direction",
                "note": .string(sentence)
            ]

        case "stage_check":
            let wanted: [StageItem] = args.has("model") ? [try stageItem(name, args, in: book)] : book.items
            guard !wanted.isEmpty else {
                return ["models": .array([]), "note": "The project has no 3D models yet. Bring one in with stage_import."]
            }
            var reports: [EditValue] = []
            var toLookAt = 0
            for item in wanted {
                do {
                    let geometry = try await stageGeometry(item, folder: folder)
                    let check = StageCheck.report(on: geometry, kind: item.kind, name: item.name, bytes: item.bytes)
                    toLookAt += check.toLookAt
                    reports.append(["name": .string(item.name), "kind": .string(item.kind.rawValue),
                                    "summary": .string(check.summary), "lines": StageTools.lines(check)])
                } catch {
                    toLookAt += 1
                    reports.append(["name": .string(item.name), "kind": .string(item.kind.rawValue),
                                    "summary": "1 thing to look at.",
                                    "lines": .array([["good": false, "about": "file", "text": .string(error.localizedDescription)]])])
                }
            }
            let noun = wanted.count == 1 ? wanted[0].name : "\(wanted.count) models"
            return [
                "models": .array(reports),
                "note": .string(toLookAt == 0 ? "\(noun): all good." : "\(noun): \(toLookAt) thing\(toLookAt == 1 ? "" : "s") to look at.")
            ]

        default:
            throw EditError.unsupported("\(name) is not a Stage tool.")
        }
    }
}
