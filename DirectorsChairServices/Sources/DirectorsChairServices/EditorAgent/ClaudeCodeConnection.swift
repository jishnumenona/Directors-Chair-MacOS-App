// DirectorsChairServices/EditorAgent/ClaudeCodeConnection.swift
//
// DC-0137 Editor: the other direction — Directors Chair driving the Claude
// Code installed on this Mac. The app finds the user's `claude`, checks it is
// signed in, and runs it as a child process in print mode with stream-json in
// both directions, pointed at the Editor's MCP server. Each line Claude Code
// prints becomes a ClaudeEvent for the Live tab; each instruction the user
// types is written to its standard input.
//
// The app never handles a Claude credential: the child uses the login the
// user already has, and API-key variables are removed from its environment
// so that login — not a key — is what gets used.

import DirectorsChairCore
import Foundation

// MARK: - Finding Claude Code

public struct ClaudeCodeInstall: Equatable, Sendable {
    public let executable: URL
    public let version: String
    /// The login shell's PATH; npm installs need `node` from it.
    public let path: String
}

public struct ClaudeCodeLogin: Equatable, Sendable {
    public let loggedIn: Bool
    /// "claude.ai" for a subscription login, or an API provider name.
    public let method: String
    public let expires: Date?
}

public enum ClaudeCodeStatus: Equatable, Sendable {
    case unknown
    case checking
    case notInstalled
    case notLoggedIn(ClaudeCodeInstall)
    case ready(ClaudeCodeInstall, ClaudeCodeLogin)

    public var install: ClaudeCodeInstall? {
        switch self {
        case .notLoggedIn(let install), .ready(let install, _): return install
        default: return nil
        }
    }

    public var isReady: Bool {
        if case .ready = self { return true }
        return false
    }
}

public enum ClaudeCodeLocator {
    public static let customPathKey = "editor.claude.executablePath"

    /// Places Claude Code is commonly installed.
    public static var candidates: [String] {
        let home = NSHomeDirectory()
        return ["\(home)/.local/bin/claude", "\(home)/.claude/local/claude", "/opt/homebrew/bin/claude", "/usr/local/bin/claude"]
    }

    /// Runs a command and returns (exit code, standard output). Never throws.
    static func run(_ executable: String, _ arguments: [String], environment: [String: String]? = nil, timeout: TimeInterval = 15) async -> (Int32, String) {
        await withCheckedContinuation { continuation in
            DispatchQueue.global(qos: .userInitiated).async {
                let process = Process()
                process.executableURL = URL(fileURLWithPath: executable)
                process.arguments = arguments
                if let environment { process.environment = environment }
                let output = Pipe()
                process.standardOutput = output
                process.standardError = Pipe()
                process.standardInput = FileHandle.nullDevice
                do { try process.run() } catch { continuation.resume(returning: (-1, "")); return }
                let deadline = DispatchWorkItem { if process.isRunning { process.terminate() } }
                DispatchQueue.global().asyncAfter(deadline: .now() + timeout, execute: deadline)
                let data = output.fileHandleForReading.readDataToEndOfFile()
                process.waitUntilExit()
                deadline.cancel()
                continuation.resume(returning: (process.terminationStatus, String(decoding: data, as: UTF8.self)))
            }
        }
    }

    /// What the user's login shell knows: its PATH and where `claude` is.
    /// A Mac app started from the Dock does not inherit either.
    static func loginShell() async -> (path: String, claude: String?) {
        let shell = ProcessInfo.processInfo.environment["SHELL"] ?? "/bin/zsh"
        let (_, output) = await run(shell, ["-lic", "printf '__DC_PATH__%s\\n' \"$PATH\"; printf '__DC_CLAUDE__%s\\n' \"$(command -v claude)\""], timeout: 12)
        var path = ProcessInfo.processInfo.environment["PATH"] ?? "/usr/bin:/bin:/usr/sbin:/sbin"
        var claude: String?
        for line in output.split(whereSeparator: \.isNewline) {
            if line.hasPrefix("__DC_PATH__") { path = String(line.dropFirst("__DC_PATH__".count)) }
            if line.hasPrefix("__DC_CLAUDE__") {
                let found = String(line.dropFirst("__DC_CLAUDE__".count))
                if found.hasPrefix("/") { claude = found }
            }
        }
        return (path, claude)
    }

