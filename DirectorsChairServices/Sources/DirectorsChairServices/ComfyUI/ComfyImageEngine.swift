// DirectorsChairServices/ComfyUI/ComfyImageEngine.swift
//
// DC-0138: one picture through the user's ComfyUI. Picks the workflow for
// the ask (new picture, or edit / reference pictures), uploads the
// pictures, fills in the prompt, seed and size, queues it, waits, and
// brings the saved picture back.

import Foundation

/// The seam `AIServiceClient` draws through; tests substitute a scripted one.
public protocol ComfyImageGenerating: Sendable {
    func generate(_ request: ImageGenerationRequest) async throws -> (picture: Data, model: String)
}

public struct ComfyImageEngine: ComfyImageGenerating, @unchecked Sendable {
    public static let shared = ComfyImageEngine()

    let defaults: UserDefaults
    let session: URLSession
    /// Seconds between checks on a run; tests shorten it.
    let pollSeconds: Double
    /// The longest a single picture may take.
    let limitSeconds: Double

    public init(defaults: UserDefaults = .standard, session: URLSession = .shared,
                pollSeconds: Double = 1, limitSeconds: Double = 1800) {
        self.defaults = defaults
        self.session = session
        self.pollSeconds = pollSeconds
        self.limitSeconds = limitSeconds
    }

    /// What a request will run: the workflow and the pictures that go with it.
    struct Plan {
        var entry: ComfyWorkflowEntry
        var pictures: [Data]
        var width: Int?
        var height: Int?
        /// The pictures are references for a new picture, not a picture being edited.
        var compose = false
        /// The request's prompt, with what each reference picture is when composing.
        var prompt = ""
        /// What becomes of the line the workflow joins to the prompt: kept
        /// whole for an edit, only its look for a new picture.
        var fixedLine = ComfyWorkflow.FixedLine.whole
    }

    /// The cloud prompt opens with its own list of the pictures ("You are
    /// given 4 reference image(s) … - Image 3 is the costume …"), written
    /// for a service that receives every one of them. Fewer go to ComfyUI,
    /// in another order, and the legend says what each of those is, so the
    /// list is taken out: left in, it called the prop's picture a costume.
    /// The list is its opening line and the "- Image N …" lines under it;
    /// the shot's own words follow on the next line.
    static func withoutPictureList(_ prompt: String) -> String {
        var lines = prompt.components(separatedBy: "\n")
        guard let first = lines.first, first.hasPrefix("You are given "), first.contains("reference image") else { return prompt }
        var end = 1
        while end < lines.count, lines[end].hasPrefix("- Image ") { end += 1 }
        while end < lines.count, lines[end].trimmingCharacters(in: .whitespaces).isEmpty { end += 1 }
        guard end > 1, end < lines.count else { return prompt }
        lines.removeSubrange(0..<end)
        return lines.joined(separator: "\n")
    }

    /// The people of a shot or a scene in words, each with what they wear
    /// ("One person in the frame: Iris Rao: … wearing Bureau Grays
    /// (charcoal-grey knit pullover, …)"): the line the model inside the
    /// app draws its cast from. The cloud prompt names a costume and
    /// leaves the garments to the costume's picture, which is not sent here.
    static func castLine(of request: ImageGenerationRequest) -> String? {
        guard let brief = request.brief, brief.purpose == .shot || brief.purpose == .scene,
              let start = brief.subject.range(of: StoryboardSubjects.castLinePattern, options: .regularExpression)
        else { return nil }
        let line = brief.subject[start.lowerBound...].trimmingCharacters(in: .whitespacesAndNewlines)
        return line.isEmpty ? nil : line
    }

    /// A shot's framing in words ("close-up, the face fills the frame, at
    /// eye level"), as the model inside the app is given it. The cloud
    /// prompt says "CU shot", which a small model reads as nothing: with a
    /// place's picture attached, every shot came out as that picture's
    /// wide view with a person standing in it (FLUX.2 klein, 28 Dec 2026).
    static func framing(of request: ImageGenerationRequest) -> String? {
        guard let brief = request.brief, brief.purpose == .shot || brief.purpose == .scene,
              let framing = brief.framing?.trimmingCharacters(in: .whitespacesAndNewlines.union(CharacterSet(charactersIn: "."))),
              !framing.isEmpty else { return nil }
        return framing
    }

