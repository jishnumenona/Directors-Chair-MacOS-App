// DirectorsChairServices/Editing/EditPlugins.swift
//
// DC-0137 Editor: downloadable and third-party tools. A plug-in is a folder
// named <Something>.dcplugin holding a manifest.json and the files it names:
//
//   luts         .cube look-up tables — each becomes a "look" effect
//   presets      saved effect stacks made from built-in effects
//   effects      Metal Core Image colour kernels, with typed parameters
//   transitions  Metal Core Image colour kernels taking two pictures
//
// Packs with only luts and presets are data: nothing in them runs. They are
// "downloadable". A pack with a shader is "third-party": its code is a GPU
// colour function compiled by the app — it can compute a pixel and nothing
// else (no files, no network). Every item's manifest entry becomes an
// EditToolSpec, so it appears in the Tools tab and to agents without any
// extra work per plug-in.

import CoreImage
import DirectorsChairCore
import Foundation

public struct EditPluginManifest: Codable, Equatable, Sendable {
    public struct LUT: Codable, Equatable, Sendable {
        public var id: String
        public var title: String
        public var summary: String?
        public var file: String
    }

    public struct Preset: Codable, Equatable, Sendable {
        public struct Step: Codable, Equatable, Sendable {
            public var type: String
            public var params: [String: EditValue]?
        }
        public var id: String
        public var title: String
        public var summary: String?
        public var effects: [Step]
    }

    public struct Parameter: Codable, Equatable, Sendable {
        public var name: String
        public var summary: String?
        public var `default`: Double?
        public var min: Double?
        public var max: Double?
    }

    public struct Shader: Codable, Equatable, Sendable {
        public var id: String
        public var title: String
        public var summary: String?
        public var category: String?
        /// File holding the Metal source.
        public var shader: String
        /// Name of the [[stitchable]] function in it.
        public var function: String
        /// Passed to the function as floats, in this order.
        public var params: [Parameter]?
    }

    public var id: String
    public var name: String
    public var version: String
    public var author: String?
    public var summary: String?
    public var luts: [LUT]?
    public var presets: [Preset]?
    public var effects: [Shader]?
    public var transitions: [Shader]?

    public var hasCode: Bool { !(effects ?? []).isEmpty || !(transitions ?? []).isEmpty }
}

public struct EditPlugin: Identifiable, Equatable, Sendable {
    public var id: String { manifest.id }
    public let manifest: EditPluginManifest
    public let folder: URL
    public let specs: [EditToolSpec]
    public var origin: EditToolOrigin { manifest.hasCode ? .thirdParty : .downloadable }
}

public enum EditPluginError: Error, LocalizedError, Equatable {
    case invalid(String)

    public var errorDescription: String? {
        if case .invalid(let reason) = self { return reason }
        return nil
    }
}

/// Loads plug-ins, checks them, and wires them into the catalogue and renderer.
@MainActor
public final class EditPluginStore: ObservableObject {
    @Published public private(set) var plugins: [EditPlugin] = []
    /// Plug-ins that were found but refused, with the reason.
    @Published public private(set) var problems: [String] = []

    public let folder: URL
    private var kernels: [String: (kernel: CIColorKernel, params: [EditPluginManifest.Parameter])] = [:]
    private var transitionKernels: [String: (kernel: CIColorKernel, params: [EditPluginManifest.Parameter])] = [:]
    private var looks: [String: URL] = [:]

    nonisolated public static var defaultFolder: URL {
        FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("DirectorsChair/Editor/Plugins", isDirectory: true)
    }

    public init(folder: URL = EditPluginStore.defaultFolder) {
        self.folder = folder
    }

    static let idPattern = "^[a-z][a-z0-9_]{0,39}$"

    static func isValidId(_ id: String) -> Bool { id.range(of: idPattern, options: .regularExpression) != nil }

    /// A file inside the plug-in folder, refusing paths that climb out of it.
    static func file(_ relative: String, in folder: URL) throws -> URL {
        let url = folder.appendingPathComponent(relative).standardizedFileURL
        guard url.path.hasPrefix(folder.standardizedFileURL.path + "/"), !relative.hasPrefix("/") else {
            throw EditPluginError.invalid("\"\(relative)\" points outside the plug-in.")
        }
        guard FileManager.default.fileExists(atPath: url.path) else {
            throw EditPluginError.invalid("The plug-in names a file it does not contain: \(relative).")
        }
        return url
    }

