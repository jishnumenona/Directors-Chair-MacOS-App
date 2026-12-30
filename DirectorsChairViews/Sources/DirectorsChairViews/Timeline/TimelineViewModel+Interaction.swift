//
// TimelineViewModel+Interaction.swift
//
// Extracted from TimelineViewModel.swift (WS9.1 god-file decomposition).
//

import Foundation
import SwiftUI
import Combine
import DirectorsChairCore
import DirectorsChairServices

extension TimelineViewModel {

    // MARK: - Public Methods

    /// Set the project reference
    public func setProject(_ project: Project) {
        self.project = project
        // The reading speed belongs to the project (DC-0171).
        let speed = FilmClock.wpm(of: project)
        if wpm != speed { wpm = speed }
    }

    /// Show a single scene on the timeline
    public func showScene(_ scene: DCScene) {
        currentSceneId = scene.id
        currentSequenceId = nil
        mode = .scene
        rebuild()
    }

    /// Show all scenes in a sequence on the timeline
    public func showSequence(_ sequence: DirectorsChairCore.Sequence) {
        currentSequenceId = sequence.id
        currentSceneId = nil
        mode = .sequence
        rebuild()
    }

    /// Show all sequences and scenes (global view)
    public func showGlobal() {
        currentSceneId = nil
        currentSequenceId = nil
        mode = .global
        rebuild()
    }

    /// Refresh the timeline (rebuild segments)
    public func refresh() {
        rebuild()
    }

    /// DC-0171: a line lasts as long as its voice take, and a take can be
    /// made again without the project changing at all (same file, new
    /// sound). Looks at the take files; when any was made, removed or
    /// rewritten since the last look, the Timeline is drawn again. Cheap:
    /// one file-system look per voiced line. Returns whether it redrew.
    @discardableResult
    public func redrawIfTakesChanged() -> Bool {
        guard let project else { return false }
        let now = TakeLengths.shared.stamp(of: project, folder: projectFolder)
        defer { takesStamp = now }
        guard let before = takesStamp, before != now else { return false }
        rebuild()
        return true
    }

    /// Move a scene boundary marker to a new time position
    public func moveSceneBoundary(name: String, newTime: CGFloat) {
        let clampedTime = max(0, newTime)
        if let index = sceneBoundaries.firstIndex(where: { $0.name == name }) {
            sceneBoundaries[index].time = clampedTime
        }
    }

    /// Move a sequence boundary marker to a new time position
    public func moveSequenceBoundary(name: String, newTime: CGFloat) {
        let clampedTime = max(0, newTime)
        if let index = sequenceBoundaries.firstIndex(where: { $0.name == name }) {
            sequenceBoundaries[index].time = clampedTime
        }
    }

    /// Move a shot label to a new time position and persist to project model
    public func moveShotLabel(shotId: Int, sceneName: String, newTime: CGFloat) {
        let clampedTime = max(0, newTime)

        // Update visual label
        if let index = shotLabels.firstIndex(where: { $0.shotId == shotId && $0.sceneName == sceneName }) {
            shotLabels[index].time = clampedTime
            shotLabels.sort {
                if $0.time != $1.time { return $0.time < $1.time }
                return $0.shotId < $1.shotId
            }
        }

        // Persist to project model
        guard let project = project else {
            computeShotSubLanes()
            computeShotDialogueConnections()
            return
        }
        for seqIdx in project.sequences.indices {
            for scnIdx in project.sequences[seqIdx].scenes.indices {
                let scene = project.sequences[seqIdx].scenes[scnIdx]
                if scene.name == sceneName,
                   let shotIdx = scene.shots.firstIndex(where: { $0.shotId == shotId }) {
                    self.project!.sequences[seqIdx].scenes[scnIdx].shots[shotIdx].timelinePosition = Double(clampedTime)
                    computeShotSubLanes()
                    computeShotDialogueConnections()
                    return
                }
            }
        }
        computeShotSubLanes()
        computeShotDialogueConnections()
    }

