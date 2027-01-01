// DirectorsChairServices/ComfyUI/ComfyServer.swift
//
// DC-0138: starting the user's ComfyUI when a picture is asked for and it
// is not running. The app runs the installation's own Python with the same
// command the user would type; it stops only a ComfyUI it started itself.

import Foundation

public actor ComfyServer {
    public static let shared = ComfyServer()

    private var process: Process?
    private var starting: Task<Void, Error>?

    /// Where a ComfyUI started by the app writes its output.
    public static var logURL: URL {
        let folder = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("DirectorsChair/ComfyUI", isDirectory: true)
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        return folder.appendingPathComponent("server.log")
    }

    /// True while a ComfyUI started by the app is alive.
    public var startedHere: Bool { process?.isRunning ?? false }

    /// The Python the installation uses: its own environment when it has one.
    static func python(for install: URL) -> URL? {
        let candidates = ["venv/bin/python", ".venv/bin/python", "python_embeded/bin/python"]
            .map { install.appendingPathComponent($0) }
            + ["/opt/homebrew/bin/python3", "/usr/local/bin/python3", "/usr/bin/python3"].map { URL(fileURLWithPath: $0) }
        return candidates.first { FileManager.default.isExecutableFile(atPath: $0.path) }
    }

    /// The command that starts ComfyUI for these settings.
    static func command(for settings: ComfySettings) throws -> (python: URL, arguments: [String], folder: URL) {
        guard !settings.installFolder.isEmpty else {
            throw ComfyError.notRunning("ComfyUI is not running at \(settings.serverURL). Start it, or choose its folder in Settings › AI Services › ComfyUI so Directors Chair can start it.")
        }
        let install = URL(fileURLWithPath: settings.installFolder)
        guard ComfySettings.isInstall(install) else {
            throw ComfyError.notRunning("\(settings.installFolder) is not a ComfyUI folder (no main.py and models inside).")
        }
        guard let python = python(for: install) else {
            throw ComfyError.notRunning("No Python was found to start ComfyUI with.")
        }
        guard let base = settings.baseURL, let host = base.host else {
            throw ComfyError.notRunning("The ComfyUI address \(settings.serverURL) is not a web address.")
        }
        guard ["127.0.0.1", "localhost", "::1"].contains(host) else {
            throw ComfyError.notRunning("ComfyUI at \(settings.serverURL) is on another computer, so it has to be started there.")
        }
        let extra = settings.launchArguments.split(whereSeparator: \.isWhitespace).map(String.init)
        return (python, ["main.py", "--listen", host == "localhost" ? "127.0.0.1" : host,
                         "--port", String(base.port ?? 8188)] + extra, install)
    }

    /// Returns once ComfyUI answers, starting it first when allowed.
    public func ensureRunning(_ settings: ComfySettings, session: URLSession = .shared,
                              waitSeconds: Double = 180) async throws {
        guard let base = settings.baseURL else {
            throw ComfyError.notRunning("The ComfyUI address \(settings.serverURL) is not a web address.")
        }
        let client = ComfyClient(base: base, session: session)
        if await client.isRunning() { return }
        guard settings.startWhenNeeded else {
            throw ComfyError.notRunning("ComfyUI is not running at \(settings.serverURL). Start it and try again.")
        }
        if let starting { return try await starting.value }
        let task = Task { try await self.start(settings, client: client, waitSeconds: waitSeconds) }
        starting = task
        defer { starting = nil }
        try await task.value
    }

    private func start(_ settings: ComfySettings, client: ComfyClient, waitSeconds: Double) async throws {
        let command = try Self.command(for: settings)
        let log = Self.logURL
        FileManager.default.createFile(atPath: log.path, contents: nil)
        let output = try FileHandle(forWritingTo: log)
        let launched = Process()
        launched.executableURL = command.python
        launched.arguments = command.arguments
        launched.currentDirectoryURL = command.folder
        launched.standardOutput = output
        launched.standardError = output
        do {
            try launched.run()
        } catch {
            throw ComfyError.notRunning("ComfyUI could not be started: \(error.localizedDescription)")
        }
        process = launched
        let deadline = Date().addingTimeInterval(waitSeconds)
        while Date() < deadline {
            if await client.isRunning() { return }
            guard launched.isRunning else {
                throw ComfyError.notRunning("ComfyUI stopped while starting. Its output is in \(log.path).")
            }
            try await Task.sleep(nanoseconds: 1_000_000_000)
        }
        throw ComfyError.notRunning("ComfyUI did not answer within \(Int(waitSeconds)) seconds of starting. Its output is in \(log.path).")
    }

    /// Stops a ComfyUI the app started. One started by the user is left alone.
    public func stop() {
        guard let process, process.isRunning else { return }
        process.terminate()
        self.process = nil
    }

    /// For the app's quit: stops the child without waiting on the actor.
    public nonisolated func stopAtQuit() {
        let done = DispatchSemaphore(value: 0)
        Task.detached { await self.stop(); done.signal() }
        _ = done.wait(timeout: .now() + 2)
    }
}