    struct Loaded {
        var plugin: EditPlugin
        var kernels: [String: (CIColorKernel, [EditPluginManifest.Parameter])] = [:]
        var transitions: [String: (CIColorKernel, [EditPluginManifest.Parameter])] = [:]
        var looks: [String: URL] = [:]
        var presets: [String: [EditEffect]] = [:]
    }

    /// Reads and checks one plug-in folder. Compiles its shaders; nothing is registered.
    static func read(_ folder: URL) throws -> Loaded {
        let manifestURL = folder.appendingPathComponent("manifest.json")
        guard let data = try? Data(contentsOf: manifestURL) else {
            throw EditPluginError.invalid("\(folder.lastPathComponent) has no manifest.json.")
        }
        let manifest: EditPluginManifest
        do { manifest = try JSONDecoder().decode(EditPluginManifest.self, from: data) }
        catch { throw EditPluginError.invalid("\(folder.lastPathComponent): manifest.json is not valid (\(error.localizedDescription)).") }
        guard isValidId(manifest.id) else {
            throw EditPluginError.invalid("\(folder.lastPathComponent): the plug-in id \"\(manifest.id)\" must be lower-case letters, digits and underscores, starting with a letter.")
        }
        var specs: [EditToolSpec] = []
        let origin: EditToolOrigin = manifest.hasCode ? .thirdParty : .downloadable
        var loaded = Loaded(plugin: EditPlugin(manifest: manifest, folder: folder, specs: []))
        var seen: Set<String> = []
        func claim(_ id: String) throws {
            guard isValidId(id) else { throw EditPluginError.invalid("\(manifest.name): the item id \"\(id)\" must be lower-case letters, digits and underscores.") }
            guard seen.insert(id).inserted else { throw EditPluginError.invalid("\(manifest.name): the id \"\(id)\" is used twice.") }
        }

        for lut in manifest.luts ?? [] {
            try claim(lut.id)
            let url = try file(lut.file, in: folder)
            guard EditLUT.load(url) != nil else { throw EditPluginError.invalid("\(manifest.name): \(lut.file) is not a readable 3D .cube LUT.") }
            let type = "look.\(manifest.id).\(lut.id)"
            loaded.looks[type] = url
            specs.append(EditToolSpec(id: type, kind: .effect, category: "Looks", title: lut.title,
                                      summary: lut.summary ?? "A colour look from \(manifest.name).",
                                      params: [EditParamSpec("intensity", .number, "How strongly the look is mixed in.", default: 1, min: 0, max: 1)],
                                      symbol: "camera.filters", origin: origin, pack: manifest.name))
        }
        for preset in manifest.presets ?? [] {
            try claim(preset.id)
            var effects: [EditEffect] = []
            for step in preset.effects {
                guard let spec = EditCatalog.effects.first(where: { $0.id == step.type }) else {
                    throw EditPluginError.invalid("\(manifest.name): preset \(preset.title) uses \"\(step.type)\", which is not a built-in effect.")
                }
                let params = step.params ?? [:]
                do { try spec.validate(params) } catch let error as EditError {
                    throw EditPluginError.invalid("\(manifest.name): preset \(preset.title): \(error.message)")
                }
                effects.append(EditEffect(type: step.type, params: spec.defaults.merging(params) { _, new in new }))
            }
            guard !effects.isEmpty else { throw EditPluginError.invalid("\(manifest.name): preset \(preset.title) has no effects.") }
            let type = "preset.\(manifest.id).\(preset.id)"
            loaded.presets[type] = effects
            specs.append(EditToolSpec(id: type, kind: .preset, category: "Presets", title: preset.title,
                                      summary: preset.summary ?? "A saved effect stack from \(manifest.name): \(effects.map(\.type).joined(separator: ", ")).",
                                      symbol: "square.stack.3d.up.fill", origin: origin, pack: manifest.name))
        }
        func shaderSpec(_ item: EditPluginManifest.Shader, kind: EditToolKind) throws -> (EditToolSpec, CIColorKernel) {
            try claim(item.id)
            let url = try file(item.shader, in: folder)
            guard let source = try? String(contentsOf: url, encoding: .utf8), source.count < 200_000 else {
                throw EditPluginError.invalid("\(manifest.name): \(item.shader) could not be read.")
            }
            let compiled: [CIKernel]
            do { compiled = try CIKernel.kernels(withMetalString: source) }
            catch { throw EditPluginError.invalid("\(manifest.name): \(item.shader) did not compile: \(error.localizedDescription)") }
            guard let kernel = compiled.first(where: { $0.name == item.function }) as? CIColorKernel else {
                throw EditPluginError.invalid("\(manifest.name): \(item.shader) has no colour kernel named \(item.function).")
            }
            let params = (item.params ?? []).map {
                EditParamSpec($0.name, .number, $0.summary ?? $0.name, default: .number($0.default ?? 0), min: $0.min, max: $0.max)
            }
            let type = (kind == .transition ? "transition" : "effect") + ".\(manifest.id).\(item.id)"
            return (EditToolSpec(id: type, kind: kind, category: item.category ?? (kind == .transition ? "Transitions" : "Stylize"),
                                 title: item.title, summary: item.summary ?? "From \(manifest.name).", params: params,
                                 symbol: kind == .transition ? "rectangle.on.rectangle.angled" : "sparkles",
                                 origin: .thirdParty, pack: manifest.name), kernel)
        }
        for item in manifest.effects ?? [] {
            let (spec, kernel) = try shaderSpec(item, kind: .effect)
            loaded.kernels[spec.id] = (kernel, item.params ?? [])
            specs.append(spec)
        }
        for item in manifest.transitions ?? [] {
            let (spec, kernel) = try shaderSpec(item, kind: .transition)
            loaded.transitions[spec.id] = (kernel, item.params ?? [])
            specs.append(spec)
        }
        guard !specs.isEmpty else { throw EditPluginError.invalid("\(manifest.name) contains no looks, presets, effects or transitions.") }
        loaded.plugin = EditPlugin(manifest: manifest, folder: folder, specs: specs)
        return loaded
    }

