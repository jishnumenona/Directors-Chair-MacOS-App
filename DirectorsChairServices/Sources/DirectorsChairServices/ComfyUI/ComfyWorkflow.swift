// DirectorsChairServices/ComfyUI/ComfyWorkflow.swift
//
// DC-0138: a ComfyUI workflow the user already has, read as it is. A
// workflow saved with "Export (API)" is a table of nodes. Nothing in it
// says which node is "the prompt" or "the picture to edit", so this file
// works that out from the wiring: the text that reaches a sampler's
// positive input is the prompt, a latent with a literal width and height
// is the size, LoadImage nodes are the pictures going in, and SaveImage is
// the picture coming out. Any workflow built from the usual nodes then
// works without the user describing it to the app.

import Foundation

/// What a workflow can do for the app.
public enum ComfyWorkflowKind: String, Sendable, Equatable {
    /// Text in, picture out.
    case generate
    /// Text and one or more pictures in, picture out.
    case edit
    /// A picture in and no text (an upscaler). Not used by the app yet.
    case enhance
    /// Cannot be run by the app; `problem` says why.
    case unusable
}

/// A workflow file, analysed.
public struct ComfyWorkflow: Sendable, Equatable {
    public struct Slot: Sendable, Equatable, Hashable {
        public var node: String
        public var input: String
    }

    /// The file's JSON, kept as written.
    public let json: Data
    public let kind: ComfyWorkflowKind
    /// Why the workflow is unusable, in words for the user.
    public let problem: String?
    /// Where the prompt text goes.
    public let promptSlots: [Slot]
    /// The fixed lines the workflow joins to the prompt (the second half
    /// of a joined string): a style line, or an editing instruction such
    /// as "keep everything not mentioned the same". See `FixedLine`.
    public let fixedSlots: [Slot]
    /// Where a random seed goes.
    public let seedSlots: [Slot]
    /// Nodes whose literal width and height set the picture size. Empty
    /// when the size follows a picture going in.
    public let sizeNodes: [String]
    /// LoadImage nodes in order: the first is the picture being edited.
    public let imageNodes: [String]
    /// The SaveImage node whose picture is the result.
    public let outputNode: String?
    /// Model files the workflow names (weights, encoders, LoRAs).
    public let modelFiles: [String]

    /// How many pictures a run can take. A workflow with one picture input
    /// built on a known reference mechanism takes more: the app adds the
    /// extra inputs when it fills the workflow in (see `Expansion`).
    public let pictureSlots: Int
    /// True when the workflow can make a new picture from text alone: a
    /// text-to-picture workflow, or an editing workflow whose input
    /// picture the app can leave out (see `withoutPictures`).
    public let makesNewPictures: Bool

    /// 0 for FLUX 2 models, 1 for FLUX 3, 2 for everything else — the
    /// order workflows are preferred in when the user has not chosen one
    /// (owner 2026-12-08: FLUX 2 and FLUX 3 first for local pictures).
    public var modelPriority: Int {
        let name = modelName.lowercased().replacingOccurrences(of: "-", with: "").replacingOccurrences(of: "_", with: "")
        if name.contains("flux2") { return 0 }
        if name.contains("flux3") { return 1 }
        return 2
    }

    /// How many nodes the workflow has; the plainer of two workflows for
    /// the same model is preferred.
    public var nodeCount: Int {
        ((try? JSONSerialization.jsonObject(with: json)) as? [String: Any])?.count ?? 0
    }

    /// The main model's file name without its extension, for labels.
    public var modelName: String {
        let main = modelFiles.first ?? ""
        return main.isEmpty ? "ComfyUI" : (main as NSString).deletingPathExtension
    }

    // MARK: Reading

    static let modelExtensions: Set<String> = ["safetensors", "gguf", "ckpt", "pt", "pth", "sft", "bin"]
    /// Inputs that name the main model, in the order they are preferred.
    static let mainModelInputs = ["unet_name", "ckpt_name", "model_name"]

