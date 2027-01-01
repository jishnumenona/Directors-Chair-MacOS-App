// DC-0147: the real-service check for spoken dialogue. Skipped unless asked
// for; it costs a few voice and text calls on the signed-in account.
//
//   TEST_RUNNER_DC_DIALOGUE_LIVE=<path to project.json>
//   TEST_RUNNER_DC_DIALOGUE_OUT=<folder for the results>
//   TEST_RUNNER_DC_DIALOGUE_SCENE=<part of a scene name>   (default: the first scene with 4+ lines)
//   TEST_RUNNER_DC_DIALOGUE_MAX=<lines to voice>            (default 6)
//   xcodebuild test -only-testing:DirectorsChair-DesktopTests/DialogueLiveCheck
//
// It takes one real scene through exactly what the app does: the scene
// brief, the text service's directions, then each line voiced twice — as
// the script alone, and with its direction. It writes brief.txt,
// answer.txt, the takes and manifest.json; scripts/dialogue-check.py then
// transcribes the takes back and builds the page to listen from.

import XCTest
import DirectorsChairCore
@testable import DirectorsChair_Desktop
@testable import DirectorsChairServices

final class DialogueLiveCheck: XCTestCase {

    private struct Take: Encodable {
        var label: String
        var character: String
        var text: String
        var tags: [String]
        var voice: String
        var direction: String?
        var plainInstruction: String?
        var directedInstruction: String?
        var plainFile: String?
        var directedFile: String?
        var problem: String?
    }

    private struct Manifest: Encodable {
        var project: String
        var scene: String
        var languages: [String]
        var textService: String
        var voiceService: String
        var directorVersion: Int
        var takes: [Take]
    }

    func testVoiceARealScene() async throws {
        let environment = ProcessInfo.processInfo.environment
        guard let projectPath = environment["DC_DIALOGUE_LIVE"], let outPath = environment["DC_DIALOGUE_OUT"] else {
            throw XCTSkip("Set TEST_RUNNER_DC_DIALOGUE_LIVE and TEST_RUNNER_DC_DIALOGUE_OUT to run the live check.")
        }
        let out = URL(fileURLWithPath: outPath)
        try FileManager.default.createDirectory(at: out, withIntermediateDirectories: true)

        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        let project = try decoder.decode(Project.self, from: Data(contentsOf: URL(fileURLWithPath: projectPath)))
        let scenes = project.sequences.flatMap(\.scenes)
        let wanted = environment["DC_DIALOGUE_SCENE"].flatMap { $0.isEmpty ? nil : $0.lowercased() }
        let scene = try XCTUnwrap(scenes.first { scene in
            if let wanted { return scene.name.lowercased().contains(wanted) }
            return scene.dialogues.count >= 4
        }, "No scene matches.")
        let limit = Int(environment["DC_DIALOGUE_MAX"] ?? "") ?? 6

        let brief = try XCTUnwrap(DialogueDeliveryDirector.brief(
            scene: scene, characters: project.characters, context: .init(project: project, sceneUUID: scene.uuid)))
        try brief.prompt.write(to: out.appendingPathComponent("brief.txt"), atomically: true, encoding: .utf8)

        // The session the app last signed in with, read from its store.
        let auth = await MainActor.run { AuthManager() }
        await auth.restoreSession()
        let token = await MainActor.run { auth.currentAccessToken }
        let signedIn = token != nil
        if let token { await AIServiceClient.shared.setAuthToken(token) }
        try XCTSkipUnless(signedIn, "brief.txt is written. The development build is not signed in, so the services were not called.")

        // TEST_RUNNER_DC_DIALOGUE_TEXT=<service id> directs with another text service than the app's.
        let chosen = await AIProviderSelection.shared.provider(for: .text)
        let textProvider = environment["DC_DIALOGUE_TEXT"].flatMap { AIProvider(rawValue: $0) } ?? chosen
        let voiceProvider = await AIProviderSelection.shared.provider(for: .speech)
        let answer = try await DialogueDeliveryRunner.live(DialogueDeliveryDirector.request(for: brief, provider: textProvider))
        try answer.write(to: out.appendingPathComponent("answer.txt"), atomically: true, encoding: .utf8)
        let directions = DialogueDeliveryDirector.directions(in: answer, for: brief)
        XCTAssertEqual(directions.count, brief.lines.count, "every line gets a direction")

        var takes: [Take] = []
        for line in brief.lines.prefix(limit) {
            guard let dialogue = scene.dialogues.first(where: { $0.uuid == line.uuid }) else { continue }
            let character = DialogueVoicer.character(named: dialogue.character, in: project)
            let text = DialogueVoicer.plainText(dialogue.text)
            var take = Take(label: line.label, character: dialogue.character, text: text, tags: dialogue.tags,
                            voice: DialogueVoicer.voiceName(for: character), direction: directions[line.uuid])
            for directed in [false, true] {
                if directed, take.direction == nil { continue }
                let request = DialogueVoicer.request(
                    text: text, characterName: dialogue.character, tags: dialogue.tags,
                    delivery: directed ? take.direction : nil, character: character, provider: voiceProvider)
                let name = "\(line.label)-\(directed ? "directed" : "plain")"
                do {
                    let response = try await AIServiceClient.shared.generateSpeech(request)
                    let file = name + (response.mimeType.contains("mpeg") ? ".mp3" : ".wav")
                    try response.audioData.write(to: out.appendingPathComponent(file))
                    if directed {
                        take.directedFile = file
                        take.directedInstruction = request.styleInstruction
                    } else {
                        take.plainFile = file
                        take.plainInstruction = request.styleInstruction
                    }
                } catch {
                    take.problem = "\(name): \(error.localizedDescription)"
                }
            }
            takes.append(take)
        }

        let manifest = Manifest(project: project.name, scene: scene.name, languages: project.languages,
                                textService: textProvider.rawValue, voiceService: voiceProvider.rawValue,
                                directorVersion: DialogueDeliveryDirector.version, takes: takes)
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
        try encoder.encode(manifest).write(to: out.appendingPathComponent("manifest.json"))
        XCTAssertTrue(takes.allSatisfy { $0.problem == nil }, takes.compactMap(\.problem).joined(separator: "; "))
    }
}