    /// Resize a shot label to a new duration and persist to the project model
    public func resizeShotLabel(shotId: Int, sceneName: String, newDuration: CGFloat) {
        let clampedDuration = max(0.5, newDuration)

        // Update visual label
        if let index = shotLabels.firstIndex(where: { $0.shotId == shotId && $0.sceneName == sceneName }) {
            shotLabels[index].duration = clampedDuration
            shotLabels.sort {
                if $0.time != $1.time { return $0.time < $1.time }
                return $0.shotId < $1.shotId
            }
        }

        // Persist to project model
        guard let project = project else {
            computeShotSubLanes()
            computeShotDialogueConnections()
            return
        }
        for seqIdx in project.sequences.indices {
            for scnIdx in project.sequences[seqIdx].scenes.indices {
                let scene = project.sequences[seqIdx].scenes[scnIdx]
                if scene.name == sceneName,
                   let shotIdx = scene.shots.firstIndex(where: { $0.shotId == shotId }) {
                    self.project!.sequences[seqIdx].scenes[scnIdx].shots[shotIdx].duration = Double(clampedDuration)
                    computeShotSubLanes()
                    computeShotDialogueConnections()
                    return
                }
            }
        }
        computeShotSubLanes()
        computeShotDialogueConnections()
    }

    /// DC-0190: a sound note moved on the whole film's timeline stays with
    /// the moment it was dropped on. It is held against the line, action or
    /// narration playing there (or its scene, between lines), so it moves
    /// with that when earlier lines change length, and Playback plays it
    /// there. Dropped into another scene, or when the timeline shows less
    /// than the film, it is pinned at the second instead.
    func holdSoundNote(_ sourceId: String, at second: Double, layout given: FilmSound.Layout? = nil) {
        guard project != nil else { return }
        for seqIdx in project!.sequences.indices {
            for scnIdx in project!.sequences[seqIdx].scenes.indices {
                guard let i = project!.sequences[seqIdx].scenes[scnIdx].soundNotes.firstIndex(where: { $0.uuid == sourceId }) else { continue }
                let scene = project!.sequences[seqIdx].scenes[scnIdx].uuid
                let layout = mode == .global ? (given ?? FilmSound.layout(of: project!, folder: projectFolder)) : nil
                if let layout, let anchor = FilmSound.anchor(at: second, in: layout), anchor.scene == scene {
                    project!.sequences[seqIdx].scenes[scnIdx].soundNotes[i].anchorId = anchor.id
                    project!.sequences[seqIdx].scenes[scnIdx].soundNotes[i].anchorEdge = anchor.edge
                    project!.sequences[seqIdx].scenes[scnIdx].soundNotes[i].anchorOffset = anchor.offset
                    project!.sequences[seqIdx].scenes[scnIdx].soundNotes[i].manualStartTime = nil
                } else {
                    project!.sequences[seqIdx].scenes[scnIdx].soundNotes[i].manualStartTime = second
                    project!.sequences[seqIdx].scenes[scnIdx].soundNotes[i].anchorId = nil
                    project!.sequences[seqIdx].scenes[scnIdx].soundNotes[i].anchorEdge = nil
                    project!.sequences[seqIdx].scenes[scnIdx].soundNotes[i].anchorOffset = nil
                }
                return
            }
        }
    }