    public init(json: Data) {
        guard let object = try? JSONSerialization.jsonObject(with: json) as? [String: Any] else {
            self.init(json: json, unusable: "This file is not a ComfyUI workflow.")
            return
        }
        if object["nodes"] is [Any] {
            self.init(json: json, unusable: "Saved in ComfyUI's editor format. In ComfyUI choose Workflow › Export (API) and put that file here.")
            return
        }
        let graph = Self.nodes(in: object)
        guard !graph.isEmpty else {
            self.init(json: json, unusable: "This file is not a ComfyUI workflow.")
            return
        }

        let ids = graph.keys.sorted(by: Self.inOrder)
        let images = ids.filter { graph[$0]?.type == "LoadImage" }
        let outputs = ids.filter { (graph[$0]?.type ?? "").hasPrefix("SaveImage") && graph[$0]?.type != "SaveImageWebsocket" }
        // Several SaveImage nodes: the one fed by the most of the graph is the final picture.
        let output = outputs.max { Self.ancestors(of: $0, in: graph).count < Self.ancestors(of: $1, in: graph).count }

        var prompts: [Slot] = []
        var fixed: [Slot] = []
        for id in ids {
            // A sampler or guider: it takes the model and the positive
            // conditioning ("positive"; "cond1" on a dual guider;
            // "conditioning" on a basic guider).
            guard let node = graph[id], node.inputs["model"] != nil,
                  let link = ["positive", "cond1", "conditioning"].lazy.compactMap({ Self.link(node.inputs[$0]) }).first
            else { continue }
            for slot in Self.textSlots(from: link, in: graph, seen: []) where !prompts.contains(slot) {
                prompts.append(slot)
            }
            for slot in Self.textSlots(from: link, in: graph, seen: [], fixedHalf: true)
            where !fixed.contains(slot) && !prompts.contains(slot) {
                fixed.append(slot)
            }
        }

        var seeds: [Slot] = []
        var sizes: [String] = []
        var models: [(rank: Int, name: String)] = []
        for id in ids {
            guard let node = graph[id] else { continue }
            for key in ["seed", "noise_seed"] where node.inputs[key] is NSNumber {
                seeds.append(Slot(node: id, input: key))
            }
            if node.type.contains("Latent"), node.inputs["width"] is NSNumber, node.inputs["height"] is NSNumber {
                sizes.append(id)
            }
            for (key, value) in node.inputs.sorted(by: { $0.key < $1.key }) {
                guard let name = value as? String,
                      Self.modelExtensions.contains((name as NSString).pathExtension.lowercased()) else { continue }
                models.append((Self.mainModelInputs.firstIndex(of: key) ?? Self.mainModelInputs.count, name))
            }
        }
        var files: [String] = []
        for entry in models.enumerated().sorted(by: { ($0.element.rank, $0.offset) < ($1.element.rank, $1.offset) })
        where !files.contains(entry.element.name) {
            files.append(entry.element.name)
        }

        let kind: ComfyWorkflowKind
        var problem: String?
        if output == nil {
            kind = .unusable
            problem = "This workflow has no Save Image node, so there is no picture to bring back."
        } else if prompts.isEmpty {
            if images.isEmpty {
                kind = .unusable
                problem = "No prompt text was found in this workflow."
            } else {
                kind = .enhance
                problem = "This workflow takes a picture and no text. Directors Chair does not use it yet."
            }
        } else {
            kind = images.isEmpty ? .generate : .edit
        }
        let slots = images.count == 1 ? (Self.expansion(in: object, first: images[0])?.capacity ?? 1) : images.count
        var fromText = kind == .generate
        if kind == .edit {
            var trial = object
            fromText = Self.withoutPictures(&trial, width: 1024, height: 1024)
        }
        self.init(json: json, kind: kind, problem: problem, promptSlots: prompts, seedSlots: seeds,
                  sizeNodes: sizes, imageNodes: images, outputNode: output, modelFiles: files, pictureSlots: slots,
                  makesNewPictures: fromText, fixedSlots: fixed)
    }

