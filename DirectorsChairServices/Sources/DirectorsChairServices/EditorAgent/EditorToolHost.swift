// DirectorsChairServices/EditorAgent/EditorToolHost.swift
//
// DC-0137 Editor: every tool an agent can call, in one place. Document
// edits go to the session (Core); the tools that need the machine — looking
// at a frame, importing a file, exporting, measuring loudness, moving the
// playhead — are implemented here. The MCP server is a thin transport over
// `specs()` and `call()`, and each call is reported to `onActivity` so the
// Live tab can show what the agent is doing as it does it.

import AVFoundation
import CoreText
import DirectorsChairCore
import Foundation

/// One tool call, as the Live tab shows it.
public struct EditorToolActivity: Identifiable, Sendable {
    public let id: Int
    public let date: Date
    /// Who called: "claude", "user", or an MCP client's name.
    public let actor: String
    public let tool: String
    public let title: String
    public let arguments: EditValue
    public let ok: Bool
    /// The result (or the refusal) in a sentence.
    public let summary: String
    public let seconds: Double
    /// A picture the tool returned, if any (JPEG).
    public let image: Data?
    public let revision: Int
}

public struct EditorToolOutcome: Sendable {
    public let text: String
    public let images: [Data]
    public let isError: Bool
}

@MainActor
public final class EditorToolHost {
    public let session: EditSession
    public let engine: EditEngine?
    public var resources: EditRenderResources
    public var onActivity: ((EditorToolActivity) -> Void)?
    /// Runs before a plug-in install or other step the user must approve.
    public var confirm: ((String) async -> Bool)?
    /// The open project, for reading its media again (sources_rescan).
    public var currentProject: (@MainActor () -> Project?)?
    /// The app's open project, for the sound tools that change it (DC-0148).
    public weak var sound: SoundProjectBridge?
    private var counter = 0

    public init(session: EditSession, engine: EditEngine? = nil) {
        self.session = session
        self.engine = engine
        self.resources = engine?.resources ?? EditRenderResources()
        self.resources.projectFolder = session.projectFolder
    }

    // MARK: Catalogue

    /// Tools that need the machine or the project, after the pure edits.
    public static let hostSpecs: [EditToolSpec] = machineSpecs + SoundTools.specs + ProjectTools.specs + StageTools.specs + ManualTools.specs

