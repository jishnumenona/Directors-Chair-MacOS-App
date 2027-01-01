// DirectorsChairServices/Sound/LineSound.swift
//
// DC-0199: a recording made in the app as a line's take, and a sound
// (effects) on the take a line plays.
//
// Nothing is ever changed in place. A recording is kept among the line's
// takes exactly as it was recorded; a sound is put on a copy, which is kept
// as another take ("shaped") that remembers which take it was made from and
// with which settings. So the sound can be changed or taken off later, and
// the take the line had before is always there to put back.

import DirectorsChairCore
import Foundation

public enum LineSound {

    public struct Used: Equatable, Sendable {
        /// The line's sound now, project-relative.
        public var path: String
        /// The take in use now.
        public var take: SoundTake
        /// The take the sound was put on, as it was: the recording, or the
        /// take the line had. nil when the take in use is that take itself.
        public var original: SoundTake?
        /// The take the line had before, kept among its takes. nil when it had none.
        public var kept: SoundTake?
        /// The length of the take in use, with any ringing after it.
        public var seconds: Double
        /// How long the room or echo rings on after the words. 0 without either.
        public var tailSeconds: Double
        /// The loudness of the take in use, in LUFS; nil when too short to say.
        public var loudness: Double?
        /// The sound on it; nil when it is as it was recorded.
        public var sound: VoiceSound?
    }

    /// What can be shaped on a line: the take as it was before any sound
    /// was put on it, and the sound it has now.
    public struct Standing: Equatable, Sendable {
        /// The take the sound goes on, project-relative.
        public var original: String
        /// The sound it has now; nil when none.
        public var sound: VoiceSound?
        /// The id of the original among the line's takes; nil when the line's
        /// take was never kept as a take.
        public var originalID: String?
    }

    // MARK: A recording

    /// Makes a recording the take a line plays, as it was recorded or with
    /// a sound on it. The recording itself is kept among the line's takes
    /// either way; the take the line had is kept too.
    public static func use(recording file: URL, microphone: String, sound: VoiceSound, for line: SoundDesk.Line,
                           projectFolder: URL, now: Date = Date()) throws -> Used {
        guard FileManager.default.fileExists(atPath: file.path) else {
            throw SoundDesk.Problem("The recording is no longer there.")
        }
        let measured = try? SoundMeasure.measure(file: file)
        guard let measured, measured.seconds > 0.05 else {
            throw SoundDesk.Problem("The recording holds no sound.")
        }
        let kept = try keepInUse(of: line, note: "Before a take was recorded", projectFolder: projectFolder, now: now)
        let maker = TakeMakers.recorded(with: microphone, now: now)
        let plain = sound.untouched || sound == VoiceSound.asRecorded
        let recording = try SoundTakes.keep(file, line: line.uuid, kind: "recorded", direction: line.delivery,
                                            note: microphone.isEmpty ? "Recorded in the app" : "Recorded with \(microphone)",
                                            inUse: plain, projectFolder: projectFolder, maker: maker, now: now)
        if plain {
            let path = try SoundTakes.use(recording.id, line: line.uuid, projectFolder: projectFolder)
            return Used(path: path, take: recording, original: nil, kept: kept, seconds: measured.seconds,
                        tailSeconds: 0, loudness: measured.loudness, sound: nil)
        }
        return try put(sound, on: recording, line: line, kept: kept, projectFolder: projectFolder, now: now)
    }

    // MARK: Recordings kept without being used (DC-0202)

    /// Keeps recordings with a line without putting any of them in the
    /// film: they are there, as takes, the next time the line is recorded.
    /// The take the line plays is kept first when it never was, so the
    /// line's takes always hold it. A recording whose file is gone is
    /// passed over.
    @discardableResult
    public static func keepSpares(_ recordings: [RecordTakeLeftovers.Recording], for line: SoundDesk.Line,
                                  projectFolder: URL, now: Date = Date()) throws -> [SoundTake] {
        let there = recordings.filter { FileManager.default.fileExists(atPath: $0.file.path) }
        guard !there.isEmpty else { return [] }
        _ = try keepInUse(of: line, note: "Before spare takes were kept", projectFolder: projectFolder, now: now)
        return try there.map { recording in
            try SoundTakes.keep(recording.file, line: line.uuid, kind: "recorded", direction: line.delivery,
                                note: recording.microphone.isEmpty ? "Recorded in the app" : "Recorded with \(recording.microphone)",
                                inUse: false, projectFolder: projectFolder,
                                maker: TakeMakers.recorded(with: recording.microphone, now: now), spare: true, now: now)
        }
    }