    private init(json: Data, kind: ComfyWorkflowKind, problem: String?, promptSlots: [Slot], seedSlots: [Slot],
                 sizeNodes: [String], imageNodes: [String], outputNode: String?, modelFiles: [String],
                 pictureSlots: Int = 0, makesNewPictures: Bool = false, fixedSlots: [Slot] = []) {
        self.pictureSlots = pictureSlots
        self.makesNewPictures = makesNewPictures
        self.fixedSlots = fixedSlots
        self.json = json
        self.kind = kind
        self.problem = problem
        self.promptSlots = promptSlots
        self.seedSlots = seedSlots
        self.sizeNodes = sizeNodes
        self.imageNodes = imageNodes
        self.outputNode = outputNode
        self.modelFiles = modelFiles
    }

    private init(json: Data, unusable problem: String) {
        self.init(json: json, kind: .unusable, problem: problem, promptSlots: [], seedSlots: [],
                  sizeNodes: [], imageNodes: [], outputNode: nil, modelFiles: [])
    }

    // MARK: Filling in

    /// The workflow ready to run: the prompt, a seed, the size and the
    /// uploaded pictures' names written into their places. `images` are the
    /// names ComfyUI gave the uploads, in order. Picture slots with no
    /// picture are disconnected where the node allows it, and otherwise
    /// given the first picture again.
    ///
    /// `compose` = the pictures are references for a new picture (a place,
    /// people, props), not a picture being edited: the result is then drawn
    /// at `width` × `height` instead of at the first picture's shape.
    ///
    /// `fixedLine` = what becomes of the line the workflow joins to the
    /// prompt (see `FixedLine`).
    public func filled(prompt: String, seed: UInt32, width: Int?, height: Int?, images: [String],
                       compose: Bool = false, fixedLine: FixedLine = .whole) throws -> Data {
        guard var object = try JSONSerialization.jsonObject(with: json) as? [String: Any] else {
            throw ComfyError.workflow("The workflow file could not be read.")
        }
        func update(_ id: String, _ change: (inout [String: Any]) -> Void) {
            guard var node = object[id] as? [String: Any], var inputs = node["inputs"] as? [String: Any] else { return }
            change(&inputs)
            node["inputs"] = inputs
            object[id] = node
        }
        for slot in promptSlots { update(slot.node) { $0[slot.input] = prompt } }
        if case .lookOnly(let people) = fixedLine {
            for slot in fixedSlots {
                update(slot.node) { inputs in
                    if let line = inputs[slot.input] as? String { inputs[slot.input] = Self.lookOnly(line, people: people) }
                }
            }
        }
        for slot in seedSlots { update(slot.node) { $0[slot.input] = Int(seed) } }
        if let width, let height {
            for id in sizeNodes { update(id) { $0["width"] = width; $0["height"] = height } }
        }
        // A new picture from text through an editing workflow: the input
        // picture and everything that only served it are taken out.
        if images.isEmpty, !imageNodes.isEmpty {
            guard let width, let height, Self.withoutPictures(&object, width: width, height: height) else {
                throw ComfyError.workflow("This workflow needs a picture to start from.")
            }
            return try JSONSerialization.data(withJSONObject: object, options: [.sortedKeys])
        }
        if imageNodes.count == 1, images.count > 1, let expansion = Self.expansion(in: object, first: imageNodes[0]) {
            Self.expand(&object, with: expansion, first: imageNodes[0],
                        extra: Array(images.dropFirst().prefix(expansion.capacity - 1)))
        }
        if compose, let width, let height, !images.isEmpty {
            Self.setOutputSize(&object, width: width, height: height)
        }
        for (index, id) in imageNodes.enumerated() {
            if index < images.count {
                update(id) { $0["image"] = images[index] }
            } else if let first = images.first {
                if Self.disconnect(id, in: &object) {
                    object[id] = nil
                } else {
                    update(id) { $0["image"] = first }
                }
            }
        }
        return try JSONSerialization.data(withJSONObject: object, options: [.sortedKeys])
    }

