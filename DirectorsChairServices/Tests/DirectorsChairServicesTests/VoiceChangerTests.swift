// DC-0196: a voice changer on this Mac. The seam with a scripted changer,
// the job runner's protocol with a stand-in for Seed-VC run by the system's
// Python, the level a changed take is set to, keeping and putting back the
// take a change was made from, and the tools an agent uses.

import AVFoundation
import XCTest
import DirectorsChairCore
@testable import DirectorsChairServices

/// A changer that needs no program: the same length at 44.1 kHz, louder, in another pitch.
actor ScriptedChanger: VoiceChanging {
    var state: VoiceChangerState = .ready
    var loaded = false
    var sources: [String] = []
    var references: [String] = []
    var options: [VoiceChangeOptions] = []
    var stops = 0
    /// Takes whose source file has one of these names fail.
    var failing: Set<String> = []
    var failEverything = false

    func set(state: VoiceChangerState) { self.state = state }
    func fail(_ names: Set<String>) { failing = names }
    func failAll(_ on: Bool) { failEverything = on }

    func status() -> VoiceChangerStatus { VoiceChangerStatus(state: state, folder: "/scripted", loaded: loaded) }

    func change(source: URL, reference: URL, options: VoiceChangeOptions) throws -> VoiceChangeOutput {
        sources.append(source.lastPathComponent)
        references.append(reference.lastPathComponent)
        self.options.append(options)
        if failEverything || failing.contains(source.lastPathComponent) { throw VoiceChangerError.failed("Seed-VC could not change the take: boom") }
        let take = try LocalVoiceSound.read(source)
        let count = Int(Double(take.samples.count) / Double(take.sampleRate) * 44_100)
        let step: Float = 2 * .pi * 320 / 44_100
        let samples: [Float] = (0..<count).map { (index: Int) -> Float in 0.6 * sinf(Float(index) * step) }
        let first = !loaded
        loaded = true
        return VoiceChangeOutput(audio: LocalVoiceAudio(samples: samples, sampleRate: 44_100), workSeconds: 0.5, loadedModels: first)
    }

    func stop() {
        loaded = false
        stops += 1
    }
}

@MainActor
final class VoiceChangerTests: XCTestCase {
    private var folder: URL!
    private var outside: URL!
    private var defaults: UserDefaults!
    private var suite = ""
    private var roomMade = 0

    override func setUp() {
        folder = FileManager.default.temporaryDirectory.appendingPathComponent("dc-voice-changer-\(UUID().uuidString)")
        outside = FileManager.default.temporaryDirectory.appendingPathComponent("dc-voice-changer-files-\(UUID().uuidString)")
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try? FileManager.default.createDirectory(at: outside, withIntermediateDirectories: true)
        suite = "dc-voice-changer-\(UUID().uuidString)"
        defaults = UserDefaults(suiteName: suite)
        VoiceChangerInstall.defaults = defaults
        VoiceChanger.makeRoom = {}
        // What the app may have downloaded on this Mac is not this test's business.
        VoiceChangerDownload.shared = VoiceChangerDownload(root: outside.appendingPathComponent("no-download"))
    }

    override func tearDown() {
        VoiceChangerDownload.shared = VoiceChangerDownload()
        VoiceChanger.shared = SeedVCWorker.shared
        VoiceChanger.makeRoom = { await LocalVoiceEngine.shared.release() }
        VoiceChangerInstall.defaults = .standard
        defaults.removePersistentDomain(forName: suite)
        try? FileManager.default.removeItem(at: folder)
        try? FileManager.default.removeItem(at: outside)
    }

    // MARK: - Helpers

    private func tone(_ seconds: Double, hz: Float = 180, level: Float = 0.3, rate: Int = 24_000) -> [Float] {
        let step: Float = 2 * .pi * hz / Float(rate)
        return (0..<Int(seconds * Double(rate))).map { (index: Int) -> Float in level * sinf(Float(index) * step) }
    }

    private func level(_ samples: [Float]) -> Float {
        samples.isEmpty ? 0 : (samples.reduce(0) { $0 + $1 * $1 } / Float(samples.count)).squareRoot()
    }

    @discardableResult
    private func sound(_ name: String, seconds: Double = 2, hz: Float = 180, level: Float = 0.3, rate: Int = 24_000) throws -> URL {
        let file = outside.appendingPathComponent(name)
        try LocalVoiceSound.wav(samples: tone(seconds, hz: hz, level: level, rate: rate), sampleRate: rate).write(to: file)
        return file
    }

    /// A film: Mara and Teo speak in turn, `count` lines each. Mara's lines are Malayalam.
    private func film(_ count: Int = 2) -> Project {
        var project = Project(name: "Film")
        project.characters = [Character(name: "Mara", gender: "female"), Character(name: "Teo", gender: "male")]
        var lines: [Dialogue] = []
        for number in 1...count {
            lines.append(Dialogue(uuid: "m\(number)", character: "Mara", text: "നീ എവിടെ പോകുന്നു \(number)", chronologyNumber: number * 2 - 1))
            lines.append(Dialogue(uuid: "t\(number)", character: "Teo", text: "I am coming, \(number).", chronologyNumber: number * 2))
        }
        project.sequences = [Sequence(name: "A", scenes: [Scene(name: "One", description: "", dialogues: lines)])]
        return project
    }

    /// Gives a line a take: a sound at the line's own path.
    private func voice(_ uuid: String, in project: inout Project, seconds: Double = 2, hz: Float = 180) throws {
        let path = "\(SoundDesk.takeFolder)/\(uuid).wav"
        let file = folder.appendingPathComponent(path)
        try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        try LocalVoiceSound.wav(samples: tone(seconds, hz: hz), sampleRate: 24_000).write(to: file)
        try SoundDesk.setTake(path, line: uuid, in: &project)
    }

    /// Gives a character a recording as their voice reference, without its words.
    private func reference(_ name: String, for character: String, in project: inout Project, hz: Float = 240) throws {
        let file = try sound(name, seconds: 5, hz: hz, rate: 44_100)
        let index = try XCTUnwrap(SoundDesk.characterIndex(character, in: project))
        try VoiceChoice.use(recording: file, words: "", for: &project.characters[index], projectFolder: folder)
    }

    private func line(_ uuid: String, in project: Project?) throws -> SoundDesk.Line {
        try XCTUnwrap(project.flatMap { SoundDesk.lines(in: $0).first { $0.uuid == uuid } })
    }

    private func call(_ host: EditorToolHost, _ tool: String, _ args: EditValue) async throws -> EditValue {
        let outcome = await host.call(tool, arguments: args, actor: "test")
        if outcome.isError { throw SoundDesk.Problem(outcome.text) }
        return try JSONDecoder().decode(EditValue.self, from: Data(outcome.text.utf8))
    }

    private func refused(_ host: EditorToolHost, _ tool: String, _ args: EditValue, saying said: String,
                         file: StaticString = #filePath, line: UInt = #line) async {
        do {
            _ = try await call(host, tool, args)
            XCTFail("should have been refused: \(said)", file: file, line: line)
        } catch {
            let message = (error as? SoundDesk.Problem)?.message ?? "\(error)"
            XCTAssertTrue(message.contains(said), message, file: file, line: line)
        }
    }

    /// A folder that looks like a Seed-VC that works, with `program` as its inference.py.
    private func seedVC(program: String, named name: String = "seed-vc") throws -> URL {
        let home = outside.appendingPathComponent(name, isDirectory: true)
        let files = FileManager.default
        try files.createDirectory(at: home.appendingPathComponent(".venv/bin"), withIntermediateDirectories: true)
        try program.write(to: home.appendingPathComponent("inference.py"), atomically: true, encoding: .utf8)
        let python = home.appendingPathComponent(".venv/bin/python")
        try "#!/bin/sh\nexec /usr/bin/python3 \"$@\"\n".write(to: python, atomically: true, encoding: .utf8)
        try files.setAttributes([.posixPermissions: 0o755], ofItemAtPath: python.path)
        for weight in VoiceChangerInstall.weights {
            let snapshot = home.appendingPathComponent(weight.folder).appendingPathComponent("snapshots/abc123", isDirectory: true)
            try files.createDirectory(at: snapshot, withIntermediateDirectories: true)
            try Data("w".utf8).write(to: snapshot.appendingPathComponent(weight.file))
        }
        return home
    }

