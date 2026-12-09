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
    }

    /// What each reference picture is, for a model that sees only pictures
    /// in order: "The first picture is the location Harbour: keep …".
    static func legend(for labels: [String]) -> String {
        let sentences = labels.enumerated().compactMap { index, label -> String? in
            let parts = label.split(separator: ":", omittingEmptySubsequences: false).map(String.init)
            let name = parts.dropFirst().joined(separator: ":")
            let ordinal = StoryboardPromptStyler.ordinal(index + 1)
            switch parts.first?.lowercased() ?? "" {
            case "location": return "The \(ordinal) picture is the location\(name.isEmpty ? "" : " \(name)"): keep its architecture, layout and details."
            case "character": return "The \(ordinal) picture is \(name.isEmpty ? "a character" : name): keep this person's face, hair, skin and build exactly."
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
        func composing(with edit: ComfyWorkflowEntry) -> Plan {
            let count = min(pictures.count, edit.workflow.pictureSlots)
            let legend = Self.legend(for: Array(references.labels.prefix(count)))
            return Plan(entry: edit, pictures: Array(pictures.prefix(count)), width: size.width, height: size.height,
                        compose: true, prompt: legend.isEmpty ? request.prompt : request.prompt + "\n\n" + legend)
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
            return Plan(entry: generate, pictures: [], width: size.width, height: size.height, prompt: request.prompt)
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
                                        width: plan.width, height: plan.height, images: names, compose: plan.compose)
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