    // MARK: More pictures than the workflow was drawn with

    /// How a one-picture workflow can be given more pictures.
    enum Expansion: Equatable {
        /// FLUX.2 klein, Kontext, OmniGen2: each picture is encoded and
        /// attached to the conditioning by a ReferenceLatent node; more
        /// pictures are more ReferenceLatent nodes in a chain.
        case referenceLatent(encode: String, references: [String], path: [String])
        /// Qwen-Image-Edit: the text encoder takes image1, image2, image3.
        case qwenEncoder(encoders: [String], path: [String])
        /// FLUX 3 Klein: one node takes images.image0, image1, …
        case multiLatent(node: String, path: [String])

        var capacity: Int {
            switch self {
            case .referenceLatent, .multiLatent: return 4
            case .qwenEncoder: return 3
            }
        }
    }

    private static func inputs(_ object: [String: Any], _ id: String) -> [String: Any] {
        (object[id] as? [String: Any])?["inputs"] as? [String: Any] ?? [:]
    }

    private static func type(_ object: [String: Any], _ id: String) -> String {
        (object[id] as? [String: Any])?["class_type"] as? String ?? ""
    }

    /// The picture-processing nodes between `source` and the LoadImage
    /// `first` (nearest the LoadImage last); nil when `source` does not
    /// come from it by a plain chain.
    private static func path(from source: String, to first: String, in object: [String: Any]) -> [String]? {
        var chain: [String] = []
        var current = source
        while current != first {
            guard chain.count < 8, !chain.contains(current) else { return nil }
            chain.append(current)
            let node = inputs(object, current)
            guard let next = link(node["image"]) ?? link(node["pixels"]) ?? link(node["images"]) else { return nil }
            current = next
        }
        return chain
    }

    static func expansion(in object: [String: Any], first: String) -> Expansion? {
        let ids = object.keys.sorted(by: inOrder)
        for id in ids where type(object, id) == "ReferenceMultiLatent" {
            let node = inputs(object, id)
            if node["images.image1"] == nil, let source = link(node["images.image0"]),
               let chain = path(from: source, to: first, in: object) {
                return .multiLatent(node: id, path: chain)
            }
        }
        let encoders = ids.filter { link(inputs(object, $0)["image1"]) != nil && inputs(object, $0)["image2"] == nil }
        if let one = encoders.first, let source = link(inputs(object, one)["image1"]),
           let chain = path(from: source, to: first, in: object),
           encoders.allSatisfy({ link(inputs(object, $0)["image1"]) == source }) {
            return .qwenEncoder(encoders: encoders, path: chain)
        }
        let references = ids.filter { type(object, $0) == "ReferenceLatent" }
        if let encode = references.compactMap({ link(inputs(object, $0)["latent"]) }).first,
           type(object, encode) == "VAEEncode", let source = link(inputs(object, encode)["pixels"]),
           let chain = path(from: source, to: first, in: object) {
            let attached = references.filter { link(inputs(object, $0)["latent"]) == encode }
            return .referenceLatent(encode: encode, references: attached, path: chain)
        }
        return nil
    }