    static let machineSpecs: [EditToolSpec] = [
        EditToolSpec(id: "timeline_apply_edits", category: "Session", title: "Apply several edits",
                     summary: "Apply a list of edits as one step: all succeed or none are kept, the preview updates once, and one undo reverses the lot. Prefer this for any change that takes more than one tool. Each edit is {\"tool\": name, \"args\": {...}} using the other editing tools' names and arguments. Ids created by an earlier edit in the same list are only known after the call returns, so build in stages when a later edit needs a new id.",
                     params: [
                        EditParamSpec("edits", .list, "The edits, in order: [{\"tool\": \"clip_insert\", \"args\": {...}}, ...].", required: true),
                        EditParamSpec("label", .string, "What this step does, in a few words, for the undo list and the activity view.")
                     ], symbol: "square.stack.3d.down.forward"),
        EditToolSpec(id: "undo", category: "Session", title: "Undo",
                     summary: "Undo the last change to the timeline (one tool call or one batch).", symbol: "arrow.uturn.backward"),
        EditToolSpec(id: "redo", category: "Session", title: "Redo",
                     summary: "Redo the change that was just undone.", symbol: "arrow.uturn.forward"),
        EditToolSpec(id: "history", category: "Session", title: "Change history",
                     summary: "List recent changes to the timeline: what was done, by whom, at which revision.",
                     params: [EditParamSpec("limit", .integer, "How many, newest first.", default: 20, min: 1, max: 200)],
                     symbol: "clock.arrow.circlepath", readOnly: true),
        EditToolSpec(id: "render_frame", category: "Look", title: "Look at a frame",
                     summary: "Render the finished timeline picture at a time and return it as an image, exactly as it will export. Use it to check framing, grades, titles and transitions after you change them.",
                     params: [
                        EditParamSpec("time", .seconds, "Timeline time.", required: true, min: 0),
                        EditParamSpec("width", .integer, "Image width.", default: 960, min: 160, max: 1920, unit: "pixels")
                     ], symbol: "photo", readOnly: true),
        EditToolSpec(id: "render_contact_sheet", category: "Look", title: "Look at a contact sheet",
                     summary: "Render several timeline moments into one labelled image to review a sequence at a glance. Give explicit times, or a range and a count for evenly spaced frames.",
                     params: [
                        EditParamSpec("times", .list, "Timeline times in seconds."),
                        EditParamSpec("from", .seconds, "Start of the range. Default 0.", min: 0),
                        EditParamSpec("to", .seconds, "End of the range. Default: the end of the timeline.", min: 0),
                        EditParamSpec("count", .integer, "How many frames across the range.", default: 8, min: 1, max: 24),
                        EditParamSpec("columns", .integer, "Frames per row.", default: 4, min: 1, max: 8)
                     ], symbol: "square.grid.3x2", readOnly: true),
        EditToolSpec(id: "source_view", category: "Look", title: "Look at a source",
                     summary: "Look at source material before using it: one frame of a video or still at a time, or several evenly spaced frames as a contact sheet. For sound it returns loudness over time.",
                     params: [
                        EditParamSpec("sourceId", .string, "The source's id.", required: true),
                        EditParamSpec("time", .seconds, "Time in the source for a single frame.", min: 0),
                        EditParamSpec("count", .integer, "Instead of one frame, this many evenly spaced frames.", min: 2, max: 24)
                     ], symbol: "eye", readOnly: true),
        EditToolSpec(id: "source_import", category: "Sources", title: "Import a file",
                     summary: "Add a video, sound or picture file on this Mac to the edit's sources. Files outside the project are copied into it so the project stays self-contained.",
                     params: [
                        EditParamSpec("path", .string, "Absolute path of the file.", required: true),
                        EditParamSpec("role", .choice, "What it is for.", options: ["footage", "generated", "still", "music", "sfx", "voice", "reference"]),
                        EditParamSpec("name", .string, "A name for the source. Default: the file's name."),
                        EditParamSpec("copy", .boolean, "Copy into the project.", default: true)
                     ], symbol: "square.and.arrow.down"),
        EditToolSpec(id: "sources_rescan", category: "Sources", title: "Read the project's media again",
                     summary: "Look through the open project again and add anything new to the sources: takes, generated shots, stills, voice, music, the script, and the Story Design pictures of characters, places and props (role \"reference\"). Existing sources keep their ids.",
                     symbol: "arrow.clockwise"),
        EditToolSpec(id: "picture_generate", category: "Sources", title: "Generate a picture",
                     summary: "Make a new still picture from a description, optionally using project pictures as references so the same people, places and things appear in it. References are source ids from sources_list: character and prop pictures have role \"reference\", place pictures and shot stills have role \"still\". The picture is saved in the project, added to the sources (role \"generated\") and returned for you to look at. It uses the image service chosen in Settings unless you name one: comfyui (the user's own ComfyUI on this Mac), device (the built-in picture model on this Mac) or online. Local services take up to 3 or 4 references; the result says how many were used. A picture can take a minute or more.",
                     params: [
                        EditParamSpec("prompt", .string, "What the picture shows: subject, action, place, light, framing.", required: true),
                        EditParamSpec("references", .list, "Source ids of pictures to use as references, most important first.", default: .array([])),
                        EditParamSpec("aspect", .choice, "Shape of the picture.", default: "16:9", options: ["16:9", "9:16", "1:1", "4:3", "3:4"]),
                        EditParamSpec("service", .choice, "Which image service makes it.", default: "default",
                                      options: ["default", "comfyui", "device", "online"]),
                        EditParamSpec("name", .string, "A name for the new source.")
                     ], symbol: "photo.badge.plus"),
        EditToolSpec(id: "clip_stabilize", category: "Time", title: "Stabilise",
                     summary: "Steady a shaky shot. Reads the clip's frames once to measure the camera's path, then removes the shake and keeps the intended move, zooming in slightly to hide the edges. Takes a few seconds per ten seconds of footage. Look at the result with render_contact_sheet; tune with clip_stabilize_adjust.",
                     params: [
                        .clip(),
                        EditParamSpec("strength", .number, "0 = untouched, 1 = fully steadied.", default: 1, min: 0, max: 1),
                        EditParamSpec("smoothing", .seconds, "How long a stretch of movement is averaged. 1 keeps pans and removes shake; 3 or more makes a near-locked shot.", default: 1, min: 0.1, max: 5),
                        EditParamSpec("zoom", .number, "Zoom that hides the moving edges, e.g. 1.08. 0 = automatic.", default: 0, min: 0, max: 2)
                     ], symbol: "scope"),
        EditToolSpec(id: "audio_measure_loudness", category: "Sound", title: "Measure loudness",
                     summary: "Measure the finished mix the way delivery specs do: integrated loudness in LUFS (ITU-R BS.1770) and peak level. Web video usually targets about −14 LUFS, broadcast −23 (EBU) or −24 (ATSC); peaks should stay below −1 dBFS.",
                     symbol: "waveform.badge.magnifyingglass", readOnly: true),
        EditToolSpec(id: "export_movie", category: "Deliver", title: "Export the movie",
                     summary: "Render the whole timeline to a movie file. Presets: h264 (MP4 for web and sharing), hevc (smaller MP4), prores422 (MOV for finishing), prores4444 (MOV with transparency), audio (M4A). An HDR edit (dynamicRange hlg or pq) exports as 10-bit HDR with hevc or prores; h264 gives an SDR version.",
                     params: [
                        EditParamSpec("preset", .choice, "Format.", default: "h264", options: EditExportPreset.all.map(\.id)),
                        EditParamSpec("path", .string, "Where to write it. Default: the project's exports folder.")
                     ], symbol: "square.and.arrow.up"),
        EditToolSpec(id: "playhead_set", category: "Session", title: "Move the playhead",
                     summary: "Move the preview's playhead so the person watching sees a moment you want to show them; optionally start playing from there.",
                     params: [
                        EditParamSpec("time", .seconds, "Timeline time.", required: true, min: 0),
                        EditParamSpec("play", .boolean, "Start playing.", default: false)
                     ], symbol: "play.circle"),
        EditToolSpec(id: "editing_guide", category: "Session", title: "Editing guide",
                     summary: "Read the editor's working method and craft guide: how to build an edit here step by step, how to check your work, and the editorial rules a professional follows. Read it once before a substantial edit.",
                     symbol: "book", readOnly: true)
    ]

    /// Every tool exposed to agents.
    public func specs() -> [EditToolSpec] { EditCatalog.operations + EditorToolHost.hostSpecs }

    // MARK: Calls

