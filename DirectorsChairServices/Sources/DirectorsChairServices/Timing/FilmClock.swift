// DirectorsChairServices/Timing/FilmClock.swift
//
// DC-0171: the one rule for how long things last. The Timeline, Playback,
// the Sound score and the Scenes badge each had their own copy of the
// rule, and none of them knew how long a voice take really is, so a take
// was cut off or followed by silence and the same film had four lengths.
// Every surface now asks here.
//
// A line of dialogue lasts, in this order:
//   1. the length set by hand (trimming its block), if any;
//   2. the length of its voice take plus a short gap, if it has one;
//   3. an estimate from its words at the project's reading speed.
// An action lasts its hand-set length, else as long as its words take to
// read, between the shortest and the longest an action may be. Narration
// follows the dialogue estimate.

import AVFoundation
import DirectorsChairCore
import Foundation

public enum FilmClock {

    // MARK: - The numbers

    /// Where the app-wide timing settings are kept (Settings › Timeline).
    /// Tests put their own store in.
    nonisolated(unsafe) public static var settings: UserDefaults = .standard

    private static func setting(_ key: String, _ fallback: Double, _ range: ClosedRange<Double>) -> Double {
        guard let stored = settings.object(forKey: key) as? NSNumber else { return fallback }
        return min(range.upperBound, max(range.lowerBound, stored.doubleValue))
    }

    public static let minWPM = 80
    public static let maxWPM = 260

    // The numbers a new installation starts with. They were measured, not
    // chosen: on 28 Dec 2026 the 87 voiced lines of Echoes of Tomorrow were
    // set against what the old numbers (150 words a minute, 0.25 s a comma,
    // 0.5 s a sentence end, 0.6 s a dash) said they would take. The takes
    // ran 312 s; the estimate said 461 s, 48 % long, which is why a film
    // nobody had voiced yet played back slowly. With the numbers below the
    // same lines come to 340 s and the average miss falls from 1.7 s a line
    // to 0.6 s.
    public static let standardWPM = 180
    public static let standardCommaPause = 0.15
    public static let standardSentencePause = 0.20
    public static let standardEllipsisPause = 0.35
    public static let standardActionSeconds = 1.5

    /// The reading speed for a project that has none of its own: the
    /// app-wide setting, 180 words a minute unless changed.
    public static var defaultWPM: Int { Int(setting("pref.timeline.wpm", Double(standardWPM), Double(minWPM)...Double(maxWPM))) }
    /// The shortest a line of dialogue lasts (a one-word take measures 0.6 s).
    public static let minLineSeconds = 0.6
    public static var commaPause: Double { setting("pref.timeline.commaPause", standardCommaPause, 0...3) }
    public static var sentencePause: Double { setting("pref.timeline.sentencePause", standardSentencePause, 0...3) }
    public static var ellipsisPause: Double { setting("pref.timeline.ellipsisPause", standardEllipsisPause, 0...3) }
    public static let stageDirectionPause = 0.40
    /// The gap after a voice take before the next thing starts. A take is
    /// saved with its silent ends cut off, so this is nearly all of the
    /// wait between one person's last word and the next person's first:
    /// about a fifth of a second, which is what people leave each other in
    /// conversation. It was 0.3 s on top of takes that carried half a
    /// second of silence of their own, and replies sounded late.
    public static let takeTail = 0.15
    /// Screen action is read faster than dialogue is spoken: at a page a
    /// minute a page of action is about 240 words.
    public static let actionWPM = 240
    /// The shortest an action lasts when nobody has set it (the app-wide
    /// setting, 1.5 seconds unless changed), and the longest: with nothing
    /// said, a longer hold on one picture reads as the film having stopped.
    /// Somebody who wants the hold sets the action's length by hand.
    public static var minActionSeconds: Double { setting("pref.timeline.actionDuration", standardActionSeconds, 0.5...10) }
    public static let maxActionSeconds = 8.0
    /// How long a sound note lasts on the Timeline when it has no times of its own.
    public static var soundNoteSeconds: Double { setting("pref.timeline.soundNoteDuration", 3.0, 0.5...30) }
    /// A scene with nothing in it still takes a moment.
    public static let minSceneSeconds = 5.0