    private static func expand(_ object: inout [String: Any], with expansion: Expansion, first: String, extra: [String]) {
        var next = (object.keys.compactMap { Int($0) }.max() ?? 0) + 1
        var created: Set<String> = []
        func add(_ type: String, _ inputs: [String: Any]) -> String {
            let id = String(next)
            next += 1
            object[id] = ["class_type": type, "inputs": inputs]
            created.insert(id)
            return id
        }
        /// A new LoadImage and a copy of the scaling nodes after it; returns the last node.
        func load(_ name: String, path: [String]) -> String {
            var tail = add("LoadImage", ["image": name])
            for id in path.reversed() {
                var copy = inputs(object, id)
                for key in ["image", "pixels", "images"] where link(copy[key]) != nil { copy[key] = [tail, 0] }
                tail = add(type(object, id), copy)
            }
            return tail
        }
        func set(_ id: String, _ key: String, _ value: Any) {
            guard var node = object[id] as? [String: Any], var values = node["inputs"] as? [String: Any] else { return }
            values[key] = value
            node["inputs"] = values
            object[id] = node
        }
        switch expansion {
        case .multiLatent(let node, let path):
            for (index, name) in extra.enumerated() { set(node, "images.image\(index + 1)", [load(name, path: path), 0]) }
            // Every reference is resized to the node's size, and the work
            // grows with their total area: four at 1 megapixel each took
            // 26 minutes and all the memory of a 36 GB Mac. Share about
            // 1 megapixel between them instead.
            if let inputs = (object[node] as? [String: Any])?["inputs"] as? [String: Any],
               let each = (inputs["resolution.megapixels"] as? NSNumber)?.doubleValue {
                set(node, "resolution.megapixels", Self.referenceMegapixels(each, pictures: extra.count + 1))
            }
        case .qwenEncoder(let encoders, let path):
            for (index, name) in extra.enumerated() {
                let picture = load(name, path: path)
                for encoder in encoders { set(encoder, "image\(index + 2)", [picture, 0]) }
            }
        case .referenceLatent(let encode, let references, let path):
            var tails = Dictionary(uniqueKeysWithValues: references.map { ($0, $0) })
            for name in extra {
                var encoder = inputs(object, encode)
                encoder["pixels"] = [load(name, path: path), 0]
                let latent = add("VAEEncode", encoder)
                for reference in references {
                    tails[reference] = add("ReferenceLatent", ["conditioning": [tails[reference]!, 0], "latent": [latent, 0]])
                }
            }
            // Whatever read the original ReferenceLatent now reads the end of its chain.
            for id in Array(object.keys) where !created.contains(id) {
                for (key, value) in inputs(object, id) {
                    if let target = link(value), let tail = tails[target], tail != target { set(id, key, [tail, 0]) }
                }
            }
        }
    }

    // MARK: An editing workflow without its picture

    /// The node and output a value links to.
    private static func linkPair(_ value: Any?) -> (node: String, output: Int)? {
        guard let node = link(value), let pair = value as? [Any], let output = pair[1] as? NSNumber else { return nil }
        return (node, output.intValue)
    }

    /// Rewrites the workflow to make a picture from text alone, at
    /// `width` × `height`: reference pictures are detached from the
    /// conditioning, the size stops following the picture, and nodes that
    /// no longer lead to a saved picture are dropped. False when a picture
    /// input is still needed afterwards (the workflow is left partly changed).
    @discardableResult
    static func withoutPictures(_ object: inout [String: Any], width: Int, height: Int) -> Bool {
        func set(_ id: String, _ key: String, _ value: Any?) {
            guard var node = object[id] as? [String: Any], var values = node["inputs"] as? [String: Any] else { return }
            values[key] = value
            node["inputs"] = values
            object[id] = node
        }
        let graph = nodes(in: object)
        let loads = Set(graph.keys.filter { graph[$0]?.type == "LoadImage" })
        func fromPicture(_ id: String) -> Bool { loads.contains(id) || !ancestors(of: id, in: graph).isDisjoint(with: loads) }

        // ReferenceLatent: whatever read it reads the conditioning it was given.
        var passThrough: [String: Any] = [:]
        for (id, node) in graph where node.type == "ReferenceLatent" {
            if let latent = link(node.inputs["latent"]), fromPicture(latent), let conditioning = node.inputs["conditioning"] {
                passThrough[id] = conditioning
            }
        }
        func resolved(_ value: Any) -> Any {
            var value = value
            var steps = 0
            while let target = link(value), let next = passThrough[target], steps < 16 { value = next; steps += 1 }
            return value
        }
        for (id, node) in graph {
            for (key, value) in node.inputs {
                if let target = link(value), passThrough[target] != nil { set(id, key, resolved(value)) }
                // Picture inputs of a text encoder (Qwen) or a multi-reference node (FLUX 3) are optional.
                let name = key.split(separator: ".").last.map(String.init) ?? key
                if name.hasPrefix("image"), Int(name.dropFirst(5)) != nil, let source = link(value), fromPicture(source) {
                    set(id, key, nil)
                }
            }
        }
        setOutputSize(&object, width: width, height: height, pictures: loads)

        // Keep only what still leads to a saved picture.
        let after = nodes(in: object)
        let outputs = after.keys.filter { (after[$0]?.type ?? "").hasPrefix("SaveImage") }
        var keep = Set(outputs)
        for output in outputs { keep.formUnion(ancestors(of: output, in: after)) }
        for id in after.keys where !keep.contains(id) { object[id] = nil }
        return !outputs.isEmpty && !keep.contains { after[$0]?.type == "LoadImage" }
    }

