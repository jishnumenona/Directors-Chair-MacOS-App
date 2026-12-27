//
//  SoundEditorModel.swift
//  DirectorsChair-Desktop
//
//  DC-0154: one sound open in the waveform editor — what is on screen,
//  what the pointer does, what is playing — over the tested edits in
//  Services (SoundEditing). Nothing touches the file until it is saved.
//

import AppKit
import AVFoundation
import SwiftUI
import DirectorsChairCore
import DirectorsChairServices

/// A sound opened for editing, and what it is in the project.
struct SoundEditTarget: Equatable, Identifiable {
    enum Kind: Equatable { case line(String), track(String), note(String) }
    var kind: Kind
    /// Project-relative path.
    var path: String
    var title: String
    var subtitle: String
    /// Hex colour the waveform is drawn in.
    var tint: String
    var id: String { path }
}

enum SoundEditorTool: String, CaseIterable, Identifiable {
    case select, move, zoom
    var id: String { rawValue }

    var title: String {
        switch self {
        case .select: return "Select (S): drag to select, click to place the playhead"
        case .move: return "Move the view (H): drag the sound left and right"
        case .zoom: return "Zoom (Z): click to zoom in, Option-click to zoom out"
        }
    }

    var symbol: String {
        switch self {
        case .select: return "character.cursor.ibeam"
        case .move: return "hand.draw"
        case .zoom: return "magnifyingglass"
        }
    }

    var key: KeyEquivalent {
        switch self {
        case .select: return "s"
        case .move: return "h"
        case .zoom: return "z"
        }
    }
}

@MainActor
final class SoundEditorModel: ObservableObject {
    let target: SoundEditTarget
    let folder: URL

    @Published private(set) var editing: SoundEditing
    /// The part of the sound on screen, in frames.
    @Published var view: Range<Int>
    @Published var tool: SoundEditorTool = .select
    @Published var playhead = 0
    @Published private(set) var isPlaying = false
    @Published var loops = false
    /// 0…1, the level at the playhead while playing.
    @Published private(set) var meter: Float = 0
    @Published var problem: String?
    @Published private(set) var isWorking = false
    private(set) var clipboard: SoundBuffer?

    private let engine = AVAudioEngine()
    private let node = AVAudioPlayerNode()
    private var timer: Timer?
    private var playedFrom = 0
    private var playedCount = 0
    private var playToken = 0

    init(target: SoundEditTarget, folder: URL) throws {
        self.target = target
        self.folder = folder
        let sound = try SoundBuffer(contentsOf: folder.appendingPathComponent(target.path))
        editing = SoundEditing(sound)
        view = 0..<max(1, sound.frames)
        engine.attach(node)
    }

    var sound: SoundBuffer { editing.sound }
    var selection: Range<Int>? {
        get { editing.selection }
        set { editing.selection = newValue.flatMap { sound.clamped($0).isEmpty ? nil : sound.clamped($0) } }
    }

    // MARK: - Editing

    /// Applies an edit; a long one (speed, pitch) shows as working.
    func apply(_ edit: SoundEdit) {
        stop()
        isWorking = true
        defer { isWorking = false }
        do {
            try editing.apply(edit)
            problem = nil
            keepInView()
        } catch {
            problem = error.localizedDescription
        }
    }

    func undo() { stop(); editing.undo(); keepInView() }
    func redo() { stop(); editing.redo(); keepInView() }

    func copy() {
        guard let selection else { return }
        clipboard = sound.slice(selection)
    }

    func cut() {
        guard let selection else { return }
        copy()
        apply(.delete(selection))
        // What was selected is gone: nothing is selected now.
        self.selection = nil
        playhead = min(sound.frames, selection.lowerBound)
    }

    func paste() {
        guard let clipboard else { return }
        let at = selection?.lowerBound ?? playhead
        apply(.paste(clipboard, at: playhead, replacing: selection))
        // What was pasted is selected, so it can be heard or moved on from at once.
        selection = at..<(at + clipboard.frames)
        playhead = at
    }

    func deleteSelection() {
        guard let selection else { return }
        apply(.delete(selection))
        self.selection = nil
        playhead = min(sound.frames, selection.lowerBound)
    }

    func selectAll() { selection = 0..<sound.frames }

    /// After the sound changed length: the view and playhead stay inside it.
    private func keepInView() {
        let frames = max(1, sound.frames)
        playhead = min(playhead, sound.frames)
        let width = min(view.count, frames)
        let start = min(max(0, view.lowerBound), frames - width)
        view = start..<(start + width)
    }

    // MARK: - Looking

    func showAll() { view = 0..<max(1, sound.frames) }

    func zoom(by factor: Double, around frame: Int? = nil) {
        let frames = max(1, sound.frames)
        let centre = frame ?? (view.lowerBound + view.count / 2)
        let width = min(frames, max(64, Int(Double(view.count) / factor)))
        let along = view.count > 0 ? Double(centre - view.lowerBound) / Double(view.count) : 0.5
        let start = min(max(0, centre - Int(Double(width) * along)), frames - width)
        view = start..<(start + width)
    }