    /// A stand-in for Seed-VC's inference.py: it "changes" a take by copying
    /// it, prints on standard output as the real one does, and fails, dies
    /// or hangs when the semitone setting says so.
    private static let standIn = """
    import json, os, shutil, sys, time
    device = "stub"
    def load_models(args):
        with open(os.path.join(os.getcwd(), "loads.txt"), "a") as record:
            record.write("x")
        print("Vocoder model total parameters: 122.00M")
        return ("model", None, None, None, None, None, {"sampling_rate": 44100})
    def main(args):
        load_models(args)
        with open(os.path.join(os.getcwd(), "last_args.json"), "w") as record:
            json.dump(vars(args), record)
        print("RTF: 1.0")
        if args.semi_tone_shift == 11:
            raise RuntimeError("boom")
        if args.semi_tone_shift == 12:
            sys.stderr.write("fatal: out of memory\\n")
            sys.stderr.flush()
            os._exit(3)
        if args.semi_tone_shift == 10:
            time.sleep(30)
        source_name = os.path.basename(args.source).split(".")[0]
        target_name = os.path.basename(args.target).split(".")[0]
        os.makedirs(args.output, exist_ok=True)
        shutil.copyfile(args.source, os.path.join(args.output, f"vc_{source_name}_{target_name}_{args.length_adjust}_{args.diffusion_steps}_{args.inference_cfg_rate}.wav"))
    """

    /// The system's Python runs the job runner in these tests; without it they are skipped.
    private func needPython() throws {
        let python = Process()
        python.executableURL = URL(fileURLWithPath: "/usr/bin/python3")
        python.arguments = ["-c", "print(1)"]
        python.standardOutput = FileHandle.nullDevice
        python.standardError = FileHandle.nullDevice
        do {
            try python.run()
            python.waitUntilExit()
        } catch {
            throw XCTSkip("/usr/bin/python3 cannot be started on this Mac")
        }
        if python.terminationStatus != 0 { throw XCTSkip("/usr/bin/python3 does not run on this Mac") }
    }

    // MARK: - The folder

    func testTheFolderCheckSaysExactlyWhatIsMissing() throws {
        XCTAssertEqual(VoiceChangerInstall.chosen().folder, nil)
        XCTAssertEqual(VoiceChangerInstall.chosen().problem,
                       "The voice changer is not set up. Download it, or choose the folder where Seed-VC is installed, in Settings › AI Services, under On this Mac.")

        let gone = VoiceChangerInstall(folder: outside.appendingPathComponent("nowhere"))
        XCTAssertEqual(gone.problem, "The voice changer's folder is gone: there is no folder at \(outside.path)/nowhere. Choose it again in Settings › AI Services.")

        let empty = outside.appendingPathComponent("empty", isDirectory: true)
        try FileManager.default.createDirectory(at: empty, withIntermediateDirectories: true)
        XCTAssertEqual(VoiceChangerInstall(folder: empty).missing,
                       ["Seed-VC's program (inference.py)", "its Python environment (.venv/bin/python)", "its weights (the checkpoints folder)"])
        XCTAssertEqual(VoiceChangerInstall(folder: empty).problem,
                       "\(empty.path) is not a working Seed-VC folder. It lacks Seed-VC's program (inference.py), its Python environment (.venv/bin/python) and its weights (the checkpoints folder).")

        let home = try seedVC(program: "")
        let whole = VoiceChangerInstall(folder: home)
        XCTAssertEqual(whole.missing, [])
        XCTAssertNil(whole.problem)
        XCTAssertTrue(whole.isReady)
        XCTAssertEqual(whole.python?.path, home.appendingPathComponent(".venv/bin/python").path)

        // One weight not yet fetched is named, with how Seed-VC gets it.
        try FileManager.default.removeItem(at: home.appendingPathComponent("checkpoints/models--lj1995--VoiceConversionWebUI"))
        XCTAssertEqual(VoiceChangerInstall(folder: home).missing, ["the pitch model (rmvpe.pt)"])
        let problem = try XCTUnwrap(VoiceChangerInstall(folder: home).problem)
        XCTAssertTrue(problem.hasSuffix("It lacks the pitch model (rmvpe.pt). Seed-VC fetches its weights the first time its own inference.py is run with the 44.1 kHz settings."), problem)

        // The choice is remembered in the settings, and forgotten.
        VoiceChangerInstall.choose(home)
        XCTAssertEqual(defaults.string(forKey: "pref.ai.voiceChanger.seedVCFolder"), home.standardizedFileURL.path)
        XCTAssertEqual(VoiceChangerInstall.chosen().folder?.path, home.standardizedFileURL.path)
        VoiceChangerInstall.choose(nil)
        XCTAssertNil(VoiceChangerInstall.chosen().folder)
    }

    // MARK: - The level

    func testAChangedTakeIsSetBackToTheLevelOfItsSource() {
        let source = tone(2, level: 0.2)
        // Seed-VC's takes come out 3 to 4 dB louder.
        let louder = tone(2, hz: 300, level: 0.2 * Float(pow(10, 3.5 / 20)), rate: 44_100)
        let matched = VoiceChanger.matched(louder, to: source)
        XCTAssertEqual(level(matched), level(source), accuracy: 0.0005)
        XCTAssertEqual(matched.count, louder.count)

        // A quieter answer is raised, but never so far that its loudest moment clips.
        var spiky = tone(2, level: 0.01)
        spiky[100] = 0.5
        let raised = VoiceChanger.matched(spiky, to: tone(2, level: 0.5))
        XCTAssertLessThanOrEqual(raised.map(abs).max() ?? 0, 0.981)
        XCTAssertGreaterThan(level(raised), level(spiky))

        // Silence on either side is left alone, and nothing that is not a number gets through.
        XCTAssertEqual(VoiceChanger.matched([0, 0, 0], to: source), [0, 0, 0])
        XCTAssertEqual(VoiceChanger.matched([0.1, .nan, -0.1], to: [0, 0, 0]), [0.1, 0, -0.1])
    }

    /// What the real model gave on 30 Dec 2026: a take 3 dB quieter than its
    /// source whose loudest moments are already at full scale. Turned up as a
    /// whole it would clip, and held under the ceiling as a whole it stays 3 dB
    /// short. Only the loudest moments are held down; the take gets its level.
    func testAQuietTakeWithLoudMomentsGetsItsLevelWithoutClipping() {
        let rate = 44_100
        let source = tone(2, level: 0.3, rate: rate)
        var changed = tone(2, hz: 300, level: 0.3 * Float(pow(10, -3.0 / 20)), rate: rate)
        for burst in stride(from: 2_000, to: changed.count - 100, by: 9_000) {
            for index in burst..<(burst + 20) { changed[index] = index % 2 == 0 ? 1.0 : -1.0 }
        }
        let matched = VoiceChanger.matched(changed, to: source)
        XCTAssertEqual(matched.count, changed.count)
        XCTAssertLessThanOrEqual(matched.map(abs).max() ?? 9, 0.98)
        XCTAssertEqual(Double(level(matched) / level(source)), 1, accuracy: 0.02, "within 0.2 dB of the source")
        // Away from a loud moment the sound is only turned up: the same shape, one gain.
        let gain = matched[1_000] / changed[1_000]
        XCTAssertGreaterThan(gain, 1.3)
        for index in [500, 1_200, 6_000, 40_000, 80_000] where abs(changed[index]) > 0.01 {
            XCTAssertEqual(matched[index] / changed[index], gain, accuracy: 0.001, "sample \(index)")
        }

        // The limiter by itself: nothing passes the ceiling, a sound under it is untouched,
        // and the gain eases in and out instead of jumping.
        XCTAssertEqual(VoiceChanger.limited([0.1, -0.5, 0.9]), [0.1, -0.5, 0.9])
        var spike = [Float](repeating: 0.5, count: 2_000)
        spike[1_000] = 2
        let held = VoiceChanger.limited(spike)
        XCTAssertLessThanOrEqual(held.map(abs).max() ?? 9, 0.98)
        XCTAssertEqual(held[0], 0.5)
        XCTAssertEqual(held[1_999], 0.5)
        XCTAssertEqual(held[700], 0.5, "more than two reaches away it is left alone")
        XCTAssertLessThan(held[990], 0.5)
        let steps = zip(held.dropFirst(), held).map { abs($0 - $1) }
        XCTAssertLessThan(steps.enumerated().filter { $0.offset != 999 && $0.offset != 1_000 }.map(\.element).max() ?? 1, 0.01)
    }

    func testTheTimeATakeNeedsCountsEveryTakeAndItsLength() {
        // Measured with the models loaded: 3.4 s in 16 to 23 s, 20.1 s in 83 s.
        XCTAssertEqual(VoiceChanger.estimate(seconds: 3.4, takes: 1, loaded: true), 19.6, accuracy: 0.01)
        XCTAssertEqual(VoiceChanger.estimate(seconds: 20.1, takes: 1, loaded: true), 86.4, accuracy: 0.01)
        // Forty-two short takes cost more than their length alone, and the first one loads the models.
        XCTAssertEqual(VoiceChanger.estimate(seconds: 150, takes: 42, loaded: false), 42 * 6 + 150 * 4 + 15, accuracy: 0.01)
        XCTAssertEqual(VoiceChanger.speedWords, "about 6 seconds a take plus 4 times its length")
    }

