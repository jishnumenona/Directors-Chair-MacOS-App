// DC-0197: the Sound section says which voice engine made each take and
// which would make the next. DC-0198: a sound file in place of a take.
//
// What the app's own writers leave beside a take, what the desk does for
// "Use a File…", "Change This Take" and "Put the Original Back", and the
// new pieces of the screen laid out.
//
// With TEST_RUNNER_DC_MAKERS_PICTURES=<folder> the pieces are also written
// there as PNG files, to be looked at.

import AppKit
import Combine
import SwiftUI
import XCTest
import DirectorsChairCore
import DirectorsChairServices
import DirectorsChairViews
@testable import DirectorsChair_Desktop

@MainActor
final class SoundMakersTests: XCTestCase {

    private var folder: URL!
    private var outside: URL!
    private var projectVM: ProjectViewModel!
    private var timeline: TimelineViewModel!
    private var coordinator: AppCoordinator!
    private var events: [AppCoordinator.ProjectEvent] = []
    private var watching: AnyCancellable?
    private var savedChanger: (any VoiceChanging)!
    private var savedRoom: (@Sendable () async -> Void)!
    private let stamp = "2026-12-30T14:05:00Z"

    /// A voice changer that needs no program: the same length at 44.1 kHz, in another pitch.
    private actor Changer: VoiceChanging {
        var loaded = true
        func status() -> VoiceChangerStatus { VoiceChangerStatus(state: .ready, folder: "/fake/seed-vc", loaded: loaded) }
        func change(source: URL, reference: URL, options: VoiceChangeOptions) throws -> VoiceChangeOutput {
            let take = try LocalVoiceSound.read(source)
            let count = Int(Double(take.samples.count) / Double(take.sampleRate) * 44_100)
            let step: Float = 2 * .pi * 320 / 44_100
            let samples: [Float] = (0..<count).map { (index: Int) -> Float in 0.6 * sinf(Float(index) * step) }
            return VoiceChangeOutput(audio: LocalVoiceAudio(samples: samples, sampleRate: 44_100), workSeconds: 0.2, loadedModels: false)
        }
        func stop() { loaded = false }
    }