    /// The reading speed a project is timed at.
    public static func wpm(of project: Project?) -> Int {
        guard let stored = project?.readingSpeedWPM else { return defaultWPM }
        return min(maxWPM, max(minWPM, stored))
    }

    // MARK: - One item

    public static func seconds(of dialogue: Dialogue, wpm: Int, folder: URL?) -> Double {
        if let manual = dialogue.manualDuration, manual > 0 { return manual }
        if let take = TakeLengths.shared.seconds(of: dialogue.audioFilePath, in: folder) { return take + takeTail }
        return spokenSeconds(of: dialogue.text, wpm: wpm)
    }

    public static func seconds(of action: Action) -> Double {
        if let manual = action.manualDuration, manual > 0 { return manual }
        return actionSeconds(of: action.description)
    }

    public static func seconds(of narration: Narration, wpm: Int) -> Double {
        if let manual = narration.manualDuration, manual > 0 { return manual }
        return max(minActionSeconds, spokenSeconds(of: narration.text, wpm: wpm))
    }

    /// How a line's length was decided, for saying so on screen and to agents.
    public enum Basis: String, Sendable { case hand, take, estimate }

    public static func basis(of dialogue: Dialogue, folder: URL?) -> Basis {
        if let manual = dialogue.manualDuration, manual > 0 { return .hand }
        return TakeLengths.shared.seconds(of: dialogue.audioFilePath, in: folder) != nil ? .take : .estimate
    }

    /// A scene's length: what it holds in story order, never under the
    /// minimum. Things attached to a line (sub-bubbles) take no time.
    public static func seconds(of scene: DirectorsChairCore.Scene, wpm: Int, folder: URL?) -> Double {
        var total = 0.0
        for dialogue in scene.dialogues { total += seconds(of: dialogue, wpm: wpm, folder: folder) }
        for action in scene.actions where action.parentDialogueId == nil { total += seconds(of: action) }
        for narration in scene.narrations where narration.parentDialogueId == nil { total += seconds(of: narration, wpm: wpm) }
        return max(minSceneSeconds, total)
    }

    public static func seconds(of project: Project, folder: URL?) -> Double {
        let wpm = wpm(of: project)
        return project.sequences.reduce(0) { $0 + $1.scenes.reduce(0) { $0 + seconds(of: $1, wpm: wpm, folder: folder) } }
    }

    // MARK: - Shots

    public struct Span: Equatable, Sendable {
        public var start: Double
        public var duration: Double
        public var end: Double { start + duration }
        public init(start: Double, duration: Double) {
            self.start = start
            self.duration = duration
        }
    }

