// DC-0171: the one rule for how long things last.

import XCTest
import DirectorsChairCore
@testable import DirectorsChairServices

final class FilmClockTests: XCTestCase {

    private var folder: URL!

    override func setUp() {
        folder = FileManager.default.temporaryDirectory.appendingPathComponent("dc-clock-\(UUID().uuidString)")
        try? FileManager.default.createDirectory(at: folder.appendingPathComponent("assets/audio/dialogues"), withIntermediateDirectories: true)
    }

    override func tearDown() { try? FileManager.default.removeItem(at: folder) }

    /// A take of the length asked for, as a 24 kHz WAV in the project.
    private func take(_ name: String, seconds: Double) throws -> String {
        let path = "assets/audio/dialogues/\(name).wav"
        let samples = (0..<Int(seconds * 24_000)).map { sin(Float($0) * 0.05) * 0.4 }
        try LocalVoiceSound.wav(samples: samples, sampleRate: 24_000).write(to: folder.appendingPathComponent(path))
        return path
    }

    func testALineLastsItsHandSetLengthElseItsTakeElseItsWords() throws {
        var line = Dialogue(character: "Iris", text: "You sleep here again, the union bills me for a hotel.")
        let estimate = FilmClock.seconds(of: line, wpm: 150, folder: folder)
        // 11 words at 150 a minute, one comma, one full stop.
        XCTAssertEqual(estimate, 11.0 / 150 * 60 + FilmClock.standardCommaPause + FilmClock.standardSentencePause, accuracy: 0.001)
        XCTAssertEqual(FilmClock.basis(of: line, folder: folder), .estimate)

        line.audioFilePath = try take("a", seconds: 5.9)
        XCTAssertEqual(FilmClock.seconds(of: line, wpm: 150, folder: folder), 5.9 + FilmClock.takeTail, accuracy: 0.01,
                       "a voiced line lasts as long as its take, with a breath after it")
        XCTAssertEqual(FilmClock.basis(of: line, folder: folder), .take)
        XCTAssertEqual(FilmClock.seconds(of: line, wpm: 150, folder: nil), estimate, accuracy: 0.001,
                       "with no folder to look in, the words decide")

        line.manualDuration = 3
        XCTAssertEqual(FilmClock.seconds(of: line, wpm: 150, folder: folder), 3, "a length set by hand wins")
        XCTAssertEqual(FilmClock.basis(of: line, folder: folder), .hand)

        line.manualDuration = nil
        line.audioFilePath = "assets/audio/dialogues/missing.wav"
        XCTAssertEqual(FilmClock.seconds(of: line, wpm: 150, folder: folder), estimate, accuracy: 0.001,
                       "a take that is not there does not count")
    }

    /// N-044 (owner, 28 Dec 2026: "the dialogue delivery feels … sluggish").
    /// The wait between two people's words is the gap after a take, and it
    /// is what people leave each other in conversation, not a third of a
    /// second on top of the take's own silence.
    func testAReplyDoesNotComeLate() {
        XCTAssertEqual(FilmClock.takeTail, 0.15, accuracy: 0.001)
        // The estimate for a line nobody has voiced is set from real takes:
        // these eleven words measured 3.4 s spoken, and were estimated at 5.2 s.
        let line = Dialogue(character: "Kav", text: "You sleep here again, the union bills me for a hotel.")
        let estimate = FilmClock.seconds(of: line, wpm: FilmClock.standardWPM, folder: nil)
        XCTAssertEqual(estimate, 11.0 / 180 * 60 + 0.15 + 0.20, accuracy: 0.001)
        XCTAssertLessThan(estimate, 4.2)
    }

    func testATakeMadeAgainIsMeasuredAgain() throws {
        var line = Dialogue(character: "Iris", text: "Raining.")
        line.audioFilePath = try take("b", seconds: 2)
        XCTAssertEqual(FilmClock.seconds(of: line, wpm: 150, folder: folder), 2 + FilmClock.takeTail, accuracy: 0.01)
        var project = Project(name: "Clock")
        project.sequences = [Sequence(name: "One", scenes: [Scene(name: "S", description: "", dialogues: [line])])]
        let before = TakeLengths.shared.stamp(of: project, folder: folder)
        Thread.sleep(forTimeInterval: 1.1)      // file dates are whole seconds on some volumes
        _ = try take("b", seconds: 4)
        XCTAssertEqual(FilmClock.seconds(of: line, wpm: 150, folder: folder), 4 + FilmClock.takeTail, accuracy: 0.01)
        XCTAssertNotEqual(TakeLengths.shared.stamp(of: project, folder: folder), before, "the stamp says a take changed")
    }