    /// The environment a Claude Code child runs in: the login shell's PATH,
    /// and the user's own sign-in settings left exactly as they are. Anthropic's
    /// terms say a product that runs Claude Code may not remove or restrict any
    /// of its sign-in methods, so an API key the user has set stays set. Only
    /// the markers of a parent Claude Code session are cleared, so this child
    /// starts as a session of its own.
    public static func environment(path: String) -> [String: String] {
        var environment = ProcessInfo.processInfo.environment
        environment["PATH"] = path
        for key in ["CLAUDECODE", "CLAUDE_CODE_ENTRYPOINT", "CLAUDE_CODE_SSE_PORT"] {
            environment[key] = nil
        }
        return environment
    }

    public static func parseVersion(_ output: String) -> String? {
        output.split(whereSeparator: { $0 == " " || $0.isNewline }).map(String.init)
            .first { $0.first?.isNumber == true && $0.contains(".") }
    }

    public static func parseLogin(_ output: String, exitCode: Int32) -> ClaudeCodeLogin {
        guard let start = output.firstIndex(of: "{"), let value = try? EditValue.parse(Data(output[start...].utf8)) else {
            return ClaudeCodeLogin(loggedIn: exitCode == 0, method: "", expires: nil)
        }
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return ClaudeCodeLogin(loggedIn: value["loggedIn"]?.boolValue ?? (exitCode == 0),
                               method: value["authMethod"]?.stringValue ?? "",
                               expires: value["loginExpiresAt"]?.stringValue.flatMap { formatter.date(from: $0) })
    }

    /// Finds Claude Code and checks its login.
    public static func detect(customPath: String? = UserDefaults.standard.string(forKey: customPathKey)) async -> ClaudeCodeStatus {
        let shell = await loginShell()
        var paths: [String] = []
        if let customPath, !customPath.isEmpty { paths.append((customPath as NSString).expandingTildeInPath) }
        if let found = shell.claude { paths.append(found) }
        paths += candidates
        let environment = environment(path: shell.path)
        for path in paths where FileManager.default.isExecutableFile(atPath: path) {
            let (code, output) = await run(path, ["--version"], environment: environment)
            guard code == 0, let version = parseVersion(output) else { continue }
            let install = ClaudeCodeInstall(executable: URL(fileURLWithPath: path), version: version, path: shell.path)
            let (authCode, authOutput) = await run(path, ["auth", "status"], environment: environment)
            let login = parseLogin(authOutput, exitCode: authCode)
            return login.loggedIn ? .ready(install, login) : .notLoggedIn(install)
        }
        return .notInstalled
    }
}

// MARK: - Events

/// One thing Claude Code reported while working.
public enum ClaudeEvent: Equatable, Sendable {
    /// The session is up: its id, model, and whether the Editor's tools attached.
    case started(sessionId: String, model: String, editorConnected: Bool, toolCount: Int)
    /// A piece of Claude's reply as it is being written.
    case textDelta(String)
    /// A complete paragraph of Claude's reply.
    case text(String)
    case toolUse(id: String, name: String, input: EditValue)
    case toolResult(id: String, isError: Bool, text: String)
    /// The turn ended.
    case finished(isError: Bool, text: String, costUSD: Double, turns: Int, seconds: Double, sessionId: String)
    /// Something worth showing that is not part of the reply (a retry, a denied tool).
    case notice(String)
    case userEcho(String)

