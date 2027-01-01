// DirectorsChairServices/Speech/VoiceChanger/SeedVCWorker.swift
//
// DC-0196: Seed-VC as a program the app starts. Seed-VC is GPL-3.0, so it
// is never part of the app: the app runs the Seed-VC folder's own Python
// on a small job runner (seedvc_worker.py, shipped beside this file with
// its own GPL notice) and talks to it through pipes, one line of JSON for
// a job and one for its answer.
//
// The program is started for the first take and kept, because loading the
// models costs about 19 seconds and a film's takes average 4. It changes
// one take at a time, is stopped when a take runs far past its time, lets
// go by itself after a few idle minutes, and is stopped when the app quits.

import Foundation

/// Lines of text arriving on a pipe, handed out one at a time.
final class WorkerLines: @unchecked Sendable {
    private let lock = NSLock()
    private var pending = Data()
    private var lines: [String] = []
    private var ended = false
    private var waiter: CheckedContinuation<String?, Never>?

    /// More bytes from the pipe. Empty data means the pipe has closed.
    func feed(_ data: Data) {
        lock.lock()
        if data.isEmpty {
            ended = true
        } else {
            pending.append(data)
            while let newline = pending.firstIndex(of: 0x0A) {
                lines.append(String(decoding: pending[pending.startIndex..<newline], as: UTF8.self))
                pending = Data(pending[pending.index(after: newline)...])
            }
        }
        var hand: (CheckedContinuation<String?, Never>, String?)?
        if let waiting = waiter {
            if !lines.isEmpty {
                hand = (waiting, lines.removeFirst())
                waiter = nil
            } else if ended {
                hand = (waiting, nil)
                waiter = nil
            }
        }
        lock.unlock()
        if let hand { hand.0.resume(returning: hand.1) }
    }

    /// The next line, or nil once the pipe has closed and nothing is left.
    func next() async -> String? {
        await withCheckedContinuation { continuation in
            lock.lock()
            if !lines.isEmpty {
                let line = lines.removeFirst()
                lock.unlock()
                continuation.resume(returning: line)
            } else if ended {
                lock.unlock()
                continuation.resume(returning: nil)
            } else {
                waiter = continuation
                lock.unlock()
            }
        }
    }
}

/// The end of what a program wrote to standard error: why it failed.
final class WorkerNoise: @unchecked Sendable {
    private let lock = NSLock()
    private var text = ""

    func feed(_ data: Data) {
        guard !data.isEmpty else { return }
        lock.lock()
        text += String(decoding: data, as: UTF8.self)
        if text.count > 8000 { text = String(text.suffix(6000)) }
        lock.unlock()
    }

    /// The last lines that say something.
    func tail(lines count: Int = 6) -> String {
        lock.lock()
        defer { lock.unlock() }
        return text.split(whereSeparator: \.isNewline)
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }
            .suffix(count).joined(separator: " | ")
    }
}

/// The running program, reachable without waiting on the actor (the app's quit).
final class WorkerChild: @unchecked Sendable {
    private let lock = NSLock()
    private var process: Process?
    private var outOfTime = false

    func set(_ process: Process?) {
        lock.lock()
        self.process = process
        outOfTime = false
        lock.unlock()
    }

    func terminate(outOfTime late: Bool = false) {
        lock.lock()
        if late { outOfTime = true }
        let running = process
        lock.unlock()
        if let running, running.isRunning { running.terminate() }
    }

    var ranOutOfTime: Bool {
        lock.lock()
        defer { lock.unlock() }
        return outOfTime
    }
}

