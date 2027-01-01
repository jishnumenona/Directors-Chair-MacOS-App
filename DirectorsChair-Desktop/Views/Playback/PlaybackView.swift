//
//  PlaybackView.swift
//  DirectorsChair-Desktop
//
//  Main playback container: viewfinder (left) + metadata sidebar (right).
//  The playhead moves on the existing Timeline panel (bottom of screen),
//  synced directly by the PlaybackViewModel (no SwiftUI onChange overhead).
//

import SwiftUI
import Combine
import DirectorsChairCore
import DirectorsChairViews
import DirectorsChairServices

struct PlaybackView: View {
    @EnvironmentObject var coordinator: AppCoordinator
    @EnvironmentObject var projectViewModel: ProjectViewModel
    @EnvironmentObject var timelineViewModel: TimelineViewModel
    @StateObject private var playbackVM = PlaybackViewModel()
    /// The "voice all dialogue" run (DC-0081); one per Playback view.
    @StateObject private var voicingBatch = DialogueVoicingBatch()

    @State private var sidebarWidth: CGFloat = 300
    @State private var keyMonitor: Any?
    /// N-047: the project changed while another view was on screen.
    @State private var changedWhileAway = false
    @State private var showStorytellerCostSheet = false

    private let minSidebarWidth: CGFloat = 200
    private let maxSidebarWidth: CGFloat = 500