    func fitSelection() {
        guard let selection, selection.count > 0 else { return }
        let pad = max(32, selection.count / 10)
        view = sound.clamped((selection.lowerBound - pad)..<(selection.upperBound + pad))
    }

    func scroll(by frames: Int) {
        let total = max(1, sound.frames)
        let start = min(max(0, view.lowerBound + frames), total - view.count)
        view = start..<(start + view.count)
    }

    // MARK: - Listening

    /// Plays the selection when there is one, otherwise from the playhead.
    func togglePlay() {
        if isPlaying { stop(); return }
        let range: Range<Int>
        if let selection, selection.count > 0 {
            range = selection
        } else {
            let from = playhead >= sound.frames ? 0 : playhead
            range = from..<sound.frames
        }
        play(range)
    }

    private func play(_ range: Range<Int>) {
        let part = sound.clamped(range)
        guard part.count > 0 else { return }
        do {
            let buffer = try sound.slice(part).playable()
            engine.disconnectNodeOutput(node)
            engine.connect(node, to: engine.mainMixerNode, format: buffer.format)
            if !engine.isRunning { try engine.start() }
            playToken += 1
            let token = playToken
            node.scheduleBuffer(buffer, at: nil, options: loops ? [.loops] : []) { [weak self] in
                Task { @MainActor in
                    guard let self, self.playToken == token, !self.loops else { return }
                    self.finish(at: part.upperBound)
                }
            }
            node.play()
            playedFrom = part.lowerBound
            playedCount = part.count
            isPlaying = true
            timer = Timer.scheduledTimer(withTimeInterval: 1.0 / 30, repeats: true) { [weak self] _ in
                Task { @MainActor in self?.tick() }
            }
        } catch {
            problem = "The sound could not be played: \(error.localizedDescription)"
        }
    }

    private func tick() {
        guard isPlaying, let time = node.lastRenderTime, let played = node.playerTime(forNodeTime: time) else { return }
        let ratio = sound.sampleRate / max(1, played.sampleRate)
        let along = Int(Double(max(0, played.sampleTime)) * ratio)
        playhead = playedFrom + (loops ? along % max(1, playedCount) : min(along, playedCount))
        let window = Int(sound.sampleRate * 0.05)
        meter = sound.level(in: playhead..<(playhead + window))
        // Keep the playhead on screen.
        if playhead >= view.upperBound || playhead < view.lowerBound {
            let start = min(max(0, playhead - view.count / 10), max(0, sound.frames - view.count))
            view = start..<(start + view.count)
        }
    }

    private func finish(at frame: Int) {
        stop()
        playhead = min(sound.frames, frame)
    }

    func stop() {
        playToken += 1
        timer?.invalidate()
        timer = nil
        if isPlaying { node.stop() }
        isPlaying = false
        meter = 0
    }

    /// Moves the playhead; a sound that is playing carries on from there.
    func seek(to frame: Int) {
        let wasPlaying = isPlaying
        stop()
        playhead = min(sound.frames, max(0, frame))
        if wasPlaying, playhead < sound.frames { play(playhead..<sound.frames) }
    }

    /// Steps the playhead by a time. Extending grows or shrinks the
    /// selection from its far edge, as Shift-arrow does in a text.
    func nudge(_ seconds: Double, extending: Bool) {
        let from = playhead
        let to = min(sound.frames, max(0, from + Int(seconds * sound.sampleRate)))
        if extending {
            let anchor = selection.map { from == $0.lowerBound ? $0.upperBound : $0.lowerBound } ?? from
            stop()
            playhead = to
            selection = min(anchor, to)..<max(anchor, to)
        } else {
            selection = nil
            seek(to: to)
        }
        if !view.contains(playhead) { scroll(by: playhead - view.lowerBound - view.count / 2) }
    }

    func selectToStart() { stop(); selection = 0..<max(1, playhead); playhead = 0 }
    func selectToEnd() { stop(); selection = playhead..<sound.frames }

    func goToStart() { stop(); playhead = 0; scroll(by: -sound.frames) }
    func goToEnd() { stop(); playhead = sound.frames; scroll(by: sound.frames) }

    // MARK: - Saving

    /// Writes the edit and returns the project-relative path it is now at.
    func save() throws -> String {
        stop()
        let path = try SoundDesk.saveEdited(sound, over: target.path, projectFolder: folder)
        editing.markSaved()
        return path
    }

    /// Asks where to put a separate copy and writes it there.
    func export() {
        let panel = NSSavePanel()
        panel.nameFieldStringValue = ((target.path as NSString).lastPathComponent as NSString).deletingPathExtension + " edit.wav"
        panel.allowedContentTypes = [.wav]
        guard panel.runModal() == .OK, let url = panel.url else { return }
        do {
            try sound.write(to: url)
        } catch {
            problem = "The copy could not be written: \(error.localizedDescription)"
        }
    }

    // MARK: - Reading times

    /// "0:02.810".
    static func clock(_ seconds: Double) -> String {
        let whole = max(0, seconds)
        return String(format: "%d:%06.3f", Int(whole) / 60, whole.truncatingRemainder(dividingBy: 60))
    }

    /// "1:02.5", "62.5" → seconds.
    static func seconds(_ text: String) -> Double? { SoundScore.seconds(text) }
}
