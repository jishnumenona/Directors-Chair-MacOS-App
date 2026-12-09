// DirectorsChairServices/ComfyUI/ComfyClient.swift
//
// DC-0138: the few ComfyUI web calls the app needs — is it up, upload a
// picture, queue a workflow, read the outcome, fetch the picture, release
// memory. ComfyUI runs on the user's own Mac; nothing here leaves it.

import Foundation

public struct ComfyClient: Sendable {
    public struct PictureReference: Sendable, Equatable {
        public var filename: String
        public var subfolder: String
        public var type: String
    }

    public enum Outcome: Sendable, Equatable {
        case running
        case finished([String: [PictureReference]])   // by node id
        case failed(String)
    }

    let base: URL
    let session: URLSession

    public init(base: URL, session: URLSession = .shared) {
        self.base = base
        self.session = session
    }

    private func url(_ path: String, query: [URLQueryItem] = []) -> URL {
        var parts = URLComponents(url: base.appendingPathComponent(path), resolvingAgainstBaseURL: false)!
        if !query.isEmpty { parts.queryItems = query }
        return parts.url!
    }

    private func send(_ request: URLRequest) async throws -> (Data, Int) {
        do {
            let (data, response) = try await session.data(for: request)
            return (data, (response as? HTTPURLResponse)?.statusCode ?? 0)
        } catch is CancellationError {
            throw CancellationError()
        } catch let error as URLError where error.code == .cancelled {
            throw CancellationError()
        } catch {
            throw ComfyError.notRunning("ComfyUI stopped answering at \(base.absoluteString).")
        }
    }

    private func post(_ path: String, json: Any) -> URLRequest {
        var request = URLRequest(url: url(path))
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = try? JSONSerialization.data(withJSONObject: json)
        return request
    }

    /// Whether ComfyUI answers at the address.
    public func isRunning() async -> Bool {
        var request = URLRequest(url: url("system_stats"))
        request.timeoutInterval = 3
        guard let (data, status) = try? await send(request), status == 200 else { return false }
        return ((try? JSONSerialization.jsonObject(with: data)) as? [String: Any])?["system"] != nil
    }