    var body: some View {
        HStack(spacing: 0) {
            // Left: Viewfinder + Transport
            VStack(spacing: 0) {
                // Viewfinder (expands to fill)
                PlaybackViewfinder(viewModel: playbackVM,
                                   narration: playbackVM.narrationPlayer)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(Color.black)

                // Transport Bar — one transport for BOTH modes; while the
                // storyteller is active every control drives the narration.
                PlaybackTransportBar(viewModel: playbackVM,
                                     storytellerActive: playbackVM.storytellerActive,
                                     onStoryteller: { toggleStoryteller() },
                                     voiceAll: voiceAllControl)

                // Storyteller scene strip (visible while the mode is open)
                if playbackVM.storytellerActive {
                    StorytellerPanel(
                        engine: playbackVM.narrationPlayer.engine,
                        narration: playbackVM.narrationPlayer,
                        onSeekChunk: { playbackVM.seekToStorytellerChunk($0) },
                        onClearCache: { clearStorytellerCache() },
                        onClose: { playbackVM.exitStorytellerMode() })
                }
            }

            // Resizable divider
            PlaybackSidebarDivider(sidebarWidth: $sidebarWidth, minWidth: minSidebarWidth, maxWidth: maxSidebarWidth)

            // Right: Metadata Sidebar
            PlaybackMetadataSidebar(viewModel: playbackVM)
                .frame(width: sidebarWidth)
        }
        .background(Color(nsColor: .windowBackgroundColor))
        .onAppear {
            // Wire up the timeline VM for direct playhead sync
            playbackVM.timelineViewModel = timelineViewModel
            timelineViewModel.playheadActive = true
            // N-047: the playhead is every view's pointer now, so Playback
            // opens where it stands (a shot chosen in the Shot List, a line
            // chosen in Sound, a click on the ruler) and no longer sends it
            // back to the start.
            let openAt = timelineViewModel.playheadTime ?? 0
            timelineViewModel.playheadTime = openAt

            // When user clicks/drags the timeline ruler → seek playback to
            // that time (the ruler speaks EDIT-timeline/WPM time; in
            // storyteller mode it's mapped onto the story clock).
            timelineViewModel.onPlayheadSeeked = { [weak playbackVM] time in
                playbackVM?.seekFromEditTimeline(time)
            }

            // When user toggles mute from timeline context menu → sync to playback
            timelineViewModel.onTrackMuteToggled = { [weak playbackVM] character in
                playbackVM?.toggleTrackMute(character)
            }

            // A performance run plays the film to measure it, not to be heard.
            if PerfScenarioRunner.requestedScenario != nil { playbackVM.isMuted = true }
            buildPlaylist()
            // A playhead left at the film's end (the film ran out last
            // time) opens at the start, as Playback always did.
            if openAt > 0.01, openAt < playbackVM.totalDuration - 0.1 {
                playbackVM.seekFromEditTimeline(openAt)
            } else {
                timelineViewModel.playheadTime = 0
            }
            installKeyMonitor()

            // Auto-play if triggered by global space bar shortcut
            if coordinator.shouldAutoPlay {
                coordinator.shouldAutoPlay = false
                // Small delay to let the playlist build complete
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) {
                    playbackVM.play()
                }
            }

            // Assistant deep-link: open Storyteller mode (start_storyteller).
            // The cost sheet still gates any generation.
            if coordinator.shouldOpenStoryteller {
                coordinator.shouldOpenStoryteller = false
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) {
                    toggleStoryteller()
                }
            }
        }
        .onChange(of: projectViewModel.project.sequences.count) { _, _ in
            // The view model re-derives the storyteller timing internally
            // when the mode is active; chunks already generated from the
            // old text stay playable until the cache is cleared.
            buildPlaylist()
        }
        .onChange(of: playbackVM.mutedTracks) { _, newValue in
            timelineViewModel.mutedTracks = newValue
        }
        // N-047: while the film plays, or is paused part-way, this view
        // stays alive behind whichever view is on screen (see
        // AppCoordinator.filmTransportEngaged), so the playhead keeps
        // moving and every view shows what it is over.
        .onChange(of: playbackVM.isPlaying) { _, _ in noteTransport() }
        // Playback used to start afresh every time it was opened, which is
        // how a change made elsewhere reached it. Now that it stays alive
        // while the film is on, a change made while another view was on
        // screen is taken in when Playback comes back, at the same moment
        // of the film.
        .onReceive(coordinator.projectEvents) { event in
            if coordinator.selectedView != .playback {
                changedWhileAway = true
            } else if event == .shots {
                // DC-0198: a line's take was replaced where it stood while
                // this view is on screen (an agent used a sound file, chose
                // another take or changed its voice). The project did not
                // change, so nothing else says the line is another length now.
                takeInChanges()
            }
        }
        // DC-0190: a sound placed while the film is open (by an agent, from
        // the Timeline under this view, or by dragging its block) is taken
        // in at once and heard the next time the film passes it.
        .onReceive(projectViewModel.$project.dropFirst().debounce(for: .milliseconds(200), scheduler: RunLoop.main)) { project in
            playbackVM.refreshSounds(from: project, basePath: projectViewModel.projectPath?.deletingLastPathComponent())
        }
        .onChange(of: coordinator.selectedView) { _, view in
            guard view == .playback else { return }
            if changedWhileAway {
                changedWhileAway = false
                guard !playbackVM.storytellerActive else { buildPlaylist(); return }
                takeInChanges()
            }
            // The playhead may have moved while this player stood still
            // (Sound's Score was playing): the picture here is the moment
            // the playhead is at, and a film that was playing from Sound
            // goes on playing here, with its pictures.
            guard !playbackVM.storytellerActive, !playbackVM.isPlaying,
                  let at = timelineViewModel.playheadTime else { return }
            let scoreWasPlaying = coordinator.transportViews.contains(.sound)
            if abs(at - playbackVM.currentTime) > 0.05 { playbackVM.seekFromEditTimeline(at) }
            if scoreWasPlaying { playbackVM.play() }
        }
        // Another player of the film started (Sound's): this one has
        // stopped, and it lets go of the space bar.
        .onReceive(NotificationCenter.default.publisher(for: .filmPlayerDidStart)) { _ in noteTransport() }
        .onChange(of: playbackVM.storytellerPlayArmRequests) { _, _ in
            // Play was pressed with ungenerated chunks and no generation
            // running — arm the cost-confirmation gate.
            armStorytellerGenerationIfNeeded()
        }
        .sheet(isPresented: $showStorytellerCostSheet) {
            StorytellerCostSheet(
                engine: playbackVM.narrationPlayer.engine,
                onGenerate: {
                    showStorytellerCostSheet = false
                    confirmStorytellerGeneration()
                },
                onCancel: {
                    showStorytellerCostSheet = false
                    // Don't sit on "Preparing scene…" for chunks that were
                    // never approved — park the transport.
                    playbackVM.pause()
                })
        }
        .onDisappear {
            coordinator.filmIsPlaying = false
            coordinator.setTransport(.playback, engaged: false)
            playbackVM.exitStorytellerMode()
            // N-047: the playhead stays where it is. It is every view's
            // pointer now, and Sound's player may be the one moving it; so
            // this player lets go of the timeline before it stops (stopping
            // would send the playhead to the start).
            playbackVM.timelineViewModel = nil
            playbackVM.stop()
            timelineViewModel.onPlayheadSeeked = nil
            timelineViewModel.onTrackMuteToggled = nil
            timelineViewModel.mutedTracks.removeAll()
            removeKeyMonitor()
        }
    }

    /// N-047: tells the app whether the film is on here: playing, or paused
    /// part-way and not given up to another player.
    private func noteTransport() {
        let partWay = playbackVM.currentTime > 0.05 && playbackVM.currentTime < playbackVM.totalDuration - 0.05
        coordinator.filmIsPlaying = playbackVM.isPlaying
        coordinator.setTransport(.playback, engaged: playbackVM.isPlaying || (partWay && !playbackVM.yielded))
    }

    /// Voice every line in the timeline through the shared voicer, saving
    /// each take as it lands; the playlist rebuilds so the cues play.
    private var voiceAllControl: VoiceAllDialogueControl {
        let provider = AIProviderSelection.shared.provider(for: .speech)
        return VoiceAllDialogueControl(
            batch: voicingBatch,
            provider: provider,
            plan: { onlyUnvoiced in
                DialogueVoicingPlan.timeline(in: projectViewModel.project, onlyUnvoiced: onlyUnvoiced)
            },
            start: { plan, directFirst in
                Task { @MainActor in
                    let direction = directFirst
                        ? (provider: DialogueDeliveryDirector.provider(chosen: AIProviderSelection.shared.provider(for: .text)),
                           write: DialogueDeliveryRunner.live)
                        : nil
                    await voicingBatch.run(plan: plan, projectViewModel: projectViewModel, provider: provider,
                                           direction: direction) { request in
                        try await AIServiceClient.shared.generateSpeech(request).audioData
                    }
                    buildPlaylist()
                }
            },
            finished: { buildPlaylist() })
    }

    /// Builds the film again from the project and its takes as they are
    /// now, at the same moment of the film, playing on if it was playing.
    private func takeInChanges() {
        guard !playbackVM.storytellerActive else { buildPlaylist(); return }
        let wasAt = playbackVM.currentTime
        let wasPlaying = playbackVM.isPlaying
        playbackVM.pause()
        buildPlaylist()
        playbackVM.seekTo(time: min(wasAt, playbackVM.totalDuration))
        if wasPlaying { playbackVM.play() }
    }

    private func buildPlaylist() {
        let basePath = projectViewModel.projectPath?.deletingLastPathComponent()
        playbackVM.buildPlaylist(from: projectViewModel.project, basePath: basePath)
    }

    // MARK: - Storyteller Mode

    private func toggleStoryteller() {
        if playbackVM.storytellerActive {
            playbackVM.exitStorytellerMode()
            return
        }
        playbackVM.enterStorytellerMode()
        guard playbackVM.storytellerActive else { return }  // nothing to tell
        // Auto-play the story; play() bumps storytellerPlayArmRequests when
        // ungenerated chunks need the cost gate.
        playbackVM.play()
    }

    /// Ungenerated chunks exist and nothing is running: either confirm via
    /// the cost sheet or start generating, per the analysis-gate precedent.
    private func armStorytellerGenerationIfNeeded() {
        let engine = playbackVM.narrationPlayer.engine
        guard engine.pendingChunkCount > 0, !engine.isGenerating else { return }
        if shouldShowStorytellerCostSheet(estimated: engine.totalEstimatedCost) {
            showStorytellerCostSheet = true
        } else {
            confirmStorytellerGeneration()
        }
    }

    private func storytellerSeenKey() -> String {
        "storyteller.costSheetSeen.\(projectViewModel.project.uuid)"
    }

    private func shouldShowStorytellerCostSheet(estimated: Double) -> Bool {
        // ALWAYS confirm the first generation for a project — a whole
        // screenplay can cost dollars, not cents. Afterwards the global
        // preference + threshold gate applies (ContentView analysis
        // precedent).
        if !UserDefaults.standard.bool(forKey: storytellerSeenKey()) { return true }
        return PreferencesManager.shared.aiShowCostEstimates
            && estimated > AIUsageStats.costWarningThreshold
    }

    private func confirmStorytellerGeneration() {
        UserDefaults.standard.set(true, forKey: storytellerSeenKey())
        playbackVM.narrationPlayer.engine.startGeneration()
    }

    private func clearStorytellerCache() {
        playbackVM.pause()
        playbackVM.narrationPlayer.engine.clearCache()
    }

    // MARK: - Keyboard Shortcut Monitor

    private func installKeyMonitor() {
        // One transport for both modes: in storyteller mode the same
        // bindings drive the narration (space = play/pause, arrows = shot
        // sub-spans, ⌘-arrows = scene/chunk boundaries).
        keyMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak playbackVM, weak coordinator] event in
            // Don't intercept if a text field is focused
            if let responder = event.window?.firstResponder,
               responder is NSTextView || responder is NSTextField {
                return event
            }
            // N-047: behind another view, the keys are the film's only
            // while the film is engaged. (This view also lingers for one
            // change of view after it is left; it used to take the space
            // bar from that view too.)
            if let coordinator, coordinator.selectedView != .playback {
                // Only the space bar, and only while the film is on: the
                // arrows belong to the list on screen. In Sound the space
                // bar is Sound's own unless the film is actually playing.
                guard event.keyCode == 49, coordinator.filmTransportEngaged,
                      coordinator.selectedView != .sound || coordinator.filmIsPlaying else { return event }
            }

            switch event.keyCode {
            case 49: // Space bar
                playbackVM?.togglePlayPause()
                return nil
            case 123: // Left arrow
                if event.modifierFlags.contains(.command) {
                    playbackVM?.skipToPreviousScene()
                } else {
                    playbackVM?.skipToPreviousShot()
                }
                return nil
            case 124: // Right arrow
                if event.modifierFlags.contains(.command) {
                    playbackVM?.skipToNextScene()
                } else {
                    playbackVM?.skipToNextShot()
                }
                return nil
            default:
                return event
            }
        }
    }

    private func removeKeyMonitor() {
        if let monitor = keyMonitor {
            NSEvent.removeMonitor(monitor)
            keyMonitor = nil
        }
    }
}

// MARK: - Sidebar Resize Divider

private struct PlaybackSidebarDivider: View {
    @Binding var sidebarWidth: CGFloat
    let minWidth: CGFloat
    let maxWidth: CGFloat

    @State private var isDragging = false

    var body: some View {
        Rectangle()
            .fill(Color(nsColor: .separatorColor))
            .frame(width: 5)
            .contentShape(Rectangle())
            .onHover { hovering in
                if hovering {
                    NSCursor.resizeLeftRight.push()
                } else {
                    NSCursor.pop()
                }
            }
            .gesture(
                DragGesture(minimumDistance: 1)
                    .onChanged { value in
                        isDragging = true
                        // Dragging left increases sidebar width, dragging right decreases
                        let delta = -value.translation.width
                        let newWidth = sidebarWidth + delta
                        sidebarWidth = max(minWidth, min(maxWidth, newWidth))
                    }
                    .onEnded { _ in
                        isDragging = false
                    }
            )
            .overlay(
                RoundedRectangle(cornerRadius: 1)
                    .fill(isDragging ? Color.accentColor : Color.clear)
                    .frame(width: 3)
            )
    }
}
