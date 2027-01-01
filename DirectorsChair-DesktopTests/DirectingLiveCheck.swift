// DC-0154: an opt-in check of directing a phrase against the real voice
// service. It answers two questions unit tests cannot: does the voice obey
// a direction given to one phrase of a line, and does one phrase of a new
// take join the old one cleanly? It makes real, paid voice calls (a few
// cents) and never writes to the project it reads: it works on a copy.
//
//   TEST_RUNNER_DC_DIRECT_LIVE=<project.json>   the project
//   TEST_RUNNER_DC_DIRECT_OUT=<folder>          where the sounds are written
//   TEST_RUNNER_DC_DIRECT_PHRASE=<words>        the words to direct (default: the line's last four)
//   TEST_RUNNER_DC_DIRECT_HOW=<direction>       default "dropping to a whisper, slower, each word weighed"

import XCTest
import DirectorsChairCore
import DirectorsChairServices
import DirectorsChairViews
@testable import DirectorsChair_Desktop

@MainActor
final class DirectingLiveCheck: XCTestCase {

    func testDirectAPhraseOfARealTake() async throws {
        let environment = ProcessInfo.processInfo.environment
        guard let projectPath = environment["DC_DIRECT_LIVE"], let outPath = environment["DC_DIRECT_OUT"] else {
            throw XCTSkip("Set TEST_RUNNER_DC_DIRECT_LIVE and TEST_RUNNER_DC_DIRECT_OUT to run the live check.")
        }
        let out = URL(fileURLWithPath: outPath)
        let files = FileManager.default
        try files.createDirectory(at: out, withIntermediateDirectories: true)

        // A copy of the project: its voice takes copied, the rest not needed.
        let source = URL(fileURLWithPath: projectPath).deletingLastPathComponent()
        let folder = files.temporaryDirectory.appendingPathComponent("dc-direct-live-\(UUID().uuidString)")
        try files.createDirectory(at: folder.appendingPathComponent("assets/audio"), withIntermediateDirectories: true)
        defer { try? files.removeItem(at: folder) }
        try files.copyItem(at: source.appendingPathComponent("assets/audio/dialogues"),
                           to: folder.appendingPathComponent("assets/audio/dialogues"))
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        let project = try decoder.decode(Project.self, from: Data(contentsOf: URL(fileURLWithPath: projectPath)))
        let pvm = ProjectViewModel(project: project)
        pvm.projectPath = folder.appendingPathComponent("project.json")
        let bridge = AppSoundBridge()
        bridge.configure(projectViewModel: pvm, timelineViewModel: nil, coordinator: nil)

        let line = try XCTUnwrap(SoundDesk.lines(in: project, filter: .voiced)
            .first { SoundWords.split($0.text).count >= 8 && files.fileExists(atPath: folder.appendingPathComponent($0.take).path) },
                                 "No voiced line of eight words or more.")
        let all = SoundWords.split(line.text)
        let words = environment["DC_DIRECT_PHRASE"].flatMap { SoundWords.find($0, in: line.text) } ?? (all.count - 4)..<all.count
        let how = environment["DC_DIRECT_HOW"] ?? "dropping to a whisper, slower, each word weighed"

        let auth = AuthManager()
        await auth.restoreSession()
        guard let token = auth.currentAccessToken else {
            throw XCTSkip("The development build is not signed in, so the voice service was not called.")
        }
        await AIServiceClient.shared.setAuthToken(token)

        let before = try SoundBuffer(contentsOf: folder.appendingPathComponent(line.take))
        try before.write(to: out.appendingPathComponent("0 take as it was.wav"))
        let answers = try await SoundDirector.perform(line: line.uuid, words: words, direction: how,
                                                      note: "live check", count: 3, bridge: bridge)
        var report = ["Line: \(line.character): \(line.text)",
                      "Directed words: \(SoundWords.text(of: words, in: line.text))",
                      "Direction given for them: \(how)",
                      "What the voice was told: \(answers.first?.direction ?? "")",
                      "", String(format: "Take as it was: %.2f s", before.seconds)]
        func level(_ sound: SoundBuffer, _ range: Range<Int>?) -> String {
            String(format: "%.1f dB", SoundBuffer.decibels(sound.level(in: range)))
        }
        let oldPart = SoundWords.frames(of: words, in: SoundWords.place(line.text, in: before))
        report.append("  directed words: level \(level(before, oldPart)), \(String(format: "%.2f s", before.time(of: oldPart?.count ?? 0)))")
        for (index, take) in answers.enumerated() {
            let letter = ["A", "B", "C"][index]
            let sound = try SoundBuffer(contentsOf: folder.appendingPathComponent(take.file))
            try sound.write(to: out.appendingPathComponent("\(index + 1) answer \(letter).wav"))
            let part = SoundWords.frames(of: words, in: SoundWords.place(line.text, in: sound))
            let joined = try SoundDirecting.splice(words: words, from: sound, into: before, text: line.text)
            try joined.write(to: out.appendingPathComponent("\(index + 1) answer \(letter) - only the part, joined into the old take.wav"))
            report.append(String(format: "Answer %@: %.2f s; whole line level %@", letter, sound.seconds, level(sound, nil)))
            report.append("  directed words: level \(level(sound, part)), \(String(format: "%.2f s", sound.time(of: part?.count ?? 0)))")
        }
        try report.joined(separator: "\n").write(to: out.appendingPathComponent("facts.txt"), atomically: true, encoding: .utf8)
        XCTAssertEqual(answers.count, 3)
    }
}