    /// Makes a recording kept with the line the take it plays, as it was
    /// recorded or with a sound on it. The take the line had is kept.
    public static func use(kept id: String, sound: VoiceSound, for line: SoundDesk.Line, projectFolder: URL,
                           now: Date = Date()) throws -> Used {
        guard var take = SoundTakes.book(line: line.uuid, projectFolder: projectFolder).takes.first(where: { $0.id == id }),
              FileManager.default.fileExists(atPath: projectFolder.appendingPathComponent(take.file).path) else {
            throw SoundDesk.Problem("That take is no longer among this line's takes.")
        }
        let kept = try keepInUse(of: line, note: "Before a kept take was used", projectFolder: projectFolder, now: now)
        // From now on it has been in the film: it is no spare any more,
        // whether it is used as it was recorded or with a sound on a copy.
        var book = SoundTakes.book(line: line.uuid, projectFolder: projectFolder)
        if let index = book.takes.firstIndex(where: { $0.id == id }), book.takes[index].spare != nil {
            book.takes[index].spare = nil
            try SoundTakes.save(book, line: line.uuid, projectFolder: projectFolder)
        }
        take.spare = nil
        if sound.untouched || sound == VoiceSound.asRecorded {
            let path = try SoundTakes.use(id, line: line.uuid, projectFolder: projectFolder)
            let measured = try? SoundMeasure.measure(file: projectFolder.appendingPathComponent(path))
            return Used(path: path, take: take, original: nil, kept: kept?.id == id ? nil : kept, seconds: measured?.seconds ?? 0,
                        tailSeconds: 0, loudness: measured?.loudness ?? nil, sound: nil)
        }
        return try put(sound, on: take, line: line, kept: kept?.id == id ? nil : kept, projectFolder: projectFolder, now: now)
    }

    /// What is said once a sitting's other takes were dealt with: how many
    /// stay with the line, and how many kept ones were let go. nil when
    /// there is nothing to say.
    public static func said(kept: Int, removed: Int) -> String? {
        var parts: [String] = []
        if kept > 0 {
            parts.append(kept == 1 ? "1 take you did not use is kept with this line, for another day."
                                   : "\(kept) takes you did not use are kept with this line, for another day.")
        }
        if removed > 0 {
            parts.append(removed == 1 ? "1 kept take you rejected was let go." : "\(removed) kept takes you rejected were let go.")
        }
        return parts.isEmpty ? nil : parts.joined(separator: " ")
    }

    // MARK: A sound on the take in use

    /// What a line's take was before a sound was put on it, and the sound it has.
    public static func standing(of line: SoundDesk.Line, projectFolder: URL) -> Standing? {
        guard line.hasTake, FileManager.default.fileExists(atPath: projectFolder.appendingPathComponent(line.take).path) else { return nil }
        let book = SoundTakes.book(line: line.uuid, projectFolder: projectFolder)
        let current = projectFolder.appendingPathComponent(line.take)
        if let inUse = book.inUse, SoundTakes.sameSound(current, projectFolder.appendingPathComponent(inUse.file)) {
            if inUse.kind == "shaped", let source = inUse.source, let original = book.takes.first(where: { $0.id == source }),
               FileManager.default.fileExists(atPath: projectFolder.appendingPathComponent(original.file).path) {
                return Standing(original: original.file, sound: inUse.sound, originalID: original.id)
            }
            return Standing(original: inUse.file, sound: nil, originalID: inUse.id)
        }
        return Standing(original: line.take, sound: nil, originalID: nil)
    }