    public func call(_ name: String, arguments: EditValue?, actor: String) async -> EditorToolOutcome {
        let started = Date()
        var images: [Data] = []
        var result: EditValue = .null
        var failure: String?
        do {
            result = try await run(name, EditArguments(arguments, tool: name), raw: arguments, actor: actor, images: &images)
        } catch let error as EditError {
            failure = error.message
        } catch {
            failure = error.localizedDescription
        }
        let spec = specs().first { $0.id == name }
        counter += 1
        let summary = failure ?? EditorToolHost.summarise(name, result)
        onActivity?(EditorToolActivity(id: counter, date: started, actor: actor, tool: name, title: spec?.title ?? name,
                                       arguments: arguments ?? .object([:]), ok: failure == nil, summary: summary,
                                       seconds: Date().timeIntervalSince(started), image: images.first,
                                       revision: session.document.revision))
        if let failure {
            return EditorToolOutcome(text: failure, images: [], isError: true)
        }
        return EditorToolOutcome(text: result.jsonString(), images: images, isError: false)
    }

    private func resolver() -> (EditSource) -> URL? {
        let urls = Dictionary(uniqueKeysWithValues: session.document.sources.compactMap { source in
            session.url(for: source).map { (source.id, $0) }
        })
        return { urls[$0.id] }
    }

    private func run(_ name: String, _ args: EditArguments, raw: EditValue?, actor: String, images: inout [Data]) async throws -> EditValue {
        if SoundTools.ids.contains(name) { return try await runSound(name, args) }
        if ManualTools.ids.contains(name) { return try ManualTools.run(name, args) }
        if ProjectTools.ids.contains(name) { return try await runProject(name, args) }
        if StageTools.ids.contains(name) { return try await runStage(name, args, images: &images) }
        switch name {
        case "timeline_apply_edits":
            guard let list = args.value("edits")?.arrayValue, !list.isEmpty else {
                throw EditError.invalid("timeline_apply_edits: \"edits\" must be a list of {\"tool\": name, \"args\": {...}}.")
            }
            var edits: [(tool: String, arguments: EditValue?)] = []
            for (index, entry) in list.enumerated() {
                guard let tool = entry["tool"]?.stringValue else {
                    throw EditError.invalid("timeline_apply_edits: edit \(index + 1) has no \"tool\".")
                }
                guard EditOperations.handled.contains(tool) else {
                    throw EditError.invalid("timeline_apply_edits: edit \(index + 1) uses \"\(tool)\", which is not a timeline edit. Only editing tools can be batched; call \(tool) on its own.")
                }
                edits.append((tool, entry["args"] ?? entry["arguments"]))
            }
            return try session.batch(edits, label: args.string("label") ?? "", actor: actor)

        case "undo":
            guard let label = session.undo(actor: actor) else { throw EditError.conflict("There is nothing to undo.") }
            return ["ok": true, "undid": .string(label), "revision": .number(Double(session.document.revision))]
        case "redo":
            guard let label = session.redo(actor: actor) else { throw EditError.conflict("There is nothing to redo.") }
            return ["ok": true, "redid": .string(label), "revision": .number(Double(session.document.revision))]
        case "history":
            let limit = args.int("limit") ?? 20
            return ["changes": .array(session.changes.suffix(limit).reversed().map {
                ["revision": .number(Double($0.revision)), "label": .string($0.label), "by": .string($0.actor),
                 "tools": .array($0.tools.map { .string($0) })]
            })]

        case "render_frame":
            let time = try args.requireDouble("time")
            guard session.document.duration > 0 else { throw EditError.conflict("The timeline is empty; add a clip before rendering a frame.") }
            let image = try await EditRenderer.frame(session.document, at: time, maxWidth: args.int("width") ?? 960,
                                                     resources: resources, resolve: resolver())
            images.append(EditRenderer.jpeg(image))
            return ["time": .number(time), "width": .number(Double(image.width)), "height": .number(Double(image.height)),
                    "timecode": .string(EditFormat.timecode(EditClock.ticks(seconds: time), rate: session.document.settings.frameRate))]

        case "render_contact_sheet":
            let document = session.document
            guard document.duration > 0 else { throw EditError.conflict("The timeline is empty; add a clip first.") }
            var times = args.value("times")?.arrayValue?.compactMap(\.doubleValue) ?? []
            if times.isEmpty {
                let from = args.double("from") ?? 0, to = args.double("to") ?? EditClock.seconds(document.duration)
                let count = max(1, args.int("count") ?? 8)
                // Sample the middle of each slice, so cuts on the boundaries are not ambiguous.
                let slice: Double = (to - from) / Double(count)
                times = (0..<count).map { (index: Int) -> Double in from + slice * (Double(index) + 0.5) }
            }
            guard times.count <= 24 else { throw EditError.invalid("render_contact_sheet: at most 24 frames per sheet.") }
            let image = try await EditRenderer.contactSheet(document, times: times, columns: args.int("columns") ?? 4,
                                                            resources: resources, resolve: resolver())
            images.append(EditRenderer.jpeg(image, quality: 0.75))
            return ["frames": .number(Double(times.count)), "times": .array(times.map { .number(($0 * 1000).rounded() / 1000) })]

        case "source_view":
            return try await sourceView(args, images: &images)

        case "source_import":
            return try await importSource(args, actor: actor)

        case "picture_generate":
            return try await generatePicture(args, actor: actor, images: &images)

        case "sources_rescan":
            guard let project = currentProject?(), let folder = session.projectFolder else {
                throw EditError.conflict("sources_rescan: no project is open in the app.")
            }
            let before = session.document.sources.count
            session.upsertSources(await EditSourceScanner.scan(project: project, projectFolder: folder), actor: actor)
            var roles: [String: Int] = [:]
            for source in session.document.sources { roles[source.role, default: 0] += 1 }
            return ["ok": true, "total": .number(Double(session.document.sources.count)),
                    "added": .number(Double(session.document.sources.count - before)),
                    "byRole": .object(roles.mapValues { .number(Double($0)) })]

        case "clip_stabilize":
            let clipId = try args.requireString("clipId")
            guard let clip = session.document.clip(clipId) else {
                throw EditError.notFound("No clip has the id \"\(clipId)\". Call timeline_get_state for the current ids.")
            }
            guard clip.kind == .media, let source = session.document.source(clip.sourceId), source.kind == .video,
                  let url = session.url(for: source), FileManager.default.fileExists(atPath: url.path) else {
                throw EditError.invalid("clip_stabilize: \(clip.name) is not a video clip with a file on this Mac.")
            }
            // The stretch of the file the clip shows, with half a second either side for the smoothing.
            var from = clip.sourceIn, to = clip.sourceOut
            if clip.isReversed { from = source.duration - clip.sourceOut; to = source.duration - clip.sourceIn }
            let start = max(0, EditClock.seconds(from) - 0.5), end = EditClock.seconds(to) + 0.5
            let analysis = try await EditStabilizer.analyze(url, start: start, end: end)
            let id = EditID.make("steady")
            try analysis.save(id: id, projectFolder: session.projectFolder)
            var edit: [String: EditValue] = ["clipId": .string(clipId), "analysisId": .string(id)]
            for key in ["strength", "smoothing", "zoom"] { if let value = args.double(key) { edit[key] = .number(value) } }
            _ = try session.perform("clip_stabilize_adjust", .object(edit), actor: actor)
            var zoom = 1.0
            if let steady = session.document.clip(clipId)?.stabilization, let now = session.document.clip(clipId) {
                zoom = EditSteadyPath(analysis: analysis, settings: steady, clip: now, sourceDuration: source.duration).zoom
            }
            return ["ok": true, "clipId": .string(clipId), "framesAnalysed": .number(Double(analysis.times.count)),
                    "zoom": .number((zoom * 1000).rounded() / 1000),
                    "note": "Steadied. The picture is zoomed by the amount shown to hide the edges; lower smoothing or strength for less crop."]

        case "audio_measure_loudness":
            let loudness = try await EditRenderer.loudness(session.document, resources: resources, resolve: resolver())
            if loudness.silent { return ["silent": true, "note": "The mix is silent or there is no sound on the timeline."] }
            func round1(_ value: Double) -> EditValue { .number((value * 10).rounded() / 10) }
            return ["integratedLUFS": round1(loudness.integrated), "peakDBFS": round1(loudness.peak),
                    "seconds": round1(loudness.seconds),
                    "toReachMinus14": round1(-14 - loudness.integrated), "toReachMinus23": round1(-23 - loudness.integrated),
                    "clipping": .bool(loudness.peak > -0.1)]

        case "export_movie":
            guard let preset = EditExportPreset.named(args.string("preset") ?? "h264") else {
                throw EditError.invalid("export_movie: preset must be one of: \(EditExportPreset.all.map(\.id).joined(separator: ", ")).")
            }
            let url: URL
            if let path = args.string("path") {
                url = URL(fileURLWithPath: (path as NSString).expandingTildeInPath)
            } else {
                let folder = session.projectFolder?.appendingPathComponent("exports", isDirectory: true)
                    ?? FileManager.default.urls(for: .moviesDirectory, in: .userDomainMask)[0].appendingPathComponent("DirectorsChair", isDirectory: true)
                let stamp = ISO8601DateFormatter.string(from: Date(), timeZone: .current, formatOptions: [.withYear, .withMonth, .withDay, .withTime])
                let safe = session.document.name.replacingOccurrences(of: "/", with: "-")
                url = folder.appendingPathComponent("\(safe)-\(stamp).\(preset.fileExtension)")
            }
            let warnings = try await EditRenderer.export(session.document, to: url, preset: preset, resources: resources, resolve: resolver())
            let size = (try? FileManager.default.attributesOfItem(atPath: url.path)[.size] as? NSNumber)?.int64Value ?? 0
            var out: [String: EditValue] = ["ok": true, "path": .string(url.path), "preset": .string(preset.id),
                                            "seconds": EditFormat.value(session.document.duration),
                                            "megabytes": .number((Double(size) / 1_048_576 * 10).rounded() / 10)]
            if !warnings.isEmpty { out["warnings"] = .array(warnings.map { .string($0) }) }
            return .object(out)

        case "playhead_set":
            let time = try args.requireDouble("time")
            guard let engine else { return ["ok": true, "note": "No preview is open."] }
            await engine.waitUntilCurrent()
            engine.seek(to: time)
            if args.bool("play") ?? false { engine.play() }
            return ["ok": true, "time": .number(time)]

        case "editing_guide":
            return ["guide": .string(EditorGuide.full)]

        default:
            guard EditOperations.handled.contains(name) else {
                throw EditError.notFound("There is no tool called \"\(name)\".")
            }
            return try session.perform(name, raw, actor: actor)
        }
    }

