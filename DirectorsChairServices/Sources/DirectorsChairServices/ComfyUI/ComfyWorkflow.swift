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

    public var pictureSlots: Int { imageNodes.count }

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
        self.init(json: json, kind: kind, problem: problem, promptSlots: prompts, seedSlots: seeds,
                  sizeNodes: sizes, imageNodes: images, outputNode: output, modelFiles: files)
    }

    private init(json: Data, kind: ComfyWorkflowKind, problem: String?, promptSlots: [Slot], seedSlots: [Slot],
                 sizeNodes: [String], imageNodes: [String], outputNode: String?, modelFiles: [String]) {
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
    public func filled(prompt: String, seed: UInt32, width: Int?, height: Int?, images: [String]) throws -> Data {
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
        for slot in seedSlots { update(slot.node) { $0[slot.input] = Int(seed) } }
        if let width, let height {
            for id in sizeNodes { update(id) { $0["width"] = width; $0["height"] = height } }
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
    private static func textSlots(from id: String, in graph: [String: Node], seen: Set<String>) -> [Slot] {
        guard let node = graph[id], !seen.contains(id) else { return [] }
        let seen = seen.union([id])
        for key in ["text", "prompt"] where node.inputs[key] != nil {
            return stringSlots(node: id, input: key, in: graph, seen: seen)
        }
        var found: [Slot] = []
        for key in ["conditioning", "positive", "conditioning_1", "conditioning_to"] {
            if let parent = link(node.inputs[key]) { found += textSlots(from: parent, in: graph, seen: seen) }
        }
        return found
    }

    /// The literal a text input finally comes from. Joined strings keep
    /// their second half (a fixed style line) and take the prompt in the first.
    private static func stringSlots(node id: String, input: String, in graph: [String: Node], seen: Set<String>) -> [Slot] {
        guard let node = graph[id] else { return [] }
        if node.inputs[input] is String { return [Slot(node: id, input: input)] }
        guard let parent = link(node.inputs[input]), let source = graph[parent], !seen.contains(parent) else { return [] }
        let seen = seen.union([parent])
        if source.inputs["string_a"] != nil {
            return stringSlots(node: parent, input: "string_a", in: graph, seen: seen)
        }
        for key in ["value", "text", "string"] where source.inputs[key] != nil {
            return stringSlots(node: parent, input: key, in: graph, seen: seen)
        }
        return []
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