    /// Puts a sound on the take a line plays, changes the one it has, or
    /// (with "as recorded") takes it off. The sound always goes on the take
    /// as it was before any sound, never on top of an earlier one.
    public static func shape(_ line: SoundDesk.Line, sound: VoiceSound, projectFolder: URL, now: Date = Date()) throws -> Used {
        guard line.hasTake else { throw SoundDesk.Problem("This line has no take to put a sound on.") }
        guard let standing = standing(of: line, projectFolder: projectFolder) else {
            throw SoundDesk.Problem("The take's sound file is not in the project.")
        }
        let plain = sound.untouched || sound == VoiceSound.asRecorded
        // Refused before anything is kept, so a refusal leaves the line's takes as they were.
        if plain, standing.sound == nil { throw SoundDesk.Problem("This take has no sound on it to take off.") }
        // The take in use is kept first when it never was, so it has an id to go back to.
        let kept = try keepInUse(of: line, note: "Before a sound was put on it", projectFolder: projectFolder, now: now)
        let book = SoundTakes.book(line: line.uuid, projectFolder: projectFolder)
        let originalID = standing.originalID ?? kept?.id ?? book.current
        guard let original = book.takes.first(where: { $0.id == originalID }) else {
            throw SoundDesk.Problem("The take as it was before could not be found among this line's takes.")
        }
        if plain {
            let path = try SoundTakes.use(original.id, line: line.uuid, projectFolder: projectFolder)
            let measured = try? SoundMeasure.measure(file: projectFolder.appendingPathComponent(path))
            return Used(path: path, take: original, original: nil, kept: kept, seconds: measured?.seconds ?? 0,
                        tailSeconds: 0, loudness: measured?.loudness ?? nil, sound: nil)
        }
        return try put(sound, on: original, line: line, kept: kept, projectFolder: projectFolder, now: now)
    }

    // MARK: The work

    private static func put(_ sound: VoiceSound, on original: SoundTake, line: SoundDesk.Line, kept: SoundTake?,
                            projectFolder: URL, now: Date) throws -> Used {
        let scratch = FileManager.default.temporaryDirectory.appendingPathComponent("dc-shaped-\(UUID().uuidString).wav")
        defer { try? FileManager.default.removeItem(at: scratch) }
        let report: VoiceRenderReport
        do {
            report = try VoiceRenderer.render(take: projectFolder.appendingPathComponent(original.file), sound: sound, to: scratch)
        } catch {
            throw SoundDesk.Problem("The sound could not be put on the take: \(error.localizedDescription)")
        }
        var shaped = try SoundTakes.keep(scratch, line: line.uuid, kind: "shaped", direction: original.direction,
                                         note: "“\(sound.name)” on \(original.id.replacingOccurrences(of: "take-", with: "take "))",
                                         inUse: true, projectFolder: projectFolder,
                                         maker: TakeMakers.shaped(original.maker, sound: sound.name, now: now), now: now)
        var book = SoundTakes.book(line: line.uuid, projectFolder: projectFolder)
        if let index = book.takes.firstIndex(where: { $0.id == shaped.id }) {
            book.takes[index].source = original.id
            book.takes[index].sound = sound
            shaped = book.takes[index]
            try SoundTakes.save(book, line: line.uuid, projectFolder: projectFolder)
        }
        let path = try SoundTakes.use(shaped.id, line: line.uuid, projectFolder: projectFolder)
        return Used(path: path, take: shaped, original: original, kept: kept,
                    seconds: report.result.seconds, tailSeconds: report.tailSeconds,
                    loudness: report.result.loudness, sound: sound)
    }

    /// The take a line plays now, kept among its takes unless it already
    /// is one of them. Returns it; nil when the line has no take.
    static func keepInUse(of line: SoundDesk.Line, note: String, projectFolder: URL, now: Date) throws -> SoundTake? {
        let current = projectFolder.appendingPathComponent(line.take)
        guard line.hasTake, FileManager.default.fileExists(atPath: current.path) else { return nil }
        let book = SoundTakes.book(line: line.uuid, projectFolder: projectFolder)
        if let inUse = book.inUse, SoundTakes.sameSound(current, projectFolder.appendingPathComponent(inUse.file)) {
            return inUse
        }
        return try SoundTakes.keep(current, line: line.uuid, kind: "voiced", direction: line.delivery,
                                   note: book.takes.isEmpty ? "As it was" : note, inUse: true, projectFolder: projectFolder,
                                   maker: TakeMakers.maker(of: line, projectFolder: projectFolder), now: now)
    }

    // MARK: Matching the other lines

    /// How loud the film's other lines are: the middle one of up to
    /// `limit` voiced lines, the scene's own first. nil when fewer than two
    /// can be measured, which is too few to call a level.
    public static func loudnessOfOthers(than line: SoundDesk.Line, in lines: [SoundDesk.Line], projectFolder: URL,
                                        limit: Int = 12) -> Double? {
        let others = lines.filter { $0.uuid != line.uuid && $0.hasTake }
        let ordered = others.filter { $0.sceneUUID == line.sceneUUID } + others.filter { $0.sceneUUID != line.sceneUUID }
        var found: [Double] = []
        for other in ordered.prefix(limit) {
            if let measured = try? SoundMeasure.measure(file: projectFolder.appendingPathComponent(other.take)),
               let loudness = measured.loudness {
                found.append(loudness)
            }
        }
        guard found.count >= 2 else { return nil }
        let sorted = found.sorted()
        let middle = sorted.count / 2
        return sorted.count % 2 == 1 ? sorted[middle] : (sorted[middle - 1] + sorted[middle]) / 2
    }
}