    // MARK: Sources

    private func sourceView(_ args: EditArguments, images: inout [Data]) async throws -> EditValue {
        let source = try session.document.requireSource(try args.requireString("sourceId"))
        if source.kind == .text { return ["kind": "text", "text": .string(source.text)] }
        guard let url = session.url(for: source), FileManager.default.fileExists(atPath: url.path) else {
            throw EditError.conflict("The file for \(source.name) is missing (\(source.path)).")
        }
        switch source.kind {
        case .audio:
            let peaks = await EditMediaProbe.waveform(for: url, buckets: 40)
            return ["kind": "audio", "seconds": EditFormat.value(source.duration),
                    "note": "Peak level in 40 equal slices from start to end (0 = silence, 1 = full scale).",
                    "peaks": .array(peaks.map { .number((Double($0) * 100).rounded() / 100) })]
        case .image:
            guard let image = await EditMediaProbe.thumbnail(for: url, maxSize: 960) else {
                throw EditError.conflict("Could not read the picture \(source.name).")
            }
            images.append(EditRenderer.jpeg(image))
            return ["kind": "image", "size": .string("\(source.width)x\(source.height)")]
        case .video:
            let length = EditClock.seconds(source.duration)
            let count = args.int("count") ?? 1
            var times: [Double] = []
            if count > 1 {
                let slice: Double = length / Double(count)
                times = (0..<count).map { (index: Int) -> Double in slice * (Double(index) + 0.5) }
            } else {
                let asked: Double = args.double("time") ?? length / 2
                times = [min(max(0, asked), max(0, length - 0.05))]
            }
            let generator = AVAssetImageGenerator(asset: AVURLAsset(url: url))
            generator.appliesPreferredTrackTransform = true
            generator.maximumSize = count > 1 ? CGSize(width: 480, height: 480) : CGSize(width: 960, height: 960)
            generator.requestedTimeToleranceBefore = CMTime(value: 1, timescale: 30)
            generator.requestedTimeToleranceAfter = CMTime(value: 1, timescale: 30)
            var frames: [(Double, CGImage)] = []
            for time in times {
                if let image = try? await generator.image(at: CMTime(seconds: time, preferredTimescale: 600)).image { frames.append((time, image)) }
            }
            guard !frames.isEmpty else { throw EditError.conflict("Could not read frames from \(source.name).") }
            if frames.count == 1 {
                images.append(EditRenderer.jpeg(frames[0].1))
            } else {
                images.append(EditRenderer.jpeg(EditorToolHost.tile(frames), quality: 0.75))
            }
            return ["kind": "video", "seconds": .number((length * 1000).rounded() / 1000),
                    "times": .array(frames.map { .number(($0.0 * 100).rounded() / 100) })]
        case .text:
            return .null
        }
    }