    func testChangingAFileGoesThroughTheSeam() async throws {
        let changer = ScriptedChanger()
        let take = try sound("take.wav", seconds: 3, level: 0.25)
        let actor = try sound("actor.wav", seconds: 6, hz: 240, rate: 44_100)
        let made = try await VoiceChanger.changed(source: take, reference: actor, using: changer)
        XCTAssertEqual(made.sampleRate, 44_100)
        XCTAssertEqual(made.seconds, 3, accuracy: 0.01)
        XCTAssertEqual(made.sourceSeconds, 3, accuracy: 0.001)
        XCTAssertEqual(level(made.samples), level(tone(3, level: 0.25)), accuracy: 0.001, "the scripted changer answers at 0.6; the take was 0.25")
        XCTAssertTrue(made.loadedModels)
        let heard = await changer.sources, voices = await changer.references
        XCTAssertEqual(heard, ["take.wav"])
        XCTAssertEqual(voices, ["actor.wav"])

        // The result is a 16-bit mono WAV file at the changer's rate.
        let file = outside.appendingPathComponent("out.wav")
        try made.wav.write(to: file)
        let back = try LocalVoiceSound.read(file)
        XCTAssertEqual(back.sampleRate, 44_100)
        XCTAssertEqual(made.wav.count, 44 + made.samples.count * 2)

        // What cannot be changed says why, and the changer is not asked.
        for (source, reference, said) in [
            (outside.appendingPathComponent("nothing.wav"), actor, "There is no sound file at"),
            (take, outside.appendingPathComponent("nobody.wav"), "There is no reference recording at"),
            (try sound("silent.wav", level: 0), actor, "“silent.wav” is silent")
        ] {
            do {
                _ = try await VoiceChanger.changed(source: source, reference: reference, using: changer)
                XCTFail("should have failed: \(said)")
            } catch {
                XCTAssertTrue((error.localizedDescription).contains(said), error.localizedDescription)
            }
        }
        await changer.set(state: .notSetUp("The voice changer is not set up."))
        do {
            _ = try await VoiceChanger.changed(source: take, reference: actor, using: changer)
            XCTFail("a changer that is not set up changes nothing")
        } catch {
            XCTAssertEqual(error as? VoiceChangerError, .notSetUp("The voice changer is not set up."))
        }
        let asked = await changer.sources
        XCTAssertEqual(asked.count, 1)
    }

    func testOtherModelsMakeRoomBeforeTheProgramStarts() async throws {
        let made = expectation(description: "room made")
        made.assertForOverFulfill = true
        VoiceChanger.makeRoom = { made.fulfill() }
        let changer = ScriptedChanger()
        let take = try sound("take.wav"), actor = try sound("actor.wav", seconds: 5, rate: 44_100)
        _ = try await VoiceChanger.changed(source: take, reference: actor, using: changer)
        // The second take finds the program started: nothing is asked to let go again.
        _ = try await VoiceChanger.changed(source: take, reference: actor, using: changer)
        await fulfillment(of: [made], timeout: 2)
    }

    // MARK: - The program (the shipped job runner, with a stand-in for Seed-VC)

    func testTheJobRunnerKeepsTheModelsLoadedAndAnswersOneLineATake() async throws {
        try needPython()
        let home = try seedVC(program: Self.standIn)
        let script = try XCTUnwrap(SeedVCWorker.shippedScript, "the job runner ships with the package")
        let source = try String(contentsOf: script, encoding: .utf8)
        XCTAssertTrue(source.contains("GNU General Public License"), "the job runner carries its licence")
        XCTAssertTrue(source.contains("version 3"))

        let worker = SeedVCWorker(install: { VoiceChangerInstall(folder: home) }, idleSeconds: 0.6, startSeconds: 60, jobSeconds: { _ in 30 })
        var status = await worker.status()
        XCTAssertEqual(status.state, .ready)
        XCTAssertFalse(status.loaded, "nothing runs until a take is changed")

        let take = try sound("My take.v2.wav", seconds: 1.5)
        let actor = try sound("actor.wav", seconds: 4, hz: 240, rate: 44_100)
        let first = try await worker.change(source: take, reference: actor, options: VoiceChangeOptions())
        XCTAssertEqual(first.audio.sampleRate, 24_000, "the stand-in gives the take back")
        XCTAssertEqual(first.audio.samples.count, 36_000)
        XCTAssertTrue(first.loadedModels)
        status = await worker.status()
        XCTAssertEqual(status.state, .ready)
        XCTAssertTrue(status.loaded)
        XCTAssertEqual(status.device, "stub")

        // What Seed-VC was asked: the settings the owner heard, on plainly named copies of the two sounds.
        let asked = try XCTUnwrap(JSONSerialization.jsonObject(with: Data(contentsOf: home.appendingPathComponent("last_args.json"))) as? [String: Any])
        XCTAssertEqual(asked["diffusion_steps"] as? Int, 30)
        XCTAssertEqual(asked["length_adjust"] as? Double, 1.0)
        XCTAssertEqual(asked["inference_cfg_rate"] as? Double, 0.7)
        XCTAssertEqual(asked["f0_condition"] as? Bool, true)
        XCTAssertEqual(asked["auto_f0_adjust"] as? Bool, true)
        XCTAssertEqual(asked["semi_tone_shift"] as? Int, 0)
        XCTAssertEqual(asked["fp16"] as? Bool, true)
        XCTAssertTrue(asked["checkpoint"] is NSNull)
        XCTAssertEqual((asked["source"] as? String).map { URL(fileURLWithPath: $0).lastPathComponent }, "source.wav")
        XCTAssertEqual((asked["target"] as? String).map { URL(fileURLWithPath: $0).lastPathComponent }, "reference.wav")
        XCTAssertFalse(FileManager.default.fileExists(atPath: (asked["output"] as? String) ?? "/"), "the job's folder is removed when it is done")

        // A second take: the same program, the models not loaded again.
        var options = VoiceChangeOptions()
        options.diffusionSteps = 20
        options.matchPitch = false
        let second = try await worker.change(source: take, reference: actor, options: options)
        XCTAssertFalse(second.loadedModels)
        let starts = await worker.starts
        XCTAssertEqual(starts, 1)
        XCTAssertEqual(try String(contentsOf: home.appendingPathComponent("loads.txt"), encoding: .utf8), "x")
        let again = try XCTUnwrap(JSONSerialization.jsonObject(with: Data(contentsOf: home.appendingPathComponent("last_args.json"))) as? [String: Any])
        XCTAssertEqual(again["diffusion_steps"] as? Int, 20)
        XCTAssertEqual(again["auto_f0_adjust"] as? Bool, false)
        status = await worker.status()
        XCTAssertNotNil(status.lastSpeed)

        // A take Seed-VC refuses fails by itself; the program stays for the next one.
        options = VoiceChangeOptions()
        options.semitones = 11
        do {
            _ = try await worker.change(source: take, reference: actor, options: options)
            XCTFail("the stand-in raises")
        } catch {
            XCTAssertEqual(error as? VoiceChangerError, .failed("Seed-VC could not change the take: RuntimeError: boom"))
        }
        status = await worker.status()
        XCTAssertEqual(status.state, .failed("Seed-VC could not change the take: RuntimeError: boom"))
        XCTAssertTrue(status.loaded)
        _ = try await worker.change(source: take, reference: actor, options: VoiceChangeOptions())
        status = await worker.status()
        XCTAssertEqual(status.state, .ready, "a take that works clears the failure")
        let stillOne = await worker.starts
        XCTAssertEqual(stillOne, 1)

        // Left idle, the program lets go of its memory by itself.
        try await Task.sleep(nanoseconds: 1_500_000_000)
        status = await worker.status()
        XCTAssertFalse(status.loaded)
        _ = try await worker.change(source: take, reference: actor, options: VoiceChangeOptions())
        let restarted = await worker.starts
        XCTAssertEqual(restarted, 2)
        await worker.stop()
        status = await worker.status()
        XCTAssertFalse(status.loaded)
    }