    /// A person's turned view (three-quarter, profile, back) in words a
    /// local model follows: said first, and again as the last word.
    ///
    /// The surfaces ask for "the same person as the reference image, exact
    /// left profile" after the person's description, with the front
    /// portrait attached. FLUX.2 klein drew the front portrait again for
    /// both profiles of two people and for one back view of two (29 Dec
    /// 2026); with the view described by what the camera sees, first and
    /// last, the same request gave a true profile. Left and right are the
    /// edges of the frame, which is how the model reads them.
    static func view(of request: ImageGenerationRequest) -> (first: String, last: String)? {
        guard let brief = request.brief, brief.purpose == .character,
              let framing = brief.framing?.lowercased() else { return nil }
        let edge = framing.contains("right") ? "right" : "left"
        if framing.contains("profile") {
            return ("Side view of the head and shoulders, in profile: the head is turned a full 90 degrees to face the \(edge) edge of the frame, so the camera sees one ear, one eye, and the outline of the forehead, nose and chin.",
                    "The picture is a side view in profile, facing the \(edge) edge of the frame, not a front view.")
        }
        if framing.contains("three-quarter") {
            return ("Three-quarter view of the head and shoulders: the head and shoulders are turned halfway toward the \(edge) edge of the frame, so the camera sees both eyes and the far cheek is narrow.",
                    "The picture is a three-quarter view, turned halfway toward the \(edge) edge of the frame, not a front view.")
        }
        if framing.hasPrefix("back view") {
            return ("Back view of the head and shoulders: the person stands with their back to the camera and faces away from it, so the camera sees the back of the head, the neck and the shoulders, and no face.",
                    "The picture is a back view, seen from behind: the face is not visible.")
        }
        return nil
    }

    /// What the picture is of: what the surface said, or, when it said
    /// nothing, what its prompt shows (the same reading the model inside
    /// the app uses, so a prop asked for without a brief is still a prop).
    static func purpose(of request: ImageGenerationRequest) -> VisualPurpose {
        request.brief?.purpose ?? StoryboardSubjects.inferredPurpose(fromPrompt: request.prompt)
    }

    /// Whether the picture asked for has people in it. A place and a prop
    /// never do (the same rule the model inside the app draws by); a
    /// character and a costume always do; anything else does unless the
    /// pictures going with it are known and none is of a person (an
    /// insert of a lantern on a table, an empty room).
    static func showsPeople(_ request: ImageGenerationRequest, labels: [String]) -> Bool {
        switch purpose(of: request) {
        case .location, .prop: return false
        case .character, .costume: return true
        default:
            let kinds = labels.map { $0.split(separator: ":").first.map(String.init)?.lowercased() ?? "" }
                .filter { !$0.isEmpty }
            return kinds.isEmpty || kinds.contains { ["character", "costume", "shot"].contains($0) }
        }
    }

    /// Said after the prompt for a picture that must hold nobody: a place
    /// is the place itself and a prop is the object alone. A person drawn
    /// into a place's picture is then copied into every shot set there.
    static func emptiness(for request: ImageGenerationRequest) -> String {
        switch purpose(of: request) {
        case .location: return "The place is empty: there are no people anywhere in the picture."
        case .prop: return "The object is alone in the picture: no people and no hands."
        default: return ""
        }
    }

    /// What each reference picture is, for a model that sees only pictures
    /// in order: "The first picture is the location Harbour: keep …".
    ///
    /// `dressedByText` = the prompt says what each person wears. A person's
    /// picture is then for the face only: without saying so, the model
    /// dresses everyone as their portrait does, whatever the scene's
    /// costume is (real model, 28 Dec 2026: the grey office clothes asked
    /// for came out as the portrait's white tunic in two shots of two).
    static func legend(for labels: [String], dressedByText: Bool = false) -> String {
        let sentences = labels.enumerated().compactMap { index, label -> String? in
            let parts = label.split(separator: ":", omittingEmptySubsequences: false).map(String.init)
            let name = parts.dropFirst().joined(separator: ":")
            let ordinal = StoryboardPromptStyler.ordinal(index + 1)
            switch parts.first?.lowercased() ?? "" {
            case "location": return "The \(ordinal) picture is the location\(name.isEmpty ? "" : " \(name)"): keep its architecture, layout and details."
            case "angle": return "The \(ordinal) picture is the location seen from its camera angle\(name.isEmpty ? "" : " \(name)"): frame the new picture from this same viewpoint and keep its architecture, layout and details."
            case "character":
                let who = name.isEmpty ? "a character" : name
                return "The \(ordinal) picture is \(who): keep this person's face, hair, skin and build exactly."
                    + (dressedByText ? " Dress \(name.isEmpty ? "them" : name) as the text says, not as in this picture." : "")
            case "costume": return "The \(ordinal) picture is a costume\(name.isEmpty ? "" : " (\(name.replacingOccurrences(of: ":", with: ", ")))"): keep these garments."
            case "prop": return "The \(ordinal) picture is the prop\(name.isEmpty ? "" : " \(name)"): keep its exact design."
            case "shot": return "The \(ordinal) picture is \(name.isEmpty ? "another shot" : name) of the same scene: keep the same place, light, cast and wardrobe, from a new angle."
            default: return label.isEmpty ? nil : "The \(ordinal) picture shows \(label)."
            }
        }
        guard !sentences.isEmpty else { return "" }
        return "Use the attached pictures only for likeness and make one new picture of the scene described above. "
            + sentences.joined(separator: " ")
    }