    /// Move a segment to a new start time and persist to project model
    public func moveSegment(id: UUID, newStart: CGFloat, recomputeSubLanes: Bool = true, soundLayout: FilmSound.Layout? = nil) {
        let clampedStart = max(0, newStart)

        // Find the segment to get its sourceItemId and content type
        guard let index = segments.firstIndex(where: { $0.id == id }) else { return }
        segments[index].start = clampedStart

        let segment = segments[index]
        guard let sourceId = segment.sourceItemId, let project = project else {
            if recomputeSubLanes { recomputeAllSubLanes() }
            return
        }

        // Persist manualStartTime to the source model item
        for seqIdx in project.sequences.indices {
            for scnIdx in project.sequences[seqIdx].scenes.indices {
                let scene = project.sequences[seqIdx].scenes[scnIdx]
                switch segment.contentType {
                case .dialogue:
                    if let itemIdx = scene.dialogues.firstIndex(where: { $0.id == sourceId }) {
                        self.project!.sequences[seqIdx].scenes[scnIdx].dialogues[itemIdx].manualStartTime = Double(clampedStart)
                        if recomputeSubLanes { recomputeAllSubLanes() }
                        return
                    }
                case .action:
                    if let itemIdx = scene.actions.firstIndex(where: { $0.id == sourceId }) {
                        self.project!.sequences[seqIdx].scenes[scnIdx].actions[itemIdx].manualStartTime = Double(clampedStart)
                        if recomputeSubLanes { recomputeAllSubLanes() }
                        return
                    }
                case .narration:
                    if let itemIdx = scene.narrations.firstIndex(where: { $0.id == sourceId }) {
                        self.project!.sequences[seqIdx].scenes[scnIdx].narrations[itemIdx].manualStartTime = Double(clampedStart)
                        if recomputeSubLanes { recomputeAllSubLanes() }
                        return
                    }
                case .soundNote:
                    if scene.soundNotes.contains(where: { $0.uuid == sourceId }) {
                        holdSoundNote(sourceId, at: Double(clampedStart), layout: soundLayout)
                        if recomputeSubLanes { recomputeAllSubLanes() }
                        return
                    }
                case .note:
                    break
                }
            }
        }
        if recomputeSubLanes { recomputeAllSubLanes() }
    }

    /// Move multiple segments at once (for group drag)
    public func moveSegments(_ moves: [(segment: TimelineSegment, newStart: CGFloat)]) {
        // One reading of the film's clock for every sound note in the group.
        let soundLayout = mode == .global && moves.contains(where: { $0.segment.contentType == .soundNote })
            ? project.map { FilmSound.layout(of: $0, folder: projectFolder) } : nil
        for move in moves {
            moveSegment(id: move.segment.id, newStart: move.newStart, recomputeSubLanes: false, soundLayout: soundLayout)
        }
        recomputeAllSubLanes()
    }

    // MARK: - Trimming (edge drags)

    /// Trim a block by one of its edges. The segment takes the new start and
    /// duration on the canvas immediately, and the dragged size is persisted
    /// the way durations are stored today: a manual duration on the source row
    /// (`Dialogue.manualDuration`, and the additive `Action` / `Narration` /
    /// `SoundNote.manualDuration`), plus `manualStartTime` when the leading
    /// edge moved — so every rebuild keeps the block at the dragged size.
    public func trimSegment(id: UUID, newStart: CGFloat, newDuration: CGFloat) {
        guard let index = segments.firstIndex(where: { $0.id == id }) else { return }
        let clampedStart = max(0, newStart)
        // Per-type floor (owner 2026-08-29): 0.5 s for action / narration / sound
        // blocks, a dialogue's label width at the current zoom
        let minimum = TimelineTrim.minimumSeconds(for: segments[index], pxPerSec: pxPerSec, showThumbs: showThumbs)
        let clampedDuration = max(minimum, newDuration)
        let startChanged = abs(segments[index].start - clampedStart) > 0.0005
        segments[index].start = clampedStart
        segments[index].duration = clampedDuration
        let segment = segments[index]

        if let sourceId = segment.sourceItemId {
            let duration = Double(clampedDuration)
            let start: Double? = startChanged ? Double(clampedStart) : nil
            updateSourceItem(
                id: sourceId,
                contentType: segment.contentType,
                dialogue: { row in
                    row.manualDuration = duration
                    if let start { row.manualStartTime = start }
                },
                action: { row in
                    row.manualDuration = duration
                    if let start { row.manualStartTime = start }
                },
                narration: { row in
                    row.manualDuration = duration
                    if let start { row.manualStartTime = start }
                },
                soundNote: { row in
                    row.manualDuration = duration
                }
            )
            if segment.contentType == .soundNote, let start { holdSoundNote(sourceId, at: start) }
        }

        // A block trimmed past the end of the scope extends the timeline
        let maxEnd = segments.map(\.end).max() ?? 0
        if maxEnd > totalDuration {
            totalDuration = maxEnd
            currentSceneDuration = maxEnd
        }
        recomputeAllSubLanes()
    }