    /// A folder the app downloaded is complete, so its program is kept off
    /// the network; a folder of the person's own runs as it always has.
    func testADownloadedFolderRunsWithoutTheNetworkAndAChosenOneAsBefore() async throws {
        try needPython()
        let telling = Self.standIn.replacingOccurrences(of: "    print(\"RTF: 1.0\")\n", with: """
            print("RTF: 1.0")
            with open(os.path.join(os.getcwd(), "network.json"), "w") as record:
                json.dump({name: os.environ.get(name) for name in ("HF_HUB_OFFLINE", "TRANSFORMERS_OFFLINE", "HF_HUB_DISABLE_IMPLICIT_TOKEN")}, record)

        """)
        XCTAssertNotEqual(telling, Self.standIn)
        let take = try sound("take.wav", seconds: 1), actor = try sound("actor.wav", seconds: 3, hz: 240)
        func told(_ home: URL) async throws -> [String: String?] {
            let worker = SeedVCWorker(install: { VoiceChangerInstall(folder: home) }, idleSeconds: 0, startSeconds: 60, jobSeconds: { _ in 30 })
            _ = try await worker.change(source: take, reference: actor, options: VoiceChangeOptions())
            await worker.stop()
            let data = try Data(contentsOf: home.appendingPathComponent("network.json"))
            return try JSONDecoder().decode([String: String?].self, from: data)
        }

        let own = try seedVC(program: telling, named: "own")
        XCTAssertFalse(VoiceChangerInstall(folder: own).isDownloadedByApp)
        let before = try await told(own)
        XCTAssertEqual(before["HF_HUB_OFFLINE"] ?? nil, ProcessInfo.processInfo.environment["HF_HUB_OFFLINE"], "a chosen folder is given the app's own environment, unchanged")
        XCTAssertEqual(before["TRANSFORMERS_OFFLINE"] ?? nil, ProcessInfo.processInfo.environment["TRANSFORMERS_OFFLINE"])

        let downloaded = try seedVC(program: telling, named: "downloaded")
        let marks = VoiceChangerInstall.marks(in: downloaded)
        try FileManager.default.createDirectory(at: marks, withIntermediateDirectories: true)
        try "1".write(to: marks.appendingPathComponent(VoiceChangerInstall.weightsMark), atomically: true, encoding: .utf8)
        XCTAssertTrue(VoiceChangerInstall(folder: downloaded).isDownloadedByApp)
        let after = try await told(downloaded)
        XCTAssertEqual(after["HF_HUB_OFFLINE"] ?? nil, "1")
        XCTAssertEqual(after["TRANSFORMERS_OFFLINE"] ?? nil, "1")
        XCTAssertEqual(after["HF_HUB_DISABLE_IMPLICIT_TOKEN"] ?? nil, "1")
    }

    func testAProgramThatDiesOrHangsIsReportedAndStartedAgain() async throws {
        try needPython()
        let home = try seedVC(program: Self.standIn)
        let worker = SeedVCWorker(install: { VoiceChangerInstall(folder: home) }, idleSeconds: 0, startSeconds: 60, jobSeconds: { _ in 2 })
        let take = try sound("take.wav", seconds: 1), actor = try sound("actor.wav", seconds: 4, rate: 44_100)

        // It dies in the middle of a take: what it said last is the reason.
        var options = VoiceChangeOptions()
        options.semitones = 12
        do {
            _ = try await worker.change(source: take, reference: actor, options: options)
            XCTFail("the stand-in exits")
        } catch {
            let said = error.localizedDescription
            XCTAssertTrue(said.hasPrefix("The voice changer stopped while changing the take."), said)
            XCTAssertTrue(said.contains("fatal: out of memory"), said)
        }
        var status = await worker.status()
        XCTAssertFalse(status.loaded)

        // It hangs: it is stopped when the take's time is up.
        options.semitones = 10
        let began = Date()
        do {
            _ = try await worker.change(source: take, reference: actor, options: options)
            XCTFail("the stand-in sleeps")
        } catch {
            XCTAssertEqual(error as? VoiceChangerError, .tookTooLong(seconds: 2))
            XCTAssertEqual(error.localizedDescription, "The voice changer did not finish within 2 seconds and was stopped.")
        }
        XCTAssertLessThan(Date().timeIntervalSince(began), 15)

        // The next take starts it afresh.
        let good = try await worker.change(source: take, reference: actor, options: VoiceChangeOptions())
        XCTAssertEqual(good.audio.samples.count, 24_000)
        let starts = await worker.starts
        XCTAssertEqual(starts, 3)
        status = await worker.status()
        XCTAssertEqual(status.state, .ready)
        worker.stopAtQuit()
    }

    func testAFolderThatCannotRunSaysWhy() async throws {
        try needPython()
        let take = try sound("take.wav", seconds: 1), actor = try sound("actor.wav", seconds: 4, rate: 44_100)

        // No folder: nothing is started.
        let none = SeedVCWorker(install: { VoiceChangerInstall(folder: nil) })
        do {
            _ = try await none.change(source: take, reference: actor, options: VoiceChangeOptions())
            XCTFail("there is no folder")
        } catch {
            XCTAssertEqual(error as? VoiceChangerError, .notSetUp(VoiceChangerInstall(folder: nil).problem ?? ""))
        }
        let never = await none.starts
        XCTAssertEqual(never, 0)
        let state = await none.status().state
        XCTAssertEqual(state, .notSetUp(VoiceChangerInstall(folder: nil).problem ?? ""))

        // A Seed-VC whose own program will not load (a broken environment).
        let broken = try seedVC(program: "import a_package_that_is_not_installed\n", named: "broken")
        let worker = SeedVCWorker(install: { VoiceChangerInstall(folder: broken) }, startSeconds: 60)
        do {
            _ = try await worker.change(source: take, reference: actor, options: VoiceChangeOptions())
            XCTFail("its program cannot be imported")
        } catch {
            let said = error.localizedDescription
            XCTAssertTrue(said.hasPrefix("Seed-VC could not be loaded in "), said)
            XCTAssertTrue(said.contains("No module named 'a_package_that_is_not_installed'"), said)
        }
        let after = await worker.status()
        XCTAssertFalse(after.loaded)
        guard case .failed = after.state else { return XCTFail("\(after.state)") }
    }

    // MARK: - A film's takes

