//
//  SoundRecording.swift
//  DirectorsChair-Desktop
//
//  DC-0199: "Record a Take…" and "Shape the Sound…" on a line in Sound.
//
//  The screen itself is `RecordTakeScreen` (DirectorsChairViews), drawn from
//  what `RecordTakeDesk` (DirectorsChairServices) publishes. This file is
//  the join between them and the open project: what the desk is told about
//  the line when it opens, and what happens when a take is used.
//

import AppKit
import SwiftUI
import DirectorsChairCore
import DirectorsChairServices
import DirectorsChairViews

extension SoundDeskModel {

    /// Opens "Record a take" on a line. With `shaping` it opens on the take
    /// the line already has, to put a sound on it: the microphone stays
    /// closed unless record is pressed.
    func record(line: SoundDesk.Line, in project: Project, shaping: Bool = false) {
        guard recording == nil else { return }
        guard let folder = bridge.projectFolder else {
            problem = "Save the project first, so the take has somewhere to go."
            return
        }
        if shaping, !line.hasTake {
            problem = "This line has no take to shape yet. Record one, voice the line, or use a file."
            return
        }
        stop()
        closeEditor()

        let lines = SoundDesk.lines(in: project)
        let inScene = lines.filter { $0.sceneUUID == line.sceneUUID }
        let place = inScene.firstIndex { $0.uuid == line.uuid }
        let before = place.flatMap { $0 > 0 ? inScene[$0 - 1] : nil }
        let after = place.flatMap { $0 + 1 < inScene.count ? inScene[$0 + 1] : nil }
        let scenes = score(of: project).scenes
        let sceneIndex = scenes.firstIndex { $0.id == line.sceneUUID }
        let scene = sceneIndex.map { scenes[$0] }
        let person = project.soundCharacter(named: line.character)

        func existing(_ path: String?) -> URL? {
            guard let path, !path.isEmpty else { return nil }
            let url = folder.appendingPathComponent(path)
            return FileManager.default.fileExists(atPath: url.path) ? url : nil
        }
        let shaped = LineSound.standing(of: line, projectFolder: folder)
        var maker = ""
        let stands = standing(of: line)
        if case .recorded(let made) = stands { maker = TakeMakers.words(for: made).title }
        let sceneName = scene?.name ?? line.sceneName
        var opening = RecordTakeOpening(
            line: line,
            projectTitle: project.name,
            scene: .init(title: [sceneIndex.map { "\($0 + 1)" } ?? "", sceneName].filter { !$0.isEmpty }.joined(separator: " · "),
                         caption: scene.map { $0.caption.isEmpty ? $0.sequence : $0.caption } ?? "",
                         picture: existing(scene?.still)),
            person: .init(name: line.character, detail: person?.recordingDetail ?? "",
                          picture: existing(person?.representativeImage), tint: person?.color ?? "#8a8a8a"),
            before: before.map { .init(speaker: $0.character, text: $0.text) },
            after: after.map { .init(speaker: $0.character, text: $0.text) },
            takeBefore: before.flatMap { $0.hasTake ? existing($0.take) : nil },
            takeAfter: after.flatMap { $0.hasTake ? existing($0.take) : nil },
            guide: line.hasTake ? existing(line.take) : nil,
            guideMaker: maker,
            original: shaped.flatMap { existing($0.original) },
            soundInUse: shaped?.sound,
            startsShaping: shaping)
        opening.guideBadge = TakeMakers.badge(for: stands)
        // Recordings kept with the line on another day are takes again (DC-0202).
        opening.spares = SoundTakes.spares(line: line.uuid, projectFolder: folder).map {
            .init(id: $0.id, file: folder.appendingPathComponent($0.file), microphone: $0.maker?.microphone ?? "", made: $0.made)
        }

        let made = RecordTakeDesk(opening: opening, parts: recordingParts())
        let uuid = line.uuid
        let bridge = self.bridge
        made.commit = { what in
            switch what {
            case .recording(let file, let microphone, let sound):
                return try await LineSoundRun.use(recording: file, microphone: microphone, sound: sound, line: uuid, bridge: bridge)
            case .sound(let sound):
                return try await LineSoundRun.shape(line: uuid, sound: sound, bridge: bridge)
            case .kept(let id, let sound):
                return try await LineSoundRun.use(kept: id, sound: sound, line: uuid, bridge: bridge)
            }
        }
        var saidOnUse: String?
        made.onUsed = { [weak self] used in
            guard let self else { return }
            self.soundChanged(used.path)
            self.problem = nil
            saidOnUse = Self.said(used)
            self.notice = saidOnUse
        }
        // As the screen closes: the takes that were neither used nor
        // rejected stay with the line, and kept ones that were rejected go.
        made.onLeftovers = { [weak self] leftovers in
            do {
                let settled = try LineSoundRun.settle(leftovers, line: uuid, bridge: bridge)
                if let words = LineSound.said(kept: settled.kept.count, removed: settled.removed.count) {
                    self?.notice = [saidOnUse, words].compactMap { $0 }.joined(separator: " ")
                }
            } catch {
                self?.problem = "The takes you did not use could not be kept with the line: "
                    + ((error as? LocalizedError)?.errorDescription ?? error.localizedDescription)
            }
        }
        made.onClose = { [weak self] in self?.recording = nil }
        made.onOpenInEditor = { [weak self] in self?.reopen(line: uuid) }
        made.openURL = { NSWorkspace.shared.open($0) }
        made.loudnessOfOthers = { LineSound.loudnessOfOthers(than: line, in: lines, projectFolder: folder) }
        made.onUseForAllLines = { [weak self] sound in self?.askSoundForAll(sound, besides: line) }
        recording = made
        made.open()
    }