    func testAnActionLastsAsLongAsItsWordsTakeToRead() {
        XCTAssertEqual(FilmClock.seconds(of: Action(description: "She runs.")), FilmClock.standardActionSeconds, "never under the shortest")
        let long = Array(repeating: "word", count: 24).joined(separator: " ")
        XCTAssertEqual(FilmClock.seconds(of: Action(description: long)), 6, accuracy: 0.001, "24 words at 240 a minute")
        // N-044: with nothing said, a hold of more than 8 s on one picture
        // read as the film having stopped.
        XCTAssertEqual(FilmClock.maxActionSeconds, 8)
        let endless = Array(repeating: "word", count: 400).joined(separator: " ")
        XCTAssertEqual(FilmClock.seconds(of: Action(description: endless)), FilmClock.maxActionSeconds)
        var trimmed = Action(description: long)
        trimmed.manualDuration = 6
        XCTAssertEqual(FilmClock.seconds(of: trimmed), 6, "a length set by hand wins")
    }

    func testASceneAndTheFilmAddUpTheSameWayEverywhere() throws {
        var first = Dialogue(character: "Iris", text: "One two three.")
        first.audioFilePath = try take("c", seconds: 3)
        var attached = Action(description: "A look.")
        attached.parentDialogueId = first.uuid
        let scene = Scene(name: "S", description: "", dialogues: [first],
                          actions: [Action(description: "She runs."), attached],
                          narrations: [Narration(text: "Later.")])
        // The take and its breath, the shortest action, the narration's floor; the attached action takes no time.
        let floor = FilmClock.standardActionSeconds
        XCTAssertEqual(FilmClock.seconds(of: scene, wpm: 150, folder: folder), 3 + FilmClock.takeTail + floor + floor, accuracy: 0.01)
        XCTAssertEqual(FilmClock.seconds(of: Scene(name: "Empty", description: ""), wpm: 150, folder: folder), FilmClock.minSceneSeconds)

        var project = Project(name: "Clock")
        project.sequences = [Sequence(name: "One", scenes: [scene, Scene(name: "Empty", description: "")])]
        XCTAssertEqual(FilmClock.seconds(of: project, folder: folder), 3 + FilmClock.takeTail + 2 * floor + 5, accuracy: 0.01)
        XCTAssertEqual(FilmClock.wpm(of: project), FilmClock.standardWPM)
        project.readingSpeedWPM = 120
        XCTAssertEqual(FilmClock.wpm(of: project), 120)
        project.readingSpeedWPM = 9_000
        XCTAssertEqual(FilmClock.wpm(of: project), FilmClock.maxWPM, "a stored speed out of range is brought into it")
    }

    func testTheReadingSpeedIsSavedWithTheProject() throws {
        var project = Project(name: "Clock")
        project.readingSpeedWPM = 130
        let data = try JSONEncoder().encode(project)
        XCTAssertTrue(String(decoding: data, as: UTF8.self).contains("\"reading_speed_wpm\":130"))
        XCTAssertEqual(try JSONDecoder().decode(Project.self, from: data).readingSpeedWPM, 130)
        project.readingSpeedWPM = nil
        XCTAssertNil(try JSONDecoder().decode(Project.self, from: try JSONEncoder().encode(project)).readingSpeedWPM)
    }