    func testAChangedTakeBecomesTheLinesTakeAndTheOriginalIsKept() async throws {
        var project = film()
        for id in ["m1", "m2", "t1"] { try voice(id, in: &project) }
        try reference("Anita audition.wav", for: "Mara", in: &project)
        let bridge = FakeBridge(project: project, folder: folder)
        let changer = ScriptedChanger()
        let mara = project.characters[0]
        let before = try Data(contentsOf: folder.appendingPathComponent("assets/audio/dialogues/m1.wav"))

        var standing = VoiceChangerTakes.standing(of: mara, in: project, projectFolder: folder)
        XCTAssertEqual([standing.lines, standing.voiced, standing.changed, standing.toChange, standing.restorable], [2, 2, 0, 2, 0])
        XCTAssertEqual(standing.secondsToChange, 4, accuracy: 0.01)

        var seen: [String] = []
        let lines = VoiceChangerTakes.linesToChange(of: mara, in: project, projectFolder: folder)
        let result = await VoiceChangeRun.change(lines: lines, of: mara, bridge: bridge, using: changer) { done, all in seen.append("\(done)/\(all)") }
        XCTAssertEqual([result.changed, result.failed, result.left], [2, 0, 0])
        XCTAssertNil(result.problem)
        XCTAssertEqual(result.summary, "2 takes changed")
        XCTAssertEqual(result.soundSeconds, 4, accuracy: 0.01)
        XCTAssertEqual(seen, ["0/2", "1/2", "2/2"])
        XCTAssertEqual(bridge.changed, ["assets/audio/dialogues/m1.wav", "assets/audio/dialogues/m2.wav"], "what shows and plays the takes is told")
        XCTAssertEqual(bridge.edits, 0, "the line's sound path did not change, so the project file is not touched")

        // The line now plays the changed take: the changer's rate, the level of the take it was made from.
        let now = try LocalVoiceSound.read(folder.appendingPathComponent("assets/audio/dialogues/m1.wav"))
        XCTAssertEqual(now.sampleRate, 44_100)
        XCTAssertEqual(Double(now.samples.count) / 44_100, 2, accuracy: 0.01)
        XCTAssertEqual(level(now.samples), level(tone(2)), accuracy: 0.001)

        // Both takes are in the line's takes; the changed one is in use and names where it came from.
        var book = SoundTakes.book(line: "m1", projectFolder: folder)
        XCTAssertEqual(book.takes.map(\.kind), ["voiced", "changed"])
        XCTAssertEqual(book.takes.map(\.note), ["As it was", "In the voice of Anita audition.wav"])
        XCTAssertEqual(book.current, "take-2")
        XCTAssertEqual(book.takes[1].source, "take-1")
        XCTAssertEqual(book.takes[1].reference, VoiceChangerTakes.mark(of: folder.appendingPathComponent(VoiceChoice.chosenPath(of: mara))))
        XCTAssertEqual(try Data(contentsOf: folder.appendingPathComponent(book.takes[0].file)), before, "the take it was made from is kept as it was")
        let heard = await changer.sources
        XCTAssertEqual(heard, ["take-1.wav", "take-1.wav"])
        let voices = await changer.references
        XCTAssertEqual(voices, ["voice.wav", "voice.wav"])

        standing = VoiceChangerTakes.standing(of: mara, in: project, projectFolder: folder)
        XCTAssertEqual([standing.changed, standing.toChange, standing.restorable], [2, 0, 2])
        XCTAssertTrue(VoiceChangerTakes.linesToChange(of: mara, in: project, projectFolder: folder).isEmpty, "a take already in the voice is not changed twice")
        XCTAssertEqual(VoiceChangerTakes.linesToChange(of: mara, in: project, projectFolder: folder, again: true).count, 2)
        // Teo was not touched.
        XCTAssertTrue(SoundTakes.book(line: "t1", projectFolder: folder).takes.isEmpty)

        // Changed again, it is made from the take it was first made from, never from the changed sound.
        _ = await VoiceChangeRun.change(lines: [try line("m1", in: project)], of: mara, bridge: bridge, using: changer)
        book = SoundTakes.book(line: "m1", projectFolder: folder)
        XCTAssertEqual(book.takes.map(\.kind), ["voiced", "changed", "changed"])
        XCTAssertEqual(book.takes[2].source, "take-1")
        XCTAssertEqual(book.current, "take-3")
        let third = await changer.sources.last
        XCTAssertEqual(third, "take-1.wav")

        // Putting the originals back: the same bytes as before, and the changed takes stay to be used again.
        let restored = VoiceChangeRun.restore(lines: SoundDesk.lines(in: project), bridge: bridge)
        XCTAssertEqual(restored.restored, 2)
        XCTAssertEqual(restored.untouched, 2, "Teo's lines play no changed take")
        XCTAssertNil(restored.problem)
        XCTAssertEqual(try Data(contentsOf: folder.appendingPathComponent("assets/audio/dialogues/m1.wav")), before)
        book = SoundTakes.book(line: "m1", projectFolder: folder)
        XCTAssertEqual(book.current, "take-1")
        XCTAssertEqual(book.takes.count, 3)
        standing = VoiceChangerTakes.standing(of: mara, in: project, projectFolder: folder)
        XCTAssertEqual([standing.changed, standing.toChange, standing.restorable], [0, 2, 0])
        XCTAssertEqual(VoiceChangeRun.restore(lines: SoundDesk.lines(in: project), bridge: bridge).restored, 0, "there is nothing left to put back")
    }

    func testARecordingInAnotherFormatGoesBackUnderItsOwnName() async throws {
        // A take brought in as an actor's recording is not a WAV file: the line's sound has a name of its own.
        var project = film(1)
        let path = "\(SoundDesk.takeFolder)/actor-m1.aiff"
        let file = folder.appendingPathComponent(path)
        try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        do {
            let out = try AVAudioFile(forWriting: file, settings: [
                AVFormatIDKey: kAudioFormatLinearPCM, AVSampleRateKey: 24_000, AVNumberOfChannelsKey: 1,
                AVLinearPCMBitDepthKey: 16, AVLinearPCMIsBigEndianKey: true, AVLinearPCMIsFloatKey: false])
            let samples = tone(2)
            let buffer = try XCTUnwrap(AVAudioPCMBuffer(pcmFormat: out.processingFormat, frameCapacity: AVAudioFrameCount(samples.count)))
            buffer.frameLength = AVAudioFrameCount(samples.count)
            let channel = try XCTUnwrap(buffer.floatChannelData)[0]
            for (index, sample) in samples.enumerated() { channel[index] = sample }
            try out.write(from: buffer)
        }
        try SoundDesk.setTake(path, line: "m1", in: &project)
        try reference("Anita audition.wav", for: "Mara", in: &project)
        let bridge = FakeBridge(project: project, folder: folder)
        let before = try Data(contentsOf: file)

        let result = await VoiceChangeRun.change(lines: [try line("m1", in: project)], of: project.characters[0], bridge: bridge, using: ScriptedChanger())
        XCTAssertEqual([result.changed, result.failed], [1, 0], result.problem ?? "")
        XCTAssertEqual(try line("m1", in: bridge.project).take, "assets/audio/dialogues/m1.wav", "a changed take is a WAV file at the line's own path")
        XCTAssertEqual(bridge.edits, 1)
        let book = SoundTakes.book(line: "m1", projectFolder: folder)
        XCTAssertEqual(book.takes.map(\.file), ["assets/audio/dialogues/takes/m1/take-1.aiff", "assets/audio/dialogues/takes/m1/take-2.wav"])

        // Put back, the recording is under its own extension again, so it still opens.
        let restored = VoiceChangeRun.restore(lines: [try line("m1", in: bridge.project)], bridge: bridge)
        XCTAssertEqual(restored.restored, 1)
        XCTAssertNil(restored.problem)
        let now = try line("m1", in: bridge.project)
        XCTAssertEqual(now.take, "assets/audio/dialogues/m1.aiff")
        XCTAssertEqual(try Data(contentsOf: folder.appendingPathComponent(now.take)), before)
        XCTAssertEqual(try LocalVoiceSound.read(folder.appendingPathComponent(now.take)).sampleRate, 24_000)
        XCTAssertEqual(SoundTakes.book(line: "m1", projectFolder: folder).current, "take-1")
        XCTAssertNil(VoiceChangerTakes.changedTake(of: now, projectFolder: folder))
        // And it can be changed again, from the recording.
        let changer = ScriptedChanger()
        let again = await VoiceChangeRun.change(lines: [now], of: project.characters[0], bridge: bridge, using: changer)
        XCTAssertEqual(again.changed, 1)
        let heard = await changer.sources
        XCTAssertEqual(heard, ["take-1.aiff"])
    }

    func testALineVoicedAgainOrARecordingReplacedIsChangedAfresh() async throws {
        var project = film()
        for id in ["m1", "m2"] { try voice(id, in: &project) }
        try reference("Anita audition.wav", for: "Mara", in: &project)
        let bridge = FakeBridge(project: project, folder: folder)
        let changer = ScriptedChanger()
        var mara = project.characters[0]
        _ = await VoiceChangeRun.change(lines: SoundDesk.lines(in: project, character: "Mara"), of: mara, bridge: bridge, using: changer)

        // The line is voiced again: its sound is new, so it no longer plays the changed take.
        try voice("m1", in: &project, seconds: 3, hz: 150)
        let fresh = try Data(contentsOf: folder.appendingPathComponent("assets/audio/dialogues/m1.wav"))
        XCTAssertNil(VoiceChangerTakes.changedTake(of: try line("m1", in: project), projectFolder: folder))
        XCTAssertEqual(VoiceChangerTakes.linesToChange(of: mara, in: project, projectFolder: folder).map(\.uuid), ["m1"])
        XCTAssertNil(try VoiceChangerTakes.restore(try line("m1", in: project), projectFolder: folder), "there is nothing of the change left in it to undo")
        _ = await VoiceChangeRun.change(lines: [try line("m1", in: project)], of: mara, bridge: bridge, using: changer)
        var book = SoundTakes.book(line: "m1", projectFolder: folder)
        XCTAssertEqual(book.takes.map(\.kind), ["voiced", "changed", "voiced", "changed"])
        XCTAssertEqual(book.takes[2].note, "Before its voice was changed")
        XCTAssertEqual(book.takes[3].source, "take-3")
        XCTAssertEqual(try Data(contentsOf: folder.appendingPathComponent(book.takes[2].file)), fresh, "the new voicing is kept before it is replaced")
        XCTAssertEqual(try VoiceChangerTakes.restore(try line("m1", in: project), projectFolder: folder), "assets/audio/dialogues/m1.wav")
        XCTAssertEqual(try Data(contentsOf: folder.appendingPathComponent("assets/audio/dialogues/m1.wav")), fresh)

        // Another recording becomes the reference: the takes changed to the first one are told apart.
        try reference("Second actor.wav", for: "Mara", in: &project, hz: 400)
        bridge.project = project
        mara = project.characters[0]
        let standing = VoiceChangerTakes.standing(of: mara, in: project, projectFolder: folder)
        XCTAssertEqual([standing.voiced, standing.changed, standing.changedEarlier, standing.toChange, standing.restorable], [2, 0, 1, 2, 1])
        XCTAssertEqual(VoiceChangerTakes.linesToChange(of: mara, in: project, projectFolder: folder).map(\.uuid), ["m1", "m2"])
        _ = await VoiceChangeRun.change(lines: [try line("m2", in: project)], of: mara, bridge: bridge, using: changer)
        book = SoundTakes.book(line: "m2", projectFolder: folder)
        XCTAssertEqual(book.takes.last?.note, "In the voice of Second actor.wav")
        XCTAssertEqual(book.takes.last?.source, "take-1", "still made from the take as it was first voiced")
    }