    // MARK: One sound for a character's other lines

    /// Asks before the sound goes on the character's other lines. Nothing
    /// is changed until the answer is yes.
    func askSoundForAll(_ sound: VoiceSound, besides line: SoundDesk.Line) {
        guard let project = bridge.project else { return }
        let others = SoundDesk.lines(in: project).filter {
            $0.uuid != line.uuid && $0.character.caseInsensitiveCompare(line.character) == .orderedSame
        }
        let voiced = others.filter(\.hasTake)
        guard !voiced.isEmpty else {
            recording?.say(notice: nil, problem: others.isEmpty
                ? "\(line.character) has no other lines."
                : "None of \(line.character)’s other lines has a take yet.")
            return
        }
        soundForAll = SoundForAll(sound: sound, character: line.character, lines: voiced.map(\.uuid),
                                  question: SoundForLines.question(sound: sound, character: line.character,
                                                                   voiced: voiced.count, unvoiced: others.count - voiced.count))
    }

    /// The answer was yes. The work is handed back so it can be waited for.
    @discardableResult
    func putSoundOnAll(_ ask: SoundForAll) -> Task<Void, Never> {
        let screen = recording
        screen?.say(notice: SoundForLines.progress(sound: ask.sound, character: ask.character, done: 0, all: ask.lines.count))
        return Task { [weak self, bridge] in
            let many = await LineSoundRun.shape(lines: ask.lines, sound: ask.sound, bridge: bridge, progress: { done, all in
                screen?.say(notice: SoundForLines.progress(sound: ask.sound, character: ask.character, done: done, all: all))
            })
            let words = SoundForLines.result(many, sound: ask.sound, character: ask.character)
            guard let self else { return }
            // Said in the recording screen while it is open, in Sound once it is closed.
            if let screen, self.recording === screen { screen.say(notice: words) } else { self.notice = words }
        }
    }

    /// What is said in Sound once a take was used from the recording screen.
    static func said(_ used: LineSound.Used) -> String {
        let recorded = used.take.maker?.service == TakeMakers.microphoneService
        let earlier = used.kept == nil ? "" : " The take it had is kept in the line's takes."
        switch (recorded, used.sound) {
        case (true, let sound?):
            return "The take you recorded is this line's take now, with “\(sound.name)” on it. The recording as it was is kept too." + earlier
        case (true, nil):
            return "The take you recorded is this line's take now." + earlier
        case (false, let sound?):
            return "“\(sound.name)” is on this line's take now. The take as it was is kept in the line's takes."
        case (false, nil):
            return "The sound was taken off: the line plays the take as it was."
        }
    }
}

extension Character {
    /// "Woman, 34 · low, steady": who speaks, in a line, for the recording screen.
    var recordingDetail: String {
        var who: [String] = []
        switch gender.lowercased() {
        case "female": who.append("Woman")
        case "male": who.append("Man")
        default: break
        }
        if age > 0 { who.append("\(age)") }
        let voice = [voiceTone, voiceStyle]
            .compactMap { $0?.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
            .map { $0.lowercased() }
        return [who.joined(separator: ", "), voice.joined(separator: ", ")].filter { !$0.isEmpty }.joined(separator: " · ")
    }
}

/// One sound for a character's other lines, waiting for a yes.
struct SoundForAll: Identifiable, Equatable {
    var id = UUID()
    var sound: VoiceSound
    var character: String
    /// The lines it would go on: the character's other lines that have a take.
    var lines: [String]
    var question: SoundForLines.Question
}

/// The recording screen over the Sound section, for as long as it is open.
struct SoundRecordTake: View {
    @ObservedObject var desk: SoundDeskModel
    @ObservedObject var recording: RecordTakeDesk

    var body: some View {
        RecordTakeScreen(state: recording.state, live: recording.live, sound: $recording.sound, actions: recording.actions)
            .alert(desk.soundForAll?.question.title ?? "", isPresented: asking, presenting: desk.soundForAll) { ask in
                Button(ask.question.go) { desk.putSoundOnAll(ask) }
                Button("Cancel", role: .cancel) {}
            } message: { ask in
                Text(ask.question.message)
            }
    }

    private var asking: Binding<Bool> {
        Binding(get: { desk.soundForAll != nil }, set: { if !$0 { desk.soundForAll = nil } })
    }
}