    /// Tiles frames into one image, left to right then down, labelled with source time.
    static func tile(_ frames: [(Double, CGImage)], columns: Int = 4) -> CGImage {
        let width = frames[0].1.width, height = frames[0].1.height
        let columnCount = min(columns, frames.count), rows = Int(ceil(Double(frames.count) / Double(columnCount)))
        let label = 20, gap = 4
        let context = CGContext(data: nil, width: columnCount * (width + gap) + gap, height: rows * (height + label + gap) + gap,
                                bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpace(name: CGColorSpace.sRGB)!,
                                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        context.setFillColor(CGColor(srgbRed: 0.1, green: 0.1, blue: 0.1, alpha: 1))
        context.fill(CGRect(x: 0, y: 0, width: context.width, height: context.height))
        let font = CTFontCreateWithName("Menlo" as CFString, 12, nil)
        for (index, frame) in frames.enumerated() {
            let x = gap + (index % columnCount) * (width + gap)
            let y = context.height - (gap + (index / columnCount + 1) * (height + label + gap)) + gap
            context.draw(frame.1, in: CGRect(x: x, y: y + label, width: width, height: height))
            let text = NSAttributedString(string: String(format: "%.2f s", frame.0), attributes: [
                NSAttributedString.Key(kCTFontAttributeName as String): font,
                NSAttributedString.Key(kCTForegroundColorAttributeName as String): CGColor(srgbRed: 0.85, green: 0.85, blue: 0.85, alpha: 1)])
            context.textPosition = CGPoint(x: x + 2, y: y + 5)
            CTLineDraw(CTLineCreateWithAttributedString(text), context)
        }
        return context.makeImage()!
    }

    /// Adds files to the edit's sources, copying outside files into the project.
    @discardableResult
    public func importFiles(_ urls: [URL], role: String = "", copy: Bool = true, actor: String = "user") async -> [EditSource] {
        var added: [EditSource] = []
        for url in urls {
            var location = url
            if copy, let project = session.projectFolder, !url.standardizedFileURL.path.hasPrefix(project.standardizedFileURL.path + "/") {
                let folder = project.appendingPathComponent("assets/editor/imports", isDirectory: true)
                try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
                var destination = folder.appendingPathComponent(url.lastPathComponent)
                var suffix = 2
                while FileManager.default.fileExists(atPath: destination.path),
                      (try? FileManager.default.attributesOfItem(atPath: destination.path)[.size] as? NSNumber)
                        != (try? FileManager.default.attributesOfItem(atPath: url.path)[.size] as? NSNumber) {
                    destination = folder.appendingPathComponent("\(url.deletingPathExtension().lastPathComponent)-\(suffix).\(url.pathExtension)")
                    suffix += 1
                }
                if !FileManager.default.fileExists(atPath: destination.path) {
                    guard (try? FileManager.default.copyItem(at: url, to: destination)) != nil else { continue }
                }
                location = destination
            }
            if let source = await EditMediaProbe.source(for: location, projectFolder: session.projectFolder, role: role, origin: "import") {
                added.append(source)
            }
        }
        session.upsertSources(added, actor: actor)
        // upsert may have kept an existing id for a known path.
        return added.compactMap { source in session.document.sources.first { $0.path == source.path } }
    }

    private func importSource(_ args: EditArguments, actor: String) async throws -> EditValue {
        let path = (try args.requireString("path") as NSString).expandingTildeInPath
        let url = URL(fileURLWithPath: path)
        guard FileManager.default.fileExists(atPath: url.path) else {
            throw EditError.notFound("source_import: there is no file at \(path).")
        }
        guard EditMediaProbe.kind(of: url) != nil else {
            throw EditError.invalid("source_import: \(url.lastPathComponent) is not a video, sound or picture file the editor can use.")
        }
        let imported = await importFiles([url], role: args.string("role") ?? "", copy: args.bool("copy") ?? true, actor: actor)
        guard var source = imported.first else { throw EditError.conflict("source_import: could not read \(url.lastPathComponent).") }
        if let name = args.string("name") {
            source.name = name
            session.upsertSources([source], actor: actor)
        }
        return ["ok": true, "source": EditOperations.sourceSummary(source, detailed: true)]
    }

    // MARK: Generating a picture (DC-0141)

    /// The reference label the image services understand ("character:Name",
    /// "location:Name", "prop:Name", "shot:Name") for a project picture.
    static func referenceLabel(for source: EditSource) -> String {
        switch source.origin {
        case "character": return "character:\(source.context["character"] ?? source.name)"
        case "prop": return "prop:\(source.context["prop"] ?? source.name)"
        case "location": return "location:\(source.context["location"] ?? source.name)"
        case "shot", "keyframe", "scene": return "shot:\(source.name)"
        default: return ""
        }
    }

    private func generatePicture(_ args: EditArguments, actor: String, images: inout [Data]) async throws -> EditValue {
        let prompt = try args.requireString("prompt")
        let provider: AIProvider
        switch args.string("service") ?? "default" {
        case "comfyui": provider = .comfyUI
        case "device": provider = .onDevice
        case "online":
            let chosen = AIProviderSelection.shared.provider(for: .image)
            provider = chosen.runsLocally ? .defaultImageProvider : chosen
        default: provider = AIProviderSelection.shared.provider(for: .image)
        }
        var references: [ReferenceImage] = []
        var named: [EditValue] = []
        for id in args.strings("references") {
            let source = try session.document.requireSource(id)
            guard source.kind == .image, let url = session.url(for: source), let data = try? Data(contentsOf: url) else {
                throw EditError.invalid("picture_generate: \(source.name) (\(id)) is not a picture that can be read.")
            }
            let label = Self.referenceLabel(for: source)
            references.append(ReferenceImage(base64: data.base64EncodedString(), label: label))
            named.append(["id": .string(id), "name": .string(source.name), "as": .string(label)])
        }
        let request = ImageGenerationRequest(prompt: prompt, provider: provider, aspectRatio: args.string("aspect") ?? "16:9",
                                             referenceImages: references.isEmpty ? nil : references,
                                             brief: VisualBrief(purpose: .shot, subject: prompt))
        // How many of the references the service will actually take.
        var used = references.count
        var workflow = ""
        if provider == .comfyUI {
            let settings = ComfySettings()
            if let plan = try? ComfyImageEngine.plan(for: request, settings: settings, entries: ComfyLibrary.workflows(in: settings)) {
                used = plan.pictures.count
                workflow = plan.entry.fileName
            }
        } else if provider == .onDevice {
            used = AIServiceClient.onDeviceReferences(for: request).pictures.count
        }
        let started = Date()
        let response: ImageGenerationResponse
        do {
            response = try await AIServiceClient.shared.generateImage(request)
        } catch {
            throw EditError.conflict("picture_generate: \(error.localizedDescription)")
        }
        guard let picture = response.images.first, let project = session.projectFolder else {
            throw EditError.conflict("picture_generate: the image service returned no picture.")
        }
        let folder = project.appendingPathComponent("assets/editor/generated", isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let stamp = Int(Date().timeIntervalSince1970)
        let file = folder.appendingPathComponent("picture-\(stamp).png")
        try picture.write(to: file)
        let imported = await importFiles([file], role: "generated", copy: false, actor: actor)
        guard var source = imported.first else { throw EditError.conflict("picture_generate: the new picture could not be added to the sources.") }
        source.name = args.string("name") ?? "Generated picture \(stamp)"
        source.origin = "generated"
        source.context["prompt"] = String(prompt.prefix(300))
        session.upsertSources([source], actor: actor)
        if let image = await EditMediaProbe.thumbnail(for: file, maxSize: 1024) { images.append(EditRenderer.jpeg(image)) }
        var result: [String: EditValue] = [
            "ok": true, "source": EditOperations.sourceSummary(source, detailed: true),
            "service": .string(response.provider.rawValue), "model": .string(response.model),
            "seconds": .number(Date().timeIntervalSince(started).rounded()),
            "referencesGiven": .array(named), "referencesUsed": .number(Double(used))
        ]
        if !workflow.isEmpty { result["workflow"] = .string(workflow) }
        if used < references.count {
            result["note"] = .string("Only the first \(used) of \(references.count) references were used: that is all this service takes.")
        }
        return .object(result)
    }

    // MARK: Summaries

    /// A short sentence for the activity view.
    static func summarise(_ tool: String, _ result: EditValue) -> String {
        if let note = result["note"]?.stringValue { return note }
        switch tool {
        case "timeline_get_state":
            return "\(result["clipCount"]?.intValue ?? 0) clips, \(result["duration"]?.doubleValue ?? 0) s"
        case "sources_list": return "\(result["total"]?.intValue ?? 0) sources"
        case "timeline_check":
            let count = result["issueCount"]?.intValue ?? 0
            return count == 0 ? "No problems found" : "\(count) issue\(count == 1 ? "" : "s") found"
        case "timeline_apply_edits": return "\(result["results"]?.arrayValue?.count ?? 0) edits applied"
        case "audio_measure_loudness":
            return result["silent"]?.boolValue == true ? "Silent" : "\(result["integratedLUFS"]?.doubleValue ?? 0) LUFS, peak \(result["peakDBFS"]?.doubleValue ?? 0) dBFS"
        case "picture_generate":
            return "Picture made with \(result["model"]?.stringValue ?? "") from \(result["referencesUsed"]?.intValue ?? 0) reference(s)"
        case "export_movie": return "Exported to \(result["path"]?.stringValue ?? "")"
        case "render_frame": return "Frame at \(result["time"]?.doubleValue ?? 0) s"
        case "render_contact_sheet": return "\(result["frames"]?.intValue ?? 0) frames"
        default:
            if let start = result["start"]?.doubleValue, let end = result["end"]?.doubleValue { return "\(start) s → \(end) s" }
            return "Done"
        }
    }
}

/// What the agent is told about working in this editor.
public enum EditorGuide {
    /// Sent to every MCP client at connection (kept short: clients truncate long instructions).
    public static let instructions = """
    You are connected to Directors Chair, a film pre-production app: the open project itself (project_… tools), its Sound section (sound_…), its Stage view of 3D models (stage_…), its Editor (a video editor built for agents) and its user manual. The person is watching the app update live as you work.

    The project: project_overview first; it names the folder of the open project, so check it is the one you mean before changing anything. project_list and project_get read anything in it; project_put creates or changes anything, with the keys of the project file (manual chapter project-file); project_check says what is missing or would spoil pictures, sound or timing; project_timing shows how long everything lasts; project_save writes the file. Changes take effect at once and are not confirmed with the person: ask before deleting or replacing their work.

    The manual comes first: manual_index lists every chapter of the user manual, manual_read reads a chapter or a section, manual_search finds a topic. It says what the app can do, which tool does each task, and which tasks have no tool and need the person. Read the chapter for a part of the app before you work in it.

    Editing the film:

    How to work:
    1. Read first: timeline_get_state (ids, times), sources_list (material; each source has story context such as scene, shot, take, rating). Look at footage with source_view before using it.
    2. Build with timeline_apply_edits: put related edits in one call so the preview updates once and one undo reverses them. Ids of new clips come back in the result; use them in the next call.
    3. Look at your work: render_frame and render_contact_sheet return the real composited picture. Check every title, grade, transition and reframing you make. Do not describe a result you have not looked at.
    4. Before you say you are done: run timeline_check (gaps, flash frames, missing media, sync, shot-length statistics) and audio_measure_loudness, fix what they report, and render a contact sheet of the whole piece.

    Conventions: all times are seconds; timeline times snap to frames. Positions and sizes are fractions of the frame (x 0, y 0 is the centre; scale 1 is fitted). Tools refuse impossible edits and say what to change. Effects and transitions types come from tools_list. Call editing_guide once before a substantial edit for the full method and craft rules.
    """

    public static let full = instructions + """


    The timeline
    - Tracks: video tracks stack (higher covers lower); audio tracks mix. Clips never overlap on a track.
    - clip_insert modes: append (after the last clip), overwrite (replace what is there), insert (push everything later down on all unlocked tracks, keeping sync). A video source with sound gets a linked audio clip that moves, trims and cuts with it.
    - Trims: clip_trim mode normal (use free space / leave a gap), ripple (later clips follow; the edit gets shorter or longer), roll (move the cut; total length unchanged). clip_slip changes which source frames show; clip_slide moves a clip between its neighbours. Results report the spare footage (handles) left on each side.
    - Transitions need handles: unused source after the outgoing clip's out point and before the incoming clip's in point. Leave 0.25–0.5 s spare when you place clips you intend to dissolve. If there is no spare footage the tool says so; trim back or cut hard.
    - Any numeric property can be keyframed (keyframe_set): transform.*, opacity, gainDb, effect.<id>.<param>. motion_zoom / motion_pan / motion_tilt / motion_ken_burns write the keyframes for common moves.
    - Colour: color_grade for primary correction on a clip; an adjustment layer (clip_add_adjustment) with effects grades everything beneath it. Match shots within a scene with effects_copy.
    - Time: clip_set_speed for a constant rate; clip_speed_ramp for a rate that changes inside the clip (ramp into slow motion, speed up through a move); clip_reverse plays a clip backwards. The first render after reversing takes a moment while a reversed copy is made.
    - Shaky footage: clip_stabilize measures the camera path and steadies the clip; check the result and the crop with render_contact_sheet, tune with clip_stabilize_adjust.
    - HDR: timeline_set_settings dynamicRange hlg or pq makes the edit HDR (Rec. 2020, 10-bit). HDR sources keep their highlights; ordinary pictures, titles and colours sit at reference white. Frames you render for checking are shown in SDR.
    - Sound: audio_set_gain, audio_pan (left-right placement; keyframe "pan" to move a sound), audio_fade, audio_duck (music under voice), crossfade transitions on audio cuts. Measure with audio_measure_loudness.
    - The project's sound (not the edit): sound_overview first, then the sound_* tools cast voices, direct and voice dialogue lines, manage music tracks and sound notes, and write the sound team's lists. They change the project itself; new takes and music reach the edit with sources_rescan.
    - Sound effects, ambience and scores are heard in Playback where you place them. Place an effect with sound_note_add (kind effects, a file, and anchor + edge + offset to hold it against a line, action, narration, shot or scene so it moves with the story; or at to pin it at a second of the film). Lay a score with sound_music_add (start or anchor, level, fadeIn, fadeOut). Every answer says where the sound landed and what is being said there; sound_film_mix lists every sound of the film on its clock and what would stop one being heard. Nothing ducks music under dialogue: under speech use level 15 to 35 for a sound note and 0.15 to 0.35 for a music track.
    - Voices can run on this Mac, free: sound_voice_engine shows the service in use and the two downloadable models (Qwen3-TTS builds a voice from the character's description; svara-TTS speaks Indian languages), sound_voice_model_download fetches one, sound_voice_engine_set switches dialogue to it, and sound_line_voice_plan shows exactly what the model will be told for a line before it is voiced.
    - Google's Gemini 3.8 voices (sound_voice_engine_set service google, model gemini-3.8-flash-tts) speak over 130 languages, Malayalam among them, and take a line in three parts: its words exactly as written, how it is spoken (sound_line_direct direction, in English: "sad and quiet"), and momentary sounds marked inside the words (sound_line_direct marked: the same words with <sigh>, <laugh>, <short pause> where they happen; an emotion is never a tag). Voice three lines first (sound_lines_voice with lines) and have them heard before the rest. sound_takes_export writes the takes as 24 kHz mono WAV files, one a line or one a scene, with lines.csv. sound_speak speaks any text that is not in the project into a WAV file; a file already there is kept, so a list can be run again.
    - To make a character sound like one person on every line voiced on this Mac: sound_voice_candidates then sound_voice_choose fixes a voice the app made, and sound_voice_sample makes a recording of an actor (a sound file and the words spoken in it) the character's voice. Both need the voice-copying model (sound_voice_model_download model copy), and neither reaches lines in an Indian script.
    - Who made a take is on record, not guessed: sound_lines_list and sound_takes_list give madeBy (a sentence) and maker (service, model, voice, online, made) for every take, and "Not recorded" for one made before the app kept this; sound_overview gives voiceEngine (which model each line of the film would be voiced by now) and takesMadeBy. sound_line_use_file makes a sound file of the person's own (WAV, AIFF, CAF, MP3, M4A, at most 10 minutes) the take a line plays; the take it had is kept, and sound_take_use puts it back.
    - The voice changer (Seed-VC, on this Mac, free) changes takes that are already voiced into a character's reference voice, keeping the words and the timing, in any language: sound_voice_changer shows whether it is set up and where each character's takes stand (sound_voice_changer_download downloads it: 2.8 GB, minutes; sound_voice_changer_set names a Seed-VC folder already on this Mac), sound_voice_sample gives a character a recording (its words are not needed for the changer), sound_voice_change changes a character's takes (at most 12 a call, about 6 seconds a take plus 4 times its length; call again until remaining is 0), sound_voice_change_undo puts the takes from before back, and sound_voice_change_file changes any sound file with no project open. Change three takes first and have them heard.
    - Sound effects for a voice, made with macOS's own audio units on this Mac, free: sound_effects lists As recorded and seven one-click sounds (Clean voice, Warm narrator, Small room, Large hall, Telephone, Radio, Echo) with what each does and its settings; sound_effects_file puts one on any sound file and writes a new WAV at -16 LUFS with no sample above -1 dBFS, and takes the settings that differ by name ({\"room\": {\"on\": true, \"kind\": \"cathedral\"}}). It reads the source and changes no project. sound_line_effects puts a sound on the take a line plays (what Shape the Sound… does in the app): the sound always goes on the take as it was, the result is kept as a new take, and As recorded takes it off again. Recording a voice from a microphone is for a person, in the app (Record a Take… on a line); there is no tool for it. The settings come from measurement, so have a person listen before a sound is used across a film.
    - 3D models (the Stage view, not the edit): stage_read lists the project's sets, props and figures with their real sizes in metres; stage_import brings in a model file (GLB, glTF, USDZ, USD, OBJ, STL, PLY, and a Blender or FBX file through the Blender on this Mac) as made, upright, with its parts named; stage_look returns a picture with the parts named on it and a legend in words (ask for the one view that answers the question; sheet is four in one); stage_measure gives sizes and gaps between named parts; stage_check is the app's report, and each problem names the stage_adjust call that puts it right (scale 0.01 for a model made in centimetres, on_floor true for one that floats). Y is up, the floor is height 0, a model's front is +Z. There is no tool yet to build a model from shapes, to place models together or to remove one.

    Craft (what makes an edit feel professional)
    - Cut for emotion and story before continuity (Murch: emotion 51%, story 23%, rhythm 10%, eye-trace 7%, two-dimensional plane 5%, three-dimensional space 4%).
    - Pace: agents under-cut. Contemporary drama averages 3–5 s a shot; action and trailers 1–2.5 s; let a shot run long only when the performance or the reveal earns it. timeline_check reports your shot lengths — read them.
    - Cut on action, and a few frames before the motion completes. Enter a shot late, leave it early.
    - J-cuts and L-cuts: let the next shot's sound start before its picture (or the previous sound continue after) — unlink or trim the audio clip a few frames past the picture cut. Hard picture-and-sound cuts on dialogue feel amateur.
    - Never leave a flash frame (a clip under about 6 frames) or a gap of black unless it is intended.
    - Transitions carry meaning: a cut is the default; a dissolve signals time passing; a dip to black ends a movement. Use them sparingly; do not decorate.
    - Music: start it under the first picture, duck it under dialogue (−12 dB is a normal amount), end it with a fade of a second or more or on a musical ending. Cut picture on or just before strong beats.
    - Dialogue sits around −12 to −6 dBFS peak; music under dialogue 12–18 dB lower. Deliver web video near −14 LUFS integrated with peaks under −1 dBFS.
    - Titles: keep them inside the central 90% of the frame; hold them long enough to read twice (about 1 s per 3 words, minimum 2 s); white on a soft shadow or a box reads on any picture.
    - Grade for consistency first (match exposure and white balance across a scene), then for mood. Push looks through an adjustment layer so they can be dialled back in one place.
    - Open with the strongest image you have; end on a held shot, not a cut to nothing.

    Checking
    - After assembling: render_contact_sheet across the whole timeline; look for wrong shots, black frames, bad framing.
    - After each look change: render_frame at a representative time; compare with the neighbouring shots.
    - Tell the person plainly what you did, what you checked, and anything you could not verify (you cannot hear the mix; you can only measure it).
    """
}
