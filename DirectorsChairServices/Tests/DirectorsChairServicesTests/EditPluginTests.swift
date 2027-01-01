// DC-0137 Editor: plug-ins — the sample packs install, their items become
// tools, they render, and unsafe or broken packs are refused with a reason.

import CoreImage
import XCTest
@testable import DirectorsChairCore
@testable import DirectorsChairServices

@MainActor
final class EditPluginTests: XCTestCase {
    private var work: URL!
    private var store: EditPluginStore!
    private let resources = EditRenderResources()

    override func setUp() async throws {
        work = FileManager.default.temporaryDirectory.appendingPathComponent("edit-plugins-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: work, withIntermediateDirectories: true)
        store = EditPluginStore(folder: work.appendingPathComponent("installed"))
        store.reload(into: resources)
    }

    override func tearDown() async throws {
        EditCatalog.installed = []
        EditCatalog.presetEffects = [:]
        try? FileManager.default.removeItem(at: work)
    }

    private func gray() -> CIImage {
        CIImage(color: CIColor(red: 0.5, green: 0.5, blue: 0.5)).cropped(to: CGRect(x: 0, y: 0, width: 64, height: 36))
    }

    private func pixel(_ image: CIImage, x: Int = 32, y: Int = 18) -> [UInt8] {
        var data = [UInt8](repeating: 0, count: 64 * 36 * 4)
        EditFrameRenderer.context.render(image, toBitmap: &data, rowBytes: 64 * 4, bounds: CGRect(x: 0, y: 0, width: 64, height: 36),
                                         format: .RGBA8, colorSpace: CGColorSpace(name: CGColorSpace.sRGB))
        return Array(data[(y * 64 + x) * 4..<(y * 64 + x) * 4 + 4])
    }

    func testDataPackInstallsAsDownloadableLooksAndPresets() throws {
        let pack = try EditPluginSamples.writeStarterLooks(in: work)
        let plugin = try store.install(from: pack, into: resources)
        XCTAssertEqual(plugin.origin, .downloadable, "a pack with no shader is data")
        XCTAssertEqual(plugin.specs.map(\.id).sorted(), [
            "look.starter_looks.bleach_bypass", "look.starter_looks.teal_orange", "look.starter_looks.warm_film",
            "preset.starter_looks.cinema_finish", "preset.starter_looks.dream"])
        XCTAssertTrue(FileManager.default.fileExists(atPath: store.folder.appendingPathComponent("starter_looks.dcplugin/manifest.json").path))
        XCTAssertNotNil(EditCatalog.effect("look.starter_looks.teal_orange"), "installed items are in the catalogue")

        // An agent finds it and applies it like any effect.
        var doc = EditDocument()
        doc.sources = [EditSource(id: "s", kind: .image, name: "S", path: "s.png", hasVideo: true)]
        let inserted = try EditOperations.perform("clip_insert", ["sourceId": "s"], on: &doc)
        let clipId = EditValue.string(inserted["clipId"]!.stringValue!)
        let listed = try EditOperations.perform("tools_list", ["category": "Looks"], on: &doc)
        XCTAssertEqual(listed["tools"]?.arrayValue?.count, 3)
        XCTAssertEqual(listed["tools"]?.arrayValue?.first?["plugin"]?.stringValue, "Starter Looks")
        _ = try EditOperations.perform("effect_add", ["clipId": clipId, "type": "look.starter_looks.bleach_bypass", "params": ["intensity": 0.8]], on: &doc)
        let preset = try EditOperations.perform("effect_add", ["clipId": clipId, "type": "preset.starter_looks.cinema_finish"], on: &doc)
        XCTAssertEqual(preset["effects"]?.arrayValue?.count, 3, "a preset expands into its effects")
        XCTAssertEqual(doc.videoTracks[0].clips[0].effects.map(\.type),
                       ["look.starter_looks.bleach_bypass", "stylize.letterbox", "stylize.vignette", "stylize.grain"])

        // The look changes the picture.
        let context = EditEffectContext(canvas: CGRect(x: 0, y: 0, width: 64, height: 36), time: 0, lut: { self.resources.lut($0) },
                                        plugin: { self.resources.pluginEffect?($0, $1, $2, $3) })
        let warm = CIImage(color: CIColor(red: 0.8, green: 0.5, blue: 0.2)).cropped(to: CGRect(x: 0, y: 0, width: 64, height: 36))
        let before = pixel(warm)
        let after = pixel(EditEffectRenderer.apply("look.starter_looks.bleach_bypass", params: ["intensity": 1], to: warm, context: context))
        XCTAssertLessThan(Int(after[0]) - Int(after[2]), Int(before[0]) - Int(before[2]), "bleach bypass pulls the colour out: \(before) → \(after)")

        store.remove("starter_looks", from: resources)
        XCTAssertTrue(store.plugins.isEmpty)
        XCTAssertNil(EditCatalog.effect("look.starter_looks.teal_orange"))
    }

    func testShaderPackInstallsAsThirdPartyAndRenders() throws {
        let pack = try EditPluginSamples.writeStarterShaders(in: work)
        let plugin = try store.install(from: pack, into: resources)
        XCTAssertEqual(plugin.origin, .thirdParty, "a pack with a shader is code")
        XCTAssertEqual(plugin.specs.map(\.id), ["effect.starter_shaders.scanlines", "transition.starter_shaders.blocks"])
        let spec = try XCTUnwrap(EditCatalog.effect("effect.starter_shaders.scanlines"))
        XCTAssertEqual(spec.params.map(\.name), ["strength", "density"])
        XCTAssertThrowsError(try spec.validate(["strength": 5]), "manifest ranges are enforced")
        XCTAssertNotNil(EditCatalog.transition("transition.starter_shaders.blocks"))

        let context = EditEffectContext(canvas: CGRect(x: 0, y: 0, width: 64, height: 36), time: 0,
                                        plugin: { self.resources.pluginEffect?($0, $1, $2, $3) })
        let lined = EditEffectRenderer.apply("effect.starter_shaders.scanlines", params: ["strength": 1, "density": 7], to: gray(), context: context)
        let rows = Set((0..<36).map { pixel(lined, y: $0)[0] })
        XCTAssertGreaterThan(rows.count, 4, "the shader darkens some rows and not others")

        let red = CIImage(color: CIColor(red: 1, green: 0, blue: 0)).cropped(to: CGRect(x: 0, y: 0, width: 64, height: 36))
        let blue = CIImage(color: CIColor(red: 0, green: 0, blue: 1)).cropped(to: CGRect(x: 0, y: 0, width: 64, height: 36))
        let transition = EditTransition(type: "transition.starter_shaders.blocks", fromClipId: "a", toClipId: "b", duration: 1, params: ["count": 8])
        func blueShare(_ progress: Double) -> Int {
            let image = EditTransitionRenderer.render(transition, from: red, to: blue, progress: progress, canvas: CGRect(x: 0, y: 0, width: 64, height: 36), resources: resources)
            var count = 0
            for y in stride(from: 2, to: 36, by: 4) { for x in stride(from: 2, to: 64, by: 4) where pixel(image, x: x, y: y)[2] > 200 { count += 1 } }
            return count
        }
        XCTAssertEqual(blueShare(0), 0)
        XCTAssertGreaterThan(blueShare(0.5), 20)
        XCTAssertLessThan(blueShare(0.5), 124)
        XCTAssertEqual(blueShare(1), 144, "at the end only the new picture shows")
    }

    func testBrokenAndUnsafePacksAreRefusedWithAReason() throws {
        func pack(_ name: String, manifest: String, files: [String: String] = [:]) throws -> URL {
            let folder = work.appendingPathComponent("\(name).dcplugin")
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            try manifest.write(to: folder.appendingPathComponent("manifest.json"), atomically: true, encoding: .utf8)
            for (path, text) in files {
                let url = folder.appendingPathComponent(path)
                try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
                try text.write(to: url, atomically: true, encoding: .utf8)
            }
            return folder
        }
        func refusal(_ url: URL) -> String {
            do { _ = try store.install(from: url, into: resources); return "" } catch { return error.localizedDescription }
        }
        XCTAssertTrue(refusal(work.appendingPathComponent("nothing.zip")).contains(".dcplugin"))
        XCTAssertTrue(refusal(try pack("nojson", manifest: "{")).contains("not valid"))
        XCTAssertTrue(refusal(try pack("badid", manifest: #"{"id":"Bad Id","name":"X","version":"1","luts":[]}"#)).contains("lower-case"))
        XCTAssertTrue(refusal(try pack("empty", manifest: #"{"id":"empty","name":"Empty","version":"1"}"#)).contains("contains no"))
        XCTAssertTrue(refusal(try pack("escape", manifest: #"{"id":"escape","name":"Escape","version":"1","luts":[{"id":"a","title":"A","file":"../../secret.cube"}]}"#)).contains("outside the plug-in"))
        XCTAssertTrue(refusal(try pack("nolut", manifest: #"{"id":"nolut","name":"NoLut","version":"1","luts":[{"id":"a","title":"A","file":"a.cube"}]}"#, files: ["a.cube": "junk"])).contains("not a readable"))
        XCTAssertTrue(refusal(try pack("badshader", manifest: #"{"id":"badshader","name":"BadShader","version":"1","effects":[{"id":"a","title":"A","shader":"a.metal","function":"a"}]}"#, files: ["a.metal": "this is not metal"])).contains("did not compile"))
        XCTAssertTrue(refusal(try pack("badpreset", manifest: #"{"id":"badpreset","name":"BadPreset","version":"1","presets":[{"id":"a","title":"A","effects":[{"type":"effect.other.thing"}]}]}"#)).contains("not a built-in effect"))
        XCTAssertTrue(refusal(try pack("badrange", manifest: #"{"id":"badrange","name":"BadRange","version":"1","presets":[{"id":"a","title":"A","effects":[{"type":"blur.gaussian","params":{"radius":50}}]}]}"#)).contains("maximum"))
        XCTAssertTrue(store.plugins.isEmpty, "nothing refused was installed")
        XCTAssertTrue(EditCatalog.installed.isEmpty)
    }
}