public actor SeedVCWorker: VoiceChanging {

    public static let shared = SeedVCWorker()

    private let install: @Sendable () -> VoiceChangerInstall
    private let script: @Sendable () -> URL?
    private let idleSeconds: Double
    private let startSeconds: Double
    private let jobSeconds: @Sendable (Double) -> Double

    private var process: Process?
    private var input: FileHandle?
    private var lines = WorkerLines()
    private var noise = WorkerNoise()
    private let child = WorkerChild()
    private var folder = ""
    private var device: String?
    private var busy = false
    private var waiting: [CheckedContinuation<Void, Never>] = []
    private var idle: Task<Void, Never>?
    private var failure: String?
    private var lastSpeed: Double?
    /// How many times the program has been started (tests).
    public private(set) var starts = 0

    /// The job runner shipped with the app.
    public static var shippedScript: URL? { Bundle.module.url(forResource: "seedvc_worker", withExtension: "py") }

    /// - Parameters:
    ///   - install: the Seed-VC folder to run (the one chosen in Settings).
    ///   - script: the job runner.
    ///   - idleSeconds: the program is stopped this long after its last take.
    ///   - startSeconds: how long the program may take to start.
    ///   - jobSeconds: how long a take of a given length may take, loading included.
    public init(install: @escaping @Sendable () -> VoiceChangerInstall = { VoiceChangerInstall.chosen() },
                script: @escaping @Sendable () -> URL? = { SeedVCWorker.shippedScript },
                idleSeconds: Double = 300,
                startSeconds: Double = 180,
                jobSeconds: @escaping @Sendable (Double) -> Double = { 240 + $0 * 20 }) {
        self.install = install
        self.script = script
        self.idleSeconds = idleSeconds
        self.startSeconds = startSeconds
        self.jobSeconds = jobSeconds
    }

    // MARK: - State

    public func status() -> VoiceChangerStatus {
        let install = self.install()
        let up = process?.isRunning ?? false
        let state: VoiceChangerState
        if let problem = install.problem {
            state = .notSetUp(problem)
        } else if busy {
            state = .running
        } else if let failure {
            state = .failed(failure)
        } else {
            state = .ready
        }
        return VoiceChangerStatus(state: state, folder: install.folder?.path ?? "", loaded: up,
                                  device: up ? device : nil, lastSpeed: lastSpeed)
    }

    // MARK: - One take at a time

    private func enter() async {
        if !busy {
            busy = true
            return
        }
        await withCheckedContinuation { waiting.append($0) }
    }

    private func leave() {
        if waiting.isEmpty {
            busy = false
            scheduleIdleStop()
        } else {
            waiting.removeFirst().resume()
        }
    }

    public func change(source: URL, reference: URL, options: VoiceChangeOptions) async throws -> VoiceChangeOutput {
        await enter()
        defer { leave() }
        idle?.cancel()
        idle = nil
        do {
            let made = try await run(source: source, reference: reference, options: options)
            failure = nil
            return made
        } catch {
            failure = (error as? LocalizedError)?.errorDescription ?? String(describing: error)
            throw error
        }
    }

    private func run(source: URL, reference: URL, options: VoiceChangeOptions) async throws -> VoiceChangeOutput {
        let install = self.install()
        if let problem = install.problem { throw VoiceChangerError.notSetUp(problem) }

        // Both sounds are handed over as plain WAV files with fixed names:
        // Seed-VC names its result after them, and reads any WAV.
        let take: LocalVoiceAudio, voice: LocalVoiceAudio
        do { take = try LocalVoiceSound.read(source) } catch {
            throw VoiceChangerError.failed("“\(source.lastPathComponent)” cannot be read as sound.")
        }
        do { voice = try LocalVoiceSound.read(reference) } catch {
            throw VoiceChangerError.failed("The reference “\(reference.lastPathComponent)” cannot be read as sound.")
        }
        let job = FileManager.default.temporaryDirectory
            .appendingPathComponent("dc-voice-change-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: job) }
        let given = job.appendingPathComponent("source.wav"), like = job.appendingPathComponent("reference.wav")
        do {
            try FileManager.default.createDirectory(at: job, withIntermediateDirectories: true)
            try LocalVoiceSound.wav(samples: take.samples, sampleRate: take.sampleRate).write(to: given)
            try LocalVoiceSound.wav(samples: voice.samples, sampleRate: voice.sampleRate).write(to: like)
        } catch {
            throw VoiceChangerError.failed("The take could not be handed to the voice changer: \(error.localizedDescription)")
        }

        try await startIfNeeded(install)
        guard let input else { throw VoiceChangerError.failed("The voice changer is not running.") }
        let lines = self.lines, noise = self.noise
        let id = UUID().uuidString
        let message: [String: Any] = [
            "id": id, "source": given.path, "reference": like.path, "output": job.path,
            "diffusion_steps": options.diffusionSteps, "length_adjust": options.lengthAdjust,
            "inference_cfg_rate": options.guidance, "f0_condition": true,
            "auto_f0_adjust": options.matchPitch, "semi_tone_shift": options.semitones, "fp16": true
        ]
        let seconds = Double(take.samples.count) / Double(max(1, take.sampleRate))
        let limit = jobSeconds(seconds)
        let began = Date()
        do {
            var line = try JSONSerialization.data(withJSONObject: message, options: [.sortedKeys])
            line.append(0x0A)
            try input.write(contentsOf: line)
        } catch {
            let why = noise.tail()
            stopProcess()
            throw VoiceChangerError.failed("The voice changer stopped before the take could be sent." + (why.isEmpty ? "" : " It said: \(why)"))
        }
        let watchdog = Task { [child] in
            try? await Task.sleep(nanoseconds: UInt64(max(0.05, limit) * 1_000_000_000))
            if !Task.isCancelled { child.terminate(outOfTime: true) }
        }
        defer { watchdog.cancel() }
        while true {
            guard let text = await lines.next() else {
                let late = child.ranOutOfTime
                let why = noise.tail()
                stopProcess()
                if late { throw VoiceChangerError.tookTooLong(seconds: Int(limit.rounded())) }
                throw VoiceChangerError.failed("The voice changer stopped while changing the take." + (why.isEmpty ? "" : " It said: \(why)"))
            }
            guard let answer = Self.object(text), answer["id"] as? String == id else { continue }
            guard answer["ok"] as? Bool == true, let path = answer["file"] as? String else {
                let why = (answer["error"] as? String) ?? "no reason was given"
                throw VoiceChangerError.failed("Seed-VC could not change the take: \(why)")
            }
            let audio: LocalVoiceAudio
            do { audio = try LocalVoiceSound.read(URL(fileURLWithPath: path)) } catch {
                throw VoiceChangerError.failed("The changed take could not be read back from the voice changer.")
            }
            let work = (answer["seconds"] as? Double) ?? Date().timeIntervalSince(began)
            let loadedModels = (answer["loaded_models"] as? Bool) ?? false
            // The speed of a take that did not also pay for loading the models.
            if seconds > 0, !loadedModels { lastSpeed = work / seconds }
            return VoiceChangeOutput(audio: audio, workSeconds: work, loadedModels: loadedModels)
        }
    }

    private static func object(_ line: String) -> [String: Any]? {
        guard let data = line.data(using: .utf8) else { return nil }
        return (try? JSONSerialization.jsonObject(with: data)) as? [String: Any]
    }

    // MARK: - The program

    private func startIfNeeded(_ install: VoiceChangerInstall) async throws {
        guard let home = install.folder, let python = install.python else {
            throw VoiceChangerError.notSetUp(install.problem ?? "The voice changer is not set up.")
        }
        if let process, process.isRunning, folder == home.path { return }
        stopProcess()
        guard let script = script(), FileManager.default.fileExists(atPath: script.path) else {
            throw VoiceChangerError.failed("The voice changer's job runner is missing from the app.")
        }
        let lines = WorkerLines(), noise = WorkerNoise()
        let launched = Process()
        launched.executableURL = python
        launched.arguments = ["-u", script.path]
        launched.currentDirectoryURL = home
        var environment = ProcessInfo.processInfo.environment
        environment["PYTHONUNBUFFERED"] = "1"
        environment["PYTHONIOENCODING"] = "utf-8"
        // The folder's own Python and packages, whatever the app was started with.
        environment.removeValue(forKey: "PYTHONHOME")
        environment.removeValue(forKey: "PYTHONPATH")
        if install.isDownloadedByApp {
            // A folder the app downloaded is complete and each of its weights
            // was checked. Its program is kept off the network, so it can
            // neither fetch weights that have changed since nor send anything.
            environment["HF_HUB_OFFLINE"] = "1"
            environment["TRANSFORMERS_OFFLINE"] = "1"
            environment["HF_HUB_DISABLE_TELEMETRY"] = "1"
            environment["HF_HUB_DISABLE_IMPLICIT_TOKEN"] = "1"
        }
        launched.environment = environment
        let stdin = Pipe(), stdout = Pipe(), stderr = Pipe()
        launched.standardInput = stdin
        launched.standardOutput = stdout
        launched.standardError = stderr
        stdout.fileHandleForReading.readabilityHandler = { handle in
            let data = handle.availableData
            lines.feed(data)
            if data.isEmpty { handle.readabilityHandler = nil }
        }
        stderr.fileHandleForReading.readabilityHandler = { handle in
            let data = handle.availableData
            noise.feed(data)
            if data.isEmpty { handle.readabilityHandler = nil }
        }
        // Should the pipe not close with the program, its end still ends the wait.
        launched.terminationHandler = { _ in
            DispatchQueue.global().asyncAfter(deadline: .now() + 0.5) { lines.feed(Data()) }
        }
        // A program that has gone must not take the app with it when it is written to.
        _ = fcntl(stdin.fileHandleForWriting.fileDescriptor, F_SETNOSIGPIPE, 1)
        do {
            try launched.run()
        } catch {
            throw VoiceChangerError.failed("The voice changer could not be started with \(python.path): \(error.localizedDescription)")
        }
        process = launched
        input = stdin.fileHandleForWriting
        self.lines = lines
        self.noise = noise
        folder = home.path
        device = nil
        child.set(launched)
        starts += 1

        let limit = startSeconds
        let watchdog = Task { [child] in
            try? await Task.sleep(nanoseconds: UInt64(max(0.05, limit) * 1_000_000_000))
            if !Task.isCancelled { child.terminate(outOfTime: true) }
        }
        defer { watchdog.cancel() }
        while true {
            guard let text = await lines.next() else {
                let late = child.ranOutOfTime
                let why = noise.tail()
                stopProcess()
                if late { throw VoiceChangerError.failed("Seed-VC did not start within \(Int(limit)) seconds and was stopped.") }
                throw VoiceChangerError.failed("Seed-VC stopped while starting." + (why.isEmpty ? "" : " It said: \(why)"))
            }
            guard let answer = Self.object(text), let event = answer["event"] as? String else { continue }
            if event == "ready" {
                device = answer["device"] as? String
                return
            }
            if event == "failed" {
                let why = (answer["error"] as? String) ?? noise.tail()
                stopProcess()
                throw VoiceChangerError.failed(why)
            }
        }
    }

    private func stopProcess() {
        // The job runner ends by itself when its input closes; it is also told to.
        try? input?.close()
        if let process, process.isRunning { process.terminate() }
        process = nil
        input = nil
        device = nil
        folder = ""
        child.set(nil)
    }

    private func scheduleIdleStop() {
        idle?.cancel()
        idle = nil
        guard idleSeconds > 0, process != nil else { return }
        let after = idleSeconds
        idle = Task { [weak self] in
            try? await Task.sleep(nanoseconds: UInt64(after * 1_000_000_000))
            guard !Task.isCancelled else { return }
            await self?.stopIfIdle()
        }
    }

    private func stopIfIdle() {
        guard !busy else { return }
        stopProcess()
    }

    /// Stops the program and frees its memory. A take being changed fails.
    public func stop() {
        idle?.cancel()
        idle = nil
        stopProcess()
    }

    /// Stops the program unless it is in the middle of a take (another
    /// model is about to load).
    public func stopUnlessBusy() {
        guard !busy else { return }
        stop()
    }

    /// For the app's quit: stops the program without waiting on the actor.
    public nonisolated func stopAtQuit() {
        child.terminate()
    }
}