    func testWhatCannotBeChangedLeavesTheTakesAsTheyWere() async throws {
        var project = film(3)
        for id in ["m1", "m2", "m3", "t1"] { try voice(id, in: &project) }
        try reference("Anita audition.wav", for: "Mara", in: &project)
        let bridge = FakeBridge(project: project, folder: folder)
        let changer = ScriptedChanger()
        let mara = project.characters[0], teo = project.characters[1]
        let lines = SoundDesk.lines(in: project, character: "Mara")
        let before = try Data(contentsOf: folder.appendingPathComponent("assets/audio/dialogues/m1.wav"))

        // Not set up: nothing is written, not even the keeping of the original.
        await changer.set(state: .notSetUp("The voice changer is not set up."))
        var result = await VoiceChangeRun.change(lines: lines, of: mara, bridge: bridge, using: changer)
        XCTAssertEqual([result.changed, result.failed, result.left], [0, 0, 3])
        XCTAssertEqual(result.problem, "The voice changer is not set up.")
        XCTAssertFalse(FileManager.default.fileExists(atPath: folder.appendingPathComponent(SoundTakes.folder(line: "m1")).path))
        await changer.set(state: .ready)

        // No reference: said, and nothing is tried.
        result = await VoiceChangeRun.change(lines: [try line("t1", in: project)], of: teo, bridge: bridge, using: changer)
        XCTAssertEqual(result.problem, "Teo has no voice reference. Give them a recording in Sound › Cast, under Actor's voice.")
        XCTAssertEqual(result.left, 1)
        let untouched = await changer.sources
        XCTAssertTrue(untouched.isEmpty)

        // One take fails: the others are changed, and the failed line still plays what it played.
        // (A line's first take is kept as take-1, which is what the changer is handed.)
        try voice("m2", in: &project, seconds: 2.5)
        _ = try SoundTakes.keep(folder.appendingPathComponent("assets/audio/dialogues/m2.wav"), line: "m2", kind: "voiced", direction: "", note: "First",
                                inUse: false, projectFolder: folder)
        _ = try SoundTakes.keep(folder.appendingPathComponent("assets/audio/dialogues/m2.wav"), line: "m2", kind: "voiced", direction: "", note: "Second",
                                inUse: true, projectFolder: folder)
        await changer.fail(["take-2.wav"])
        let second = try Data(contentsOf: folder.appendingPathComponent("assets/audio/dialogues/m2.wav"))
        result = await VoiceChangeRun.change(lines: lines, of: mara, bridge: bridge, using: changer)
        XCTAssertEqual([result.changed, result.failed, result.left], [2, 1, 0])
        XCTAssertEqual(result.summary, "2 takes changed, 1 failed")
        XCTAssertEqual(result.lines.map(\.changed), [true, false, true])
        XCTAssertEqual(result.lines[1].note, "Seed-VC could not change the take: boom")
        XCTAssertEqual(try Data(contentsOf: folder.appendingPathComponent("assets/audio/dialogues/m2.wav")), second)
        XCTAssertEqual(SoundTakes.book(line: "m2", projectFolder: folder).current, "take-2")
        XCTAssertNotEqual(try Data(contentsOf: folder.appendingPathComponent("assets/audio/dialogues/m1.wav")), before)

        // Three failures in a row are the changer, not the takes: the run stops.
        _ = VoiceChangeRun.restore(lines: lines, bridge: bridge)
        await changer.failAll(true)
        var long = film(6)
        for number in 1...6 { try voice("m\(number)", in: &long) }
        long.characters = project.characters
        let longBridge = FakeBridge(project: long, folder: folder)
        result = await VoiceChangeRun.change(lines: SoundDesk.lines(in: long, character: "Mara"), of: mara, bridge: longBridge, using: changer)
        XCTAssertEqual([result.changed, result.failed, result.left], [0, 3, 3])

        // Asked to stop, it stops before the next take.
        await changer.failAll(false)
        var done = 0
        result = await VoiceChangeRun.change(lines: SoundDesk.lines(in: long, character: "Mara"), of: mara, bridge: longBridge, using: changer,
                                             progress: { finished, _ in done = finished }, shouldStop: { done >= 2 })
        XCTAssertEqual([result.changed, result.failed, result.left], [2, 0, 4])

        // A line with no take, and a take whose file is gone.
        do {
            _ = try await VoiceChangerTakes.change(try line("t2", in: project), to: folder.appendingPathComponent(VoiceChoice.chosenPath(of: mara)),
                                                   named: "x", projectFolder: folder, using: changer)
            XCTFail("t2 has no take")
        } catch {
            XCTAssertEqual(error.localizedDescription, "This line has no take to change. Voice it first.")
        }
        try FileManager.default.removeItem(at: folder.appendingPathComponent("assets/audio/dialogues/t1.wav"))
        do {
            _ = try await VoiceChangerTakes.change(try line("t1", in: project), to: folder.appendingPathComponent(VoiceChoice.chosenPath(of: mara)),
                                                   named: "x", projectFolder: folder, using: changer)
            XCTFail("t1's file is gone")
        } catch {
            XCTAssertEqual(error.localizedDescription, "The take of this line is missing from the project's files.")
        }
    }

    func testTheTakesBookKeepsWhereAChangedTakeCameFrom() throws {
        // The new fields are written and read back.
        var book = SoundTakeBook()
        var changed = SoundTake(id: "take-2", file: "assets/audio/dialogues/takes/d1/take-2.wav", direction: "quiet", note: "In the voice of A.wav",
                                kind: "changed", made: Date(timeIntervalSince1970: 1_800_000_000))
        changed.source = "take-1"
        changed.reference = "0a1b2c3d4e5f"
        book.takes = [changed]
        book.current = "take-2"
        try SoundTakes.save(book, line: "d1", projectFolder: folder)
        XCTAssertEqual(SoundTakes.book(line: "d1", projectFolder: folder), book)

        // A book written before the voice changer still reads, with nothing to undo.
        let old = #"{"base":"","current":"take-1","phrases":[],"takes":[{"direction":"","file":"assets/audio/dialogues/takes/d2/take-1.wav","id":"take-1","kind":"voiced","made":"2026-12-01T10:00:00Z","note":"As it was"}]}"#
        let url = folder.appendingPathComponent(SoundTakes.folder(line: "d2")).appendingPathComponent("takes.json")
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data(old.utf8).write(to: url)
        let read = SoundTakes.book(line: "d2", projectFolder: folder)
        XCTAssertEqual(read.takes.count, 1)
        XCTAssertNil(read.takes[0].source)
        XCTAssertNil(read.takes[0].reference)
    }

    // MARK: - A recording without its words

    func testARecordingWithoutItsWordsServesTheVoiceChangerAlone() throws {
        var project = film()
        try reference("Anita audition.wav", for: "Mara", in: &project)
        let mara = project.characters[0]
        XCTAssertTrue(VoiceChoice.isRecording(mara))
        XCTAssertNil(mara.voiceReferenceText)
        XCTAssertEqual(VoiceChoice.state(of: mara, projectFolder: folder, copies: true), .recordingWithoutWords)
        XCTAssertEqual(VoiceChoice.changerReference(for: mara, projectFolder: folder)?.lastPathComponent, "voice.wav")
        XCTAssertEqual(VoiceChoice.referenceName(of: mara), "Anita audition.wav")

        // The copying model is not handed it: it needs the words.
        XCTAssertNil(VoiceChoice.reference(for: mara, projectFolder: folder))
        let request = SpeechGenerationRequest.line(text: "Where are you going?", characterName: "Mara", character: mara,
                                                   provider: .onDevice, projectFolder: folder)
        XCTAssertNil(request.voiceReference)
        XCTAssertFalse(VoiceChoice.isCopied(mara, text: "Where are you going?", projectFolder: folder, copies: true))
        let plan = CharacterVoicePlan.of(mara, service: "device", preferred: LocalVoiceCatalog.qwen, downloaded: [LocalVoiceCatalog.qwen.id],
                                         projectFolder: folder, copies: true)
        XCTAssertEqual(plan.model, LocalVoiceCatalog.qwen.displayName, "lines are still made from the description")
        XCTAssertEqual(plan.warning?.hasPrefix("Mara's recording has no words typed for it"), true, plan.warning ?? "")

        // Which model can use a recording is said in one sentence either way.
        XCTAssertTrue(VoiceChoice.recordingUse(words: " ").hasPrefix("Without its words, only the voice changer (Seed-VC) can use this recording"))
        XCTAssertTrue(VoiceChoice.recordingUse(words: "Good evening.").hasPrefix("Qwen3-TTS Voice Copy speaks new lines in this voice, and the voice changer (Seed-VC) changes takes"))

        // With its words, both can; a made voice is a reference for the changer too.
        var teo = project.characters[1]
        try VoiceChoice.use(recording: try sound("Teo.wav", seconds: 5), words: "Good evening.", for: &teo, projectFolder: folder)
        XCTAssertEqual(VoiceChoice.state(of: teo, projectFolder: folder, copies: true), .chosen)
        XCTAssertNotNil(VoiceChoice.reference(for: teo, projectFolder: folder))
        XCTAssertNotNil(VoiceChoice.changerReference(for: teo, projectFolder: folder))
        try FileManager.default.removeItem(at: folder.appendingPathComponent(VoiceChoice.chosenPath(of: teo)))
        XCTAssertNil(VoiceChoice.changerReference(for: teo, projectFolder: folder))
        XCTAssertNil(VoiceChoice.changerReference(for: Character(name: "New"), projectFolder: folder))
    }

