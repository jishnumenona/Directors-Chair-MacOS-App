// DC-0137 Editor: the in-app MCP server, driven the way Claude Code drives
// it — JSON-RPC over HTTP on localhost with a bearer token.

import AVFoundation
import XCTest
@testable import DirectorsChairCore
@testable import DirectorsChairServices

@MainActor
final class EditorMCPServerTests: XCTestCase {
    private var folder: URL!
    private var session: EditSession!
    private var host: EditorToolHost!
    private var server: EditorMCPServer!
    private var activity: [EditorToolActivity] = []
    private let token = String(repeating: "ab", count: 32)
    private static var nextPort: UInt16 = 47_900 + UInt16(ProcessInfo.processInfo.processIdentifier % 400)

    override func setUp() async throws {
        folder = FileManager.default.temporaryDirectory.appendingPathComponent("edit-mcp-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        var document = EditDocument(name: "MCP")
        document.settings = EditSettings(width: 320, height: 180)
        session = EditSession(document: document, fileURL: EditSession.fileURL(inProject: folder), projectFolder: folder)
        host = EditorToolHost(session: session)
        activity = []
        host.onActivity = { [weak self] in self?.activity.append($0) }
        server = EditorMCPServer(host: host, token: token)
        // A fresh port range per test: a just-stopped listener may still hold the last one.
        EditorMCPServerTests.nextPort += 11
        server.start(preferredPort: EditorMCPServerTests.nextPort)
        XCTAssertTrue(server.isRunning, server.lastError ?? "")
    }

    override func tearDown() async throws {
        server.stop()
        try? FileManager.default.removeItem(at: folder)
    }

    // MARK: Helpers

    private func post(_ body: EditValue, token: String? = nil, headers: [String: String] = [:], path: String = "/mcp") async throws -> (Int, EditValue) {
        var request = URLRequest(url: URL(string: "http://127.0.0.1:\(server.port)\(path)")!)
        request.httpMethod = "POST"
        request.httpBody = body.data()
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        if let token = token ?? Optional(self.token), !token.isEmpty { request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization") }
        for (name, value) in headers { request.setValue(value, forHTTPHeaderField: name) }
        let (data, response) = try await URLSession.shared.data(for: request)
        let status = (response as! HTTPURLResponse).statusCode
        return (status, data.isEmpty ? .null : (try EditValue.parse(data)))
    }

    private var nextId = 0

    /// Calls a tool; returns (result JSON or error text, isError, image count).
    private func call(_ tool: String, _ arguments: EditValue = .object([:])) async throws -> (EditValue, Bool, Int) {
        nextId += 1
        let (status, reply) = try await post(["jsonrpc": "2.0", "id": .number(Double(nextId)), "method": "tools/call",
                                              "params": ["name": .string(tool), "arguments": arguments]])
        XCTAssertEqual(status, 200)
        let content = reply["result"]?["content"]?.arrayValue ?? []
        let text = content.first { $0["type"]?.stringValue == "text" }?["text"]?.stringValue ?? ""
        let images = content.filter { $0["type"]?.stringValue == "image" }
        for image in images {
            XCTAssertNotNil(Data(base64Encoded: image["data"]?.stringValue ?? ""), "image content is base64")
            XCTAssertEqual(image["mimeType"]?.stringValue, "image/jpeg")
        }
        let isError = reply["result"]?["isError"]?.boolValue ?? true
        return ((try? EditValue.parse(Data(text.utf8))) ?? .string(text), isError, images.count)
    }

    private func writeStill(_ name: String) throws -> URL {
        let url = folder.appendingPathComponent(name)
        let context = CGContext(data: nil, width: 320, height: 180, bitsPerComponent: 8, bytesPerRow: 0,
                                space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        context.setFillColor(CGColor(srgbRed: 0.9, green: 0.4, blue: 0.1, alpha: 1))
        context.fill(CGRect(x: 0, y: 0, width: 320, height: 180))
        try EditRenderer.png(context.makeImage()!).write(to: url)
        return url
    }

    // MARK: Protocol

    func testInitializeNegotiatesAVersionAndSendsInstructions() async throws {
        let (status, reply) = try await post(["jsonrpc": "2.0", "id": 1, "method": "initialize", "params": [
            "protocolVersion": "2025-06-18", "capabilities": [:], "clientInfo": ["name": "claude-code", "version": "2.1.337"]]])
        XCTAssertEqual(status, 200)
        XCTAssertEqual(reply["result"]?["protocolVersion"]?.stringValue, "2025-06-18")
        XCTAssertEqual(reply["result"]?["serverInfo"]?["name"]?.stringValue, "directorschair")
        let instructions = reply["result"]?["instructions"]?.stringValue ?? ""
        XCTAssertTrue(instructions.contains("timeline_get_state"))
        XCTAssertLessThan(instructions.count, 4096, "clients truncate longer instructions")
        XCTAssertEqual(server.clients.first?.name, "claude-code", "\(reply) \(server.clients)")
        let unknown = try await post(["jsonrpc": "2.0", "id": 2, "method": "initialize", "params": ["protocolVersion": "1999-01-01"]])
        XCTAssertEqual(unknown.1["result"]?["protocolVersion"]?.stringValue, EditorMCPServer.supportedProtocols[0])
        let notification = try await post(["jsonrpc": "2.0", "method": "notifications/initialized"])
        XCTAssertEqual(notification.0, 202, "notifications get no body")
        let ping = try await post(["jsonrpc": "2.0", "id": 3, "method": "ping"])
        XCTAssertNotNil(ping.1["result"])
        let missing = try await post(["jsonrpc": "2.0", "id": 4, "method": "nope/nothing"])
        XCTAssertEqual(missing.1["error"]?["code"]?.intValue, -32601)
    }

    func testTheServerRefusesStrangers() async throws {
        let wrong = try await post(["jsonrpc": "2.0", "id": 1, "method": "ping"], token: String(repeating: "0", count: 64))
        XCTAssertEqual(wrong.0, 401)
        var request = URLRequest(url: URL(string: "http://127.0.0.1:\(server.port)/mcp")!)
        request.httpMethod = "POST"
        request.httpBody = Data("{}".utf8)
        let (_, anonymous) = try await URLSession.shared.data(for: request)
        XCTAssertEqual((anonymous as! HTTPURLResponse).statusCode, 401, "no token, no entry")
        let web = try await post(["jsonrpc": "2.0", "id": 1, "method": "ping"], headers: ["Origin": "https://evil.example"])
        XCTAssertEqual(web.0, 403, "a web page's origin is refused even with the token")
        let elsewhere = try await post(["jsonrpc": "2.0", "id": 1, "method": "ping"], path: "/other")
        XCTAssertEqual(elsewhere.0, 404)
        let garbage = try await post(.string("not an object"))
        XCTAssertNotEqual(garbage.0, 200 + 1000)
    }

    func testToolListIsValidAndComplete() async throws {
        let (_, reply) = try await post(["jsonrpc": "2.0", "id": 1, "method": "tools/list"])
        let tools = reply["result"]?["tools"]?.arrayValue ?? []
        XCTAssertEqual(tools.count, EditCatalog.operations.count + EditorToolHost.hostSpecs.count)
        let names = tools.compactMap { $0["name"]?.stringValue }
        XCTAssertEqual(names.count, Set(names).count)
        for tool in tools {
            let name = tool["name"]?.stringValue ?? ""
            XCTAssertTrue(name.range(of: "^[a-z_]+$", options: .regularExpression) != nil, name)
            XCTAssertLessThan("mcp__directorschair__\(name)".count, 64)
            XCTAssertEqual(tool["inputSchema"]?["type"]?.stringValue, "object", name)
            XCTAssertFalse((tool["description"]?.stringValue ?? "").isEmpty, name)
        }
        for required in ["timeline_get_state", "timeline_apply_edits", "clip_insert", "clip_trim", "clip_split", "transform_resize",
                         "motion_zoom", "motion_pan", "motion_tilt", "transform_rotate", "render_frame", "export_movie", "undo"] {
            XCTAssertTrue(names.contains(required), required)
        }
        let state = tools.first { $0["name"]?.stringValue == "timeline_get_state" }
        XCTAssertEqual(state?["annotations"]?["readOnlyHint"]?.boolValue, true)
        XCTAssertEqual(state?["_meta"]?["anthropic/alwaysLoad"]?.boolValue, true)
        let trim = tools.first { $0["name"]?.stringValue == "clip_trim" }
        XCTAssertEqual(trim?["annotations"]?["readOnlyHint"]?.boolValue, false)
        XCTAssertEqual(trim?["inputSchema"]?["required"]?.arrayValue?.compactMap(\.stringValue).sorted(), ["clipId", "edge"])
    }

    // MARK: Editing through the server

    func testAnAgentCanImportAssembleLookAndUndo() async throws {
        _ = try await post(["jsonrpc": "2.0", "id": 0, "method": "initialize", "params": ["clientInfo": ["name": "claude-code"]]])
        let still = try writeStill("card.png")
        let imported = try await call("source_import", ["path": .string(still.path), "role": "still"])
        XCTAssertFalse(imported.1, "\(imported.0)")
        let sourceId = try XCTUnwrap(imported.0["source"]?["id"]?.stringValue)
        XCTAssertEqual(imported.0["source"]?["path"]?.stringValue, "card.png", "a file inside the project is referenced, not copied")

        let batch = try await call("timeline_apply_edits", ["label": "Open on the card", "edits": [
            ["tool": "clip_insert", "args": ["sourceId": .string(sourceId), "duration": 3]],
            ["tool": "clip_add_title", "args": ["text": "ONE", "at": 0.5, "duration": 2, "fontSize": 0.3]]
        ]])
        XCTAssertFalse(batch.1, "\(batch.0)")
        XCTAssertEqual(batch.0["results"]?.arrayValue?.count, 2)
        XCTAssertEqual(session.document.clipCount, 2)
        XCTAssertEqual(session.changes.last?.actor, "claude")
        XCTAssertEqual(session.changes.last?.label, "Open on the card")

        let frame = try await call("render_frame", ["time": 1])
        XCTAssertFalse(frame.1, "\(frame.0)")
        XCTAssertEqual(frame.2, 1, "the frame comes back as an image the agent can look at")
        XCTAssertEqual(frame.0["timecode"]?.stringValue, "00:00:01:00")
        let sheet = try await call("render_contact_sheet", ["count": 4])
        XCTAssertEqual(sheet.2, 1)
        XCTAssertEqual(sheet.0["frames"]?.intValue, 4)
        let look = try await call("source_view", ["sourceId": .string(sourceId)])
        XCTAssertEqual(look.2, 1)

        let check = try await call("timeline_check")
        XCTAssertEqual(check.0["ok"]?.boolValue, true)

        let undone = try await call("undo")
        XCTAssertEqual(undone.0["undid"]?.stringValue, "Open on the card")
        XCTAssertEqual(session.document.clipCount, 0, "one undo reverses the whole batch")

        // Saved to the project as it goes.
        XCTAssertTrue(FileManager.default.fileExists(atPath: EditSession.fileURL(inProject: folder).path))
        // And every call was reported for the Live tab.
        XCTAssertEqual(activity.map(\.tool), ["source_import", "timeline_apply_edits", "render_frame", "render_contact_sheet", "source_view", "timeline_check", "undo"])
        XCTAssertTrue(activity.allSatisfy { $0.ok && $0.actor == "claude" })
        XCTAssertNotNil(activity[2].image)
        XCTAssertEqual(server.clients.first?.calls, 7)
    }

    func testRefusalsComeBackAsToolResultsThatSayWhatToFix() async throws {
        let missing = try await call("clip_trim", ["clipId": "clip_nope", "edge": "end", "delta": 1])
        XCTAssertTrue(missing.1)
        XCTAssertTrue(missing.0.stringValue?.contains("timeline_get_state") == true, "\(missing.0)")
        let empty = try await call("render_frame", ["time": 1])
        XCTAssertTrue(empty.1)
        XCTAssertTrue(empty.0.stringValue?.contains("empty") == true)
        let badBatch = try await call("timeline_apply_edits", ["edits": [["tool": "export_movie"]]])
        XCTAssertTrue(badBatch.1)
        XCTAssertTrue(badBatch.0.stringValue?.contains("not a timeline edit") == true)
        let noFile = try await call("source_import", ["path": "/nowhere/at/all.mov"])
        XCTAssertTrue(noFile.1)
        XCTAssertEqual(activity.filter { !$0.ok }.count, 4)
        let (_, unknown) = try await post(["jsonrpc": "2.0", "id": 9, "method": "tools/call", "params": ["name": "rm_rf"]])
        XCTAssertEqual(unknown["error"]?["code"]?.intValue, -32602)
    }

    func testTheUserCanPauseAgentControl() async throws {
        server.acceptsCalls = false
        let paused = try await call("timeline_get_state")
        XCTAssertTrue(paused.1)
        XCTAssertTrue(paused.0.stringValue?.contains("paused") == true)
        server.acceptsCalls = true
        let resumed = try await call("timeline_get_state")
        XCTAssertFalse(resumed.1)
    }

    func testImportCopiesOutsideFilesIntoTheProject() async throws {
        let outside = FileManager.default.temporaryDirectory.appendingPathComponent("outside-\(UUID().uuidString).png")
        defer { try? FileManager.default.removeItem(at: outside) }
        try FileManager.default.copyItem(at: try writeStill("seed.png"), to: outside)
        let imported = try await call("source_import", ["path": .string(outside.path)])
        XCTAssertEqual(imported.0["source"]?["path"]?.stringValue, "assets/editor/imports/\(outside.lastPathComponent)")
        XCTAssertTrue(FileManager.default.fileExists(atPath: folder.appendingPathComponent("assets/editor/imports/\(outside.lastPathComponent)").path))
        let again = try await call("source_import", ["path": .string(outside.path)])
        XCTAssertEqual(again.0["source"]?["id"], imported.0["source"]?["id"], "importing the same file twice gives the same source")
        XCTAssertEqual(session.document.sources.filter { $0.path.contains(outside.lastPathComponent) }.count, 1)
    }

    func testConfigurationForClaudeCode() throws {
        let configuration = EditorMCPConfiguration(port: 47_823, token: "tok")
        let parsed = try EditValue.parse(Data(configuration.claudeConfigJSON.utf8))
        XCTAssertEqual(parsed["mcpServers"]?["directorschair"]?["type"]?.stringValue, "http")
        XCTAssertEqual(parsed["mcpServers"]?["directorschair"]?["url"]?.stringValue, "http://127.0.0.1:47823/mcp")
        XCTAssertEqual(parsed["mcpServers"]?["directorschair"]?["headers"]?["Authorization"]?.stringValue, "Bearer tok")
        XCTAssertTrue(configuration.terminalCommand.hasPrefix("claude mcp add --transport http directorschair http://127.0.0.1:47823/mcp"))
        let stored = EditorMCPConfiguration.storedToken(directory: folder)
        XCTAssertEqual(stored.count, 64)
        XCTAssertEqual(EditorMCPConfiguration.storedToken(directory: folder), stored, "the token is kept between launches")
        let permissions = try FileManager.default.attributesOfItem(atPath: folder.appendingPathComponent("mcp-token").path)[.posixPermissions] as? NSNumber
        XCTAssertEqual(permissions?.intValue, 0o600)
    }

    func testThePreviewFollowsTheSession() async throws {
        let engine = EditEngine(session: session)
        engine.previewScale = 0.5
        await engine.waitUntilCurrent()
        XCTAssertEqual(engine.duration, 0)
        let still = try writeStill("live.png")
        let liveHost = EditorToolHost(session: session, engine: engine)
        let imported = await liveHost.importFiles([still])
        _ = await liveHost.call("clip_insert", arguments: ["sourceId": .string(imported[0].id), "duration": 2], actor: "claude")
        await engine.waitUntilCurrent()
        XCTAssertEqual(engine.duration, 2, accuracy: 0.001, "a new clip shows up in the preview")
        XCTAssertNotNil(engine.player.currentItem?.videoComposition)
        let item = engine.player.currentItem
        _ = await liveHost.call("color_grade", arguments: ["clipId": .string(session.document.videoTracks[0].clips[0].id), "exposure": 1], actor: "claude")
        await engine.waitUntilCurrent()
        XCTAssertTrue(engine.player.currentItem === item, "a look-only change keeps the playing item")
        _ = await liveHost.call("playhead_set", arguments: ["time": 1.5], actor: "claude")
        XCTAssertEqual(engine.currentTime, 1.5, accuracy: 0.001)
        _ = await liveHost.call("clip_trim", arguments: ["clipId": .string(session.document.videoTracks[0].clips[0].id), "edge": "end", "delta": -1], actor: "claude")
        await engine.waitUntilCurrent()
        XCTAssertFalse(engine.player.currentItem === item, "a timing change rebuilds the item")
        XCTAssertEqual(engine.duration, 1, accuracy: 0.001)
    }
}
