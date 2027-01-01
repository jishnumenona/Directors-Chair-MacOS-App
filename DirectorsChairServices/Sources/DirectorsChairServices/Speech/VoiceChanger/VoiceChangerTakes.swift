// DirectorsChairServices/Speech/VoiceChanger/VoiceChangerTakes.swift
//
// DC-0196: a film's takes in a character's reference voice.
//
// A changed take is one more take of its line (SoundTakes): the take it
// was made from stays in the line's takes, the changed one becomes the
// take in use, and "put the originals back" makes the first one the take
// in use again. Nothing is deleted, and nothing new is invented to
// remember what a line sounded like before.

import CryptoKit
import DirectorsChairCore
import Foundation

public enum VoiceChangerTakes {

    /// The kind of a take made by the voice changer.
    public static let kind = "changed"

    /// A short mark of a reference recording: the same file gives the same mark.
    public static func mark(of reference: URL) -> String? {
        guard let data = try? Data(contentsOf: reference) else { return nil }
        return SHA256.hash(data: data).prefix(6).map { String(format: "%02x", $0) }.joined()
    }

    private static func same(_ first: URL, _ second: URL) -> Bool {
        let files = FileManager.default
        guard let one = (try? files.attributesOfItem(atPath: first.path))?[.size] as? NSNumber,
              let other = (try? files.attributesOfItem(atPath: second.path))?[.size] as? NSNumber,
              one == other else { return false }
        return files.contentsEqual(atPath: first.path, andPath: second.path)
    }

    /// The changed take a line plays now: its take in use is one, and the
    /// line's own sound is still that take (it was not voiced again since).
    public static func changedTake(of line: SoundDesk.Line, projectFolder: URL) -> SoundTake? {
        guard line.hasTake else { return nil }
        let book = SoundTakes.book(line: line.uuid, projectFolder: projectFolder)
        guard let inUse = book.inUse, inUse.kind == kind,
              same(projectFolder.appendingPathComponent(line.take), projectFolder.appendingPathComponent(inUse.file)) else { return nil }
        return inUse
    }

    // MARK: - Where a character's takes stand

    public struct Standing: Equatable, Sendable {
        /// Lines the character speaks.
        public var lines = 0
        /// Lines with a take.
        public var voiced = 0
        /// Takes that are in the reference voice as it is now.
        public var changed = 0
        /// Takes changed to a reference the character no longer has.
        public var changedEarlier = 0
        /// The length of the takes still to change, in seconds.
        public var secondsToChange = 0.0

        public init() {}

        /// Takes that are not in the reference voice as it is now.
        public var toChange: Int { voiced - changed }
        /// Takes whose original can be put back.
        public var restorable: Int { changed + changedEarlier }
    }

    /// The lines of a character that have a take, each with the changed take it plays now, if any.
    static func takes(of character: Character, in project: Project, projectFolder: URL) -> [(line: SoundDesk.Line, changed: SoundTake?)] {
        SoundDesk.lines(in: project, character: character.name, filter: .voiced)
            .map { ($0, changedTake(of: $0, projectFolder: projectFolder)) }
    }

    public static func standing(of character: Character, in project: Project, projectFolder: URL) -> Standing {
        var standing = Standing()
        standing.lines = SoundDesk.lines(in: project, character: character.name).count
        let mark = VoiceChoice.changerReference(for: character, projectFolder: projectFolder).flatMap(mark(of:))
        for (line, changed) in takes(of: character, in: project, projectFolder: projectFolder) {
            standing.voiced += 1
            if let changed, mark != nil, changed.reference == mark {
                standing.changed += 1
            } else {
                if changed != nil { standing.changedEarlier += 1 }
                standing.secondsToChange += TakeLengths.shared.seconds(of: line.take, in: projectFolder) ?? 0
            }
        }
        return standing
    }

    /// The lines whose takes would be changed: those with a take that is
    /// not already in the character's reference voice as it is now. With
    /// `again`, every line with a take.
    public static func linesToChange(of character: Character, in project: Project, projectFolder: URL, again: Bool = false) -> [SoundDesk.Line] {
        let mark = VoiceChoice.changerReference(for: character, projectFolder: projectFolder).flatMap(mark(of:))
        return takes(of: character, in: project, projectFolder: projectFolder)
            .filter { again || $0.changed == nil || mark == nil || $0.changed?.reference != mark }
            .map(\.line)
    }

    // MARK: - One line

    public struct Changed: Sendable {
        /// The line's sound now, project-relative.
        public var path: String
        /// The changed take.
        public var take: SoundTake
        /// The take it was made from, which is kept.
        public var original: SoundTake
        public var seconds: Double
        public var workSeconds: Double
    }