    // MARK: - An agent's tools

    func testAnAgentReadsAndSetsUpTheVoiceChanger() async throws {
        // The real worker, reading its folder from the settings; no program is started by any of this.
        VoiceChanger.shared = SeedVCWorker(install: { VoiceChangerInstall.chosen() })
        let host = EditorToolHost(session: EditSession(projectFolder: folder))

        var state = try await call(host, "sound_voice_changer", .object([:]))
        XCTAssertEqual(state["model"]?.stringValue, "Seed-VC")
        XCTAssertEqual(state["setUp"]?.boolValue, false)
        XCTAssertEqual(state["state"]?.stringValue, "not set up")
        XCTAssertEqual(state["lacks"]?.arrayValue?.compactMap(\.stringValue), ["a Seed-VC folder (none is chosen)"])
        XCTAssertEqual(state["licence"]?.stringValue, "GPL-3.0")
        XCTAssertEqual(state["measuredSpeed"]?.doubleValue, 4)
        XCTAssertEqual(state["perTakeSeconds"]?.doubleValue, 6)
        XCTAssertTrue(state["note"]?.stringValue?.contains("sound_voice_changer_set") ?? false)
        XCTAssertNil(state["characters"], "no project is open")

        await refused(host, "sound_voice_changer_set", .object([:]), saying: "give folder or stop")
        let empty = outside.appendingPathComponent("empty", isDirectory: true)
        try FileManager.default.createDirectory(at: empty, withIntermediateDirectories: true)
        await refused(host, "sound_voice_changer_set", ["folder": .string(empty.path)],
                      saying: "is not a working Seed-VC folder. It lacks Seed-VC's program (inference.py), its Python environment (.venv/bin/python) and its weights (the checkpoints folder). The folder was not set.")
        XCTAssertNil(VoiceChangerInstall.chosen().folder)

        let home = try seedVC(program: "")
        state = try await call(host, "sound_voice_changer_set", ["folder": .string(home.path)])
        XCTAssertEqual(state["setUp"]?.boolValue, true)
        XCTAssertEqual(state["state"]?.stringValue, "ready")
        XCTAssertEqual(state["folder"]?.stringValue, home.standardizedFileURL.path)
        XCTAssertEqual(state["programStarted"]?.boolValue, false)
        XCTAssertEqual(state["lacks"]?.arrayValue?.count, 0)

        // With a project open, each character's takes are counted.
        var project = film()
        for id in ["m1", "t1", "t2"] { try voice(id, in: &project) }
        try reference("Anita audition.wav", for: "Mara", in: &project)
        let bridge = FakeBridge(project: project, folder: folder)
        host.sound = bridge
        state = try await call(host, "sound_voice_changer", .object([:]))
        let rows = state["characters"]?.arrayValue ?? []
        XCTAssertEqual(rows.map { $0["character"]?.stringValue }, ["Mara", "Teo"])
        XCTAssertEqual(rows[0]["hasReference"]?.boolValue, true)
        XCTAssertEqual(rows[0]["reference"]?.stringValue, "Anita audition.wav")
        XCTAssertEqual([rows[0]["lines"]?.intValue, rows[0]["takes"]?.intValue, rows[0]["changed"]?.intValue, rows[0]["toChange"]?.intValue], [2, 1, 0, 1])
        XCTAssertEqual(rows[0]["secondsToChange"]?.doubleValue ?? 0, 2, accuracy: 0.05)
        XCTAssertEqual(rows[1]["hasReference"]?.boolValue, false)
        XCTAssertEqual([rows[1]["takes"]?.intValue, rows[1]["toChange"]?.intValue], [2, 0], "without a reference there is nothing to change to")

        // Forgetting the folder.
        state = try await call(host, "sound_voice_changer_set", ["folder": ""])
        XCTAssertEqual(state["setUp"]?.boolValue, false)
        XCTAssertNil(VoiceChangerInstall.chosen().folder)
    }