    /// Turns one line of `--output-format stream-json` into events.
    /// Unknown message types are ignored: the format grows between versions.
    public static func parse(line: String) -> [ClaudeEvent] {
        guard let data = line.data(using: .utf8), let message = try? EditValue.parse(data),
              let type = message["type"]?.stringValue else { return [] }
        switch type {
        case "system":
            switch message["subtype"]?.stringValue {
            case "init":
                let servers = message["mcp_servers"]?.arrayValue ?? []
                let editor = servers.first { $0["name"]?.stringValue == EditorMCPConfiguration.serverName }
                let tools = message["tools"]?.arrayValue?.compactMap(\.stringValue) ?? []
                return [.started(sessionId: message["session_id"]?.stringValue ?? "", model: message["model"]?.stringValue ?? "",
                                 editorConnected: editor?["status"]?.stringValue == "connected",
                                 toolCount: tools.filter { $0.hasPrefix("mcp__\(EditorMCPConfiguration.serverName)__") }.count)]
            case "api_retry":
                return [.notice("Claude's service is busy; retrying.")]
            default:
                return []
            }
        case "stream_event":
            let event = message["event"]
            if event?["type"]?.stringValue == "content_block_delta", event?["delta"]?["type"]?.stringValue == "text_delta",
               let text = event?["delta"]?["text"]?.stringValue, !text.isEmpty {
                return [.textDelta(text)]
            }
            return []
        case "assistant":
            // Sub-agent messages carry a parent id; show only the main thread.
            if let parent = message["parent_tool_use_id"], !parent.isNull { return [] }
            return (message["message"]?["content"]?.arrayValue ?? []).compactMap { block in
                switch block["type"]?.stringValue {
                case "text":
                    guard let text = block["text"]?.stringValue, !text.isEmpty else { return nil }
                    return .text(text)
                case "tool_use":
                    return .toolUse(id: block["id"]?.stringValue ?? "", name: block["name"]?.stringValue ?? "", input: block["input"] ?? .object([:]))
                default:
                    return nil
                }
            }
        case "user":
            if let parent = message["parent_tool_use_id"], !parent.isNull { return [] }
            let content = message["message"]?["content"]
            if let text = content?.stringValue { return [.userEcho(text)] }
            return (content?.arrayValue ?? []).compactMap { block in
                switch block["type"]?.stringValue {
                case "tool_result":
                    var text = block["content"]?.stringValue ?? ""
                    if let parts = block["content"]?.arrayValue {
                        text = parts.map { $0["type"]?.stringValue == "text" ? ($0["text"]?.stringValue ?? "") : "[\($0["type"]?.stringValue ?? "content")]" }
                            .joined(separator: " ")
                    }
                    return .toolResult(id: block["tool_use_id"]?.stringValue ?? "", isError: block["is_error"]?.boolValue ?? false, text: text)
                case "text":
                    guard let text = block["text"]?.stringValue else { return nil }
                    return .userEcho(text)
                default:
                    return nil
                }
            }
        case "result":
            var events: [ClaudeEvent] = []
            for denial in message["permission_denials"]?.arrayValue ?? [] {
                events.append(.notice("Claude tried to use \(denial["tool_name"]?.stringValue ?? "a tool") outside the Editor and was not allowed."))
            }
            let isError = message["is_error"]?.boolValue ?? (message["subtype"]?.stringValue != "success")
            var text = message["result"]?.stringValue ?? ""
            if text.isEmpty, isError {
                text = (message["errors"]?.arrayValue?.compactMap(\.stringValue).joined(separator: " ")) ?? message["subtype"]?.stringValue ?? "The turn ended with an error."
            }
            events.append(.finished(isError: isError, text: text, costUSD: message["total_cost_usd"]?.doubleValue ?? 0,
                                    turns: message["num_turns"]?.intValue ?? 0,
                                    seconds: (message["duration_ms"]?.doubleValue ?? 0) / 1000,
                                    sessionId: message["session_id"]?.stringValue ?? ""))
            return events
        default:
            return []
        }
    }

    /// The tool's own name without the MCP prefix: "mcp__directorschair__clip_trim" → "clip_trim".
    public static func editorTool(_ name: String) -> String? {
        let prefix = "mcp__\(EditorMCPConfiguration.serverName)__"
        return name.hasPrefix(prefix) ? String(name.dropFirst(prefix.count)) : nil
    }
}

