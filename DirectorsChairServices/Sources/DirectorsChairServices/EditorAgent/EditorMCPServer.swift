// DirectorsChairServices/EditorAgent/EditorMCPServer.swift
//
// DC-0137 Editor: the Model Context Protocol server inside the app. It
// listens on 127.0.0.1 only, requires a bearer token, and answers JSON-RPC
// over HTTP POST (MCP "Streamable HTTP", JSON responses, no session state).
// Tools are whatever EditorToolHost offers, so a Claude Code session — one
// the app started or one the user runs in their own terminal — gets the
// whole editor.
//
// The server is hand-written on Network.framework: it needs four methods
// (initialize, ping, tools/list, tools/call), and owning them keeps it
// working across MCP revisions (2025-03-26, 2025-06-18, 2025-11-25) without
// waiting on an SDK.

import DirectorsChairCore
import Foundation
import Network

public struct EditorMCPConfiguration: Sendable {
    public static let defaultPort: UInt16 = 47_823
    public static let serverName = "directorschair"

    public var port: UInt16
    public var token: String

    public init(port: UInt16 = EditorMCPConfiguration.defaultPort, token: String) {
        self.port = port
        self.token = token
    }

    public var url: String { "http://127.0.0.1:\(port)/mcp" }

    /// The `--mcp-config` JSON that points Claude Code at this server.
    public var claudeConfigJSON: String {
        let server: EditValue = ["type": "http", "url": .string(url), "headers": ["Authorization": .string("Bearer \(token)")]]
        let value: EditValue = ["mcpServers": .object([EditorMCPConfiguration.serverName: server])]
        return value.jsonString()
    }

    /// What the user pastes into Terminal to give their own Claude Code the editor.
    public var terminalCommand: String {
        "claude mcp add --transport http \(EditorMCPConfiguration.serverName) \(url) --header \"Authorization: Bearer \(token)\""
    }

    /// The token persists on this Mac so a terminal registration keeps working
    /// across launches. Stored in Application Support, readable only by the user.
    public static func storedToken(directory: URL? = nil) -> String {
        let folder = directory ?? FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("DirectorsChair/Editor", isDirectory: true)
        let file = folder.appendingPathComponent("mcp-token")
        if let existing = try? String(contentsOf: file, encoding: .utf8).trimmingCharacters(in: .whitespacesAndNewlines),
           existing.count >= 32 { return existing }
        var bytes = [UInt8](repeating: 0, count: 32)
        _ = SecRandomCopyBytes(kSecRandomDefault, bytes.count, &bytes)
        let token = bytes.map { String(format: "%02x", $0) }.joined()
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try? token.write(to: file, atomically: true, encoding: .utf8)
        try? FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: file.path)
        return token
    }
}

/// A client that has spoken to the server, for the Live tab.
public struct EditorMCPClient: Identifiable, Equatable, Sendable {
    public var id: String { name }
    public let name: String
    public let version: String
    public var lastSeen: Date
    public var calls: Int
}

@MainActor
public final class EditorMCPServer: ObservableObject {
    public static let supportedProtocols = ["2025-11-25", "2025-06-18", "2025-03-26", "2024-11-05"]

    @Published public private(set) var isRunning = false
    @Published public private(set) var port: UInt16 = 0
    @Published public private(set) var clients: [EditorMCPClient] = []
    @Published public private(set) var lastError: String?

    public let token: String
    private let host: EditorToolHost
    private var listener: NWListener?
    private let queue = DispatchQueue(label: "app.directorschair.editor.mcp")
    /// Whether tool calls are accepted. The user can pause agent control.
    public var acceptsCalls = true

    public init(host: EditorToolHost, token: String) {
        self.host = host
        self.token = token
    }

    public var configuration: EditorMCPConfiguration { EditorMCPConfiguration(port: port, token: token) }

    // MARK: Lifecycle

    /// Starts listening. Tries the preferred port, then the next nine.
    public func start(preferredPort: UInt16 = EditorMCPConfiguration.defaultPort) {
        guard listener == nil else { return }
        for candidate in preferredPort..<(preferredPort + 10) {
            let parameters = NWParameters.tcp
            parameters.allowLocalEndpointReuse = true
            parameters.requiredLocalEndpoint = .hostPort(host: .ipv4(.loopback), port: NWEndpoint.Port(rawValue: candidate)!)
            guard let created = try? NWListener(using: parameters) else { continue }
            let ready = DispatchSemaphore(value: 0)
            var succeeded = false
            created.stateUpdateHandler = { state in
                switch state {
                case .ready: succeeded = true; ready.signal()
                case .failed, .cancelled: ready.signal()
                default: break
                }
            }
            created.newConnectionHandler = { [weak self] connection in
                self?.accept(connection)
            }
            created.start(queue: queue)
            _ = ready.wait(timeout: .now() + 2)
            if succeeded {
                listener = created
                port = candidate
                isRunning = true
                lastError = nil
                return
            }
            created.cancel()
        }
        lastError = "Could not open a local port for the Editor's agent connection (tried \(preferredPort)–\(preferredPort + 9))."
    }