    /// Makes the result `width` × `height` where the workflow took its size
    /// from the first picture: sizes wired to a GetImageSize node become
    /// numbers, and a sampler that started from the encoded picture at full
    /// strength starts from an empty picture of that size.
    /// A multi-reference node's own empty picture (always square, or the
    /// first picture's shape) is replaced by one of the asked size too.
    /// `pictures`: when given, a sampler that started from one of these
    /// pictures at less than full strength cannot be freed from it and is
    /// left alone.
    private static func setOutputSize(_ object: inout [String: Any], width: Int, height: Int, pictures: Set<String>? = nil) {
        var next = (object.keys.compactMap { Int($0) }.max() ?? 0) + 1
        var multiEmpty: String?
        for id in Array(object.keys) {
            guard var node = object[id] as? [String: Any], var values = node["inputs"] as? [String: Any] else { continue }
            var changed = false
            if let w = link(values["width"]), let h = link(values["height"]),
               type(object, w) == "GetImageSize", type(object, h) == "GetImageSize" {
                values["width"] = width
                values["height"] = height
                changed = true
            }
            if let start = link(values["latent_image"]), type(object, start) == "VAEEncode",
               ((values["denoise"] as? NSNumber)?.doubleValue ?? 1) == 1 {
                let empty = String(next)
                next += 1
                object[empty] = ["class_type": "EmptySD3LatentImage",
                                 "inputs": ["width": width, "height": height, "batch_size": 1]]
                values["latent_image"] = [empty, 0]
                changed = true
            }
            for (key, value) in values {
                guard let from = linkPair(value), from.output == 2, type(object, from.node) == "ReferenceMultiLatent" else { continue }
                if multiEmpty == nil {
                    multiEmpty = String(next)
                    next += 1
                    object[multiEmpty!] = ["class_type": "EmptyLatentImage",
                                           "inputs": ["width": width, "height": height, "batch_size": 1]]
                }
                values[key] = [multiEmpty!, 0]
                changed = true
            }
            if changed {
                node["inputs"] = values
                object[id] = node
            }
        }
    }

    /// Removes every link to a LoadImage node when all of them are optional
    /// extra-picture inputs ("image2", "images.image1"). False = left alone.
    private static func disconnect(_ id: String, in object: inout [String: Any]) -> Bool {
        var found: [(node: String, input: String)] = []
        for (other, value) in object {
            guard let inputs = (value as? [String: Any])?["inputs"] as? [String: Any] else { continue }
            for (key, input) in inputs where link(input) == id {
                guard isExtraPicture(key) else { return false }
                found.append((other, key))
            }
        }
        for entry in found {
            guard var node = object[entry.node] as? [String: Any], var inputs = node["inputs"] as? [String: Any] else { continue }
            inputs[entry.input] = nil
            node["inputs"] = inputs
            object[entry.node] = node
        }
        return true
    }