// MARK: - A running session

@MainActor
public final class ClaudeCodeSession: ObservableObject {
    public enum State: Equatable, Sendable {
        case idle
        case starting
        /// Waiting for an instruction.
        case ready
        /// Claude is working on a turn.
        case working
        case stopped(String)
    }

    @Published public private(set) var state: State = .idle
    @Published public private(set) var sessionId: String = ""
    @Published public private(set) var model: String = ""
    @Published public private(set) var editorConnected = false
    @Published public private(set) var totalCostUSD: Double = 0

    public var onEvent: ((ClaudeEvent) -> Void)?

    private var process: Process?
    private var input: FileHandle?
    private var buffer = Data()
    private var errorText = ""
    private var pendingMessages: [String] = []

    public init() {}

    public var isRunning: Bool { process?.isRunning ?? false }

    /// The arguments that run Claude Code as the Editor's agent.
    public static func arguments(mcp: EditorMCPConfiguration, resume: String?, sessionId: String, model: String?,
                                 systemPrompt: String) -> [String] {
        var arguments = ["-p", "--input-format", "stream-json", "--output-format", "stream-json", "--verbose",
                         "--include-partial-messages",
                         "--mcp-config", mcp.claudeConfigJSON, "--strict-mcp-config",
                         "--allowedTools", "mcp__\(EditorMCPConfiguration.serverName)",
                         "--disallowedTools", "Bash", "Edit", "Write", "NotebookEdit", "WebFetch", "WebSearch",
                         "--append-system-prompt", systemPrompt]
        if let resume, !resume.isEmpty { arguments += ["--resume", resume] } else { arguments += ["--session-id", sessionId] }
        if let model, !model.isEmpty { arguments += ["--model", model] }
        return arguments
    }

    public static let systemPrompt = """
    You are the editor inside Directors Chair, a filmmaking app. The person you are working with is watching the Editor's timeline and preview update live as you call tools, and reads what you write in a panel beside it. Do all editing through the directorschair tools; you cannot and need not touch files directly.

    Write to the person in short plain sentences: say what you are about to do, do it, then say what you did and what you checked. Never claim an edit looks right without rendering a frame or contact sheet and looking at it. If the brief is unclear, ask one question before a large edit.
    """

    /// Starts Claude Code. `resume` continues an earlier conversation.
    public func start(install: ClaudeCodeInstall, workingDirectory: URL, mcp: EditorMCPConfiguration,
                      resume: String? = nil, model: String? = nil, systemPrompt: String = ClaudeCodeSession.systemPrompt) {
        stop()
        state = .starting
        editorConnected = false
        buffer = Data()
        errorText = ""
        let fresh = UUID().uuidString.lowercased()
        sessionId = resume ?? fresh
        let process = Process()
        process.executableURL = install.executable
        process.arguments = ClaudeCodeSession.arguments(mcp: mcp, resume: resume, sessionId: fresh, model: model, systemPrompt: systemPrompt)
        process.environment = ClaudeCodeLocator.environment(path: install.path)
        process.currentDirectoryURL = workingDirectory
        let stdin = Pipe(), stdout = Pipe(), stderr = Pipe()
        process.standardInput = stdin
        process.standardOutput = stdout
        process.standardError = stderr
        stdout.fileHandleForReading.readabilityHandler = { [weak self] handle in
            let data = handle.availableData
            guard !data.isEmpty else { return }
            Task { @MainActor in self?.consume(data) }
        }
        stderr.fileHandleForReading.readabilityHandler = { [weak self] handle in
            let data = handle.availableData
            guard !data.isEmpty else { return }
            let text = String(decoding: data, as: UTF8.self)
            Task { @MainActor in self?.errorText = String(((self?.errorText ?? "") + text).suffix(2000)) }
        }
        process.terminationHandler = { [weak self] finished in
            let code = finished.terminationStatus
            Task { @MainActor in self?.ended(process: finished, code: code) }
        }
        do {
            try process.run()
        } catch {
            state = .stopped("Could not start Claude Code: \(error.localizedDescription)")
            return
        }
        self.process = process
        self.input = stdin.fileHandleForWriting
        // In stream-json input mode Claude Code reports nothing until the
        // first message arrives, so it is ready for one as soon as it runs.
        state = .ready
        for message in pendingMessages { write(message) }
        pendingMessages.removeAll()
    }