    /// The size ComfyUI draws for a shape: the chosen area, sides in
    /// multiples of 64 (what every installed model's latent grid accepts).
    static func size(aspect: Double, area: Double) -> (width: Int, height: Int) {
        let aspect = min(4, max(0.25, aspect))
        func snap(_ side: Double) -> Int { max(256, 64 * Int((side / 64).rounded())) }
        return (snap((area * aspect).squareRoot()), snap((area / aspect).squareRoot()))
    }

    static func aspect(of request: ImageGenerationRequest) -> Double {
        if let target = request.targetSize { return Double(target.width) / Double(target.height) }
        let parts = request.aspectRatio.split(separator: ":").compactMap { Double($0) }
        return parts.count == 2 && parts[1] > 0 ? parts[0] / parts[1] : 16.0 / 9.0
    }

    /// Chooses the workflow. Pure, so the rules are pinned by tests:
    /// an edit needs the editing workflow; a new picture with reference
    /// pictures uses the editing workflow when the user allows it and one
    /// exists, and is otherwise drawn from the text alone.
    static func plan(for request: ImageGenerationRequest, settings: ComfySettings,
                     entries: [ComfyWorkflowEntry]) throws -> Plan {
        let size = Self.size(aspect: aspect(of: request), area: settings.pictureSize.area)
        let references = AIServiceClient.onDeviceReferences(for: request)
        let pictures = references.pictures
        /// A new picture drawn from reference pictures, at the requested shape.
        let empty = Self.emptiness(for: request)
        let view = Self.view(of: request)
        var asked = empty.isEmpty ? request.prompt : request.prompt + "\n\n" + empty
        if let view { asked = view.first + " " + asked + "\n\n" + view.last }
        func composing(with edit: ComfyWorkflowEntry) -> Plan {
            let count = min(pictures.count, edit.workflow.pictureSlots)
            // The place first (its plain picture or a camera angle's), then
            // the rest in the order they came.
            let kind: (String) -> String = { $0.split(separator: ":").first.map(String.init)?.lowercased() ?? "" }
            let chosen = zip(pictures.prefix(count), references.labels.prefix(count)).enumerated()
                .sorted { a, b in
                    let (first, second) = (["location", "angle"].contains(kind(a.element.1)), ["location", "angle"].contains(kind(b.element.1)))
                    return first != second ? first : a.offset < b.offset
                }
                .map(\.element)
            let labels = chosen.map(\.1)
            let cast = Self.castLine(of: request)
            let framing = Self.framing(of: request)
            // A composition sketch comes with its own instruction in the
            // cloud list (place things where the shapes are, copy none of
            // its lines), which the legend has no words for: that list stays.
            let sketched = (request.referenceImages ?? []).contains { kind($0.label) == "sketch" }
            var words = sketched ? request.prompt : Self.withoutPictureList(request.prompt)
            // The framing leads, and is said again after the pictures are
            // named: "keep its layout" about the place is otherwise the
            // last word on how the picture is framed.
            if let framing { words = framing.prefix(1).uppercased() + framing.dropFirst() + ". " + words }
            if let view { words = view.first + " " + words }
            if let cast { words += "\n\n" + cast }
            if !empty.isEmpty { words += "\n\n" + empty }
            var legend = Self.legend(for: labels, dressedByText: cast?.contains("wearing ") ?? false)
            if let framing, !legend.isEmpty {
                legend += " The place is where the scene happens; the framing is this: \(framing)."
            }
            var text = legend.isEmpty ? words : words + "\n\n" + legend
            if let view { text += "\n\n" + view.last }
            return Plan(entry: edit, pictures: chosen.map(\.0), width: size.width, height: size.height,
                        compose: true, prompt: text,
                        fixedLine: .lookOnly(people: Self.showsPeople(request, labels: labels)))
        }
        let generate = ComfyLibrary.chosen(.generate, in: settings, from: entries)
        let edit = ComfyLibrary.chosen(.edit, in: settings, from: entries)

        if request.isEditOfExistingImage {
            guard !pictures.isEmpty else {
                throw ComfyError.notConfigured("There is no picture to edit — generate one first, then mark it up.")
            }
            guard let edit else {
                throw ComfyError.notConfigured("No ComfyUI workflow that edits a picture is set up. Add one in Settings › AI Services › ComfyUI, or pick another image service for edits.")
            }
            return Plan(entry: edit, pictures: Array(pictures.prefix(edit.workflow.pictureSlots)), prompt: request.prompt)
        }
        if !pictures.isEmpty, settings.useReferencePictures, let edit {
            return composing(with: edit)
        }
        if let generate {
            return Plan(entry: generate, pictures: [], width: size.width, height: size.height, prompt: asked,
                        fixedLine: .lookOnly(people: Self.showsPeople(request, labels: [])))
        }
        if !pictures.isEmpty, let edit {
            return composing(with: edit)
        }
        if edit != nil {
            throw ComfyError.notConfigured("The ComfyUI workflows set up here all need a picture to start from. Add a text-to-picture workflow in Settings › AI Services › ComfyUI.")
        }
        throw ComfyError.notConfigured("No usable ComfyUI workflow is set up. Choose your workflows folder in Settings › AI Services › ComfyUI.")
    }