    func testTheAppWideTimingSettingsAreUsed() {
        let saved = FilmClock.settings
        defer { FilmClock.settings = saved }
        let store = UserDefaults(suiteName: "dc-clock-\(UUID().uuidString)")!
        FilmClock.settings = store
        XCTAssertEqual(FilmClock.defaultWPM, FilmClock.standardWPM)
        XCTAssertEqual(FilmClock.seconds(of: Action(description: "She runs.")), FilmClock.standardActionSeconds)
        let plain = FilmClock.spokenSeconds(of: "One, two. Three…", wpm: 150)

        store.set(120, forKey: "pref.timeline.wpm")
        store.set(1.0, forKey: "pref.timeline.commaPause")
        store.set(4.0, forKey: "pref.timeline.actionDuration")
        XCTAssertEqual(FilmClock.defaultWPM, 120)
        XCTAssertEqual(FilmClock.wpm(of: Project(name: "No speed of its own")), 120)
        XCTAssertEqual(FilmClock.spokenSeconds(of: "One, two. Three…", wpm: 150), plain + 1.0 - FilmClock.standardCommaPause, accuracy: 0.001)
        XCTAssertEqual(FilmClock.seconds(of: Action(description: "She runs.")), 4, "the shortest action is the setting")
        store.set(9_999, forKey: "pref.timeline.wpm")
        XCTAssertEqual(FilmClock.defaultWPM, FilmClock.maxWPM, "a setting out of range is brought into it")
    }

    func testShotsAreShownWithWhatTheyCoverAndTheRestShareWhatIsLeft() {
        typealias Span = FilmClock.Span
        func shot(_ id: Int, lines: [String] = [], actions: [String] = [], planned: Double? = nil) -> Shot {
            var shot = Shot(shotId: id)
            shot.linkedDialogueIds = lines
            shot.linkedActionIds = actions
            shot.duration = planned
            return shot
        }
        // A 20-second scene starting at 100: an action 100–104, lines 104–110 and 110–116, nothing 116–120.
        let items = ["a1": Span(start: 100, duration: 4), "d1": Span(start: 104, duration: 6), "d2": Span(start: 110, duration: 6)]

        let linked = FilmClock.shotSpans(for: [shot(1, actions: ["a1"]), shot(2, lines: ["d1", "d2"])],
                                         sceneStart: 100, sceneLength: 20, items: items)
        XCTAssertEqual(linked, [Span(start: 100, duration: 4), Span(start: 104, duration: 12)],
                       "a shot lasts from the first thing it covers to the last; an action counts")

        // Two unlinked shots before a linked one share the room before it, 1 : 3 by their planned lengths.
        let before = FilmClock.shotSpans(for: [shot(1, planned: 2), shot(2, planned: 6), shot(3, lines: ["d2"])],
                                         sceneStart: 100, sceneLength: 20, items: items)
        XCTAssertEqual(before[0], Span(start: 100, duration: 2.5))
        XCTAssertEqual(before[1], Span(start: 102.5, duration: 7.5))
        XCTAssertEqual(before[2], Span(start: 110, duration: 6))

        // An unlinked shot after the last linked one runs to the end of the scene.
        let after = FilmClock.shotSpans(for: [shot(1, lines: ["d1"]), shot(2)], sceneStart: 100, sceneLength: 20, items: items)
        XCTAssertEqual(after[1], Span(start: 110, duration: 10))

        // Nothing linked at all: the shots tile the scene in order, equally when no lengths are planned.
        let none = FilmClock.shotSpans(for: [shot(1), shot(2), shot(3), shot(4)], sceneStart: 100, sceneLength: 20, items: items)
        XCTAssertEqual(none.map(\.start), [100, 105, 110, 115])
        XCTAssertEqual(none.map(\.duration), [5, 5, 5, 5])

        // One planned, one not: the unplanned shot counts as typical, it is not squeezed out.
        let mixed = FilmClock.shotSpans(for: [shot(1, planned: 4), shot(2)], sceneStart: 100, sceneLength: 20, items: [:])
        XCTAssertEqual(mixed.map(\.duration), [10, 10])

        // No room between its neighbours: it keeps its planned length from that moment, and is not lost.
        let squeezed = FilmClock.shotSpans(for: [shot(1, lines: ["d1"]), shot(2, planned: 3), shot(3, lines: ["d2"])],
                                           sceneStart: 100, sceneLength: 20, items: items)
        XCTAssertEqual(squeezed[1], Span(start: 110, duration: 3))
        // Dragged into place on the Timeline: it stays there, at its own length.
        var placed = shot(1, planned: 4)
        placed.timelinePosition = 102.5
        XCTAssertEqual(FilmClock.shotSpans(for: [placed], sceneStart: 100, sceneLength: 20, items: items), [Span(start: 102.5, duration: 4)])
        // Linked and dragged: where it was dragged to, for as long as what it is linked to.
        var moved = shot(1, lines: ["d1"])
        moved.timelinePosition = 104
        let linkedLength = FilmClock.shotSpans(for: [shot(1, lines: ["d1"])], sceneStart: 100, sceneLength: 20, items: items)[0].duration
        XCTAssertEqual(FilmClock.shotSpans(for: [moved], sceneStart: 100, sceneLength: 20, items: items),
                       [Span(start: 104, duration: linkedLength)])
        // A link to something that is not in the scene is no link.
        XCTAssertEqual(FilmClock.shotSpans(for: [shot(1, lines: ["gone"])], sceneStart: 100, sceneLength: 20, items: items),
                       [Span(start: 100, duration: 20)])
        XCTAssertTrue(FilmClock.shotSpans(for: [], sceneStart: 0, sceneLength: 5, items: [:]).isEmpty)
    }