    /// When each of a scene's shots is on screen, in the scene's own shot
    /// order (DC-0171).
    ///
    /// A shot linked to lines, actions or narration is shown from the
    /// start of the first of them to the end of the last. Shots linked to
    /// nothing share the stretch between the linked shots either side of
    /// them (or the scene's edges), in order, each in proportion to its
    /// planned length. So no shot is skipped, and unlinked shots never
    /// play out of order. A shot dragged into place on the Timeline keeps
    /// that place and its own length. `items` is when each line, action and narration
    /// of the scene plays, by its id.
    public static func shotSpans(for shots: [Shot], sceneStart: Double, sceneLength: Double,
                                 items: [String: Span]) -> [Span] {
        let sceneEnd = sceneStart + max(0, sceneLength)
        var spans = [Span?](repeating: nil, count: shots.count)
        for (index, shot) in shots.enumerated() {
            let linked = (shot.linkedDialogueIds + shot.linkedActionIds + shot.linkedNarrationIds).compactMap { items[$0] }
            if let first = linked.map(\.start).min(), let last = linked.map(\.end).max() {
                // Shown for as long as what it is linked to; and where it was
                // dragged to on the Timeline, when it was (the Timeline draws it
                // there, so every other screen must agree).
                spans[index] = Span(start: shot.timelinePosition ?? first, duration: max(0, last - first))
            } else if let placed = shot.timelinePosition {
                // Dragged into place on the Timeline: it stays there, at its own length.
                spans[index] = Span(start: placed, duration: max(0, shot.duration ?? 0))
            }
        }
        var index = 0
        while index < shots.count {
            guard spans[index] == nil else { index += 1; continue }
            // A run of shots linked to nothing, and the room there is for it.
            var end = index
            while end < shots.count, spans[end] == nil { end += 1 }
            let from = index == 0 ? sceneStart : (spans[..<index].compactMap { $0?.end }.max() ?? sceneStart)
            let to = end < shots.count ? (spans[end]?.start ?? sceneEnd) : sceneEnd
            // A shot with no planned length counts as the average of those that have one,
            // so it is not squeezed out by its neighbours.
            let stated = shots[index..<end].compactMap(\.duration).filter { $0 > 0 }
            let typical = stated.isEmpty ? 0 : stated.reduce(0, +) / Double(stated.count)
            let planned = shots[index..<end].map { shot -> Double in
                if let own = shot.duration, own > 0 { return own }
                return typical
            }
            let room = to - from
            if room > 0.0001 {
                let total = planned.reduce(0, +)
                var at = from
                for offset in 0..<(end - index) {
                    let share = total > 0 ? planned[offset] / total : 1 / Double(end - index)
                    spans[index + offset] = Span(start: at, duration: room * share)
                    at += room * share
                }
            } else {
                // No room between its neighbours: each keeps its planned length from that moment on.
                var at = max(sceneStart, min(from, sceneEnd))
                for offset in 0..<(end - index) {
                    spans[index + offset] = Span(start: at, duration: planned[offset])
                    at += planned[offset]
                }
            }
            index = end
        }
        return spans.map { $0 ?? Span(start: sceneStart, duration: 0) }
    }

    // MARK: - Estimates from words

    private static let commaPattern = try! NSRegularExpression(pattern: "[,;]")
    private static let sentencePattern = try! NSRegularExpression(pattern: "[.!?]")
    private static let ellipsisPattern = try! NSRegularExpression(pattern: "\\.{3}|—|-{2,}")
    private static let stageDirectionPattern = try! NSRegularExpression(pattern: "[\\(\\[\\{].*?[\\)\\]\\}]")
    private static let tagPattern = try! NSRegularExpression(pattern: "<[^>]+>")
    private static let wordPattern = try! NSRegularExpression(pattern: "\\b[\\w']+\\b")

    /// Script text without its HTML.
    public static func plainText(_ text: String?) -> String {
        guard let text, !text.isEmpty else { return "" }
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed.hasPrefix("<"), trimmed.contains("</p>") || trimmed.contains("</div>") || trimmed.contains("</span>") else {
            return text
        }
        let range = NSRange(location: 0, length: trimmed.utf16.count)
        return tagPattern.stringByReplacingMatches(in: trimmed, range: range, withTemplate: "")
            .replacingOccurrences(of: "&nbsp;", with: " ").replacingOccurrences(of: "&amp;", with: "&")
            .replacingOccurrences(of: "&lt;", with: "<").replacingOccurrences(of: "&gt;", with: ">")
            .replacingOccurrences(of: "&quot;", with: "\"").replacingOccurrences(of: "&#39;", with: "'")
    }

    public static func words(in text: String?) -> Int {
        let plain = plainText(text)
        return wordPattern.numberOfMatches(in: plain, range: NSRange(location: 0, length: plain.utf16.count))
    }

