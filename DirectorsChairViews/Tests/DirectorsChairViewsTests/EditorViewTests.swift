// DC-0137 Editor: the three tabs lay out and draw from a real workspace.
// With DC_EDITOR_SHOTS=<folder> the test also writes a PNG of each tab.

import AppKit
import SwiftUI
import XCTest
@testable import DirectorsChairCore
@testable import DirectorsChairServices
@testable import DirectorsChairViews

@MainActor
final class EditorViewTests: XCTestCase {
    private var folder: URL!

    override func setUp() async throws {
        folder = FileManager.default.temporaryDirectory.appendingPathComponent("editor-view-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    }

    override func tearDown() async throws {
        EditCatalog.installed = []
        EditCatalog.presetEffects = [:]
        try? FileManager.default.removeItem(at: folder)
    }

    private func still(_ name: String, _ r: CGFloat, _ g: CGFloat, _ b: CGFloat) throws -> URL {
        let url = folder.appendingPathComponent(name)
        let context = CGContext(data: nil, width: 640, height: 360, bitsPerComponent: 8, bytesPerRow: 0,
                                space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        context.setFillColor(CGColor(srgbRed: r, green: g, blue: b, alpha: 1))
        context.fill(CGRect(x: 0, y: 0, width: 640, height: 360))
        context.setFillColor(CGColor(srgbRed: 1, green: 1, blue: 1, alpha: 0.5))
        context.fillEllipse(in: CGRect(x: 240, y: 100, width: 160, height: 160))
        try EditRenderer.png(context.makeImage()!).write(to: url)
        return url
    }

    private func makeWorkspace() async throws -> EditorWorkspace {
        let workspace = EditorWorkspace(projectFolder: folder, projectName: "The Keeper's Light",
                                        connection: ClaudeConnectionModel(),
                                        plugins: EditPluginStore(folder: folder.appendingPathComponent("plugins")), startServer: false)
        let added = await workspace.importFiles([try still("lighthouse.png", 0.15, 0.3, 0.6), try still("storm.png", 0.25, 0.25, 0.3),
                                                 try still("dawn.png", 0.9, 0.55, 0.2)], role: "still")
        var sources = workspace.session.document.sources
        sources[0].context = ["sceneNumber": "1", "scene": "The lamp room", "shot": "3", "shotType": "Wide", "take": "2", "rating": "Circle"]
        sources[1].context = ["sceneNumber": "1", "scene": "The lamp room", "shot": "4", "shotType": "Close-up", "take": "1", "rating": "NG"]
        sources[2].context = ["sceneNumber": "2", "scene": "Morning after", "shot": "1", "shotType": "Wide"]
        sources.append(EditSource(id: "txt_1", kind: .text, name: "Scene 1: The lamp room", role: "script", origin: "scene",
                                  context: ["sceneNumber": "1", "scene": "The lamp room"],
                                  text: "The keeper climbs the last stairs.\nKEEPER: She'll hold till morning."))
        workspace.session.upsertSources(sources)
        workspace.noteUser("Open on the lighthouse, cut to the storm, then dawn. Add a title and a slow push in.")
        workspace.ingest(.text("I'll assemble the three shots, then add the title and the push in."))
        _ = await workspace.host.call("timeline_apply_edits", arguments: ["label": "Assemble", "edits": [
            ["tool": "clip_insert", "args": ["sourceId": .string(added[0].id), "duration": 3]],
            ["tool": "clip_insert", "args": ["sourceId": .string(added[1].id), "duration": 2]],
            ["tool": "clip_insert", "args": ["sourceId": .string(added[2].id), "duration": 3]]
        ]], actor: "claude")
        let first = workspace.session.document.videoTracks[0].clips[0].id
        _ = await workspace.host.call("motion_zoom", arguments: ["clipId": .string(first), "to": 1.15], actor: "claude")
        _ = await workspace.host.call("color_grade", arguments: ["clipId": .string(first), "temperature": 20], actor: "claude")
        _ = await workspace.host.call("clip_add_title", arguments: ["text": "THE KEEPER'S LIGHT", "at": 0.5, "duration": 2.5], actor: "claude")
        _ = await workspace.host.call("transition_add", arguments: ["clipId": .string(first), "edge": "start", "duration": 1], actor: "claude")
        _ = await workspace.host.call("render_frame", arguments: ["time": 1.5, "width": 480], actor: "claude")
        _ = await workspace.host.call("clip_trim", arguments: ["clipId": "clip_missing", "edge": "end", "delta": 1], actor: "claude")
        workspace.ingest(.finished(isError: false, text: "Done.", costUSD: 0.21, turns: 7, seconds: 19, sessionId: ""))
        await workspace.engine.waitUntilCurrent()
        return workspace
    }

    /// Lays a view out in an off-screen window and returns its picture.
    private func render<V: View>(_ view: V, width: CGFloat = 1440, height: CGFloat = 860) -> NSBitmapImageRep? {
        let hosting = NSHostingView(rootView: view.frame(width: width, height: height))
        hosting.frame = NSRect(x: 0, y: 0, width: width, height: height)
        let window = NSWindow(contentRect: hosting.frame, styleMask: [.borderless], backing: .buffered, defer: false)
        window.contentView = hosting
        hosting.layoutSubtreeIfNeeded()
        RunLoop.main.run(until: Date().addingTimeInterval(0.6))
        hosting.layoutSubtreeIfNeeded()
        guard let rep = hosting.bitmapImageRepForCachingDisplay(in: hosting.bounds) else { return nil }
        hosting.cacheDisplay(in: hosting.bounds, to: rep)
        return rep
    }

    private func save(_ rep: NSBitmapImageRep?, _ name: String) {
        guard let rep, let out = ProcessInfo.processInfo.environment["DC_EDITOR_SHOTS"] else { return }
        try? FileManager.default.createDirectory(atPath: out, withIntermediateDirectories: true)
        try? rep.representation(using: .png, properties: [:])?.write(to: URL(fileURLWithPath: out).appendingPathComponent(name))
    }

    func testTheThreeTabsDrawFromAWorkspace() async throws {
        let workspace = try await makeWorkspace()
        XCTAssertEqual(workspace.feed.map(\.kind), [.user, .claude, .tool, .tool, .tool, .tool, .tool, .tool, .tool, .result])
        XCTAssertEqual(workspace.feed.filter { !$0.ok }.count, 1, "the refused trim is shown as refused")
        XCTAssertNotNil(workspace.feed.first { $0.tool == "render_frame" }?.image, "the frame Claude looked at is in the feed")
        XCTAssertEqual(workspace.referencedSourceIds.count, 3, "the sources Claude used are remembered for the context card")
        _ = try workspace.plugins.install(from: EditPluginSamples.writeStarterLooks(in: folder), into: workspace.engine.resources)

        for tab in EditorSection.allCases {
            let view = EditorView(workspace: workspace, initialTab: tab, onOpenClaudeSettings: {}, onRescanProject: {})
            let rep = render(view)
            XCTAssertNotNil(rep, tab.rawValue)
            XCTAssertEqual(rep?.pixelsWide ?? 0 > 0, true)
            save(rep, "editor-\(tab.rawValue).png")
        }
        let settings = ClaudeConnectionSettingsView(connection: workspace.connection)
        save(render(settings, width: 700, height: 620), "editor-settings.png")
    }

    func testTabsAndFormatting() {
        XCTAssertEqual(EditorSection.allCases.map(\.title), ["Live", "Sources", "Tools"])
        XCTAssertEqual(EditorFormat.duration(EditClock.ticks(seconds: 4.5)), "0:04.5")
        XCTAssertEqual(EditorFormat.duration(EditClock.ticks(seconds: 83)), "1:23")
        XCTAssertEqual(EditorFormat.duration(0), "0:00")
        XCTAssertEqual(EditorFormat.roleTitle("sfx"), "Sound effects")
        XCTAssertEqual(EditorFormat.roleTitle(""), "Other")
        XCTAssertLessThan(EditorSourcesTab.roleOrder("footage"), EditorSourcesTab.roleOrder("script"))
        // Every built-in tool's category has a place in the Tools tab's order.
        let categories = Set((EditCatalog.operations + EditorToolHost.hostSpecs + EditCatalog.effects + EditCatalog.transitions).map(\.category))
        XCTAssertTrue(categories.isSubset(of: Set(EditorToolsTab.categoryOrder)), "\(categories.subtracting(EditorToolsTab.categoryOrder))")
    }
}
