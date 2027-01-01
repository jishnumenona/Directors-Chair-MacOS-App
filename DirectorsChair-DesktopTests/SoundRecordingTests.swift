// DC-0199: "Record a Take…" and "Shape the Sound…" on a line in Sound.
//
// What the Sound section tells the recording screen about a line, and what
// becomes of the film when a take is used from it. The microphone, the
// player and the clock are stand-ins: no test here opens a real microphone.
// The files, the effects and the project are the real ones, in a folder of
// the test's own.

import AppKit
import Combine
import SwiftUI
import XCTest
import DirectorsChairCore
import DirectorsChairServices
import DirectorsChairViews
@testable import DirectorsChair_Desktop

@MainActor
final class SoundRecordingTests: XCTestCase {

    private var folder: URL!
    private var projectVM: ProjectViewModel!
    private var timeline: TimelineViewModel!
    private var coordinator: AppCoordinator!
    private var events: [AppCoordinator.ProjectEvent] = []
    private var watching: AnyCancellable?
    private var defaults: UserDefaults!
    private var suite = ""

    private var recorder: ScriptedTakeRecorder!
    private var preview: ScriptedVoicePreview!
    private var player: ScriptedLinePlayer!
    private var desk: SoundDeskModel!

    override func setUp() async throws {
        folder = FileManager.default.temporaryDirectory.appendingPathComponent("dc-recording-app-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        suite = "dc-recording-app-\(UUID().uuidString)"
        defaults = UserDefaults(suiteName: suite)
        defaults.set(false, forKey: RecordTakeDesk.Key.countsIn)

        var mara = Character(name: "Mara", role: "Lead")
        mara.gender = "female"
        mara.voiceTone = "Warm"
        var ilya = Character(name: "Ilya")
        ilya.gender = "male"
        ilya.age = 61
        var lines = [
            Dialogue(uuid: "d1", character: "Mara", text: "Where are you going?", chronologyNumber: 1),
            Dialogue(uuid: "d2", character: "Ilya", text: "Where, exactly? Nobody has seen the boat since morning.", chronologyNumber: 2),
            Dialogue(uuid: "d3", character: "Mara", text: "It was here when I left.", chronologyNumber: 3),
            Dialogue(uuid: "d4", character: "Ilya", text: "Then somebody took it.", chronologyNumber: 4),
            Dialogue(uuid: "d5", character: "Ilya", text: "Stay behind me.", chronologyNumber: 5),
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

        let permission = ScriptedMicrophonePermission(.allowed)
        let devices = ScriptedInputDevices([
            InputDevice(uid: "built-in", name: "MacBook Pro Microphone", kind: .builtIn, currentSampleRate: 48_000, isSystemDefault: true),
        ])
        recorder = ScriptedTakeRecorder(permission: permission, devices: devices)
        preview = ScriptedVoicePreview()
        player = ScriptedLinePlayer()
        let scratch = folder.appendingPathComponent("sitting", isDirectory: true)
        let parts = RecordTakeDesk.Parts(devices: devices, permission: permission, recorder: recorder, preview: preview, player: player,
                                         timing: ScriptedTiming(), defaults: defaults, scratch: scratch, shapeDelay: 0)
        desk = SoundDeskModel()
        desk.recordingParts = { parts }
    }

    override func tearDown() async throws {
        desk.recording?.close()
        desk = nil
        watching = nil
        defaults.removePersistentDomain(forName: suite)
        try? FileManager.default.removeItem(at: folder)
        projectVM = nil
    }

    // MARK: - Helpers

    /// A sound shaped like speech: it rises and falls.
    private func speech(_ seconds: Double, rate: Int) -> [Float] {
        let hz = Float.random(in: 140...320)
        let count = Int(seconds * Double(rate))
        return (0..<count).map { (index: Int) -> Float in
            let place = Float(index) / Float(count)
            return 0.45 * sinf(.pi * place) * abs(sinf(place * 23)) * sinf(2 * .pi * hz * Float(index) / Float(rate))
        }
    }

    private func line(_ id: String) throws -> SoundDesk.Line {
        try XCTUnwrap(SoundDesk.lines(in: projectVM.project).first { $0.uuid == id })
    }

    /// Gives a line a voiced take, with who made it on record.
    private func voice(_ id: String, seconds: Double = 1.4) throws {
        let path = "\(SoundDesk.takeFolder)/\(id).wav"
        let url = folder.appendingPathComponent(path)
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try LocalVoiceSound.wav(samples: speech(seconds, rate: 24_000), sampleRate: 24_000).write(to: url)
        try AppSoundBridge.shared.edit { try SoundDesk.setTake(path, line: id, in: &$0) }
        TakeMakers.record(TakeMaker(service: "google", model: "Gemini 3.8 Flash TTS", modelId: OnlineVoiceModel.flash, voice: "Kore",
                                    online: true, made: "2026-12-30T14:05:00Z"),
                          soundAt: path, line: id, projectFolder: folder)
    }

    private func sound(of id: String) throws -> Data {
        try Data(contentsOf: folder.appendingPathComponent(try line(id).take))
    }

    private func book(_ id: String) -> SoundTakeBook { SoundTakes.book(line: id, projectFolder: folder) }

    // MARK: - Recording

    func testARecordedTakeBecomesTheLinesTakeAndEverythingBeforeItIsKept() async throws {
        try voice("d1")
        try voice("d2")
        let before = try sound(of: "d2")

        desk.record(line: try line("d2"), in: projectVM.project)
        let screen = try XCTUnwrap(desk.recording)
        await screen.settle()

        // What the screen is told about the line.
        XCTAssertEqual(screen.state.face, .recording)
        XCTAssertTrue(screen.state.title.hasPrefix("Ilya · “Where, exactly?"), screen.state.title)
        XCTAssertEqual(screen.state.subtitle, "Record a take · Fixture Film")
        XCTAssertEqual(screen.state.scene.title, "1 · The jetty")
        XCTAssertEqual(screen.state.person.name, "Ilya")
        XCTAssertEqual(screen.state.person.detail, "Man, 61")
        XCTAssertEqual(screen.state.before, .init(speaker: "Mara", text: "Where are you going?"))
        XCTAssertEqual(screen.state.after, .init(speaker: "Mara", text: "It was here when I left."))
        XCTAssertEqual(screen.state.delivery, "wary, almost a whisper")
        XCTAssertEqual(screen.state.guide?.label, "The take in the film")
        XCTAssertEqual(screen.state.takes.first?.title, "In the film now")
        XCTAssertEqual(screen.state.takes.first?.badge, "VOICED")
        XCTAssertEqual(screen.state.takes.first?.caption, "Gemini 3.8 Flash TTS · the take the film plays")
        XCTAssertEqual(screen.state.guide?.seconds ?? 0, 1.4, accuracy: 0.05)
        XCTAssertTrue(screen.state.canHearLineBefore, "the line before has a take to play")
        XCTAssertTrue(screen.state.canPlayInScene)
        XCTAssertEqual(screen.state.allLinesTitle, "Use for all of Ilya’s lines…")
        XCTAssertEqual(screen.state.microphones.map(\.name), ["MacBook Pro Microphone"])
        XCTAssertTrue(recorder.isListening, "the level is shown before the first take")

        // Nothing in the film has changed by opening, or by recording.
        screen.record()
        XCTAssertTrue(screen.state.isRecording, screen.state.problem ?? "")
        recorder.record([speech(1.2, rate: 48_000)])
        screen.record()
        await screen.settle()
        XCTAssertEqual(screen.state.takes.filter { $0.name == nil }.count, 1)
        XCTAssertEqual(try sound(of: "d2"), before)
        XCTAssertTrue(book("d2").takes.isEmpty)
        XCTAssertTrue(screen.state.canUseTake)

        // Use This Take: the recording, with the sound it was heard with.
        events = []
        let revision = desk.soundRevision
        screen.useThisTake()
        await screen.settle()
        XCTAssertNil(desk.recording, "the screen closes once the take is on the line")
        XCTAssertNil(desk.problem)
        XCTAssertEqual(desk.notice, "The take you recorded is this line's take now, with “Clean voice” on it. The recording as it was is kept too. The take it had is kept in the line's takes.")
        let takes = book("d2").takes
        XCTAssertEqual(takes.map(\.kind), ["voiced", "recorded", "shaped"])
        XCTAssertEqual(try Data(contentsOf: folder.appendingPathComponent(takes[0].file)), before, "the take the line had is kept as it was")
        XCTAssertEqual(takes[1].maker?.service, TakeMakers.microphoneService)
        XCTAssertEqual(takes[1].maker?.microphone, "MacBook Pro Microphone")
        XCTAssertEqual(takes[2].source, takes[1].id)
        XCTAssertEqual(takes[2].sound?.name, "Clean voice")
        XCTAssertEqual(book("d2").current, takes[2].id)
        XCTAssertNotEqual(try sound(of: "d2"), before)
        XCTAssertEqual(TakeMakers.words(for: desk.standing(of: try line("d2"))).title, "Recorded in the app")
        XCTAssertGreaterThan(desk.soundRevision, revision, "the Score's player is given the film again")
        XCTAssertTrue(events.contains(.shots), "Playback, alive behind the other views, is told the take changed")
        XCTAssertFalse(recorder.isListening, "the microphone is closed with the screen")
        XCTAssertFalse(FileManager.default.fileExists(atPath: folder.appendingPathComponent("sitting").path),
                       "the sitting's own recordings are let go")
    }

    func testClosingWithEveryTakeRejectedChangesNothing() async throws {
        try voice("d2")
        let before = try sound(of: "d2")
        desk.record(line: try line("d2"), in: projectVM.project)
        let screen = try XCTUnwrap(desk.recording)
        screen.record()
        recorder.record([speech(0.8, rate: 48_000)])
        screen.record()
        await screen.settle()
        screen.rejectTake("take-1")
        events = []
        screen.close()
        XCTAssertNil(desk.recording)
        XCTAssertEqual(try sound(of: "d2"), before)
        XCTAssertTrue(book("d2").takes.isEmpty)
        XCTAssertEqual(events, [])
        XCTAssertNil(desk.notice)
        XCTAssertFalse(recorder.isListening)
    }

    // MARK: - Approving, rejecting, and the takes that stay with the line (DC-0202)

    func testATakeNeitherUsedNorRejectedStaysWithTheLineAndIsATakeAgainNextTime() async throws {
        try voice("d2")
        let before = try sound(of: "d2")
        desk.record(line: try line("d2"), in: projectVM.project)
        var screen = try XCTUnwrap(desk.recording)
        screen.record()
        recorder.record([speech(0.8, rate: 48_000)])
        screen.record()
        await screen.settle()
        events = []
        screen.close()

        // Closing: the film plays what it played, and the take is kept beside it.
        XCTAssertNil(desk.recording)
        XCTAssertEqual(try sound(of: "d2"), before)
        XCTAssertEqual(events, [], "nothing in the film changed")
        XCTAssertNil(desk.problem)
        XCTAssertEqual(desk.notice, "1 take you did not use is kept with this line, for another day.")
        var takes = book("d2").takes
        XCTAssertEqual(takes.map(\.kind), ["voiced", "recorded"])
        XCTAssertEqual(takes.map(\.spare), [nil, true])
        XCTAssertEqual(book("d2").current, takes[0].id, "the take the film plays is the one in use")
        XCTAssertEqual(takes[1].maker?.microphone, "MacBook Pro Microphone")
        let kept = folder.appendingPathComponent(takes[1].file)
        XCTAssertTrue(FileManager.default.fileExists(atPath: kept.path))

        // The next time the line is recorded it is a take of the list again.
        desk.record(line: try line("d2"), in: projectVM.project)
        screen = try XCTUnwrap(desk.recording)
        await screen.settle()
        XCTAssertEqual(screen.state.takes.map(\.title), ["In the film now", "Take 1"])
        XCTAssertTrue(screen.state.takes[1].caption.hasPrefix("kept "), screen.state.takes[1].caption)

        // Rejected now, it is let go when the screen closes.
        screen.rejectTake(screen.state.takes[1].id)
        screen.close()
        XCTAssertEqual(desk.notice, "1 kept take you rejected was let go.")
        takes = book("d2").takes
        XCTAssertEqual(takes.map(\.kind), ["voiced"])
        XCTAssertFalse(FileManager.default.fileExists(atPath: kept.path))
        XCTAssertEqual(try sound(of: "d2"), before)
    }

    func testTheApprovedTakeGoesIntoTheFilmAndTheOtherStaysWithTheLine() async throws {
        try voice("d2")
        desk.record(line: try line("d2"), in: projectVM.project)
        let screen = try XCTUnwrap(desk.recording)
        for seconds in [0.8, 1.1] {
            screen.record()
            recorder.record([speech(seconds, rate: 48_000)])
            screen.record()
        }
        await screen.settle()
        XCTAssertEqual(screen.state.takeID, "take-2")
        screen.approveTake("take-1")
        XCTAssertEqual(screen.state.status, "Take 1 approved · listening to take 2")
        screen.setSide(.asRecorded)
        let first = try Data(contentsOf: folder.appendingPathComponent("sitting/take-1.wav"))
        screen.useThisTake()
        await screen.settle()

        XCTAssertNil(desk.recording)
        XCTAssertNil(desk.problem)
        XCTAssertEqual(try sound(of: "d2"), first, "the approved take is in the film, not the one that was being listened to")
        XCTAssertEqual(desk.notice, "The take you recorded is this line's take now. The take it had is kept in the line's takes. 1 take you did not use is kept with this line, for another day.")
        let takes = book("d2").takes
        XCTAssertEqual(takes.map(\.kind), ["voiced", "recorded", "recorded"])
        XCTAssertEqual(takes.map(\.spare), [nil, nil, true])
        XCTAssertEqual(book("d2").current, takes[1].id)

        // The spare is used on another day: it becomes the line's take.
        desk.record(line: try line("d2"), in: projectVM.project, shaping: true)
        let again = try XCTUnwrap(desk.recording)
        await again.settle()
        XCTAssertEqual(again.state.takes.map(\.title), ["In the film now", "Take 1"])
        XCTAssertEqual(again.state.takes[0].badge, "RECORDED")
        let spare = try Data(contentsOf: folder.appendingPathComponent(takes[2].file))
        again.approveTake(again.state.takes[1].id)
        again.setSide(.asRecorded)
        again.useThisTake()
        await again.settle()
        XCTAssertNil(desk.problem)
        XCTAssertEqual(try sound(of: "d2"), spare)
        XCTAssertEqual(book("d2").takes.map(\.spare), [nil, nil, nil], "it has been in the film: no spare any more")
        XCTAssertEqual(book("d2").current, takes[2].id)
    }

    // MARK: - Shaping

    func testASoundIsPutOnATakeChangedAndTakenOff() async throws {
        try voice("d2")
        let before = try sound(of: "d2")

        desk.record(line: try line("d2"), in: projectVM.project, shaping: true)
        var screen = try XCTUnwrap(desk.recording)
        await screen.settle()
        XCTAssertEqual(screen.state.face, .shaping)
        XCTAssertEqual(screen.state.subtitle, "Shape the sound · Fixture Film")
        XCTAssertEqual(recorder.timesOpened, 0, "shaping a take does not open the microphone")
        XCTAssertEqual(screen.state.takes.map(\.title), ["In the film now"])

        screen.chooseSound("Large hall")
        await screen.settle()
        screen.useThisTake()
        await screen.settle()
        XCTAssertNil(desk.recording)
        XCTAssertEqual(desk.notice, "“Large hall” is on this line's take now. The take as it was is kept in the line's takes.")
        XCTAssertEqual(book("d2").takes.map(\.kind), ["voiced", "shaped"])
        XCTAssertEqual(book("d2").takes.last?.sound?.name, "Large hall")
        XCTAssertTrue(TakeMakers.words(for: desk.standing(of: try line("d2"))).sentence.hasSuffix("with the sound “Large hall” on it."))

        // Opened again it shows the take as it was, with the sound it has.
        desk.record(line: try line("d2"), in: projectVM.project, shaping: true)
        screen = try XCTUnwrap(desk.recording)
        await screen.settle()
        XCTAssertEqual(screen.state.soundName, "Large hall")
        XCTAssertEqual(screen.sound.name, "Large hall")

        // As recorded, used: the sound is taken off and the line plays what it played before.
        screen.setSide(.asRecorded)
        screen.useThisTake()
        await screen.settle()
        XCTAssertEqual(desk.notice, "The sound was taken off: the line plays the take as it was.")
        XCTAssertEqual(try sound(of: "d2"), before)
        XCTAssertEqual(book("d2").takes.count, 2, "the take with the sound stays among the line's takes")
        XCTAssertEqual(recorder.timesOpened, 0)
    }

    func testOneSoundForTheCharactersOtherLinesIsAskedFirst() async throws {
        try voice("d2")
        try voice("d4")
        let fourth = try sound(of: "d4")
        desk.record(line: try line("d2"), in: projectVM.project, shaping: true)
        let screen = try XCTUnwrap(desk.recording)
        await screen.settle()
        screen.chooseSound("Warm narrator")
        await screen.settle()

        screen.useForAllLines()
        let ask = try XCTUnwrap(desk.soundForAll)
        XCTAssertEqual(ask.question.title, "Put “Warm narrator” on Ilya’s other line?")
        XCTAssertTrue(ask.question.message.contains("1 line of Ilya’s has no take yet and is left alone."), ask.question.message)
        XCTAssertEqual(ask.lines, ["d4"])
        XCTAssertEqual(try sound(of: "d4"), fourth, "nothing is changed until the answer is yes")
        XCTAssertTrue(book("d4").takes.isEmpty)

        await desk.putSoundOnAll(ask).value
        XCTAssertEqual(book("d4").takes.map(\.kind), ["voiced", "shaped"])
        XCTAssertEqual(book("d4").takes.last?.sound?.name, "Warm narrator")
        XCTAssertNotEqual(try sound(of: "d4"), fourth)
        XCTAssertEqual(screen.state.notice, "“Warm narrator” is on 1 line of Ilya’s. Each kept the take it had. Nobody has listened to them in the film yet.")
        XCTAssertTrue(book("d2").takes.isEmpty, "this line waits for Use This Take")
        XCTAssertNotNil(desk.recording, "the screen stays open")

        // A character with no other line that has a take: said, not asked.
        screen.close()
        try voice("d1")
        desk.soundForAll = nil
        desk.record(line: try line("d1"), in: projectVM.project, shaping: true)
        let other = try XCTUnwrap(desk.recording)
        other.useForAllLines()
        XCTAssertNil(desk.soundForAll)
        XCTAssertEqual(other.state.problem, "None of Mara’s other lines has a take yet.")
    }

    // MARK: - What is refused, and the screen itself

    func testALineWithNoTakeCannotBeShapedAndAnUnsavedProjectCannotBeRecordedInto() throws {
        desk.record(line: try line("d3"), in: projectVM.project, shaping: true)
        XCTAssertNil(desk.recording)
        XCTAssertEqual(desk.problem, "This line has no take to shape yet. Record one, voice the line, or use a file.")

        desk.problem = nil
        projectVM.projectPath = nil
        desk.record(line: try line("d3"), in: projectVM.project)
        XCTAssertNil(desk.recording)
        XCTAssertEqual(desk.problem, "Save the project first, so the take has somewhere to go.")
    }

    func testWhoSpeaksIsSaidInALine() {
        // A character's age is 30 until it is set, and is shown as the cast shows it.
        XCTAssertEqual(projectVM.project.characters[0].recordingDetail, "Woman, 30 · warm")
        XCTAssertEqual(projectVM.project.characters[1].recordingDetail, "Man, 61")
        var nobody = Character(name: "Nobody")
        nobody.age = 0
        XCTAssertEqual(nobody.recordingDetail, "")
    }

    func testTheScreenLaysOutOverTheSoundSection() async throws {
        try voice("d2")
        desk.record(line: try line("d2"), in: projectVM.project, shaping: true)
        let screen = try XCTUnwrap(desk.recording)
        await screen.settle()
        let hosting = NSHostingView(rootView: AnyView(SoundRecordTake(desk: desk, recording: screen).frame(width: 1280, height: 800)))
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 1280, height: 800), styleMask: [.borderless],
                              backing: .buffered, defer: false)
        window.contentView = hosting
        hosting.frame = NSRect(x: 0, y: 0, width: 1280, height: 800)
        hosting.layoutSubtreeIfNeeded()
        try await Task.sleep(nanoseconds: 300_000_000)
        hosting.layoutSubtreeIfNeeded()
        XCTAssertEqual(hosting.bounds.width, 1280, accuracy: 1)
        XCTAssertEqual(hosting.fittingSize.width, 1280, accuracy: 1, "the screen fits the section it covers")
        window.contentView = nil
    }
}