    /// Sends an instruction. During a turn it is queued by Claude Code and
    /// read when the current tool calls finish.
    public func send(_ text: String) {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        guard isRunning else { pendingMessages.append(trimmed); return }
        write(trimmed)
    }

    private func write(_ text: String) {
        let message: EditValue = ["type": "user", "message": ["role": "user", "content": [["type": "text", "text": .string(text)]]]]
        var data = message.data()
        data.append(0x0A)
        do {
            try input?.write(contentsOf: data)
            state = .working
        } catch {
            state = .stopped("Claude Code is no longer accepting input.")
        }
    }

    /// Stops the current turn but keeps the session.
    public func interrupt() {
        guard let process, process.isRunning, state == .working else { return }
        kill(process.processIdentifier, SIGINT)
    }

    public func stop() {
        guard let process else { return }
        process.terminationHandler = nil
        (process.standardOutput as? Pipe)?.fileHandleForReading.readabilityHandler = nil
        (process.standardError as? Pipe)?.fileHandleForReading.readabilityHandler = nil
        try? input?.close()
        if process.isRunning { process.terminate() }
        self.process = nil
        input = nil
        if state != .idle { state = .stopped("") }
    }

    private func consume(_ data: Data) {
        buffer.append(data)
        while let newline = buffer.firstIndex(of: 0x0A) {
            let line = String(decoding: buffer[buffer.startIndex..<newline], as: UTF8.self)
            buffer.removeSubrange(buffer.startIndex...newline)
            for event in ClaudeEvent.parse(line: line) { handle(event) }
        }
    }

    private func handle(_ event: ClaudeEvent) {
        switch event {
        case .started(let id, let model, let connected, _):
            if !id.isEmpty { sessionId = id }
            self.model = model
            editorConnected = connected
        case .finished(_, _, let cost, _, _, let id):
            if !id.isEmpty { sessionId = id }
            totalCostUSD = max(totalCostUSD, cost)
            state = .ready
        default:
            break
        }
        onEvent?(event)
    }

    private func ended(process finished: Process, code: Int32) {
        guard finished === process else { return }
        (finished.standardOutput as? Pipe)?.fileHandleForReading.readabilityHandler = nil
        (finished.standardError as? Pipe)?.fileHandleForReading.readabilityHandler = nil
        process = nil
        input = nil
        let detail = errorText.trimmingCharacters(in: .whitespacesAndNewlines)
        if code == 0 || code == 143 || code == 15 {
            state = .stopped("")
        } else {
            state = .stopped(detail.isEmpty ? "Claude Code stopped unexpectedly (code \(code))." : String(detail.suffix(400)))
        }
    }

    // MARK: Remembering the conversation per project

    public static func sessionFile(inProject folder: URL) -> URL {
        folder.appendingPathComponent("editor", isDirectory: true).appendingPathComponent("claude-session.json")
    }

    public static func rememberedSession(inProject folder: URL) -> String? {
        guard let data = try? Data(contentsOf: sessionFile(inProject: folder)), let value = try? EditValue.parse(data) else { return nil }
        return value["sessionId"]?.stringValue
    }

    public static func remember(sessionId: String, inProject folder: URL) {
        let file = sessionFile(inProject: folder)
        try? FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        let value: EditValue = ["sessionId": .string(sessionId), "savedAt": .string(ISO8601DateFormatter().string(from: Date()))]
        try? value.data(pretty: true).write(to: file, options: .atomic)
    }
}