/// Using a recording, or putting a sound on a take, in the open project:
/// for the app's own screen and for agents alike. The rendering is done off
/// the main thread; the project is told on it.
@MainActor
public enum LineSoundRun {

    private static func line(_ uuid: String, bridge: SoundProjectBridge) throws -> (SoundDesk.Line, URL) {
        guard let project = bridge.project, let folder = bridge.projectFolder else {
            throw SoundDesk.Problem("Save the project first, so the sound file has somewhere to go.")
        }
        guard let line = SoundDesk.lines(in: project).first(where: { $0.uuid == uuid }) else {
            throw SoundDesk.Problem("There is no line with the id “\(uuid)”.")
        }
        return (line, folder)
    }

    private static func tell(_ bridge: SoundProjectBridge, _ used: LineSound.Used, line: SoundDesk.Line) throws {
        if used.path != line.take { try bridge.edit { try SoundDesk.setTake(used.path, line: line.uuid, in: &$0) } }
        // The line's length follows its take: everything that plays or draws it reads the file again.
        bridge.soundChanged(used.path)
    }

    public static func use(recording file: URL, microphone: String, sound: VoiceSound, line uuid: String,
                           bridge: SoundProjectBridge) async throws -> LineSound.Used {
        let (line, folder) = try line(uuid, bridge: bridge)
        let used = try await Task.detached(priority: .userInitiated) {
            try LineSound.use(recording: file, microphone: microphone, sound: sound, for: line, projectFolder: folder)
        }.value
        try tell(bridge, used, line: line)
        return used
    }

    /// A recording kept with the line on another day becomes its take.
    public static func use(kept id: String, sound: VoiceSound, line uuid: String,
                           bridge: SoundProjectBridge) async throws -> LineSound.Used {
        let (line, folder) = try line(uuid, bridge: bridge)
        let used = try await Task.detached(priority: .userInitiated) {
            try LineSound.use(kept: id, sound: sound, for: line, projectFolder: folder)
        }.value
        try tell(bridge, used, line: line)
        return used
    }

    /// What a sitting leaves behind when its screen closes (DC-0202): the
    /// recordings that were neither used nor rejected are kept with the
    /// line, and the kept ones that were rejected are let go. The line's
    /// take is not changed. Done at once, on the caller's thread: the
    /// sitting's own files are removed right after, and these are a few
    /// short recordings.
    @discardableResult
    public static func settle(_ leftovers: RecordTakeLeftovers, line uuid: String,
                              bridge: SoundProjectBridge) throws -> (kept: [SoundTake], removed: [String]) {
        let (line, folder) = try line(uuid, bridge: bridge)
        let removed = try SoundTakes.discardSpares(leftovers.remove, line: uuid, projectFolder: folder)
        let kept = try LineSound.keepSpares(leftovers.keep, for: line, projectFolder: folder)
        return (kept, removed)
    }

    public static func shape(line uuid: String, sound: VoiceSound, bridge: SoundProjectBridge) async throws -> LineSound.Used {
        let (line, folder) = try line(uuid, bridge: bridge)
        let used = try await Task.detached(priority: .userInitiated) {
            try LineSound.shape(line, sound: sound, projectFolder: folder)
        }.value
        try tell(bridge, used, line: line)
        return used
    }

    /// What putting one sound on many lines came to, line by line.
    public struct Many: Equatable, Sendable {
        /// Lines that changed: the sound is on them now, or was taken off.
        public var changed: [String] = []
        /// Lines left alone because they were already so: the same sound on
        /// them, or, for As recorded, none to take off.
        public var already: [String] = []
        /// Lines that could not be done, each with why, in a plain sentence.
        public var failed: [Failure] = []
        /// Lines not reached because it was stopped.
        public var notReached = 0

        public struct Failure: Equatable, Sendable {
            public var line: String
            public var why: String
        }
        public init() {}
    }