    public func stop() {
        listener?.cancel()
        listener = nil
        isRunning = false
    }

    // MARK: HTTP

    nonisolated private func accept(_ connection: NWConnection) {
        connection.start(queue: queue)
        receive(on: connection, buffer: Data())
    }

    nonisolated private func receive(on connection: NWConnection, buffer: Data) {
        connection.receive(minimumIncompleteLength: 1, maximumLength: 1 << 20) { [weak self] data, _, isComplete, error in
            guard let self else { connection.cancel(); return }
            var buffer = buffer
            if let data { buffer.append(data) }
            if let request = HTTPRequest.parse(buffer) {
                Task { @MainActor in
                    let response = await self.respond(to: request)
                    connection.send(content: response.serialized(), completion: .contentProcessed { _ in
                        if request.keepAlive { self.receive(on: connection, buffer: Data()) } else { connection.cancel() }
                    })
                }
                return
            }
            if isComplete || error != nil || buffer.count > 32 << 20 { connection.cancel(); return }
            self.receive(on: connection, buffer: buffer)
        }
    }

    struct HTTPRequest {
        var method: String
        var path: String
        var headers: [String: String]
        var body: Data
        var keepAlive: Bool { headers["connection"]?.lowercased() != "close" }

        /// Returns nil until the whole request (headers + declared body) has arrived.
        static func parse(_ data: Data) -> HTTPRequest? {
            guard let headerEnd = data.range(of: Data("\r\n\r\n".utf8)) else { return nil }
            guard let head = String(data: data[data.startIndex..<headerEnd.lowerBound], encoding: .utf8) else { return nil }
            var lines = head.components(separatedBy: "\r\n")
            let requestLine = lines.removeFirst().split(separator: " ")
            guard requestLine.count >= 2 else { return nil }
            var headers: [String: String] = [:]
            for line in lines {
                guard let colon = line.firstIndex(of: ":") else { continue }
                headers[line[..<colon].lowercased()] = line[line.index(after: colon)...].trimmingCharacters(in: .whitespaces)
            }
            let length = Int(headers["content-length"] ?? "0") ?? 0
            let bodyStart = headerEnd.upperBound
            guard data.count - data.distance(from: data.startIndex, to: bodyStart) >= length else { return nil }
            let body = data.subdata(in: bodyStart..<data.index(bodyStart, offsetBy: length))
            return HTTPRequest(method: String(requestLine[0]), path: String(requestLine[1].split(separator: "?").first ?? ""),
                               headers: headers, body: body)
        }
    }

    struct HTTPResponse {
        var status: Int
        var body: Data = Data()
        var contentType = "application/json"
        var extraHeaders: [String: String] = [:]

        func serialized() -> Data {
            let reason = [200: "OK", 202: "Accepted", 400: "Bad Request", 401: "Unauthorized", 403: "Forbidden",
                          404: "Not Found", 405: "Method Not Allowed", 503: "Service Unavailable"][status] ?? "OK"
            var head = "HTTP/1.1 \(status) \(reason)\r\nContent-Length: \(body.count)\r\n"
            if !body.isEmpty { head += "Content-Type: \(contentType)\r\n" }
            for (name, value) in extraHeaders { head += "\(name): \(value)\r\n" }
            head += "\r\n"
            return Data(head.utf8) + body
        }

        static func json(_ value: EditValue, status: Int = 200) -> HTTPResponse { HTTPResponse(status: status, body: value.data()) }
    }

    func respond(to request: HTTPRequest) async -> HTTPResponse {
        // A browser page must never reach this server: refuse any web Origin.
        if let origin = request.headers["origin"], !origin.isEmpty, origin != "null",
           !(origin.hasPrefix("http://127.0.0.1") || origin.hasPrefix("http://localhost")) {
            return HTTPResponse(status: 403)
        }
        if request.path == "/health", request.method == "GET" {
            return .json(["ok": true, "server": .string(EditorMCPConfiguration.serverName)])
        }
        guard request.path == "/mcp" else { return HTTPResponse(status: 404) }
        guard request.headers["authorization"] == "Bearer \(token)" else {
            return HTTPResponse(status: 401, extraHeaders: ["WWW-Authenticate": "Bearer"])
        }
        guard request.method == "POST" else {
            return HTTPResponse(status: 405, extraHeaders: ["Allow": "POST"])
        }
        guard let message = try? EditValue.parse(request.body) else {
            return .json(EditorMCPServer.error(id: .null, code: -32700, message: "Parse error: the body is not JSON."), status: 400)
        }
        let clientName = request.headers["user-agent"] ?? ""
        if let batch = message.arrayValue {
            var replies: [EditValue] = []
            for entry in batch { if let reply = await handle(entry, userAgent: clientName) { replies.append(reply) } }
            return replies.isEmpty ? HTTPResponse(status: 202) : .json(.array(replies))
        }
        guard let reply = await handle(message, userAgent: clientName) else { return HTTPResponse(status: 202) }
        return .json(reply)
    }