    /// Trim a shot card by either edge: new start and duration in one edit,
    /// persisted as `Shot.timelinePosition` + `Shot.duration` (the same fields
    /// a move / right-edge resize write).
    public func trimShotLabel(shotId: Int, sceneName: String, newTime: CGFloat, newDuration: CGFloat) {
        let clampedTime = max(0, newTime)
        let clampedDuration = max(TimelineTrim.minimumDuration, newDuration)

        if let index = shotLabels.firstIndex(where: { $0.shotId == shotId && $0.sceneName == sceneName }) {
            shotLabels[index].time = clampedTime
            shotLabels[index].duration = clampedDuration
            shotLabels.sort {
                if $0.time != $1.time { return $0.time < $1.time }
                return $0.shotId < $1.shotId
            }
        }

        if project != nil {
            search: for seqIdx in project!.sequences.indices {
                for scnIdx in project!.sequences[seqIdx].scenes.indices {
                    let scene = project!.sequences[seqIdx].scenes[scnIdx]
                    if scene.name == sceneName,
                       let shotIdx = scene.shots.firstIndex(where: { $0.shotId == shotId }) {
                        project!.sequences[seqIdx].scenes[scnIdx].shots[shotIdx].timelinePosition = Double(clampedTime)
                        project!.sequences[seqIdx].scenes[scnIdx].shots[shotIdx].duration = Double(clampedDuration)
                        break search
                    }
                }
            }
        }

        computeShotSubLanes()
        computeShotDialogueConnections()
    }

    // MARK: - Spoken length (dialogue)

    /// Words per minute for a segment's speaker: the character's voice pace
    /// (Voice tab) scaled onto the timeline WPM; the timeline WPM itself when
    /// the character carries no pace. See `SpokenLength.wordsPerMinute`.
    public func spokenWordsPerMinute(for segment: TimelineSegment) -> Int {
        let character = characterByName[segment.character] ?? findCharacter(name: segment.character)
        return SpokenLength.wordsPerMinute(voicePace: character?.voicePace, timelineWPM: wpm)
    }

    /// How long a dialogue block's line takes to say, on the 0.1 s trim grid
    /// (the figure shown in "Reset to spoken length (N.N s)").
    public func spokenLength(for segment: TimelineSegment) -> CGFloat {
        let seconds = SpokenLength.seconds(forText: segment.text, wordsPerMinute: spokenWordsPerMinute(for: segment))
        return max(TimelineTrim.minimumDuration, TimelineTrim.snap(seconds))
    }

    /// Reset a dialogue block to its spoken length. The estimate is stored as
    /// the row's `manualDuration` — the same field a trim writes — and any
    /// manual start offset is cleared, then the timeline is rebuilt so the
    /// block, and everything after it, flow back into chronology order.
    /// Returns the block's new placement; nil when the segment is not a
    /// dialogue with a source row.
    @discardableResult
    public func resetToSpokenLength(id: UUID) -> TimelineTrim.Result? {
        guard let segment = segments.first(where: { $0.id == id }),
              segment.contentType == .dialogue,
              let sourceId = segment.sourceItemId else { return nil }
        let estimate = Double(spokenLength(for: segment))
        let found = updateSourceItem(
            id: sourceId,
            contentType: .dialogue,
            dialogue: { row in
                row.manualDuration = estimate
                row.manualStartTime = nil
            },
            action: { _ in },
            narration: { _ in },
            soundNote: { _ in }
        )
        guard found else { return nil }
        rebuild()
        guard let placed = segments.first(where: { $0.sourceItemId == sourceId }) else { return nil }
        return TimelineTrim.Result(start: placed.start, duration: placed.duration)
    }