    func testAnAgentChangesACharactersTakesAndPutsThemBack() async throws {
        let changer = ScriptedChanger()
        VoiceChanger.shared = changer
        var project = film(14)
        for number in 1...14 { try voice("m\(number)", in: &project, seconds: 1) }
        try voice("t1", in: &project, seconds: 1)
        let bridge = FakeBridge(project: project, folder: folder)
        let host = EditorToolHost(session: EditSession(projectFolder: folder))
        host.sound = bridge
        let before = try Data(contentsOf: folder.appendingPathComponent("assets/audio/dialogues/m1.wav"))

        // Refusals, each saying what to do.
        await refused(host, "sound_voice_change", .object([:]), saying: "name a character, or give line ids")
        await refused(host, "sound_voice_change", ["character": "Nobody"], saying: "there is no character called “Nobody”")
        await refused(host, "sound_voice_change", ["character": "Mara"],
                      saying: "Mara has no voice reference. Give them one with sound_voice_sample (a recording of the voice; its words are not needed for the voice changer)")
        await refused(host, "sound_voice_change", ["lines": ["m1", "zzz"]], saying: "no line has the id zzz")
        await refused(host, "sound_voice_change", ["lines": ["t1", "t2", "t3"]], saying: "no take on lines t2, t3. Voice them first (sound_lines_voice)")
        await refused(host, "sound_voice_change", ["character": "Mara", "steps": 5], saying: "steps is 10 to 100")

        // A recording without its words is enough for the changer.
        let actor = try sound("Anita audition.wav", seconds: 5, hz: 240, rate: 44_100)
        let kept = try await call(host, "sound_voice_sample", ["character": "Mara", "path": .string(actor.path)])
        XCTAssertEqual(kept["usedBy"]?.arrayValue?.compactMap(\.stringValue), ["changer"])
        XCTAssertEqual(kept["copied"]?.boolValue, false)
        XCTAssertTrue(kept["note"]?.stringValue?.contains("Kept without its words, so only the voice changer can use it") ?? false, kept["note"]?.stringValue ?? "")
        XCTAssertNil(bridge.project?.characters[0].voiceReferenceText)

        await changer.set(state: .notSetUp("The voice changer is not set up. Choose the folder where Seed-VC is installed in Settings › AI Services, under On this Mac."))
        await refused(host, "sound_voice_change", ["character": "Mara"], saying: "Nothing was changed. sound_voice_changer_set sets the folder.")
        await changer.set(state: .ready)
        let teoHasNone = bridge.project
        var silent = try XCTUnwrap(teoHasNone)
        silent.characters.append(Character(name: "Ilya"))
        bridge.project = silent
        await refused(host, "sound_voice_change", ["character": "Ilya"], saying: "Ilya speaks no lines, so there are no takes")
        await refused(host, "sound_voice_change", ["character": "Teo"], saying: "Teo has no voice reference")
        XCTAssertEqual(try Data(contentsOf: folder.appendingPathComponent("assets/audio/dialogues/m1.wav")), before, "a refusal changes nothing")

        // Twelve takes a call; the answer says how many remain.
        var answer = try await call(host, "sound_voice_change", ["character": "mara", "steps": 20, "semitones": -2, "matchPitch": false])
        XCTAssertEqual(answer["ok"]?.boolValue, true)
        XCTAssertEqual([answer["changed"]?.intValue, answer["failed"]?.intValue, answer["remaining"]?.intValue], [12, 0, 2])
        XCTAssertEqual(answer["soundSeconds"]?.doubleValue ?? 0, 12, accuracy: 0.05)
        XCTAssertEqual(answer["lines"]?.arrayValue?.count, 12)
        XCTAssertEqual(answer["lines"]?.arrayValue?.first?["take"]?.stringValue, "take-2")
        let note = answer["note"]?.stringValue ?? ""
        XCTAssertTrue(note.hasPrefix("12 takes changed, 2 still to change in 6 s (0.5 times their length)."), note)
        XCTAssertTrue(note.contains("sound_voice_change_undo puts them back"), note)
        XCTAssertTrue(note.hasSuffix("Call again for the next 2."), note)
        let asked = await changer.options.first
        XCTAssertEqual([asked?.diffusionSteps, asked?.semitones], [20, -2])
        XCTAssertEqual(asked?.matchPitch, false)

        answer = try await call(host, "sound_voice_change", ["character": "Mara"])
        XCTAssertEqual([answer["changed"]?.intValue, answer["remaining"]?.intValue], [2, 0])
        answer = try await call(host, "sound_voice_change", ["character": "Mara"])
        XCTAssertEqual(answer["changed"]?.intValue, 0)
        XCTAssertEqual(answer["note"]?.stringValue, "Every take of Mara is already in the reference voice. Pass again to change them once more.")

        // The takes list shows where a changed take came from.
        let takes = try await call(host, "sound_takes_list", ["line": "m1"])
        let rows = takes["takes"]?.arrayValue ?? []
        XCTAssertEqual(rows.map { $0["kind"]?.stringValue }, ["voiced", "changed"])
        XCTAssertEqual(rows.last?["madeFrom"]?.stringValue, "take-1")
        XCTAssertNil(rows.first?["madeFrom"])

        // Chosen lines, changed again; a failing take is reported beside the ones that worked.
        await changer.fail(["take-1.wav"])
        answer = try await call(host, "sound_voice_change", ["lines": ["m3"], "again": true])
        XCTAssertEqual(answer["ok"]?.boolValue, false)
        XCTAssertEqual([answer["changed"]?.intValue, answer["failed"]?.intValue, answer["remaining"]?.intValue], [0, 1, 0])
        XCTAssertEqual(answer["lines"]?.arrayValue?.first?["problem"]?.stringValue, "Seed-VC could not change the take: boom")
        XCTAssertEqual(answer["problem"]?.stringValue, "Seed-VC could not change the take: boom")
        await changer.fail([])

        // Putting them back.
        answer = try await call(host, "sound_voice_change_undo", ["lines": ["m1"]])
        XCTAssertEqual([answer["restored"]?.intValue, answer["untouched"]?.intValue], [1, 0])
        XCTAssertEqual(try Data(contentsOf: folder.appendingPathComponent("assets/audio/dialogues/m1.wav")), before)
        answer = try await call(host, "sound_voice_change_undo", ["character": "Mara"])
        XCTAssertEqual([answer["restored"]?.intValue, answer["untouched"]?.intValue], [13, 1])
        XCTAssertTrue(answer["note"]?.stringValue?.hasPrefix("13 takes put back as they were before the voice change.") ?? false)
        answer = try await call(host, "sound_voice_change_undo", ["character": "Mara"])
        XCTAssertEqual(answer["restored"]?.intValue, 0)
        XCTAssertEqual(answer["note"]?.stringValue, "No line of Mara plays a changed take, so nothing was put back.")
        await refused(host, "sound_voice_change_undo", ["character": "Ilya"], saying: "Ilya speaks no lines")

        // No project open: said plainly.
        host.sound = nil
        await refused(host, "sound_voice_change", ["character": "Mara"], saying: "no project is open in the app")
    }

    func testAnAgentChangesAnySoundFileWithNoProjectOpen() async throws {
        let changer = ScriptedChanger()
        VoiceChanger.shared = changer
        let host = EditorToolHost(session: EditSession(projectFolder: folder))
        let take = try sound("narration.wav", seconds: 3, level: 0.2)
        let actor = try sound("actor.wav", seconds: 6, hz: 240, rate: 44_100)
        let out = outside.appendingPathComponent("made/in a new folder/narration actor.wav")

        var answer = try await call(host, "sound_voice_change_file", ["source": .string(take.path), "reference": .string(actor.path), "path": .string(out.path)])
        XCTAssertEqual(answer["ok"]?.boolValue, true)
        XCTAssertEqual(answer["changed"]?.boolValue, true)
        XCTAssertEqual(answer["sampleRate"]?.intValue, 44_100)
        XCTAssertEqual(answer["seconds"]?.doubleValue ?? 0, 3, accuracy: 0.01)
        XCTAssertEqual(answer["sourceSeconds"]?.doubleValue ?? 0, 3, accuracy: 0.01)
        XCTAssertEqual(answer["loadedModels"]?.boolValue, true)
        XCTAssertTrue(answer["note"]?.stringValue?.hasSuffix("Nobody has listened to it yet.") ?? false)
        let written = try LocalVoiceSound.read(out)
        XCTAssertEqual(written.sampleRate, 44_100)
        XCTAssertEqual(level(written.samples), level(tone(3, level: 0.2)), accuracy: 0.001)
        XCTAssertEqual(try Data(contentsOf: out).count, 44 + written.samples.count * 2, "16-bit mono")

        // A file already there is kept, so a list can be resumed.
        answer = try await call(host, "sound_voice_change_file", ["source": .string(take.path), "reference": .string(actor.path), "path": .string(out.path)])
        XCTAssertEqual(answer["changed"]?.boolValue, false)
        var count = await changer.sources.count
        XCTAssertEqual(count, 1)
        answer = try await call(host, "sound_voice_change_file", ["source": .string(take.path), "reference": .string(actor.path), "path": .string(out.path), "overwrite": true])
        XCTAssertEqual(answer["changed"]?.boolValue, true)
        count = await changer.sources.count
        XCTAssertEqual(count, 2)

        // Refusals write nothing.
        let other = outside.appendingPathComponent("other.wav")
        let base: [String: EditValue] = ["source": .string(take.path), "reference": .string(actor.path), "path": .string(other.path)]
        func with(_ key: String, _ value: String) -> EditValue {
            var changed = base
            changed[key] = .string(value)
            return .object(changed)
        }
        await refused(host, "sound_voice_change_file", with("path", outside.appendingPathComponent("other.mp3").path), saying: "path must end in .wav")
        await refused(host, "sound_voice_change_file", with("source", "/nowhere/take.wav"), saying: "there is no source file at /nowhere/take.wav")
        await refused(host, "sound_voice_change_file", with("reference", "/nowhere/actor.wav"), saying: "there is no reference file at /nowhere/actor.wav")
        await refused(host, "sound_voice_change_file", with("path", take.path), saying: "path must not be the source or the reference")
        await changer.failAll(true)
        await refused(host, "sound_voice_change_file", .object(base), saying: "Seed-VC could not change the take: boom Nothing was written.")
        await changer.set(state: .notSetUp("The voice changer is not set up."))
        await refused(host, "sound_voice_change_file", .object(base), saying: "The voice changer is not set up. Nothing was written. sound_voice_changer_set sets the folder.")
        XCTAssertFalse(FileManager.default.fileExists(atPath: other.path))

        // Stopping the program frees its memory.
        _ = try await call(host, "sound_voice_changer_set", ["stop": true])
        let stops = await changer.stops
        XCTAssertEqual(stops, 1)
    }

    func testTheToolsAndTheGuideNameTheVoiceChanger() {
        let ids = ["sound_voice_changer", "sound_voice_changer_set", "sound_voice_change", "sound_voice_change_undo", "sound_voice_change_file"]
        for id in ids {
            XCTAssertTrue(SoundTools.ids.contains(id), id)
            XCTAssertTrue(EditorGuide.full.contains(id), "the guide names \(id)")
        }
        XCTAssertEqual(SoundTools.specs.first { $0.id == "sound_voice_changer" }?.readOnly, true)
        XCTAssertEqual(SoundTools.specs.first { $0.id == "sound_voice_change" }?.readOnly, false)
        XCTAssertEqual(SoundTools.specs.first { $0.id == "sound_voice_sample" }?.params.first { $0.name == "words" }?.required, false)
        XCTAssertLessThan(EditorGuide.instructions.count, 4096)
        // The app's Settings list the changer among what runs on this Mac.
        XCTAssertEqual(AILocalEngine.voiceChanger.title, "Voice changer")
        XCTAssertTrue(AILocalEngine.allCases.contains(.voiceChanger))
        XCTAssertTrue(AILocalEngine.voiceChanger.functionsInUse { _ in "device" }.isEmpty, "it is not one of the six tasks")
    }
}