    public func generate(_ request: ImageGenerationRequest) async throws -> (picture: Data, model: String) {
        let settings = ComfySettings(defaults: defaults)
        let plan = try Self.plan(for: request, settings: settings, entries: ComfyLibrary.workflows(in: settings))
        guard let base = settings.baseURL else {
            throw ComfyError.notRunning("The ComfyUI address \(settings.serverURL) is not a web address.")
        }
        try await ComfyServer.shared.ensureRunning(settings, session: session)
        let client = ComfyClient(base: base, session: session)

        var names: [String] = []
        let run = UUID().uuidString.prefix(8)
        for (index, picture) in plan.pictures.enumerated() {
            names.append(try await client.upload(picture, name: "dc-\(run)-\(index + 1).png"))
        }
        let workflow = plan.entry.workflow
        let graph = try workflow.filled(prompt: plan.prompt, seed: UInt32.random(in: 1...UInt32.max),
                                        width: plan.width, height: plan.height, images: names, compose: plan.compose,
                                        fixedLine: plan.fixedLine)
        let id = try await client.queue(graph)
        let picture: Data
        do {
            picture = try await result(of: id, workflow: workflow, client: client)
        } catch {
            if error is CancellationError { await client.cancel(id) }
            if settings.unloadAfterEachPicture { await client.releaseMemory() }
            throw error
        }
        if settings.unloadAfterEachPicture { await client.releaseMemory() }
        return (picture, workflow.modelName)
    }

    private func result(of id: String, workflow: ComfyWorkflow, client: ComfyClient) async throws -> Data {
        // The limit counts the time the picture is being made, not the
        // time it waits behind another run.
        var deadline = Date().addingTimeInterval(limitSeconds)
        while Date() < deadline {
            try await Task.sleep(nanoseconds: UInt64(pollSeconds * 1_000_000_000))
            switch try await client.outcome(of: id) {
            case .running:
                if await client.isWaiting(id) { deadline = Date().addingTimeInterval(limitSeconds) }
                continue
            case .failed(let reason):
                throw ComfyError.failed("ComfyUI could not make the picture. \(reason)")
            case .finished(let pictures):
                let wanted = workflow.outputNode.flatMap { pictures[$0]?.first }
                    ?? pictures.sorted { ComfyWorkflow.inOrder($1.key, $0.key) }.compactMap(\.value.first).first
                guard let wanted else {
                    throw ComfyError.failed("ComfyUI finished without saving a picture.")
                }
                return try await client.picture(wanted)
            }
        }
        await client.cancel(id)
        throw ComfyError.failed("ComfyUI took longer than \(Int(limitSeconds / 60)) minutes, so the run was stopped.")
    }
}