    /// The take a change is made from, kept in the line's takes so it can
    /// be put back. A line that plays a changed take is changed again from
    /// what that one was made from, never from the changed sound.
    static func original(of line: SoundDesk.Line, projectFolder: URL) throws -> SoundTake {
        let current = projectFolder.appendingPathComponent(line.take)
        let book = SoundTakes.book(line: line.uuid, projectFolder: projectFolder)
        if let inUse = book.inUse, same(current, projectFolder.appendingPathComponent(inUse.file)) {
            if inUse.kind == kind, let from = inUse.source, let source = book.takes.first(where: { $0.id == from }),
               FileManager.default.fileExists(atPath: projectFolder.appendingPathComponent(source.file).path) {
                return source
            }
            return inUse
        }
        // The line's sound was made outside its takes (voiced again, or made before takes were kept): keep it now.
        return try SoundTakes.keep(current, line: line.uuid, kind: "voiced", direction: line.delivery,
                                   note: book.takes.isEmpty ? "As it was" : "Before its voice was changed",
                                   inUse: true, projectFolder: projectFolder,
                                   maker: TakeMakers.maker(of: line, projectFolder: projectFolder))
    }

    /// Who made the take a change is made from (DC-0197): what is kept
    /// with the take, else the line's own record while the line still
    /// plays that very take.
    static func maker(of original: SoundTake, line: SoundDesk.Line, projectFolder: URL) -> TakeMaker? {
        if let maker = original.maker { return maker }
        guard same(projectFolder.appendingPathComponent(line.take), projectFolder.appendingPathComponent(original.file)) else { return nil }
        return TakeMakers.maker(of: line, projectFolder: projectFolder)
    }

    /// Changes a line's take into the voice of `reference` and makes the
    /// result the take in use. The take it was made from is kept.
    public static func change(_ line: SoundDesk.Line, to reference: URL, named name: String, projectFolder: URL,
                              options: VoiceChangeOptions = VoiceChangeOptions(),
                              using changer: (any VoiceChanging)? = nil) async throws -> Changed {
        guard line.hasTake else { throw SoundDesk.Problem("This line has no take to change. Voice it first.") }
        guard FileManager.default.fileExists(atPath: projectFolder.appendingPathComponent(line.take).path) else {
            throw SoundDesk.Problem("The take of this line is missing from the project's files.")
        }
        // Checked before anything is written: an unusable changer must leave the line's takes as they were.
        if case .notSetUp(let why) = await (changer ?? VoiceChanger.shared).status().state { throw VoiceChangerError.notSetUp(why) }
        let original = try original(of: line, projectFolder: projectFolder)
        let madeFrom = maker(of: original, line: line, projectFolder: projectFolder)
        let voice = try await VoiceChanger.changed(source: projectFolder.appendingPathComponent(original.file),
                                                   reference: reference, options: options, using: changer)
        let scratch = FileManager.default.temporaryDirectory.appendingPathComponent("dc-changed-\(UUID().uuidString).wav")
        try voice.wav.write(to: scratch)
        defer { try? FileManager.default.removeItem(at: scratch) }
        var kept = try SoundTakes.keep(scratch, line: line.uuid, kind: kind, direction: original.direction,
                                       note: "In the voice of \(name)", inUse: true, projectFolder: projectFolder,
                                       maker: TakeMakers.changed(from: madeFrom, reference: name))
        var book = SoundTakes.book(line: line.uuid, projectFolder: projectFolder)
        if let index = book.takes.firstIndex(where: { $0.id == kept.id }) {
            book.takes[index].source = original.id
            book.takes[index].reference = mark(of: reference)
            kept = book.takes[index]
            try SoundTakes.save(book, line: line.uuid, projectFolder: projectFolder)
        }
        let path = try SoundTakes.use(kept.id, line: line.uuid, projectFolder: projectFolder)
        return Changed(path: path, take: kept, original: original, seconds: voice.seconds, workSeconds: voice.workSeconds)
    }

