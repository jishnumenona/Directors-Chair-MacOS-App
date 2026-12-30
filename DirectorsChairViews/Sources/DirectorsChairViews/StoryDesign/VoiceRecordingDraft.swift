//
//  VoiceRecordingDraft.swift
//  DirectorsChairViews
//
//  DC-0191: a recording of someone speaking (an actor) on its way to
//  becoming a character's voice. It holds the part of the recording that
//  will be kept, the words typed for it, and plays it; Character › Voice
//  and Sound › Cast each draw it in their own look.
//

import AppKit
import AVFoundation
import SwiftUI
import UniformTypeIdentifiers
import DirectorsChairCore
import DirectorsChairServices

@MainActor
public final class VoiceRecordingDraft: ObservableObject {
    /// The part of the chosen recording that will be kept. nil when none is chosen.
    @Published public private(set) var recording: VoiceChoice.Recording?
    @Published public private(set) var fileName = ""
    /// The words spoken in the kept part, typed by the person.
    @Published public var words = ""
    @Published public var problem: String?
    @Published public private(set) var isPlaying = false

    private var file: URL?
    private var player: AVAudioPlayer?
    private var turn = 0

    public init() {}

    /// A recording is chosen and waits for its words.
    public var isOpen: Bool { recording != nil }

    /// The words are not needed to keep a recording (DC-0196): without
    /// them it serves the voice changer alone.
    public var canUse: Bool { isOpen }

    /// Whether the words spoken in the kept part have been typed.
    public var hasWords: Bool { !words.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }

    /// "8.5 s", or "the first 13.1 s of 20.9 s" when the recording was longer than can be copied.
    public var length: String {
        guard let recording else { return "" }
        return recording.wasCut
            ? String(format: "the first %.1f s of %.1f s", recording.seconds, recording.fileSeconds)
            : String(format: "%.1f s", recording.seconds)
    }

    /// What to type, said once where the words are asked for.
    public var guidance: String {
        guard let recording else { return "" }
        let which = recording.wasCut
            ? String(format: "Only the first %.1f seconds are used: press play to hear them, and type the words of that part only.", recording.seconds)
            : "Type the words spoken in it, as they are said."
        return "\(which) With its words, \(LocalVoiceCatalog.qwenCopy.displayName) speaks new lines in this voice. Without them, only the voice changer uses the recording, on takes already made. Use a person's voice only with their permission."
    }

    /// A caution about the words typed so far, or nil.
    public var caution: String? { VoiceChoice.wordsCaution(words) }

    /// Asks for a sound file of the actor speaking and takes it in.
    public func choose(for name: String) {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.audio]
        panel.allowsMultipleSelection = false
        panel.canChooseDirectories = false
        panel.title = "A recording of \(name)'s voice"
        panel.message = "Choose a sound file of the actor speaking: 3 to 15 seconds, one voice, no music behind it."
        panel.prompt = "Choose"
        guard panel.runModal() == .OK, let url = panel.url else { return }
        take(url)
    }

    /// Reads a sound file and keeps the part a voice can be copied from.
    public func take(_ url: URL) {
        stop()
        do {
            recording = try VoiceChoice.prepared(recording: url)
            file = url
            fileName = url.lastPathComponent
            words = ""
            problem = nil
        } catch {
            recording = nil
            file = nil
            fileName = ""
            problem = (error as? LocalizedError)?.errorDescription ?? error.localizedDescription
        }
    }

    /// Plays the kept part, or stops it.
    public func togglePlay() {
        if isPlaying { stop(); return }
        guard let recording, let sound = try? AVAudioPlayer(data: recording.wav) else {
            problem = "The recording could not be played."
            return
        }
        sound.play()
        player = sound
        isPlaying = true
        turn += 1
        let mine = turn
        let length = sound.duration
        Task { [weak self] in
            try? await Task.sleep(nanoseconds: UInt64((length + 0.1) * 1_000_000_000))
            guard let self, self.turn == mine else { return }
            self.isPlaying = false
        }
    }

    public func stop() {
        player?.stop()
        player = nil
        isPlaying = false
        turn += 1
    }

    /// Puts the recording away without using it.
    public func cancel() {
        stop()
        recording = nil
        file = nil
        fileName = ""
        words = ""
        problem = nil
    }

    /// Makes the recording the character's voice. False, with `problem`
    /// saying why, when it could not; the character is then unchanged.
    @discardableResult
    public func use(for character: inout Character, projectFolder: URL) -> Bool {
        guard let file else { return false }
        do {
            try VoiceChoice.use(recording: file, words: words, for: &character, projectFolder: projectFolder)
            cancel()
            return true
        } catch {
            problem = (error as? LocalizedError)?.errorDescription ?? error.localizedDescription
            return false
        }
    }
}

public extension VoiceChoice {
    /// One sentence for a character with lines the copied voice cannot
    /// reach, or nil when every line of theirs can be copied.
    static func scriptNote(for character: Character, in project: Project) -> String? {
        let count = VoiceChoice.lines(of: character, in: project)
        guard count.indianScript > 0 else { return nil }
        let which = count.indianScript == count.all
            ? (count.all == 1 ? "\(character.name)'s one line is" : "All \(count.all) of \(character.name)'s lines are")
            : "\(count.indianScript) of \(character.name)'s \(count.all) lines \(count.indianScript == 1 ? "is" : "are")"
        return "\(which) in an Indian script. svara-TTS speaks those, and it cannot copy a voice."
    }
}