    /// DC-0171: the length of a dialogue block's voice take with its breath,
    /// when the line has a take and its length was set by hand: what
    /// "Follow the voice take" would make it. nil otherwise.
    public func takeLength(for segment: TimelineSegment) -> CGFloat? {
        guard segment.contentType == .dialogue, let sourceId = segment.sourceItemId,
              let dialogue = findDialogue(sourceItemId: sourceId), let manual = dialogue.manualDuration, manual > 0,
              let take = TakeLengths.shared.seconds(of: dialogue.audioFilePath, in: projectFolder) else { return nil }
        return CGFloat(take + FilmClock.takeTail)
    }

    /// Clears a dialogue block's hand-set length and position, so the line
    /// lasts as long as its voice take again and flows back into place.
    @discardableResult
    public func followTake(id: UUID) -> TimelineTrim.Result? {
        guard let segment = segments.first(where: { $0.id == id }), segment.contentType == .dialogue,
              let sourceId = segment.sourceItemId else { return nil }
        let found = updateSourceItem(
            id: sourceId, contentType: .dialogue,
            dialogue: { row in
                row.manualDuration = nil
                row.manualStartTime = nil
            },
            action: { _ in }, narration: { _ in }, soundNote: { _ in })
        guard found else { return nil }
        rebuild()
        guard let placed = segments.first(where: { $0.sourceItemId == sourceId }) else { return nil }
        return TimelineTrim.Result(start: placed.start, duration: placed.duration)
    }

    /// Apply an edit to the model row behind a segment, matched by its source
    /// id and content type. Returns true when a row was found.
    @discardableResult
    func updateSourceItem(id sourceId: String,
                          contentType: TimelineSegment.ContentType,
                          dialogue: (inout Dialogue) -> Void,
                          action: (inout Action) -> Void,
                          narration: (inout Narration) -> Void,
                          soundNote: (inout SoundNote) -> Void) -> Bool {
        guard project != nil else { return false }
        for seqIdx in project!.sequences.indices {
            for scnIdx in project!.sequences[seqIdx].scenes.indices {
                switch contentType {
                case .dialogue:
                    if let i = project!.sequences[seqIdx].scenes[scnIdx].dialogues.firstIndex(where: { $0.id == sourceId }) {
                        dialogue(&project!.sequences[seqIdx].scenes[scnIdx].dialogues[i])
                        return true
                    }
                case .action:
                    if let i = project!.sequences[seqIdx].scenes[scnIdx].actions.firstIndex(where: { $0.id == sourceId }) {
                        action(&project!.sequences[seqIdx].scenes[scnIdx].actions[i])
                        return true
                    }
                case .narration:
                    if let i = project!.sequences[seqIdx].scenes[scnIdx].narrations.firstIndex(where: { $0.id == sourceId }) {
                        narration(&project!.sequences[seqIdx].scenes[scnIdx].narrations[i])
                        return true
                    }
                case .soundNote:
                    if let i = project!.sequences[seqIdx].scenes[scnIdx].soundNotes.firstIndex(where: { $0.uuid == sourceId }) {
                        soundNote(&project!.sequences[seqIdx].scenes[scnIdx].soundNotes[i])
                        return true
                    }
                case .note:
                    return false
                }
            }
        }
        return false
    }

    /// Get the current project (for persistence by parent)
    public func getProject() -> Project? {
        return project
    }

    // MARK: - Soundtrack CRUD

    /// Add a new soundtrack track
    public func addSoundtrack(_ track: SoundtrackTrack) {
        var t = track
        t.sortOrder = soundtrackTracks.count
        soundtrackTracks.append(t)
        onSoundtracksChanged?(soundtrackTracks)
    }

    /// Remove a soundtrack track by ID
    public func removeSoundtrack(id: String) {
        soundtrackTracks.removeAll { $0.id == id }
        for i in soundtrackTracks.indices {
            soundtrackTracks[i].sortOrder = i
        }
        onSoundtracksChanged?(soundtrackTracks)
    }

    /// Move a soundtrack track to a new timeline offset
    public func moveSoundtrack(id: String, newOffset: Double) {
        if let idx = soundtrackTracks.firstIndex(where: { $0.id == id }) {
            soundtrackTracks[idx].startTimeOffset = max(0, newOffset)
            onSoundtracksChanged?(soundtrackTracks)
        }
    }