    override func setUp() async throws {
        folder = FileManager.default.temporaryDirectory.appendingPathComponent("dc-makers-app-\(UUID().uuidString)")
        outside = FileManager.default.temporaryDirectory.appendingPathComponent("dc-makers-app-files-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: outside, withIntermediateDirectories: true)

        var mara = Character(name: "Mara", role: "Lead")
        mara.gender = "female"
        mara.voice = "Kore"
        var ilya = Character(name: "Ilya")
        ilya.gender = "male"
        ilya.age = 61
        var lines = [
            Dialogue(uuid: "d1", character: "Mara", text: "നീ എവിടെ പോകുന്നു?", chronologyNumber: 1),
            Dialogue(uuid: "d2", character: "Ilya", text: "Where, exactly? Nobody has seen the boat since morning.", chronologyNumber: 2),
            Dialogue(uuid: "d3", character: "Mara", text: "It was here when I left.", chronologyNumber: 3),
            Dialogue(uuid: "d4", character: "Ilya", text: "Then somebody took it.", chronologyNumber: 4),
            Dialogue(uuid: "d5", character: "Mara", text: "Listen. Do you hear the engine?", chronologyNumber: 5),
            Dialogue(uuid: "d6", character: "Mara", text: "It is coming back.", chronologyNumber: 6),
            Dialogue(uuid: "d7", character: "Ilya", text: "Stay behind me.", chronologyNumber: 7),
        ]
        lines[1].delivery = "wary, almost a whisper"
        var project = Project(name: "Fixture Film")
        project.characters = [mara, ilya]
        project.sequences = [Sequence(name: "Act 1", scenes: [Scene(uuid: "s1", name: "The jetty", description: "d", dialogues: lines)])]
        projectVM = ProjectViewModel(project: project)
        projectVM.projectPath = folder.appendingPathComponent("project.json")
        timeline = TimelineViewModel()
        coordinator = AppCoordinator()
        events = []
        watching = coordinator.projectEvents.sink { [weak self] in self?.events.append($0) }
        AppSoundBridge.shared.configure(projectViewModel: projectVM, timelineViewModel: timeline, coordinator: coordinator)
        savedChanger = VoiceChanger.shared
        savedRoom = VoiceChanger.makeRoom
        VoiceChanger.shared = Changer()
        VoiceChanger.makeRoom = {}
    }

    override func tearDown() async throws {
        VoiceChanger.shared = savedChanger
        VoiceChanger.makeRoom = savedRoom
        watching = nil
        try? FileManager.default.removeItem(at: folder)
        try? FileManager.default.removeItem(at: outside)
        projectVM = nil
    }

    // MARK: - Helpers

    /// A sound like no other in this run, shaped like speech: it rises and falls.
    private func sound(_ seconds: Double = 1.4, rate: Int = 24_000) -> Data {
        let hz = Float.random(in: 140...320)
        let count = Int(seconds * Double(rate))
        let samples: [Float] = (0..<count).map { (index: Int) -> Float in
            let place = Float(index) / Float(count)
            return 0.45 * sinf(.pi * place) * abs(sinf(place * 23)) * sinf(2 * .pi * hz * Float(index) / Float(rate))
        }
        return LocalVoiceSound.wav(samples: samples, sampleRate: rate)
    }

    private func file(_ name: String, _ data: Data) throws -> URL {
        let url = outside.appendingPathComponent(name)
        try data.write(to: url)
        return url
    }

    private func line(_ id: String) throws -> SoundDesk.Line {
        try XCTUnwrap(SoundDesk.lines(in: projectVM.project).first { $0.uuid == id })
    }

    private func standing(_ id: String) throws -> TakeMakers.Standing {
        TakeMakers.standing(of: try line(id), projectFolder: folder)
    }

    /// Gives a line a take, with who made it on record or (nil) with no record.
    private func take(_ id: String, by maker: TakeMaker?, seconds: Double = 1.4) throws {
        let path = "\(SoundDesk.takeFolder)/\(id).wav"
        let url = folder.appendingPathComponent(path)
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try sound(seconds).write(to: url)
        try AppSoundBridge.shared.edit { try SoundDesk.setTake(path, line: id, in: &$0) }
        if let maker { TakeMakers.record(maker, soundAt: path, line: id, projectFolder: folder) }
    }

    private var gemini: TakeMaker {
        TakeMaker(service: "google", model: "Gemini 3.8 Flash TTS", modelId: OnlineVoiceModel.flash, voice: "Kore", online: true, made: stamp)
    }
    private var svara: TakeMaker {
        TakeMaker(service: "device", model: "svara-TTS", modelId: LocalVoiceCatalog.svara.id, voice: "Malayalam (Female)", online: false, made: stamp)
    }
    private var qwen: TakeMaker {
        TakeMaker(service: "device", model: "Qwen3-TTS Voice Design", modelId: LocalVoiceCatalog.qwen.id, voice: TakeMakers.describedVoice, online: false, made: stamp)
    }

    /// Mara gets an actor's recording, kept without its words: for the voice changer alone.
    private func giveMaraARecording() throws {
        let step: Float = 2 * .pi * 240 / 44_100
        let voice: [Float] = (0..<(44_100 * 5)).map { (index: Int) -> Float in 0.3 * sinf(Float(index) * step) }
        let recording = try file("Anita audition.wav", LocalVoiceSound.wav(samples: voice, sampleRate: 44_100))
        try VoiceChoice.use(recording: recording, words: "", for: projectVM.project.characters[0].characterId,
                            in: &projectVM.project, projectFolder: folder)
    }

    /// Lays a view out in a window and, when a folder is given, writes it there as a picture.
    private func picture(_ name: String, width: CGFloat, height: CGFloat, wait: Double = 0.7, _ view: some View) async throws {
        let hosting = NSHostingView(rootView: AnyView(view.frame(width: width, height: height).preferredColorScheme(.dark)))
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: width, height: height),
                              styleMask: [.borderless], backing: .buffered, defer: false)
        window.appearance = NSAppearance(named: .darkAqua)
        window.contentView = hosting
        hosting.frame = NSRect(x: 0, y: 0, width: width, height: height)
        hosting.layoutSubtreeIfNeeded()
        // The voice changer is asked how it stands, and waveforms are read, off the drawing.
        try await Task.sleep(nanoseconds: UInt64(wait * 1_000_000_000))
        hosting.layoutSubtreeIfNeeded()
        XCTAssertEqual(hosting.bounds.width, width, accuracy: 1, name)
        guard let out = ProcessInfo.processInfo.environment["DC_MAKERS_PICTURES"] else { return }
        try FileManager.default.createDirectory(atPath: out, withIntermediateDirectories: true)
        let bitmap = try XCTUnwrap(hosting.bitmapImageRepForCachingDisplay(in: hosting.bounds))
        hosting.cacheDisplay(in: hosting.bounds, to: bitmap)
        try XCTUnwrap(bitmap.representation(using: .png, properties: [:]))
            .write(to: URL(fileURLWithPath: out).appendingPathComponent("\(name).png"))
    }

    private func panel(for id: String) -> some View {
        let desk = SoundDeskModel()
        desk.selection = .line(id)
        return SoundInspector(desk: desk, project: projectVM.project, score: SoundScore(project: projectVM.project), askToVoice: { _ in })
            .environmentObject(coordinator)
    }

    // MARK: - What the app's writers leave beside a take

    func testVoicingALineRecordsWhoSpokeItAndNothingWhenNobodyKnows() async throws {
        let bridge = AppSoundBridge()
        bridge.configure(projectViewModel: projectVM, timelineViewModel: timeline, coordinator: nil)
        // What a voice service does: it remembers the bytes it hands back.
        let spoken = sound()
        bridge.generate = { request in
            TakeMakers.remember(TakeMakers.onThisMac(LocalVoiceCatalog.svara, request: request), for: spoken)
            return spoken
        }
        let result = await bridge.voice(lines: ["d1"])
        XCTAssertEqual(result.voiced, 1)
        let maker = try XCTUnwrap(try standing("d1").maker)
        XCTAssertEqual([maker.service, maker.model, maker.voice], ["device", "svara-TTS", "Malayalam (Female)"])
        XCTAssertTrue(FileManager.default.fileExists(atPath: folder.appendingPathComponent("assets/audio/dialogues/d1.maker.json").path))

        // Bytes nobody was seen making: the take is there and its maker is not made up.
        let stray = sound()
        bridge.generate = { _ in stray }
        _ = await bridge.voice(lines: ["d2"])
        XCTAssertTrue(try line("d2").hasTake)
        XCTAssertEqual(try standing("d2"), .notRecorded(.before))
    }

    // MARK: - The desk

    func testUsingAFileKeepsTheTakeItHadAndTellsWhoeverPlaysTheLine() throws {
        try take("d2", by: gemini)
        let desk = SoundDeskModel()
        XCTAssertEqual(desk.standing(of: try line("d2")).maker?.model, "Gemini 3.8 Flash TTS")
        let revision = desk.soundRevision
        events = []

        let recording = try file("Anita take 3.wav", sound(2.5, rate: 44_100))
        desk.useRecording(recording, forLine: "d2")
        XCTAssertNil(desk.problem)
        XCTAssertEqual(desk.notice, "“Anita take 3.wav” is this line's take now. The take it had is kept in the line's takes.")
        XCTAssertEqual(TakeMakers.words(for: desk.standing(of: try line("d2"))).title, "Your file: Anita take 3.wav",
                       "who made it is read again at once, not from what was remembered")
        XCTAssertGreaterThan(desk.soundRevision, revision, "the Score's player is given the film again")
        XCTAssertEqual(events, [.shots], "Playback, alive behind the other views, is told the take changed")
        let book = SoundTakes.book(line: "d2", projectFolder: folder)
        XCTAssertEqual(book.takes.map(\.kind), ["voiced", "recorded"])
        XCTAssertEqual(book.takes.map { $0.maker?.service }, ["google", "file"])
        // The line is as long as the file now.
        let dialogue = try XCTUnwrap(projectVM.project.sequences[0].scenes[0].dialogues.first { $0.uuid == "d2" })
        XCTAssertEqual(FilmClock.seconds(of: dialogue, wpm: 150, folder: folder), 2.5 + FilmClock.takeTail, accuracy: 0.02)

        // A file that cannot be a take: the reason, and nothing changed.
        let silence = try file("silence.wav", LocalVoiceSound.wav(samples: [Float](repeating: 0, count: 24_000), sampleRate: 24_000))
        desk.notice = nil
        desk.useRecording(silence, forLine: "d2")
        XCTAssertEqual(desk.problem, "“silence.wav” is silent.")
        XCTAssertNil(desk.notice)
        XCTAssertEqual(SoundTakes.book(line: "d2", projectFolder: folder).takes.count, 2)

        // A line with no take gets one, and there is nothing to keep.
        desk.problem = nil
        desk.useRecording(try file("on set.wav", sound()), forLine: "d7")
        XCTAssertEqual(desk.notice, "“on set.wav” is this line's take now.")
        XCTAssertEqual(try line("d7").take, "assets/audio/dialogues/d7.wav")
    }

    func testOneTakeIsChangedFromItsLineAndTheOriginalPutBack() async throws {
        try take("d6", by: svara)
        try giveMaraARecording()
        let mara = projectVM.project.characters[0]
        let desk = SoundDeskModel()
        let before = try Data(contentsOf: folder.appendingPathComponent("assets/audio/dialogues/d6.wav"))

        await desk.changeTake(of: try line("d6"), by: mara)
        XCTAssertNil(desk.problem)
        XCTAssertEqual(desk.notice, "This take is in Mara's reference voice now. The take it was made from is kept.")
        XCTAssertNil(desk.voiceChange, "the run is over")
        XCTAssertFalse(desk.isBusy)
        let changed = try XCTUnwrap(desk.standing(of: try line("d6")).maker)
        XCTAssertEqual(TakeMakers.words(for: changed).title, "Voice changed with Seed-VC to Anita audition.wav")
        XCTAssertEqual(changed.from, "a svara-TTS take")
        let status = await VoiceChanger.shared.status()
        XCTAssertEqual(VoiceChangerTakes.row(for: try line("d6"), character: mara, projectFolder: folder, status: status, running: false).actions,
                       [.putBack])

        desk.restoreTake(of: try line("d6"))
        XCTAssertEqual(desk.notice, "The take from before the voice change is in use again.")
        XCTAssertEqual(try Data(contentsOf: folder.appendingPathComponent("assets/audio/dialogues/d6.wav")), before)
        XCTAssertEqual(desk.standing(of: try line("d6")).maker?.model, "svara-TTS")
        desk.restoreTake(of: try line("d6"))
        XCTAssertEqual(desk.problem, "This line does not play a changed take.")

        // A character with no recording: the change says where to add one.
        desk.problem = nil
        try take("d4", by: qwen)
        await desk.changeTake(of: try line("d4"), by: projectVM.project.characters[1])
        XCTAssertEqual(desk.problem, "Ilya has no voice reference. Give them a recording in Sound › Cast, under Actor's voice.")
    }

    func testTheEngineInUseIsCountedFromTheFilmsLines() throws {
        let lines = SoundDesk.lines(in: projectVM.project)
        let desk = SoundDeskModel()
        let engine = desk.engineInUse(lines: lines, project: projectVM.project, key: "a", onTheServer: nil)
        XCTAssertTrue(engine.sentence.hasPrefix("Dialogue voices: "), engine.sentence)
        XCTAssertEqual(engine.parts.map(\.lines).reduce(0, +), lines.count, "every line of the film goes to some model")
        XCTAssertEqual(engine, SoundDesk.engineInUse(for: lines, in: projectVM.project, onTheServer: nil))
    }

    // MARK: - The pieces, laid out

    func testTheSidePanelSaysWhoMadeTheTakeInEveryState() async throws {
        try take("d2", by: gemini, seconds: 3.2)
        try take("d3", by: nil)
        try take("d4", by: qwen)
        try take("d5", by: svara)
        try take("d6", by: svara)
        try giveMaraARecording()
        let desk = SoundDeskModel()
        desk.useRecording(try file("Anita take 3.wav", sound(2.0, rate: 44_100)), forLine: "d5")
        await desk.changeTake(of: try line("d6"), by: projectVM.project.characters[0])
        XCTAssertNil(desk.problem)

        XCTAssertEqual(TakeMakers.words(for: try standing("d2")).title, "Gemini 3.8 Flash TTS")
        XCTAssertEqual(TakeMakers.words(for: try standing("d3")).title, "Not recorded")
        XCTAssertEqual(TakeMakers.words(for: try standing("d5")).title, "Your file: Anita take 3.wav")
        XCTAssertEqual(TakeMakers.words(for: try standing("d6")).title, "Voice changed with Seed-VC to Anita audition.wav")

        try await picture("panel-1-recorded-maker", width: 336, height: 900, panel(for: "d2"))
        try await picture("panel-2-not-recorded", width: 336, height: 900, panel(for: "d3"))
        try await picture("panel-3-changed-take", width: 336, height: 900, panel(for: "d6"))
        try await picture("panel-4-file-take", width: 336, height: 900, panel(for: "d5"))
        try await picture("panel-5-no-take-yet", width: 336, height: 900, panel(for: "d7"))
    }

    func testTheScoreAndTheTopOfSoundSayWhichEngine() async throws {
        try take("d1", by: svara, seconds: 2.2)
        try take("d2", by: gemini, seconds: 3.4)
        try take("d3", by: nil, seconds: 1.8)
        try take("d4", by: qwen, seconds: 1.6)
        try take("d5", by: svara, seconds: 2.4)
        try take("d6", by: svara, seconds: 1.5)
        try giveMaraARecording()
        let desk = SoundDeskModel()
        desk.useRecording(try file("Anita take 3.wav", sound(2.0, rate: 44_100)), forLine: "d5")
        await desk.changeTake(of: try line("d6"), by: projectVM.project.characters[0])
        XCTAssertEqual(SoundDesk.lines(in: projectVM.project).map { TakeMakers.words(for: TakeMakers.standing(of: $0, projectFolder: folder)).mark },
                       ["svara", "Gemini 3.8", "", "Qwen", "File", "Seed-VC", ""])

        // A mark is never cut: whole where there is room, short where there is less, a dot where there is none.
        XCTAssertEqual(SoundEngineMark.letters(for: .recorded(gemini), in: 80), "Gemini 3.8")
        XCTAssertEqual(SoundEngineMark.letters(for: .recorded(gemini), in: SoundEngineMark.width(of: "Gemini 3.8") - 1), "G3.8")
        XCTAssertNil(SoundEngineMark.letters(for: .recorded(gemini), in: 6))
        XCTAssertEqual(SoundEngineMark.letters(for: .recorded(svara), in: 30), "svara")
        XCTAssertNil(SoundEngineMark.letters(for: .notRecorded(.before), in: 200), "a take with no record has no letters")

        // The whole section on its Score: the engine at the top, a mark under every line.
        let saved = UserDefaults.standard.string(forKey: "sound.mode")
        defer { UserDefaults.standard.set(saved, forKey: "sound.mode") }
        UserDefaults.standard.set(SoundMode.score.rawValue, forKey: "sound.mode")
        try await picture("sound-score", width: 1440, height: 900, wait: 2.0,
                          SoundView().environmentObject(coordinator).environmentObject(projectVM))
        UserDefaults.standard.set(SoundMode.cast.rawValue, forKey: "sound.mode")
        try await picture("sound-cast", width: 1440, height: 900, wait: 1.2,
                          SoundView().environmentObject(coordinator).environmentObject(projectVM))

        // The top of Sound in each state it can be in.
        func source(_ model: String, problem: String? = nil) -> LocalVoiceSource { LocalVoiceSource(model: model, detail: "", problem: problem) }
        let both = [LocalVoiceCatalog.qwen, LocalVoiceCatalog.svara]
        let needed = LocalVoiceError.needsModel(LocalVoiceCatalog.svara, forLanguage: "Malayalam").errorDescription
        let states: [VoiceEngineInUse] = [
            .of(sources: Array(repeating: source("svara-TTS"), count: 42) + Array(repeating: source("Qwen3-TTS Voice Design"), count: 3),
                service: "device", downloaded: both, online: nil, onTheServer: nil),
            .of(sources: [], service: "device", downloaded: both, online: nil, onTheServer: nil),
            .of(sources: [source("svara-TTS", problem: needed), source("Qwen3-TTS Voice Design")], service: "device",
                downloaded: [LocalVoiceCatalog.qwen], online: nil, onTheServer: nil),
            .of(sources: [source("x")], service: "google", downloaded: [], online: OnlineVoiceModel.flash, onTheServer: [OnlineVoiceModel.preview, OnlineVoiceModel.flash]),
            .of(sources: [source("x")], service: "google", downloaded: [], online: nil, onTheServer: [OnlineVoiceModel.preview]),
            .of(sources: [source("x")], service: "google", downloaded: [], online: OnlineVoiceModel.flash, onTheServer: [OnlineVoiceModel.preview]),
            .of(sources: [source("x")], service: "elevenlabs", downloaded: [], online: nil, onTheServer: nil),
        ]
        try await picture("header-states", width: 1104, height: CGFloat(states.count) * 29, wait: 0.3,
                          VStack(spacing: 1) { ForEach(states.indices, id: \.self) { SoundEngineLine(engine: states[$0]) } })

        // The marks alone, large enough to read their spacing.
        let standings: [TakeMakers.Standing] = [.recorded(gemini), .recorded(svara), .recorded(qwen), try standing("d5"), try standing("d6"),
                                                .notRecorded(.before)]
        try await picture("score-marks", width: 620, height: 96, wait: 0.2,
                          VStack(alignment: .leading, spacing: 14) {
                              ForEach([CGFloat(90), 30, 8], id: \.self) { room in
                                  HStack(spacing: 28) {
                                      ForEach(standings.indices, id: \.self) {
                                          SoundEngineMark(standing: standings[$0], width: room).frame(width: 64, alignment: .leading)
                                      }
                                  }
                              }
                          }
                          .padding(.horizontal, 20)
                          .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading).background(SoundLook.stage))
    }
}
