// DirectorsChairServices/EditorAgent/EditorWorkspace.swift
//
// DC-0137 Editor: everything one open project's Editor needs, held together.
// The workspace owns the edit session, the live preview, the tool host, the
// MCP server and the Claude Code session, and turns what they report into
// one feed the Live tab draws: the person's instructions, Claude's replies as
// they are written, each tool call with its result and any picture it
// returned. Tool calls from a Claude Code session the user runs in their own
// terminal arrive through the same server and show in the same feed.

import Combine
import DirectorsChairCore
import Foundation

public struct EditorFeedItem: Identifiable, Equatable, Sendable {
    public enum Kind: String, Sendable { case user, claude, tool, notice, result }

    public let id: Int
    public let date: Date
    public var kind: Kind
    /// The words: an instruction, a reply, a tool's title, a notice.
    public var text: String
    /// Secondary line: a tool's result or refusal, a turn's cost and time.
    public var detail: String
    public var ok: Bool
    /// A picture a tool returned (JPEG).
    public var image: Data?
    public var tool: String
    public var actor: String
    public var arguments: String
    /// True while Claude is still writing this reply.
    public var streaming: Bool
}

/// The Claude Code install and login on this Mac, shared by Settings and the Editor.
@MainActor
public final class ClaudeConnectionModel: ObservableObject {
    public static let shared = ClaudeConnectionModel()

    @Published public private(set) var status: ClaudeCodeStatus = .unknown
    @Published public var customPath: String {
        didSet { UserDefaults.standard.set(customPath, forKey: ClaudeCodeLocator.customPathKey) }
    }
    /// Where the Editor's MCP server is listening, once a project is open.
    @Published public var serverPort: UInt16 = 0
    @Published public var lastChecked: Date?

    public static let agentControlKey = "editor.agentControl.enabled"

    /// Whether agents may call the Editor's tools at all.
    public var agentControlEnabled: Bool {
        get { UserDefaults.standard.object(forKey: ClaudeConnectionModel.agentControlKey) as? Bool ?? true }
        set {
            UserDefaults.standard.set(newValue, forKey: ClaudeConnectionModel.agentControlKey)
            objectWillChange.send()
        }
    }

    public init() {
        customPath = UserDefaults.standard.string(forKey: ClaudeCodeLocator.customPathKey) ?? ""
    }

    public func refresh() async {
        status = .checking
        status = await ClaudeCodeLocator.detect(customPath: customPath.isEmpty ? nil : customPath)
        lastChecked = Date()
    }

    public var configuration: EditorMCPConfiguration {
        EditorMCPConfiguration(port: serverPort == 0 ? EditorMCPConfiguration.defaultPort : serverPort,
                               token: EditorMCPConfiguration.storedToken())
    }
}

@MainActor
public final class EditorWorkspace: ObservableObject {
    public let session: EditSession
    public let engine: EditEngine
    public let host: EditorToolHost
    public let server: EditorMCPServer
    public let claude = ClaudeCodeSession()
    public let plugins: EditPluginStore
    public let connection: ClaudeConnectionModel

    @Published public private(set) var feed: [EditorFeedItem] = []
    @Published public private(set) var isScanning = false
    /// Sources Claude looked at or used in this conversation, newest last.
    @Published public private(set) var referencedSourceIds: [String] = []
    @Published public private(set) var turnCount = 0
    @Published public var agentPaused = false {
        didSet { server.acceptsCalls = !agentPaused && connection.agentControlEnabled }
    }

    public let projectFolder: URL?
    private var counter = 0
    private var streamingItem: Int?
    private var resumedSession = false
    private var sawStart = false
    private var lastInstruction = ""
    private var cancellables: Set<AnyCancellable> = []