    /// The size each reference picture is resized to when several are sent:
    /// the workflow's own size for one, about 1 megapixel shared between
    /// several, never under a quarter megapixel each.
    static func referenceMegapixels(_ each: Double, pictures: Int) -> Double {
        guard pictures > 1 else { return each }
        return min(each, max(0.25, (100 / Double(pictures)).rounded() / 100))
    }

    /// "image2", "image3", "images.image1": a second or later picture input.
    static func isExtraPicture(_ input: String) -> Bool {
        let name = input.split(separator: ".").last.map(String.init) ?? input
        guard name.hasPrefix("image"), let number = Int(name.dropFirst(5)) else { return false }
        // "image1" is the first of image1…3; "image0" the first of image0…n.
        return input.contains(".") ? number >= 1 : number >= 2
    }

    // MARK: Graph helpers

    struct Node {
        var type: String
        var inputs: [String: Any]
    }

    static func nodes(in object: [String: Any]) -> [String: Node] {
        var graph: [String: Node] = [:]
        for (id, value) in object {
            guard let node = value as? [String: Any], let type = node["class_type"] as? String else { continue }
            graph[id] = Node(type: type, inputs: node["inputs"] as? [String: Any] ?? [:])
        }
        return graph
    }

    static func inOrder(_ a: String, _ b: String) -> Bool {
        switch (Int(a), Int(b)) {
        case let (x?, y?): return x < y
        case (_?, nil): return true
        case (nil, _?): return false
        default: return a < b
        }
    }

    /// The node a value links to, when the value is a link ([node, output]).
    static func link(_ value: Any?) -> String? {
        guard let pair = value as? [Any], pair.count == 2, pair[1] is NSNumber else { return nil }
        if let id = pair[0] as? String { return id }
        if let id = pair[0] as? NSNumber { return id.stringValue }
        return nil
    }

    static func ancestors(of id: String, in graph: [String: Node]) -> Set<String> {
        var seen: Set<String> = []
        var queue = [id]
        while let next = queue.popLast() {
            for value in graph[next]?.inputs.values.map({ $0 }) ?? [] {
                if let parent = link(value), seen.insert(parent).inserted { queue.append(parent) }
            }
        }
        return seen
    }

    /// Follows conditioning back from a sampler to the text that made it.
    private static func textSlots(from id: String, in graph: [String: Node], seen: Set<String>,
                                  fixedHalf: Bool = false) -> [Slot] {
        guard let node = graph[id], !seen.contains(id) else { return [] }
        let seen = seen.union([id])
        for key in ["text", "prompt"] where node.inputs[key] != nil {
            return stringSlots(node: id, input: key, in: graph, seen: seen, fixedHalf: fixedHalf)
        }
        var found: [Slot] = []
        for key in ["conditioning", "positive", "conditioning_1", "conditioning_to"] {
            if let parent = link(node.inputs[key]) {
                found += textSlots(from: parent, in: graph, seen: seen, fixedHalf: fixedHalf)
            }
        }
        return found
    }

    /// The literal a text input finally comes from. Joined strings keep
    /// their second half (a fixed style line) and take the prompt in the
    /// first. With `fixedHalf` the answer is the other way round: the
    /// literals of the second halves met on the way to the prompt.
    private static func stringSlots(node id: String, input: String, in graph: [String: Node], seen: Set<String>,
                                    fixedHalf: Bool = false) -> [Slot] {
        guard let node = graph[id] else { return [] }
        if node.inputs[input] is String { return fixedHalf ? [] : [Slot(node: id, input: input)] }
        guard let parent = link(node.inputs[input]), let source = graph[parent], !seen.contains(parent) else { return [] }
        let seen = seen.union([parent])
        if source.inputs["string_a"] != nil {
            let first = stringSlots(node: parent, input: "string_a", in: graph, seen: seen, fixedHalf: fixedHalf)
            guard fixedHalf else { return first }
            return first + stringSlots(node: parent, input: "string_b", in: graph, seen: seen)
        }
        for key in ["value", "text", "string"] where source.inputs[key] != nil {
            return stringSlots(node: parent, input: key, in: graph, seen: seen, fixedHalf: fixedHalf)
        }
        return []
    }
}