    /// Puts a picture in ComfyUI's input folder and returns the name a
    /// LoadImage node uses for it.
    public func upload(_ picture: Data, name: String) async throws -> String {
        let boundary = "dc-\(UUID().uuidString)"
        var body = Data()
        func field(_ name: String, _ value: String) {
            body.append(Data("--\(boundary)\r\nContent-Disposition: form-data; name=\"\(name)\"\r\n\r\n\(value)\r\n".utf8))
        }
        body.append(Data("--\(boundary)\r\nContent-Disposition: form-data; name=\"image\"; filename=\"\(name)\"\r\nContent-Type: image/png\r\n\r\n".utf8))
        body.append(picture)
        body.append(Data("\r\n".utf8))
        field("type", "input")
        field("subfolder", "directors-chair")
        field("overwrite", "true")
        body.append(Data("--\(boundary)--\r\n".utf8))
        var request = URLRequest(url: url("upload/image"))
        request.httpMethod = "POST"
        request.setValue("multipart/form-data; boundary=\(boundary)", forHTTPHeaderField: "Content-Type")
        request.httpBody = body
        let (data, status) = try await send(request)
        guard status == 200, let reply = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any],
              let stored = reply["name"] as? String else {
            throw ComfyError.failed("ComfyUI did not accept the picture (\(status)).")
        }
        let subfolder = reply["subfolder"] as? String ?? ""
        return subfolder.isEmpty ? stored : "\(subfolder)/\(stored)"
    }

    /// Queues a filled-in workflow and returns the run's id.
    public func queue(_ workflow: Data) async throws -> String {
        let graph = try JSONSerialization.jsonObject(with: workflow)
        let (data, status) = try await send(post("prompt", json: ["prompt": graph, "client_id": UUID().uuidString]))
        let reply = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] ?? [:]
        if status == 200, let id = reply["prompt_id"] as? String { return id }
        throw ComfyError.failed("ComfyUI refused the workflow: " + Self.refusal(reply, status: status))
    }

    /// ComfyUI's validation reply in one sentence: the first node problem
    /// (a missing model file names itself here), else the overall message.
    static func refusal(_ reply: [String: Any], status: Int) -> String {
        if let nodes = reply["node_errors"] as? [String: Any] {
            for (_, value) in nodes.sorted(by: { $0.key < $1.key }) {
                guard let node = value as? [String: Any], let errors = node["errors"] as? [[String: Any]],
                      let first = errors.first else { continue }
                let message = first["message"] as? String ?? "problem"
                let details = first["details"] as? String ?? ""
                let type = node["class_type"] as? String ?? "a node"
                return "\(type): \(message)" + (details.isEmpty ? "" : " (\(String(details.prefix(240))))")
            }
        }
        if let error = reply["error"] as? [String: Any], let message = error["message"] as? String { return message }
        if let error = reply["error"] as? String { return error }
        return "HTTP \(status)"
    }

    /// Where a queued run stands.
    public func outcome(of id: String) async throws -> Outcome {
        let (data, status) = try await send(URLRequest(url: url("history/\(id)")))
        guard status == 200, let history = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any],
              let entry = history[id] as? [String: Any] else { return .running }
        let state = entry["status"] as? [String: Any] ?? [:]
        if state["status_str"] as? String == "error" {
            for message in state["messages"] as? [[Any]] ?? [] where message.first as? String == "execution_error" {
                let detail = message.last as? [String: Any] ?? [:]
                let text = detail["exception_message"] as? String ?? "The workflow failed."
                let node = detail["node_type"] as? String
                return .failed((node.map { "\($0): " } ?? "") + text.trimmingCharacters(in: .whitespacesAndNewlines))
            }
            for message in state["messages"] as? [[Any]] ?? [] where message.first as? String == "execution_interrupted" {
                return .failed("The run was stopped in ComfyUI.")
            }
            return .failed("The workflow failed in ComfyUI.")
        }
        var pictures: [String: [PictureReference]] = [:]
        for (node, value) in entry["outputs"] as? [String: Any] ?? [:] {
            let images = (value as? [String: Any])?["images"] as? [[String: Any]] ?? []
            pictures[node] = images.compactMap { image in
                guard let filename = image["filename"] as? String else { return nil }
                return PictureReference(filename: filename, subfolder: image["subfolder"] as? String ?? "",
                                        type: image["type"] as? String ?? "output")
            }
        }
        return .finished(pictures)
    }

    public func picture(_ reference: PictureReference) async throws -> Data {
        let (data, status) = try await send(URLRequest(url: url("view", query: [
            URLQueryItem(name: "filename", value: reference.filename),
            URLQueryItem(name: "subfolder", value: reference.subfolder),
            URLQueryItem(name: "type", value: reference.type)
        ])))
        guard status == 200, !data.isEmpty else {
            throw ComfyError.failed("ComfyUI finished but the picture could not be read back.")
        }
        return data
    }

    /// Asks ComfyUI to unload its models. Failure is not an error.
    public func releaseMemory() async {
        _ = try? await send(post("free", json: ["unload_models": true, "free_memory": true]))
    }

    /// Stops one run: taken out of the queue if it is waiting, interrupted
    /// if it is being made. Other runs are left alone. Failure is not an error.
    public func cancel(_ id: String) async {
        _ = try? await send(post("queue", json: ["delete": [id]]))
        _ = try? await send(post("interrupt", json: ["prompt_id": id]))
    }

    /// True while a run is waiting behind another one.
    public func isWaiting(_ id: String) async -> Bool {
        guard let (data, status) = try? await send(URLRequest(url: url("queue"))), status == 200,
              let queue = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] else { return false }
        return (queue["queue_pending"] as? [[Any]] ?? []).contains { $0.count > 1 && $0[1] as? String == id }
    }

    /// Stops the run in progress. Failure is not an error.
    public func interrupt() async {
        _ = try? await send(post("interrupt", json: [String: Any]()))
    }
}