    /// DC_CLOCK_PROJECT=<path to a project.json> prints how the clock times
    /// that project: its length, how its lines were timed, and its shots.
    func testReportsARealProjectsTimingWhenAsked() throws {
        guard let path = ProcessInfo.processInfo.environment["DC_CLOCK_PROJECT"] else { return }
        let file = URL(fileURLWithPath: path), folder = file.deletingLastPathComponent()
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        let project = try decoder.decode(Project.self, from: Data(contentsOf: file))
        let wpm = FilmClock.wpm(of: project)
        var basis: [FilmClock.Basis: Int] = [:], takes = 0.0, actions = 0.0, actionCount = 0
        var shots = 0, linked = 0, unseen = 0, brief = 0, outOfOrder = 0, t = 0.0
        for sequence in project.sequences {
            for scene in sequence.scenes {
                let start = t
                var items: [String: FilmClock.Span] = [:]
                var ordered: [(order: Int, id: String, length: Double)] = []
                for line in scene.dialogues {
                    basis[FilmClock.basis(of: line, folder: folder), default: 0] += 1
                    if let take = TakeLengths.shared.seconds(of: line.audioFilePath, in: folder) { takes += take }
                    ordered.append((line.chronologyNumber, line.id, FilmClock.seconds(of: line, wpm: wpm, folder: folder)))
                }
                for action in scene.actions where action.parentDialogueId == nil {
                    actions += FilmClock.seconds(of: action); actionCount += 1
                    ordered.append((action.chronologyNumber, action.id, FilmClock.seconds(of: action)))
                }
                for narration in scene.narrations where narration.parentDialogueId == nil {
                    ordered.append((narration.chronologyNumber, narration.id, FilmClock.seconds(of: narration, wpm: wpm)))
                }
                for item in ordered.enumerated().sorted(by: { ($0.element.order, $0.offset) < ($1.element.order, $1.offset) }).map(\.element) {
                    items[item.id] = FilmClock.Span(start: t, duration: item.length)
                    t += item.length
                }
                if ordered.isEmpty { t += FilmClock.minSceneSeconds }
                let spans = FilmClock.shotSpans(for: scene.shots, sceneStart: start, sceneLength: max(t - start, FilmClock.minSceneSeconds), items: items)
                shots += spans.count
                linked += scene.shots.filter { !($0.linkedDialogueIds + $0.linkedActionIds + $0.linkedNarrationIds).isEmpty }.count
                unseen += spans.filter { $0.duration < 0.05 }.count
                brief += spans.filter { $0.duration >= 0.05 && $0.duration < 2 }.count
                outOfOrder += zip(spans, spans.dropFirst()).filter { $1.start < $0.start - 0.001 }.count
            }
        }
        func clock(_ seconds: Double) -> String { String(format: "%d:%02d", Int(seconds) / 60, Int(seconds) % 60) }
        print("CLOCK \(project.name): film \(clock(t)) at \(wpm) wpm; lines by take \(basis[.take] ?? 0), by words \(basis[.estimate] ?? 0), by hand \(basis[.hand] ?? 0); takes \(clock(takes)); \(actionCount) actions \(clock(actions))")
        print("CLOCK shots \(shots), linked \(linked), never shown \(unseen), under 2 s \(brief), out of order \(outOfOrder)")
    }
}