    public init(projectFolder: URL?, projectName: String, connection: ClaudeConnectionModel? = nil,
                plugins: EditPluginStore? = nil, startServer: Bool = true) {
        self.projectFolder = projectFolder
        let connection = connection ?? ClaudeConnectionModel.shared
        let plugins = plugins ?? EditPluginStore()
        self.connection = connection
        self.plugins = plugins
        if let projectFolder {
            session = EditSession.open(projectFolder: projectFolder, projectName: projectName)
        } else {
            session = EditSession(document: EditDocument(name: projectName.isEmpty ? "Edit" : projectName))
        }
        engine = EditEngine(session: session)
        // Reversed and two-channel copies not used for a month are cleared.
        Task.detached(priority: .utility) { EditProxyStore.prune() }
        host = EditorToolHost(session: session, engine: engine)
        server = EditorMCPServer(host: host, token: EditorMCPConfiguration.storedToken())
        plugins.reload(into: engine.resources)
        engine.resources.lutFolders = [plugins.folder]
        host.onActivity = { [weak self] activity in self?.record(activity) }
        claude.onEvent = { [weak self] event in self?.record(event) }
        // Republish the parts the views watch through the workspace.
        claude.objectWillChange.sink { [weak self] _ in self?.objectWillChange.send() }.store(in: &cancellables)
        claude.$state.sink { [weak self] state in
            Task { @MainActor in self?.recoverFromFailedResume(state) }
        }.store(in: &cancellables)
        server.objectWillChange.sink { [weak self] _ in self?.objectWillChange.send() }.store(in: &cancellables)
        plugins.objectWillChange.sink { [weak self] _ in self?.objectWillChange.send() }.store(in: &cancellables)
        if startServer, connection.agentControlEnabled {
            server.start()
            connection.serverPort = server.port
        }
        server.acceptsCalls = connection.agentControlEnabled
    }

    public func shutdown() {
        claude.stop()
        server.stop()
        engine.pause()
        session.save()
    }

    // MARK: Feed

    @discardableResult
    private func append(_ kind: EditorFeedItem.Kind, _ text: String, detail: String = "", ok: Bool = true, image: Data? = nil,
                        tool: String = "", actor: String = "", arguments: String = "", streaming: Bool = false) -> Int {
        counter += 1
        feed.append(EditorFeedItem(id: counter, date: Date(), kind: kind, text: text, detail: detail, ok: ok, image: image,
                                   tool: tool, actor: actor, arguments: arguments, streaming: streaming))
        if feed.count > 600 { feed.removeFirst(feed.count - 600) }
        return counter
    }

    private func closeStreaming() {
        if let id = streamingItem, let index = feed.firstIndex(where: { $0.id == id }) { feed[index].streaming = false }
        streamingItem = nil
    }

    private func record(_ activity: EditorToolActivity) {
        closeStreaming()
        var arguments = activity.arguments
        if case .object(var object) = arguments {
            object["requestId"] = nil
            arguments = .object(object)
        }
        let text = arguments.objectValue?.isEmpty == false ? arguments.jsonString() : ""
        append(.tool, activity.title, detail: activity.summary, ok: activity.ok, image: activity.image, tool: activity.tool,
               actor: activity.actor, arguments: String(text.prefix(600)))
        for key in ["sourceId"] {
            if let id = activity.arguments[key]?.stringValue { noteReference(id) }
        }
        for edit in activity.arguments["edits"]?.arrayValue ?? [] {
            if let id = (edit["args"] ?? edit["arguments"])?["sourceId"]?.stringValue { noteReference(id) }
        }
    }

    private func noteReference(_ sourceId: String) {
        guard session.document.source(sourceId) != nil else { return }
        referencedSourceIds.removeAll { $0 == sourceId }
        referencedSourceIds.append(sourceId)
    }

    /// Feeds one Claude Code event into the conversation (the live session
    /// calls this; tests and previews can too).
    public func ingest(_ event: ClaudeEvent) { record(event) }

    /// Adds the person's own line to the conversation without sending it.
    public func noteUser(_ text: String) { append(.user, text) }

    private func record(_ event: ClaudeEvent) {
        switch event {
        case .started(_, _, let connected, _):
            sawStart = true
            if !connected {
                append(.notice, "Claude started, but the Editor's tools did not attach. Check Connect to Claude in Settings.", ok: false)
            }
        case .textDelta(let text):
            if let id = streamingItem, let index = feed.firstIndex(where: { $0.id == id }) {
                feed[index].text += text
            } else {
                streamingItem = append(.claude, text, streaming: true)
            }
        case .text(let text):
            // The complete paragraph replaces what streamed in (or stands alone if nothing streamed).
            if let id = streamingItem, let index = feed.firstIndex(where: { $0.id == id }) {
                feed[index].text = text
                feed[index].streaming = false
                streamingItem = nil
            } else if feed.last?.kind != .claude || feed.last?.text != text {
                append(.claude, text)
            }
        case .toolUse(_, let name, _):
            closeStreaming()
            if ClaudeEvent.editorTool(name) == nil, name != "ToolSearch" {
                append(.notice, "Claude used \(name).")
            }
        case .toolResult:
            break
        case .finished(let isError, let text, let cost, let turns, let seconds, let id):
            closeStreaming()
            turnCount += 1
            if let projectFolder, !id.isEmpty { ClaudeCodeSession.remember(sessionId: id, inProject: projectFolder) }
            let detail = String(format: "%d step%@ · %.0f s", turns, turns == 1 ? "" : "s", seconds)
                + (cost > 0 ? String(format: " · about $%.2f of usage", cost) : "")
            if isError {
                append(.result, text.isEmpty ? "The turn ended with an error." : text, detail: detail, ok: false)
            } else {
                append(.result, "Done", detail: detail)
            }
        case .notice(let text):
            append(.notice, text)
        case .userEcho:
            break
        }
    }