    /// Puts back the take a line had before its voice was changed. Returns
    /// the line's sound path, or nil when the line does not play a changed take.
    public static func restore(_ line: SoundDesk.Line, projectFolder: URL) throws -> String? {
        guard let changed = changedTake(of: line, projectFolder: projectFolder) else { return nil }
        let book = SoundTakes.book(line: line.uuid, projectFolder: projectFolder)
        guard let from = changed.source, let source = book.takes.first(where: { $0.id == from }),
              FileManager.default.fileExists(atPath: projectFolder.appendingPathComponent(source.file).path) else {
            throw SoundDesk.Problem("The take this line had before its voice was changed is no longer in the project's files.")
        }
        let kind = (source.file as NSString).pathExtension.lowercased()
        guard !kind.isEmpty, kind != "wav" else {
            return try SoundTakes.use(source.id, line: line.uuid, projectFolder: projectFolder)
        }
        // A take kept in another format (a recording brought in as MP3 or
        // M4A) goes back under its own extension: the line's .wav name on
        // those bytes would be a file that may not open everywhere.
        let path = "\(SoundDesk.takeFolder)/\(line.uuid).\(kind)"
        let target = projectFolder.appendingPathComponent(path)
        try FileManager.default.createDirectory(at: target.deletingLastPathComponent(), withIntermediateDirectories: true)
        try? FileManager.default.removeItem(at: target)
        try FileManager.default.copyItem(at: projectFolder.appendingPathComponent(source.file), to: target)
        var restored = book
        restored.current = source.id
        try SoundTakes.save(restored, line: line.uuid, projectFolder: projectFolder)
        TakeMakers.record(source.maker, soundAt: path, line: line.uuid, projectFolder: projectFolder)
        return path
    }
}

/// What changing a run of takes came to.
public struct VoiceChangeResult: Equatable, Sendable {
    public struct Line: Equatable, Sendable {
        public var id: String
        public var changed: Bool
        /// The changed take's id, or why the line could not be changed.
        public var note: String
        public var seconds: Double
    }

    public var changed = 0
    public var failed = 0
    /// Lines not reached: the run was stopped, or the changer could not go on.
    public var left = 0
    /// The length of the takes changed, and the time it took.
    public var soundSeconds = 0.0
    public var workSeconds = 0.0
    public var problem: String?
    public var lines: [Line] = []

    public init() {}

    /// "12 takes changed", "11 takes changed, 1 failed, 3 still to change".
    public var summary: String { summary(remaining: left) }

    public func summary(remaining: Int) -> String {
        var words = "\(changed) take\(changed == 1 ? "" : "s") changed"
        if failed > 0 { words += ", \(failed) failed" }
        if remaining > 0 { words += ", \(remaining) still to change" }
        return words
    }
}

/// Changing and restoring takes of the open project, for the app's own
/// buttons and for agents alike.
@MainActor
public enum VoiceChangeRun {

    /// Changes these lines' takes into the character's reference voice,
    /// one after another. `progress` is told how many are done before each
    /// take; `shouldStop` is asked before each take.
    public static func change(lines: [SoundDesk.Line], of character: Character, bridge: SoundProjectBridge,
                              options: VoiceChangeOptions = VoiceChangeOptions(), using changer: (any VoiceChanging)? = nil,
                              progress: ((_ done: Int, _ all: Int) -> Void)? = nil,
                              shouldStop: (() -> Bool)? = nil) async -> VoiceChangeResult {
        var result = VoiceChangeResult()
        guard let folder = bridge.projectFolder else {
            result.problem = "No project is open."
            result.left = lines.count
            return result
        }
        guard let reference = VoiceChoice.changerReference(for: character, projectFolder: folder) else {
            result.problem = "\(character.name) has no voice reference. Give them a recording in Sound › Cast, under Actor's voice."
            result.left = lines.count
            return result
        }
        let name = VoiceChoice.referenceName(of: character)
        var failuresInARow = 0
        for (index, line) in lines.enumerated() {
            progress?(index, lines.count)
            if shouldStop?() == true {
                result.left = lines.count - index
                break
            }
            do {
                let made = try await VoiceChangerTakes.change(line, to: reference, named: name, projectFolder: folder,
                                                             options: options, using: changer)
                if made.path != line.take {
                    try bridge.edit { try SoundDesk.setTake(made.path, line: line.uuid, in: &$0) }
                }
                bridge.soundChanged(made.path)
                result.changed += 1
                result.soundSeconds += made.seconds
                result.workSeconds += made.workSeconds
                result.lines.append(.init(id: line.uuid, changed: true, note: made.take.id, seconds: made.seconds))
                failuresInARow = 0
            } catch VoiceChangerError.notSetUp(let why) {
                result.problem = why
                result.left = lines.count - index
                break
            } catch {
                let why = (error as? LocalizedError)?.errorDescription ?? error.localizedDescription
                result.failed += 1
                result.problem = why
                result.lines.append(.init(id: line.uuid, changed: false, note: why, seconds: 0))
                failuresInARow += 1
                // Three in a row is the changer, not the takes.
                if failuresInARow >= 3 {
                    result.left = lines.count - index - 1
                    break
                }
            }
        }
        progress?(result.changed + result.failed, lines.count)
        return result
    }