    /// Toggle mute on a soundtrack track
    public func toggleSoundtrackMute(id: String) {
        if let idx = soundtrackTracks.firstIndex(where: { $0.id == id }) {
            soundtrackTracks[idx].isMuted.toggle()
            onSoundtracksChanged?(soundtrackTracks)
        }
    }

    /// Set volume on a soundtrack track
    public func setSoundtrackVolume(id: String, volume: Double) {
        if let idx = soundtrackTracks.firstIndex(where: { $0.id == id }) {
            soundtrackTracks[idx].volume = max(0, min(1, volume))
            onSoundtracksChanged?(soundtrackTracks)
        }
    }

    /// Select a segment by ID (replaces current selection)
    public func selectSegment(_ id: UUID?) {
        if let id = id {
            selectedSegmentIds = [id]
        } else {
            selectedSegmentIds = []
        }
    }

    /// Toggle a segment in the selection (for Command+click multi-select)
    public func toggleSegmentSelection(_ id: UUID) {
        if selectedSegmentIds.contains(id) {
            selectedSegmentIds.remove(id)
        } else {
            selectedSegmentIds.insert(id)
        }
    }

    /// Set zoom level
    public func setZoom(_ pxPerSec: CGFloat) {
        self.pxPerSec = max(
            TimelineLayoutConstants.minPxPerSec,
            min(TimelineLayoutConstants.maxPxPerSec, pxPerSec)
        )
    }

    /// Zoom by factor (for pinch gesture)
    public func zoomByFactor(_ factor: CGFloat) {
        let newZoom = pxPerSec * factor
        setZoom(newZoom)
    }

    /// Scroll to a specific time
    public func scrollToTime(_ time: CGFloat) {
        let originX = TimelineLayoutConstants.leftMargin + TimelineLayoutConstants.rowLabelWidth
        let x = originX + time * pxPerSec
        viewportOffset = CGPoint(x: max(0, x - 100), y: viewportOffset.y)
        scrollRequestId = UUID()
    }

    /// Follow the playhead during playback — scrolls only when the playhead
    /// moves past the right edge of the visible area (FCP page-scroll style).
    public func followPlayheadIfNeeded() {
        guard let time = playheadTime, playheadActive else { return }
        let originX = TimelineLayoutConstants.leftMargin + TimelineLayoutConstants.rowLabelWidth
        let playheadX = originX + time * pxPerSec
        let visibleRight = viewportOffset.x + viewportWidth

        // If playhead is past the right edge, page forward so playhead is near the left
        if playheadX > visibleRight - 20 {
            let newOffset = playheadX - 80  // place playhead 80px from left edge
            viewportOffset = CGPoint(x: max(0, newOffset), y: viewportOffset.y)
            scrollRequestId = UUID()
        }
        // If playhead scrolled back (e.g. skip to previous), bring it into view
        else if playheadX < viewportOffset.x + originX {
            let newOffset = playheadX - 80
            viewportOffset = CGPoint(x: max(0, newOffset), y: viewportOffset.y)
            scrollRequestId = UUID()
        }
    }

    /// Navigate to next marker
    public func navigateToNextMarker() {
        let allTimes = getAllMarkerTimes()
        let currentTime = getCurrentTimeFromViewport()

        if let nextTime = allTimes.first(where: { $0 > currentTime }) {
            scrollToTime(nextTime)
        }
    }

    /// Navigate to previous marker
    public func navigateToPreviousMarker() {
        let allTimes = getAllMarkerTimes()
        let currentTime = getCurrentTimeFromViewport()

        if let prevTime = allTimes.last(where: { $0 < currentTime }) {
            scrollToTime(prevTime)
        }
    }

    // MARK: - Scene Navigation

    /// Navigate to the previous scene in scope
    public func navigateToPreviousScene() {
        guard currentSceneIndex > 0 else { return }
        navigateToScene(at: currentSceneIndex - 1)
    }

