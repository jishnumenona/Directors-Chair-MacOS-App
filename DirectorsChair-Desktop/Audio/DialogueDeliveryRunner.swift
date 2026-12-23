//
//  DialogueDeliveryRunner.swift
//  DirectorsChair-Desktop
//
//  DC-0146: asks the text service how each line of a scene is spoken and
//  stores the answer on the line (`Dialogue.delivery`). One request per
//  scene, so every line is directed with the whole scene in view. A
//  direction that is already there — written earlier or by hand — is kept
//  unless the caller asks to replace it.
//

import Foundation
import DirectorsChairCore
import DirectorsChairServices

enum DialogueDeliveryRunner {

    /// The text call, injectable so tests never touch the network.
    typealias Write = @Sendable (TextGenerationRequest) async throws -> String

    static let live: Write = { request in
        try await AIServiceClient.shared.generateText(request).text
    }

    struct Outcome: Equatable {
        /// Lines that now have a direction they did not have before.
        var written = 0
        /// Scenes the text service was asked about.
        var scenes = 0
        var firstError: String?
    }

    /// The scenes holding any of `uuids`, with the lines of each that need a
    /// direction, in timeline order.
    static func targets(for uuids: Set<String>, in project: Project,
                        replacing: Bool) -> [(sceneUUID: String, lines: Set<String>)] {
        var found: [(String, Set<String>)] = []
        for sequence in project.sequences {
            for scene in sequence.scenes {
                let lines = scene.dialogues.filter { dialogue in
                    uuids.contains(dialogue.uuid)
                        && (replacing || (dialogue.delivery ?? "").trimmingCharacters(in: .whitespaces).isEmpty)
                }
                if !lines.isEmpty { found.append((scene.uuid, Set(lines.map(\.uuid)))) }
            }
        }
        return found
    }

    /// Writes directions for the given lines. A scene that fails is skipped
    /// and reported; the lines keep whatever they had.
    @MainActor
    @discardableResult
    static func direct(lines uuids: Set<String>, in pvm: ProjectViewModel, provider: AIProvider,
                       replacing: Bool = false, write: @escaping Write = live,
                       progress: (_ sceneName: String) -> Void = { _ in },
                       shouldStop: () -> Bool = { false }) async -> Outcome {
        var outcome = Outcome()
        for target in targets(for: uuids, in: pvm.project, replacing: replacing) {
            if shouldStop() || Task.isCancelled { break }
            guard let scene = pvm.project.sequences.flatMap(\.scenes).first(where: { $0.uuid == target.sceneUUID }),
                  let brief = DialogueDeliveryDirector.brief(scene: scene, characters: pvm.project.characters,
                                                             context: .init(project: pvm.project, sceneUUID: scene.uuid),
                                                             only: target.lines) else { continue }
            progress(scene.name)
            outcome.scenes += 1
            do {
                let answer = try await write(DialogueDeliveryDirector.request(for: brief, provider: provider))
                let directions = DialogueDeliveryDirector.directions(in: answer, for: brief)
                if directions.isEmpty, outcome.firstError == nil {
                    outcome.firstError = "The text service did not return directions for “\(scene.name)”."
                }
                for (uuid, direction) in directions {
                    // Re-locate: the scene may have been edited while the answer came.
                    guard let at = DialogueVoicingBatch.locate(uuid: uuid, in: pvm.project) else { continue }
                    pvm.project.sequences[at.sequence].scenes[at.scene].dialogues[at.dialogue].delivery = direction
                    outcome.written += 1
                }
            } catch {
                if outcome.firstError == nil { outcome.firstError = error.localizedDescription }
            }
        }
        return outcome
    }
}