    /// Loads every plug-in in the store folder and registers what passes the checks.
    public func reload(into resources: EditRenderResources? = nil) {
        var loadedPlugins: [EditPlugin] = []
        var issues: [String] = []
        kernels = [:]; transitionKernels = [:]; looks = [:]
        var presets: [String: [EditEffect]] = [:]
        let folders = ((try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)) ?? [])
            .filter { $0.pathExtension == "dcplugin" }.sorted { $0.lastPathComponent < $1.lastPathComponent }
        for pluginFolder in folders {
            do {
                let loaded = try EditPluginStore.read(pluginFolder)
                guard !loadedPlugins.contains(where: { $0.id == loaded.plugin.id }) else {
                    issues.append("\(pluginFolder.lastPathComponent): another plug-in already uses the id \(loaded.plugin.id).")
                    continue
                }
                loadedPlugins.append(loaded.plugin)
                for (key, value) in loaded.kernels { kernels[key] = value }
                for (key, value) in loaded.transitions { transitionKernels[key] = value }
                looks.merge(loaded.looks) { _, new in new }
                presets.merge(loaded.presets) { _, new in new }
            } catch {
                issues.append(error.localizedDescription)
            }
        }
        plugins = loadedPlugins
        problems = issues
        EditCatalog.installed = loadedPlugins.flatMap(\.specs)
        EditCatalog.presetEffects = presets
        if let resources { attach(to: resources) }
    }

    /// Gives the renderer this store's looks, effects and transitions.
    public func attach(to resources: EditRenderResources) {
        let kernels = self.kernels, transitions = self.transitionKernels, looks = self.looks
        resources.pluginEffect = { type, image, params, context in
            if let url = looks[type] {
                guard let lut = context.lut(url.path) else { return image }
                let graded = image.applyingFilter("CIColorCubeWithColorSpace", parameters: [
                    "inputCubeDimension": lut.size, "inputCubeData": lut.data, "inputColorSpace": CGColorSpace(name: CGColorSpace.sRGB)!
                ])
                return EditEffectRenderer.mix(image, graded, params["intensity"]?.doubleValue ?? 1)
            }
            guard let entry = kernels[type], !image.extent.isInfinite else { return nil }
            // Contract: (sample, size, time, params…, destination). Core Image supplies the destination.
            var arguments: [Any] = [image, CIVector(x: image.extent.width, y: image.extent.height), context.time]
            for param in entry.params { arguments.append(params[param.name]?.doubleValue ?? param.default ?? 0) }
            return entry.kernel.apply(extent: image.extent, arguments: arguments)
        }
        resources.pluginTransition = { type, from, to, progress, params, canvas in
            guard let entry = transitions[type] else { return nil }
            // Contract: (from sample, to sample, size, progress, params…, destination).
            var arguments: [Any] = [from, to, CIVector(x: canvas.width, y: canvas.height), progress]
            for param in entry.params { arguments.append(params[param.name]?.doubleValue ?? param.default ?? 0) }
            return entry.kernel.apply(extent: canvas, arguments: arguments)
        }
    }

    /// Installs a plug-in folder: checks it first, then copies it into the store.
    @discardableResult
    public func install(from source: URL, into resources: EditRenderResources? = nil) throws -> EditPlugin {
        guard source.pathExtension == "dcplugin" else {
            throw EditPluginError.invalid("Choose a folder whose name ends in .dcplugin.")
        }
        let checked = try EditPluginStore.read(source)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let destination = folder.appendingPathComponent("\(checked.plugin.id).dcplugin")
        if source.standardizedFileURL != destination.standardizedFileURL {
            try? FileManager.default.removeItem(at: destination)
            try FileManager.default.copyItem(at: source, to: destination)
        }
        reload(into: resources)
        guard let installed = plugins.first(where: { $0.id == checked.plugin.id }) else {
            throw EditPluginError.invalid(problems.last ?? "The plug-in could not be installed.")
        }
        return installed
    }

    public func remove(_ id: String, from resources: EditRenderResources? = nil) {
        guard let plugin = plugins.first(where: { $0.id == id }) else { return }
        try? FileManager.default.removeItem(at: plugin.folder)
        reload(into: resources)
    }
}