    /// The same sound on each of these lines, one after another: what
    /// "Use for all of her lines" does. Every line keeps the take it had,
    /// exactly as `shape(line:)` keeps it. A line that cannot be done is
    /// reported and the rest go on. `progress` hears how many are dealt
    /// with, of how many; `goOn` is asked before each line.
    public static func shape(lines: [String], sound: VoiceSound, bridge: SoundProjectBridge,
                             progress: ((Int, Int) -> Void)? = nil, goOn: () -> Bool = { true }) async -> Many {
        var result = Many()
        let plain = sound.untouched || sound == VoiceSound.asRecorded
        for (index, uuid) in lines.enumerated() {
            guard goOn() else {
                result.notReached = lines.count - index
                break
            }
            do {
                let (line, folder) = try line(uuid, bridge: bridge)
                let standing = line.hasTake ? LineSound.standing(of: line, projectFolder: folder) : nil
                if let standing, plain ? standing.sound == nil : standing.sound == sound {
                    result.already.append(uuid)
                } else {
                    _ = try await shape(line: uuid, sound: sound, bridge: bridge)
                    result.changed.append(uuid)
                }
            } catch {
                result.failed.append(.init(line: uuid, why: (error as? LocalizedError)?.errorDescription ?? error.localizedDescription))
            }
            progress?(index + 1, lines.count)
        }
        return result
    }
}

// MARK: - One sound for a character's lines, in words

/// What is asked before one sound goes on a character's other lines, and
/// what is said afterwards. Words only, so they can be read in a test.
public enum SoundForLines {

    public struct Question: Equatable, Sendable {
        public var title: String
        public var message: String
        /// The button that goes ahead.
        public var go: String
    }

    private static func lines(_ count: Int) -> String { count == 1 ? "1 line" : "\(count) lines" }
    private static func takesOff(_ sound: VoiceSound) -> Bool { sound.untouched || sound == VoiceSound.asRecorded }

    /// `voiced` other lines of `character` have a take; `unvoiced` have none.
    public static func question(sound: VoiceSound, character: String, voiced: Int, unvoiced: Int) -> Question {
        let off = takesOff(sound)
        let other = voiced == 1 ? "other line" : "other \(voiced) lines"
        let title = off ? "Take the sound off \(character)’s \(other)?" : "Put “\(sound.name)” on \(character)’s \(other)?"
        var message = off
            ? "Each line goes back to the take as it was before a sound was put on it. The takes with a sound on them stay in each line's takes."
            : "Each line keeps the take it has now, so the sound can be taken off again, one line at a time or all at once."
        if unvoiced > 0 {
            message += " \(lines(unvoiced)) of \(character)’s \(unvoiced == 1 ? "has" : "have") no take yet and \(unvoiced == 1 ? "is" : "are") left alone."
        }
        message += off ? " This line is not changed: choose As Recorded and Use This Take for it."
                       : " This line gets the sound when you choose Use This Take."
        return Question(title: title, message: message, go: off ? "Take It Off" : "Put It On \(voiced == 1 ? "1 Line" : "\(voiced) Lines")")
    }

    /// While it runs.
    public static func progress(sound: VoiceSound, character: String, done: Int, all: Int) -> String {
        takesOff(sound) ? "Taking the sound off \(character)’s other lines: \(done) of \(all)…"
                        : "Putting “\(sound.name)” on \(character)’s other lines: \(done) of \(all)…"
    }

    /// When it is over.
    public static func result(_ many: LineSoundRun.Many, sound: VoiceSound, character: String) -> String {
        let off = takesOff(sound)
        var parts: [String] = []
        if !many.changed.isEmpty {
            parts.append(off ? "The sound is off \(lines(many.changed.count)) of \(character)’s."
                             : "“\(sound.name)” is on \(lines(many.changed.count)) of \(character)’s. Each kept the take it had.")
        }
        if !many.already.isEmpty {
            let count = many.already.count
            parts.append(off ? "\(count == 1 ? "1 line had" : "\(count) lines had") no sound on."
                             : "\(count == 1 ? "1 line already had" : "\(count) lines already had") this sound.")
        }
        if !many.failed.isEmpty {
            let count = many.failed.count
            parts.append("\(count == 1 ? "1 line" : "\(count) lines") could not be done: \(many.failed[0].why)")
        }
        if many.notReached > 0 { parts.append("Stopped with \(lines(many.notReached)) to go.") }
        if parts.isEmpty { parts.append("No line was changed.") }
        if !many.changed.isEmpty { parts.append("Nobody has listened to them in the film yet.") }
        return parts.joined(separator: " ")
    }
}