    /// Navigate to the next scene in scope
    public func navigateToNextScene() {
        guard currentSceneIndex < allScenesInScope.count - 1 else { return }
        navigateToScene(at: currentSceneIndex + 1)
    }

    /// Navigate to a specific scene by index
    public func navigateToScene(at index: Int) {
        guard index >= 0, index < allScenesInScope.count else { return }
        currentSceneIndex = index

        // Find the scene boundary time for this scene
        if index < sceneBoundaries.count {
            scrollToTime(sceneBoundaries[index].time)
        } else if mode == .scene {
            // For single scene mode, just scroll to start
            scrollToTime(0)
        }
    }

    /// Zoom to fit the current scene/content in the viewport
    public func zoomToFit(viewportWidth: CGFloat) {
        // Calculate content duration
        let contentDuration: CGFloat
        if mode == .scene {
            contentDuration = currentSceneDuration
        } else {
            contentDuration = totalDuration
        }

        guard contentDuration > 0 else { return }

        // Calculate pxPerSec to fit content in viewport
        // Leave some padding (20% of viewport width)
        let availableWidth = viewportWidth * 0.8 - TimelineLayoutConstants.leftMargin - TimelineLayoutConstants.rowLabelWidth
        guard availableWidth > 100 else { return }

        let newPxPerSec = availableWidth / contentDuration

        // Clamp to valid range
        setZoom(newPxPerSec)

        // Scroll to start
        scrollToTime(0)
    }

    /// Toggle visibility for a track type
    public func toggleTrack(_ type: TimelineSegment.ContentType) {
        switch type {
        case .dialogue: showDialogue.toggle()
        case .action: showAction.toggle()
        case .narration: showNarration.toggle()
        case .soundNote: showSoundNote.toggle()
        case .note: break  // Notes always visible
        }
    }

    /// Toggle per-track visibility by track name
    public func toggleTrackVisibility(_ trackName: String) {
        if hiddenTracks.contains(trackName) {
            hiddenTracks.remove(trackName)
        } else {
            hiddenTracks.insert(trackName)
        }
    }

    /// Check if a track is hidden
    public func isTrackHidden(_ trackName: String) -> Bool {
        hiddenTracks.contains(trackName)
    }

    /// Show all tracks (clear hidden set)
    public func showAllTracks() {
        hiddenTracks.removeAll()
    }

    // MARK: - Playhead Methods

    /// Toggle playhead on/off via double-click on ruler
    public func togglePlayhead(at x: CGFloat) {
        if playheadActive {
            // Deactivate
            playheadActive = false
            playheadTime = nil
        } else {
            // Activate at this position
            playheadActive = true
            setPlayheadFromX(x)
        }
    }

    /// Position the playhead from a click/drag on the ruler (FCP-style).
    /// Activates the playhead if not already active, and notifies external
    /// consumers (e.g. PlaybackView) via onPlayheadSeeked.
    public func seekPlayheadFromX(_ x: CGFloat) {
        let originX = TimelineLayoutConstants.leftMargin + TimelineLayoutConstants.rowLabelWidth
        let time = max(0, (x - originX) / pxPerSec)
        playheadActive = true
        playheadTime = time
        onPlayheadSeeked?(time)
        playheadSeeks.send(time)
    }

    /// Set the playhead from a pixel X coordinate (programmatic, no seek callback)
    public func setPlayheadFromX(_ x: CGFloat) {
        let originX = TimelineLayoutConstants.leftMargin + TimelineLayoutConstants.rowLabelWidth
        let time = max(0, (x - originX) / pxPerSec)
        playheadTime = time
    }

    /// Formatted playhead time string (e.g. "00:05.2")
    public var playheadTimeFormatted: String {
        guard let t = playheadTime else { return "--:--.-" }
        let totalSec = Int(t)
        let minutes = totalSec / 60
        let secs = totalSec % 60
        let frac = Int((t - CGFloat(totalSec)) * 10)
        return String(format: "%02d:%02d.%d", minutes, secs, frac)
    }
}
