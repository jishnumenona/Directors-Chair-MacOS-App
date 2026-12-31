// DirectorsChairServices/Sound/LineFile.swift
//
// DC-0198: a sound file of the owner's own in place of a line's take.
//
// The file is read with the system's decoders and written into the project
// as a take of the line, in the format every take uses (a 16-bit WAV at the
// file's own rate and channels). The take the line had is kept among its
// takes, as the voice changer keeps the take it changes, so it can be put
// back. The file given is only read: it is never moved or changed.

import DirectorsChairCore
import Foundation

public enum LineFile {

    /// The longest file taken as one line's take. A line is seconds long
    /// and a narration a few minutes; a file longer than this is a whole
    /// recording session, not one line.
    public static let longestSeconds: Double = 600

    /// The kinds of file the open panel offers.
    public static let kinds = ["wav", "aif", "aiff", "caf", "mp3", "m4a"]
    public static let kindsInWords = "WAV, AIFF, CAF, MP3 or M4A"

    /// A sound quieter than this throughout is silence (about −50 dB).
    static let quietest: Float = 0.003

    public struct Used: Equatable, Sendable {
        /// The line's sound now, project-relative.
        public var path: String
        /// The new take, the one in use.
        public var take: SoundTake
        /// The take the line had, kept among its takes. nil when the line had none.
        public var kept: SoundTake?
        public var seconds: Double
        public var sampleRate: Double
        public var channels: Int
        public var maker: TakeMaker
    }

    /// Reads a file as a line's take, or says plainly why it cannot be one.
    public static func read(_ file: URL) throws -> SoundBuffer {
        let name = file.lastPathComponent
        guard FileManager.default.fileExists(atPath: file.path) else {
            throw SoundDesk.Problem("There is no file at \(file.path).")
        }
        let sound: SoundBuffer
        do { sound = try SoundBuffer(contentsOf: file) } catch {
            throw SoundDesk.Problem("“\(name)” cannot be read as sound. Use a \(kindsInWords) file.")
        }
        guard sound.sampleRate > 0, sound.seconds > 0.05 else {
            throw SoundDesk.Problem("“\(name)” holds no sound.")
        }
        guard sound.seconds <= longestSeconds else {
            throw SoundDesk.Problem("“\(name)” is \(length(sound.seconds)) long. A line's take can be at most \(length(longestSeconds)).")
        }
        guard sound.peak() > quietest else {
            throw SoundDesk.Problem("“\(name)” is silent.")
        }
        return sound
    }

    /// "12 minutes", "1 minute 30 seconds", "8 seconds".
    static func length(_ seconds: Double) -> String {
        let whole = Int(seconds.rounded())
        let minutes = whole / 60, rest = whole % 60
        let m = "\(minutes) minute\(minutes == 1 ? "" : "s")", s = "\(rest) second\(rest == 1 ? "" : "s")"
        if minutes == 0 { return s }
        return rest == 0 ? m : "\(m) \(s)"
    }

    /// Makes a file the take a line plays. The take it had is kept among
    /// the line's takes; the new one is a take of kind "recorded" whose
    /// maker is the file. Returns what was done. The project is told
    /// where the line's sound is by the caller (`SoundDesk.setTake`).
    public static func use(_ file: URL, for line: SoundDesk.Line, projectFolder: URL, now: Date = Date()) throws -> Used {
        let name = file.lastPathComponent
        let current = projectFolder.appendingPathComponent(line.take)
        guard !line.hasTake || file.standardizedFileURL.path != current.standardizedFileURL.path else {
            throw SoundDesk.Problem("“\(name)” is already the take this line plays.")
        }
        let sound = try read(file)

        // The take the line plays now is kept first, unless it is one of its kept takes already.
        var kept: SoundTake?
        if line.hasTake, FileManager.default.fileExists(atPath: current.path) {
            let book = SoundTakes.book(line: line.uuid, projectFolder: projectFolder)
            if let inUse = book.inUse, SoundTakes.sameSound(current, projectFolder.appendingPathComponent(inUse.file)) {
                kept = inUse
            } else {
                kept = try SoundTakes.keep(current, line: line.uuid, kind: "voiced", direction: line.delivery,
                                           note: book.takes.isEmpty ? "As it was" : "Before “\(name)” was used",
                                           inUse: true, projectFolder: projectFolder,
                                           maker: TakeMakers.maker(of: line, projectFolder: projectFolder), now: now)
            }
        }

        let scratch = FileManager.default.temporaryDirectory.appendingPathComponent("dc-file-\(UUID().uuidString).wav")
        try sound.write(to: scratch)
        defer { try? FileManager.default.removeItem(at: scratch) }
        let maker = TakeMakers.broughtIn(name, now: now)
        let take = try SoundTakes.keep(scratch, line: line.uuid, kind: "recorded", direction: line.delivery,
                                       note: "Your file “\(name)”", inUse: true, projectFolder: projectFolder,
                                       maker: maker, now: now)
        let path = try SoundTakes.use(take.id, line: line.uuid, projectFolder: projectFolder)
        return Used(path: path, take: take, kept: kept, seconds: sound.seconds, sampleRate: sound.sampleRate,
                    channels: max(1, sound.channels.count), maker: take.maker ?? maker)
    }
}

/// Using a file as a line's take in the open project, for the app's own
/// button and for agents alike.
@MainActor
public enum LineFileRun {

    public static func use(_ file: URL, line uuid: String, bridge: SoundProjectBridge) throws -> LineFile.Used {
        guard let project = bridge.project, let folder = bridge.projectFolder else {
            throw SoundDesk.Problem("Save the project first, so the sound file has somewhere to go.")
        }
        guard let line = SoundDesk.lines(in: project).first(where: { $0.uuid == uuid }) else {
            throw SoundDesk.Problem("There is no line with the id “\(uuid)”.")
        }
        let used = try LineFile.use(file, for: line, projectFolder: folder)
        if used.path != line.take { try bridge.edit { try SoundDesk.setTake(used.path, line: uuid, in: &$0) } }
        // The line's length follows its take: everything that plays or draws it reads the file again.
        bridge.soundChanged(used.path)
        return used
    }
}