// MARK: - The workflow's fixed line

public extension ComfyWorkflow {

    /// What becomes of the line a workflow joins to every prompt.
    ///
    /// A workflow made for editing a photograph ends its prompt with an
    /// instruction to the editor, such as "Keep the person's identity,
    /// face, pose, composition and everything not mentioned exactly the
    /// same", followed by words for the look ("must look like a real,
    /// unretouched photograph: natural skin with visible pores, ...").
    /// That is right when the app edits a picture, and wrong when the app
    /// makes a new one through the same workflow: asked for an empty
    /// office, FLUX 3 drew a man in front of it (there was a "person" to
    /// keep), and a close shot composed from that picture kept its
    /// "composition exactly the same" and showed him instead of the
    /// character (real model, 28 Dec 2026).
    enum FixedLine: Equatable, Sendable {
        /// Editing an existing picture: the line as the workflow has it.
        case whole
        /// A new picture, from text or from reference pictures: only the
        /// sentences about the look. `people` false also drops what is
        /// said about skin and faces, for a picture with nobody in it.
        case lookOnly(people: Bool)
    }

    /// The part of a fixed line that describes the look. Sentences that
    /// tell an editor what to keep are left out; with `people` false, so
    /// is whatever speaks of a person (a whole sentence, or one item of a
    /// list after a colon).
    static func lookOnly(_ line: String, people: Bool) -> String {
        func has(_ words: [String], in text: String) -> Bool {
            words.contains { word in
                text.range(of: "\\b" + NSRegularExpression.escapedPattern(for: word) + "\\b",
                           options: [.regularExpression, .caseInsensitive]) != nil
            }
        }
        let keeping = ["keep", "keeps", "keeping", "preserve", "preserving", "maintain", "retain", "unchanged", "untouched",
                       "identical", "exactly the same", "do not change", "don't change", "do not alter", "don't alter"]
        let person = ["person", "person's", "people", "face", "faces", "facial", "skin", "pores", "hair", "eyes", "body",
                      "complexion", "wrinkles", "portrait", "identity", "pose", "expression"]

        var kept: [String] = []
        var sentence = ""
        var sentences: [String] = []
        for character in line {
            sentence.append(character)
            if ".!?\n".contains(character) { sentences.append(sentence); sentence = "" }
        }
        if !sentence.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { sentences.append(sentence) }

        for raw in sentences {
            let whole = raw.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !whole.isEmpty, !has(keeping, in: whole) else { continue }
            guard !people, has(person, in: whole) else { kept.append(whole); continue }
            // A list after a colon ("a real photograph: natural skin, real fabric, ..."): only the items about a person go.
            guard let colon = whole.range(of: ": ") else { continue }
            let head = String(whole[..<colon.lowerBound])
            guard !has(person, in: head) else { continue }
            var tail = String(whole[colon.upperBound...])
            let end = tail.last.map { ".!?".contains($0) } == true ? String(tail.removeLast()) : ""
            let items = tail.components(separatedBy: ", ").filter { !has(person, in: $0) }
            kept.append(items.isEmpty ? head + end : head + ": " + items.joined(separator: ", ") + end)
        }
        return kept.joined(separator: " ")
    }
}

public enum ComfyError: Error, LocalizedError, Sendable, Equatable {
    /// ComfyUI is not answering and could not be started.
    case notRunning(String)
    /// Nothing is set up, or the chosen workflow cannot do what was asked.
    case notConfigured(String)
    case workflow(String)
    /// ComfyUI refused or failed the run; the text is its own explanation.
    case failed(String)

    public var errorDescription: String? {
        switch self {
        case .notRunning(let text), .notConfigured(let text), .workflow(let text), .failed(let text): return text
        }
    }
}