// MARK: - Sample packs

/// Two small packs that show the format: a data-only pack of looks and
/// presets, and a shader pack with an effect and a transition.
public enum EditPluginSamples {
    static func cube(title: String, _ transform: (Double, Double, Double) -> (Double, Double, Double)) -> String {
        let size = 17
        var text = "TITLE \"\(title)\"\nLUT_3D_SIZE \(size)\n"
        for b in 0..<size { for g in 0..<size { for r in 0..<size {
            let out = transform(Double(r) / Double(size - 1), Double(g) / Double(size - 1), Double(b) / Double(size - 1))
            text += String(format: "%.5f %.5f %.5f\n", min(1, max(0, out.0)), min(1, max(0, out.1)), min(1, max(0, out.2)))
        } } }
        return text
    }

    /// Writes "Starter Looks.dcplugin" (data only) into a folder and returns it.
    public static func writeStarterLooks(in folder: URL) throws -> URL {
        let pack = folder.appendingPathComponent("Starter Looks.dcplugin", isDirectory: true)
        try FileManager.default.createDirectory(at: pack.appendingPathComponent("luts"), withIntermediateDirectories: true)
        func luma(_ r: Double, _ g: Double, _ b: Double) -> Double { 0.2126 * r + 0.7152 * g + 0.0722 * b }
        try cube(title: "Teal and Orange") { r, g, b in
            let l = luma(r, g, b)
            // Shadows toward teal, highlights toward orange.
            return (r + 0.10 * (l - 0.5) + 0.02, g + 0.01, b - 0.14 * (l - 0.5) + 0.03 * (1 - l))
        }.write(to: pack.appendingPathComponent("luts/teal-orange.cube"), atomically: true, encoding: .utf8)
        try cube(title: "Bleach Bypass") { r, g, b in
            let l = luma(r, g, b)
            func curve(_ x: Double) -> Double { x < 0.5 ? 2 * x * x : 1 - 2 * (1 - x) * (1 - x) }
            return (curve(l + 0.45 * (r - l)), curve(l + 0.45 * (g - l)), curve(l + 0.45 * (b - l)))
        }.write(to: pack.appendingPathComponent("luts/bleach-bypass.cube"), atomically: true, encoding: .utf8)
        try cube(title: "Warm Film") { r, g, b in
            (pow(r, 0.92) * 1.03 + 0.02, pow(g, 0.97) + 0.01, pow(b, 1.08) * 0.94 + 0.02)
        }.write(to: pack.appendingPathComponent("luts/warm-film.cube"), atomically: true, encoding: .utf8)
        let manifest = """
        {
          "id": "starter_looks", "name": "Starter Looks", "version": "1.0", "author": "Directors Chair",
          "summary": "Three colour looks and two finishing presets. Data only: nothing in this pack runs.",
          "luts": [
            {"id": "teal_orange", "title": "Teal and Orange", "summary": "Cool shadows, warm skin: the blockbuster look.", "file": "luts/teal-orange.cube"},
            {"id": "bleach_bypass", "title": "Bleach Bypass", "summary": "Low colour, hard contrast: war films and thrillers.", "file": "luts/bleach-bypass.cube"},
            {"id": "warm_film", "title": "Warm Film", "summary": "Gentle warmth with soft blues, like print stock.", "file": "luts/warm-film.cube"}
          ],
          "presets": [
            {"id": "cinema_finish", "title": "Cinema Finish", "summary": "2.39 letterbox, a soft vignette and fine grain.",
             "effects": [{"type": "stylize.letterbox", "params": {"aspect": 2.39}}, {"type": "stylize.vignette", "params": {"intensity": 0.5}}, {"type": "stylize.grain", "params": {"amount": 0.08}}]},
            {"id": "dream", "title": "Dream", "summary": "Soft glow with lifted, desaturated colour.",
             "effects": [{"type": "stylize.glow", "params": {"intensity": 0.7, "radius": 0.03}}, {"type": "color.grade", "params": {"saturation": 0.8, "brightness": 0.03}}]}
          ]
        }
        """
        try manifest.write(to: pack.appendingPathComponent("manifest.json"), atomically: true, encoding: .utf8)
        return pack
    }

