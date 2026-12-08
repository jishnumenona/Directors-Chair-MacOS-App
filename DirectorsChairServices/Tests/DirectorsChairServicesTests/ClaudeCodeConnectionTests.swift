// DC-0137 Editor: the Claude Code connection — reading its event stream,
// building its launch line, and (opt-in) a real session editing a timeline.

import XCTest
@testable import DirectorsChairCore
@testable import DirectorsChairServices

@MainActor
final class ClaudeCodeConnectionTests: XCTestCase {
    func testStreamLinesBecomeEvents() {
        let initLine = #"{"type":"system","subtype":"init","session_id":"abc","model":"claude-x","tools":["Read","mcp__directorschair__clip_trim","mcp__directorschair__undo"],"mcp_servers":[{"name":"directorschair","status":"connected"}]}"#
        XCTAssertEqual(ClaudeEvent.parse(line: initLine), [.started(sessionId: "abc", model: "claude-x", editorConnected: true, toolCount: 2)])
        let failed = #"{"type":"system","subtype":"init","session_id":"abc","model":"m","tools":[],"mcp_servers":[{"name":"directorschair","status":"failed"}]}"#
        XCTAssertEqual(ClaudeEvent.parse(line: failed), [.started(sessionId: "abc", model: "m", editorConnected: false, toolCount: 0)])

        let delta = #"{"type":"stream_event","event":{"type":"content_block_delta","index":0,"delta":{"type":"text_delta","text":"Trimming "}}}"#
        XCTAssertEqual(ClaudeEvent.parse(line: delta), [.textDelta("Trimming ")])
        let thinking = #"{"type":"stream_event","event":{"type":"content_block_delta","delta":{"type":"thinking_delta","thinking":"hmm"}}}"#
        XCTAssertEqual(ClaudeEvent.parse(line: thinking), [])

        let assistant = #"{"type":"assistant","message":{"role":"assistant","content":[{"type":"text","text":"I'll trim it."},{"type":"tool_use","id":"tu1","name":"mcp__directorschair__clip_trim","input":{"clipId":"c1","edge":"end","delta":-1}}]}}"#
        XCTAssertEqual(ClaudeEvent.parse(line: assistant), [
            .text("I'll trim it."),
            .toolUse(id: "tu1", name: "mcp__directorschair__clip_trim", input: ["clipId": "c1", "edge": "end", "delta": -1])
        ])
        XCTAssertEqual(ClaudeEvent.editorTool("mcp__directorschair__clip_trim"), "clip_trim")
        XCTAssertNil(ClaudeEvent.editorTool("Read"))

        let result = #"{"type":"user","message":{"role":"user","content":[{"type":"tool_result","tool_use_id":"tu1","is_error":false,"content":[{"type":"text","text":"{\"ok\":true}"},{"type":"image","source":{}}]}]}}"#
        XCTAssertEqual(ClaudeEvent.parse(line: result), [.toolResult(id: "tu1", isError: false, text: "{\"ok\":true} [image]")])

        let done = #"{"type":"result","subtype":"success","is_error":false,"result":"Done.","total_cost_usd":0.0421,"num_turns":3,"duration_ms":8200,"session_id":"abc","permission_denials":[{"tool_name":"Bash"}]}"#
        XCTAssertEqual(ClaudeEvent.parse(line: done), [
            .notice("Claude tried to use Bash outside the Editor and was not allowed."),
            .finished(isError: false, text: "Done.", costUSD: 0.0421, turns: 3, seconds: 8.2, sessionId: "abc")
        ])
        let broke = #"{"type":"result","subtype":"error_max_turns","is_error":true,"session_id":"abc"}"#
        if case .finished(let isError, let text, _, _, _, _)? = ClaudeEvent.parse(line: broke).first {
            XCTAssertTrue(isError)
            XCTAssertEqual(text, "error_max_turns")
        } else { XCTFail("no finished event") }

        // Sub-agent chatter, unknown types and noise are ignored.
        XCTAssertEqual(ClaudeEvent.parse(line: #"{"type":"assistant","parent_tool_use_id":"x","message":{"content":[{"type":"text","text":"sub"}]}}"#), [])
        XCTAssertEqual(ClaudeEvent.parse(line: #"{"type":"something_new","payload":1}"#), [])
        XCTAssertEqual(ClaudeEvent.parse(line: "not json"), [])
        XCTAssertEqual(ClaudeEvent.parse(line: ""), [])
    }

    func testLaunchLineUsesTheEditorServerAndTheUsersLogin() throws {
        let mcp = EditorMCPConfiguration(port: 47_823, token: "tok")
        let fresh = ClaudeCodeSession.arguments(mcp: mcp, resume: nil, sessionId: "11111111-2222-3333-4444-555555555555", model: nil, systemPrompt: "P")
        XCTAssertEqual(fresh.first, "-p")
        for flag in ["--input-format", "--output-format", "--verbose", "--include-partial-messages", "--strict-mcp-config"] {
            XCTAssertTrue(fresh.contains(flag), flag)
        }
        XCTAssertFalse(fresh.contains("--bare"), "bare mode would skip the user's login")
        XCTAssertFalse(fresh.contains("--dangerously-skip-permissions"))
        let config = try EditValue.parse(Data(fresh[fresh.firstIndex(of: "--mcp-config")! + 1].utf8))
        XCTAssertEqual(config["mcpServers"]?["directorschair"]?["url"]?.stringValue, "http://127.0.0.1:47823/mcp")
        XCTAssertEqual(fresh[fresh.firstIndex(of: "--allowedTools")! + 1], "mcp__directorschair")
        XCTAssertEqual(fresh[fresh.firstIndex(of: "--session-id")! + 1], "11111111-2222-3333-4444-555555555555")
        let resumed = ClaudeCodeSession.arguments(mcp: mcp, resume: "old", sessionId: "new", model: "sonnet", systemPrompt: "P")
        XCTAssertEqual(resumed[resumed.firstIndex(of: "--resume")! + 1], "old")
        XCTAssertFalse(resumed.contains("--session-id"))
        XCTAssertEqual(resumed[resumed.firstIndex(of: "--model")! + 1], "sonnet")

        setenv("ANTHROPIC_API_KEY", "sk-test", 1)
        defer { unsetenv("ANTHROPIC_API_KEY") }
        let environment = ClaudeCodeLocator.environment(path: "/custom/bin:/usr/bin")
        XCTAssertEqual(environment["ANTHROPIC_API_KEY"], "sk-test", "the user's own sign-in method must not be removed")
        XCTAssertNil(environment["CLAUDECODE"])
        XCTAssertEqual(environment["PATH"], "/custom/bin:/usr/bin")
    }

    func testVersionAndLoginParsing() {
        XCTAssertEqual(ClaudeCodeLocator.parseVersion("2.1.337 (Claude Code)\n"), "2.1.337")
        XCTAssertNil(ClaudeCodeLocator.parseVersion("command not found"))
        let login = ClaudeCodeLocator.parseLogin(#"{"loggedIn": true, "authMethod": "claude.ai", "loginExpiresAt": "2026-12-25T23:43:25.900Z"}"#, exitCode: 0)
        XCTAssertTrue(login.loggedIn)
        XCTAssertEqual(login.method, "claude.ai")
        XCTAssertNotNil(login.expires)
        XCTAssertFalse(ClaudeCodeLocator.parseLogin(#"{"loggedIn": false}"#, exitCode: 1).loggedIn)
        XCTAssertFalse(ClaudeCodeLocator.parseLogin("", exitCode: 1).loggedIn)
    }

    func testSessionIdIsRememberedPerProject() {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("claude-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: folder) }
        XCTAssertNil(ClaudeCodeSession.rememberedSession(inProject: folder))
        ClaudeCodeSession.remember(sessionId: "abc-123", inProject: folder)
        XCTAssertEqual(ClaudeCodeSession.rememberedSession(inProject: folder), "abc-123")
    }

    /// A real Claude Code session edits a real timeline through the real MCP
    /// server. Opt-in (it uses the Claude login on this Mac):
    ///   DC_EDITOR_LIVE_CLAUDE=1 swift test --filter testARealClaudeSessionEditsTheTimeline
    func testARealClaudeSessionEditsTheTimeline() async throws {
        try XCTSkipUnless(ProcessInfo.processInfo.environment["DC_EDITOR_LIVE_CLAUDE"] == "1", "set DC_EDITOR_LIVE_CLAUDE=1 to run against Claude Code")
        let status = await ClaudeCodeLocator.detect(customPath: nil)
        guard case .ready(let install, let login) = status else { return XCTFail("Claude Code is not installed and signed in: \(status)") }
        print("LIVE claude \(install.version) at \(install.executable.path), login \(login.method)")

        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("edit-live-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        for (name, color) in [("sunrise.png", (0.95, 0.55, 0.15)), ("ocean.png", (0.1, 0.35, 0.8))] {
            let context = CGContext(data: nil, width: 640, height: 360, bitsPerComponent: 8, bytesPerRow: 0,
                                    space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
            context.setFillColor(CGColor(srgbRed: color.0, green: color.1, blue: color.2, alpha: 1))
            context.fill(CGRect(x: 0, y: 0, width: 640, height: 360))
            try EditRenderer.png(context.makeImage()!).write(to: folder.appendingPathComponent(name))
        }
        var document = EditDocument(name: "Live")
        document.settings = EditSettings(width: 640, height: 360)
        let session = EditSession(document: document, fileURL: EditSession.fileURL(inProject: folder), projectFolder: folder)
        let host = EditorToolHost(session: session)
        _ = await host.importFiles([folder.appendingPathComponent("sunrise.png"), folder.appendingPathComponent("ocean.png")], role: "still")
        var calls: [EditorToolActivity] = []
        host.onActivity = { calls.append($0) }
        let server = EditorMCPServer(host: host, token: EditorMCPConfiguration.storedToken(directory: folder))
        server.start(preferredPort: 47_990)
        XCTAssertTrue(server.isRunning)
        defer { server.stop() }

        let claude = ClaudeCodeSession()
        var events: [ClaudeEvent] = []
        var finished: ClaudeEvent?
        claude.onEvent = { event in
            events.append(event)
            if case .finished = event { finished = event }
        }
        claude.start(install: install, workingDirectory: folder, mcp: server.configuration)
        claude.send("Build a 6 second edit: the sunrise still for 3 seconds, then the ocean still for 3 seconds. Add a slow zoom in on the sunrise, and a white title that says DAWN over the first 2 seconds. Look at a frame to check the title is visible, run the quality check, then tell me in one sentence what you made.")
        let deadline = Date().addingTimeInterval(240)
        while finished == nil, Date() < deadline, claude.state != .stopped("") {
            if case .stopped(let reason) = claude.state, !reason.isEmpty { XCTFail("Claude Code stopped: \(reason)"); break }
            try await Task.sleep(nanoseconds: 200_000_000)
        }
        claude.stop()

        guard case .finished(let isError, let text, let cost, let turns, let seconds, let id)? = finished else {
            return XCTFail("no result within the time limit; events: \(events.suffix(5))")
        }
        print("LIVE result isError=\(isError) turns=\(turns) seconds=\(seconds) cost=\(cost) session=\(id)\nLIVE said: \(text)")
        print("LIVE tool calls: \(calls.map { "\($0.tool)\($0.ok ? "" : " (refused: \($0.summary))")" })")
        XCTAssertFalse(isError, text)
        if case .started(_, _, let connected, let toolCount)? = events.first(where: { if case .started = $0 { return true }; return false }) {
            XCTAssertTrue(connected, "the Editor's MCP server attached")
            print("LIVE editor tools visible up front: \(toolCount)")
        } else { XCTFail("no init event") }

        let final = session.document
        print("LIVE timeline: \(EditOperations.state(final, EditArguments(nil, tool: "x")).jsonString())")
        XCTAssertEqual(EditClock.seconds(final.duration), 6, accuracy: 0.5)
        let picture = final.videoTracks.flatMap(\.clips).filter { $0.kind == .media }
        XCTAssertEqual(picture.count, 2)
        XCTAssertTrue(final.allClips.contains { $0.title?.text.uppercased().contains("DAWN") == true }, "the title exists")
        XCTAssertTrue(picture.first?.keyframes["transform.scale"] != nil, "the zoom is keyframed")
        XCTAssertTrue(calls.contains { $0.tool == "render_frame" || $0.tool == "render_contact_sheet" }, "Claude looked at its work")
        XCTAssertTrue(calls.contains { $0.tool == "timeline_check" })
        XCTAssertTrue(session.changes.contains { $0.actor == "claude" })
    }
}