    /// How long words take to say: the words at the reading speed, plus a
    /// pause for each comma, sentence end, ellipsis or dash, and one for
    /// any stage direction.
    public static func spokenSeconds(of text: String?, wpm: Int) -> Double {
        let plain = plainText(text)
        guard !plain.isEmpty else { return minLineSeconds }
        let range = NSRange(location: 0, length: plain.utf16.count)
        var seconds = Double(wordPattern.numberOfMatches(in: plain, range: range)) / Double(max(1, wpm)) * 60
        seconds += Double(commaPattern.numberOfMatches(in: plain, range: range)) * commaPause
        seconds += Double(sentencePattern.numberOfMatches(in: plain, range: range)) * sentencePause
        seconds += Double(ellipsisPattern.numberOfMatches(in: plain, range: range)) * ellipsisPause
        if stageDirectionPattern.numberOfMatches(in: plain, range: range) > 0 { seconds += stageDirectionPause }
        return max(minLineSeconds, seconds)
    }

    /// How long an action takes on screen when nobody has set it: as long
    /// as its description takes to read, between the two limits.
    public static func actionSeconds(of description: String?) -> Double {
        let read = Double(words(in: description)) / Double(actionWPM) * 60
        let shortest = minActionSeconds
        return min(max(maxActionSeconds, shortest), max(shortest, read))
    }
}

/// How long each voice take is, read from its sound file and remembered
/// until the file changes.
public final class TakeLengths: @unchecked Sendable {

    public static let shared = TakeLengths()

    private struct Entry {
        let modified: Date
        let size: Int
        let seconds: Double?
    }
    private let lock = NSLock()
    private var known: [String: Entry] = [:]

    public init() {}

    /// The length of a project's sound file in seconds, or nil when the
    /// line has no take, the file is missing or it cannot be read.
    public func seconds(of path: String?, in folder: URL?) -> Double? {
        guard let path, !path.isEmpty, let folder else { return nil }
        let file = path.hasPrefix("/") ? URL(fileURLWithPath: path) : folder.appendingPathComponent(path)
        guard let attributes = try? FileManager.default.attributesOfItem(atPath: file.path),
              let modified = attributes[.modificationDate] as? Date, let size = attributes[.size] as? Int else {
            return nil
        }
        lock.lock()
        if let entry = known[file.path], entry.modified == modified, entry.size == size {
            lock.unlock()
            return entry.seconds
        }
        lock.unlock()
        let seconds = Self.measure(file)
        lock.lock()
        if known.count > 5_000 { known.removeAll() }
        known[file.path] = Entry(modified: modified, size: size, seconds: seconds)
        lock.unlock()
        return seconds
    }

    /// A number that changes when any of a project's voice takes is made,
    /// removed or rewritten: what a cached layout of the film is checked
    /// against. One file-system look per voiced line.
    public func stamp(of project: Project, folder: URL?) -> Int {
        guard let folder else { return 0 }
        var hasher = Hasher()
        for sequence in project.sequences {
            for scene in sequence.scenes {
                for dialogue in scene.dialogues {
                    guard let path = dialogue.audioFilePath, !path.isEmpty else { continue }
                    hasher.combine(path)
                    let file = path.hasPrefix("/") ? path : folder.appendingPathComponent(path).path
                    if let attributes = try? FileManager.default.attributesOfItem(atPath: file) {
                        hasher.combine(attributes[.modificationDate] as? Date)
                        hasher.combine(attributes[.size] as? Int)
                    }
                }
            }
        }
        return hasher.finalize()
    }

    static func measure(_ file: URL) -> Double? {
        guard let audio = try? AVAudioFile(forReading: file) else { return nil }
        let rate = audio.fileFormat.sampleRate
        guard rate > 0, audio.length > 0 else { return nil }
        let seconds = Double(audio.length) / rate
        return seconds > 0.05 ? seconds : nil
    }
}