    // MARK: Talking to Claude

    /// Sends an instruction, starting (or resuming) Claude Code if it is not running.
    public func send(_ instruction: String) {
        let text = instruction.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return }
        append(.user, text)
        guard case .ready(let install, _) = connection.status else {
            append(.notice, "Claude is not connected on this Mac yet. Open Connect to Claude to set it up.", ok: false)
            return
        }
        if !server.isRunning {
            guard connection.agentControlEnabled else {
                append(.notice, "Agent control of the Editor is switched off in Settings › Connect to Claude.", ok: false)
                return
            }
            server.start()
            connection.serverPort = server.port
        }
        guard server.isRunning else {
            append(.notice, server.lastError ?? "The Editor's agent connection could not start.", ok: false)
            return
        }
        if !claude.isRunning {
            let folder = projectFolder ?? FileManager.default.temporaryDirectory
            let resume = projectFolder.flatMap { ClaudeCodeSession.rememberedSession(inProject: $0) }
            resumedSession = resume != nil
            sawStart = false
            lastInstruction = text
            claude.start(install: install, workingDirectory: folder, mcp: server.configuration, resume: resume)
        }
        claude.send(text)
    }

    /// An earlier conversation that can no longer be resumed (cleared, or from
    /// another Mac) must not strand the user: start a fresh one and resend.
    private func recoverFromFailedResume(_ state: ClaudeCodeSession.State) {
        guard case .stopped(let reason) = state, !reason.isEmpty, resumedSession, !sawStart,
              case .ready(let install, _) = connection.status, server.isRunning else { return }
        resumedSession = false
        if let projectFolder { try? FileManager.default.removeItem(at: ClaudeCodeSession.sessionFile(inProject: projectFolder)) }
        append(.notice, "The earlier conversation could not be reopened, so this is a new one.")
        claude.start(install: install, workingDirectory: projectFolder ?? FileManager.default.temporaryDirectory, mcp: server.configuration)
        claude.send(lastInstruction)
    }

    public func stopTurn() {
        claude.interrupt()
        append(.notice, "Stopped at your request.")
    }

    /// Forgets the conversation; the timeline is untouched.
    public func newConversation() {
        claude.stop()
        closeStreaming()
        feed.removeAll()
        referencedSourceIds.removeAll()
        turnCount = 0
        if let projectFolder { try? FileManager.default.removeItem(at: ClaudeCodeSession.sessionFile(inProject: projectFolder)) }
    }

    public var isClaudeWorking: Bool { claude.state == .working || claude.state == .starting }

    public var claudeStoppedReason: String? {
        if case .stopped(let reason) = claude.state, !reason.isEmpty { return reason }
        return nil
    }

    // MARK: Sources

    /// Refreshes the sources that come from the project (takes, generated shots, stills, sound, script).
    public func rescan(project: Project) async {
        guard let projectFolder else { return }
        isScanning = true
        defer { isScanning = false }
        let scanned = await EditSourceScanner.scan(project: project, projectFolder: projectFolder)
        session.upsertSources(scanned)
    }

    @discardableResult
    public func importFiles(_ urls: [URL], role: String = "") async -> [EditSource] {
        await host.importFiles(urls, role: role, copy: true, actor: "user")
    }

    /// Runs a tool on behalf of the person (the same path an agent uses).
    @discardableResult
    public func perform(_ tool: String, _ arguments: EditValue = .object([:])) async -> EditorToolOutcome {
        await host.call(tool, arguments: arguments, actor: "user")
    }
}