    // MARK: JSON-RPC

    static func result(id: EditValue, _ value: EditValue) -> EditValue { ["jsonrpc": "2.0", "id": id, "result": value] }

    static func error(id: EditValue, code: Int, message: String) -> EditValue {
        ["jsonrpc": "2.0", "id": id, "error": ["code": .number(Double(code)), "message": .string(message)]]
    }

    private var currentClient = "agent"

    private func note(client name: String, version: String = "", call: Bool) {
        if let index = clients.firstIndex(where: { $0.name == name }) {
            clients[index].lastSeen = Date()
            if call { clients[index].calls += 1 }
        } else {
            clients.append(EditorMCPClient(name: name, version: version, lastSeen: Date(), calls: call ? 1 : 0))
        }
    }

    /// Handles one JSON-RPC message. Returns nil for notifications.
    func handle(_ message: EditValue, userAgent: String = "") async -> EditValue? {
        guard let method = message["method"]?.stringValue else {
            return message["id"] == nil ? nil : EditorMCPServer.error(id: message["id"] ?? .null, code: -32600, message: "Invalid request: no method.")
        }
        guard let id = message["id"], !id.isNull else { return nil }       // notification
        let params = message["params"] ?? .object([:])
        switch method {
        case "initialize":
            let requested = params["protocolVersion"]?.stringValue ?? ""
            let version = EditorMCPServer.supportedProtocols.contains(requested) ? requested : EditorMCPServer.supportedProtocols[0]
            let name = params["clientInfo"]?["name"]?.stringValue ?? "agent"
            currentClient = name
            note(client: name, version: params["clientInfo"]?["version"]?.stringValue ?? "", call: false)
            return EditorMCPServer.result(id: id, [
                "protocolVersion": .string(version),
                "capabilities": ["tools": ["listChanged": false]],
                "serverInfo": ["name": .string(EditorMCPConfiguration.serverName), "title": "Directors Chair Editor",
                               "version": .string(Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "dev")],
                "instructions": .string(EditorGuide.instructions)
            ])
        case "ping":
            return EditorMCPServer.result(id: id, .object([:]))
        case "tools/list":
            let tools: [EditValue] = host.specs().map { spec in
                var annotations: [String: EditValue] = ["title": .string(spec.title), "readOnlyHint": .bool(spec.readOnly)]
                if spec.readOnly { annotations["idempotentHint"] = true }
                if spec.id == "export_movie" { annotations["destructiveHint"] = false }
                var tool: [String: EditValue] = ["name": .string(spec.id), "title": .string(spec.title),
                                                 "description": .string(spec.summary), "inputSchema": spec.inputSchema,
                                                 "annotations": .object(annotations)]
                // The handful every session needs are loaded up front; the rest are found by search.
                if EditorMCPServer.alwaysLoaded.contains(spec.id) { tool["_meta"] = ["anthropic/alwaysLoad": true] }
                return .object(tool)
            }
            return EditorMCPServer.result(id: id, ["tools": .array(tools)])
        case "tools/call":
            guard let name = params["name"]?.stringValue else {
                return EditorMCPServer.error(id: id, code: -32602, message: "tools/call needs \"name\".")
            }
            guard host.specs().contains(where: { $0.id == name }) else {
                return EditorMCPServer.error(id: id, code: -32602, message: "Unknown tool: \(name)")
            }
            guard acceptsCalls else {
                return EditorMCPServer.result(id: id, ["content": [["type": "text", "text": "Agent control of the Editor is paused by the user. Ask them to resume it in the Editor's Live tab."]], "isError": true])
            }
            let actor = currentClient.lowercased().contains("claude") ? "claude" : currentClient
            note(client: currentClient, call: true)
            let outcome = await host.call(name, arguments: params["arguments"], actor: actor)
            var content: [EditValue] = [["type": "text", "text": .string(outcome.text)]]
            for image in outcome.images {
                content.append(["type": "image", "data": .string(image.base64EncodedString()), "mimeType": "image/jpeg"])
            }
            return EditorMCPServer.result(id: id, ["content": .array(content), "isError": .bool(outcome.isError)])
        case "resources/list":
            return EditorMCPServer.result(id: id, ["resources": []])
        case "prompts/list":
            return EditorMCPServer.result(id: id, ["prompts": []])
        default:
            return EditorMCPServer.error(id: id, code: -32601, message: "Method not found: \(method)")
        }
    }

    static let alwaysLoaded: Set<String> = [
        "timeline_get_state", "sources_list", "timeline_apply_edits", "clip_insert", "render_frame",
        "render_contact_sheet", "timeline_check", "undo", "editing_guide", "tools_list"
    ]
}