    /// Puts back the take each of these lines had before its voice was
    /// changed. Lines that do not play a changed take are left alone.
    public static func restore(lines: [SoundDesk.Line], bridge: SoundProjectBridge) -> (restored: Int, untouched: Int, problem: String?) {
        guard let folder = bridge.projectFolder else { return (0, lines.count, "No project is open.") }
        var restored = 0, untouched = 0
        var problem: String?
        for line in lines {
            do {
                guard let path = try VoiceChangerTakes.restore(line, projectFolder: folder) else {
                    untouched += 1
                    continue
                }
                if path != line.take { try bridge.edit { try SoundDesk.setTake(path, line: line.uuid, in: &$0) } }
                bridge.soundChanged(path)
                restored += 1
            } catch {
                untouched += 1
                problem = (error as? LocalizedError)?.errorDescription ?? error.localizedDescription
            }
        }
        return (restored, untouched, problem)
    }
}

// MARK: - What a line's side panel says (DC-0197)

/// What the side panel of a line says about the voice changer, and what
/// can be done from it, in each state. The changing itself is the same
/// path the Cast uses: the take it is made from is kept.
public struct TakeChangerRow: Equatable, Sendable {
    public enum Action: String, Equatable, Sendable {
        /// "Change This Take".
        case change
        /// "Put the Original Back".
        case putBack
        /// "Open Cast": Sound › Cast, on the line's character.
        case openCast
    }

    /// "Seed-VC, to actor.wav". nil when the character has no voice to change to.
    public var title: String?
    public var text: String
    public var actions: [Action]
    /// A take is being changed right now.
    public var isRunning: Bool

    public init(title: String? = nil, text: String, actions: [Action] = [], isRunning: Bool = false) {
        self.title = title
        self.text = text
        self.actions = actions
        self.isRunning = isRunning
    }

    public static func label(_ action: Action) -> String {
        switch action {
        case .change: return "Change This Take"
        case .putBack: return "Put the Original Back"
        case .openCast: return "Open Cast"
        }
    }

    /// `reference`: what the character's voice reference is called, nil
    /// when they have none. `setUp`: whether the changer can run on this
    /// Mac, nil while that is being asked. `changed`: the line plays a
    /// changed take; `toThisReference`: one made with the reference as it
    /// is now. `seconds`: the length of the line's take.
    public static func of(character: String, reference: String?, setUp: Bool?, hasTake: Bool, changed: Bool,
                          toThisReference: Bool, seconds: Double?, loaded: Bool, running: Bool) -> TakeChangerRow {
        guard let reference else {
            let then = hasTake ? "the voice changer can give this take that voice"
                               : "once this line is voiced the voice changer can give its take that voice"
            return TakeChangerRow(text: "\(character) has no actor's voice yet. Add a recording in Sound › Cast, under Actor's voice, and \(then).",
                                  actions: [.openCast])
        }
        let title = "\(VoiceChanger.modelName), to \(reference)"
        if running { return TakeChangerRow(title: title, text: "Changing this take…", isRunning: true) }
        guard let setUp else { return TakeChangerRow(title: title, text: "") }
        guard setUp else {
            return TakeChangerRow(title: title, text: "The voice changer is not set up on this Mac. Download \(VoiceChanger.modelName), or choose its folder, in Settings › AI Services, under On this Mac.")
        }
        guard hasTake else {
            return TakeChangerRow(title: title, text: "Voice this line first. The voice changer changes a take that is already made; it does not speak text.")
        }
        if changed, toThisReference {
            return TakeChangerRow(title: title, text: "This take is in that voice. The take it was made from is kept.", actions: [.putBack])
        }
        let time = VoiceChanger.roughly(VoiceChanger.estimate(seconds: seconds ?? 0, takes: 1, loaded: loaded))
        if changed {
            return TakeChangerRow(title: title, text: "This take is in the voice of an earlier recording. Changing it again takes \(time).",
                                  actions: [.change, .putBack])
        }
        return TakeChangerRow(title: title, text: "Gives this take that voice, with the same words and timing, in any language. It takes \(time), and the take as it is now is kept.",
                              actions: [.change])
    }
}

public extension VoiceChangerTakes {

    /// The side panel's row for one line of the open project.
    static func row(for line: SoundDesk.Line, character: Character, projectFolder: URL?, status: VoiceChangerStatus?,
                    running: Bool) -> TakeChangerRow {
        let reference = VoiceChoice.changerReference(for: character, projectFolder: projectFolder)
        let changed = projectFolder.flatMap { changedTake(of: line, projectFolder: $0) }
        let now = reference.flatMap(mark(of:))
        return TakeChangerRow.of(
            character: character.name, reference: reference == nil ? nil : VoiceChoice.referenceName(of: character),
            setUp: status?.isSetUp, hasTake: line.hasTake, changed: changed != nil,
            toThisReference: changed != nil && now != nil && changed?.reference == now,
            seconds: line.hasTake ? TakeLengths.shared.seconds(of: line.take, in: projectFolder) : nil,
            loaded: status?.loaded ?? false, running: running)
    }
}