    /// Writes "Starter Shaders.dcplugin" (a third-party style pack with code).
    public static func writeStarterShaders(in folder: URL) throws -> URL {
        let pack = folder.appendingPathComponent("Starter Shaders.dcplugin", isDirectory: true)
        try FileManager.default.createDirectory(at: pack.appendingPathComponent("shaders"), withIntermediateDirectories: true)
        let effect = """
        #include <CoreImage/CoreImage.h>
        using namespace metal;

        // Horizontal scan lines with a slow roll, like an old monitor.
        [[ stitchable ]] float4 scanlines(coreimage::sample_t s, float2 size, float time, float strength, float density, coreimage::destination dest) {
            float y = dest.coord().y / max(size.y, 1.0);
            float line = 0.5 + 0.5 * sin((y * density + time * 0.6) * 6.2831853);
            float shade = 1.0 - strength * line;
            return float4(s.rgb * shade, s.a);
        }
        """
        try effect.write(to: pack.appendingPathComponent("shaders/scanlines.metal"), atomically: true, encoding: .utf8)
        let transition = """
        #include <CoreImage/CoreImage.h>
        using namespace metal;

        // The new picture arrives through a field of square blocks.
        [[ stitchable ]] float4 blocks(coreimage::sample_t from, coreimage::sample_t to, float2 size, float progress, float count, coreimage::destination dest) {
            float2 uv = dest.coord() / max(size, float2(1.0));
            float2 cell = floor(uv * float2(count, count * size.y / max(size.x, 1.0)));
            float noise = fract(sin(dot(cell, float2(12.9898, 78.233))) * 43758.5453);
            float mask = step(noise + 0.001, progress * 1.02);
            return mix(from, to, mask);
        }
        """
        try transition.write(to: pack.appendingPathComponent("shaders/blocks.metal"), atomically: true, encoding: .utf8)
        let manifest = """
        {
          "id": "starter_shaders", "name": "Starter Shaders", "version": "1.0", "author": "Directors Chair",
          "summary": "One effect and one transition written as shaders. Shows how third-party tools are built.",
          "effects": [
            {"id": "scanlines", "title": "Scan Lines", "summary": "Rolling monitor scan lines.", "category": "Stylize",
             "shader": "shaders/scanlines.metal", "function": "scanlines",
             "params": [{"name": "strength", "summary": "How dark the lines are.", "default": 0.35, "min": 0, "max": 1},
                        {"name": "density", "summary": "Lines down the frame.", "default": 120, "min": 10, "max": 600}]}
          ],
          "transitions": [
            {"id": "blocks", "title": "Blocks", "summary": "The new shot arrives in random blocks.",
             "shader": "shaders/blocks.metal", "function": "blocks",
             "params": [{"name": "count", "summary": "Blocks across the frame.", "default": 24, "min": 2, "max": 200}]}
          ]
        }
        """
        try manifest.write(to: pack.appendingPathComponent("manifest.json"), atomically: true, encoding: .utf8)
        return pack
    }
}
