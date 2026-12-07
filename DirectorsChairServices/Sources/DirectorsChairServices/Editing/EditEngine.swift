// DirectorsChairServices/Editing/EditEngine.swift
//
// DC-0137 Editor: the live preview. The engine watches the edit session;
// every committed change is recompiled and shown in one AVPlayer, so the
// person watching sees an agent's edit the moment it lands. A change that
// only alters looks or sound swaps the video composition and audio mix on
// the playing item; a change to clips or timing replaces the item and puts
// the playhead back where it was.

import AVFoundation
import Combine
import DirectorsChairCore
import Foundation

@MainActor
public final class EditEngine: ObservableObject {
    public let session: EditSession
    public let resources: EditRenderResources
    public let player = AVPlayer()

    @Published public private(set) var currentTime: Double = 0
    @Published public private(set) var duration: Double = 0
    @Published public private(set) var isPlaying = false
    @Published public private(set) var isCompiling = false
    @Published public private(set) var warnings: [String] = []
    /// Counts completed refreshes — tests and the UI wait on it.
    @Published public private(set) var refreshCount = 0

    private var compiled: EditCompiled?
    private var cancellables: Set<AnyCancellable> = []
    private var timeObserver: Any?
    private var compileTask: Task<Void, Never>?
    private var needsCompile = false
    /// The document revision the player is currently showing.
    private var shownRevision = -1
    /// Preview resolution as a fraction of the document size.
    public var previewScale: Double = 1

    public init(session: EditSession, resources: EditRenderResources = EditRenderResources()) {
        self.session = session
        self.resources = resources
        resources.projectFolder = session.projectFolder
        player.actionAtItemEnd = .pause
        timeObserver = player.addPeriodicTimeObserver(forInterval: CMTime(value: 1, timescale: 30), queue: .main) { [weak self] time in
            MainActor.assumeIsolated {
                guard let self else { return }
                self.currentTime = max(0, time.seconds.isFinite ? time.seconds : 0)
                let playing = self.player.rate != 0
                if playing != self.isPlaying { self.isPlaying = playing }
            }
        }
        session.$document
            .dropFirst()
            .sink { [weak self] _ in
                // $document fires before the property changes; compile on the next turn.
                Task { @MainActor in self?.refresh() }
            }
            .store(in: &cancellables)
        refresh()
    }

    deinit {
        if let timeObserver { player.removeTimeObserver(timeObserver) }
    }

    public func resolve(_ source: EditSource) -> URL? { session.url(for: source) }

    // MARK: Refresh

    /// Recompiles the edit and updates the player. Coalesces bursts of changes.
    public func refresh() {
        needsCompile = true
        guard compileTask == nil else { return }
        compileTask = Task { [weak self] in
            while let self, self.needsCompile {
                self.needsCompile = false
                await self.compileAndShow()
            }
            self?.compileTask = nil
        }
    }

    /// Waits until the preview reflects the current document.
    public func waitUntilCurrent() async {
        while shownRevision != session.document.revision || compileTask != nil || needsCompile {
            try? await Task.sleep(nanoseconds: 15_000_000)
        }
    }

    private func compileAndShow() async {
        let document = session.document
        resources.projectFolder = session.projectFolder
        isCompiling = true
        defer { isCompiling = false; refreshCount += 1; shownRevision = document.revision }
        let urls = Dictionary(uniqueKeysWithValues: document.sources.compactMap { source in
            session.url(for: source).map { (source.id, $0) }
        })
        guard let next = try? await EditCompiler.compile(document, renderScale: previewScale, resources: resources,
                                                         resolve: { urls[$0.id] }) else {
            warnings = ["The preview could not be built."]
            return
        }
        warnings = next.warnings
        duration = EditClock.seconds(document.duration)
        let wasPlaying = player.rate != 0
        let position = player.currentTime()
        if let item = player.currentItem, let previous = compiled, previous.structure == next.structure,
           previous.renderSize == next.renderSize {
            // Looks or sound only: keep the item, swap what draws and mixes it.
            item.videoComposition = next.videoComposition
            item.audioMix = next.audioMix
            if !wasPlaying { await player.seek(to: position, toleranceBefore: .zero, toleranceAfter: .zero) }
        } else {
            let item = AVPlayerItem(asset: next.composition)
            item.videoComposition = next.videoComposition
            item.audioMix = next.audioMix
            player.replaceCurrentItem(with: item)
            let end = CMTime(ticks: max(0, document.duration - document.frame))
            let target = position.isNumeric ? CMTimeMinimum(position, end) : .zero
            await player.seek(to: target, toleranceBefore: .zero, toleranceAfter: .zero)
            if wasPlaying { player.play() }
        }
        compiled = next
    }

    // MARK: Transport

    public func play() {
        if duration > 0, currentTime >= duration - 0.05 { seek(to: 0) }
        player.play()
        isPlaying = true
    }

    public func pause() {
        player.pause()
        isPlaying = false
    }

    public func togglePlay() { isPlaying ? pause() : play() }

    public func seek(to seconds: Double) {
        let clamped = min(max(0, seconds), max(0, duration))
        currentTime = clamped
        player.seek(to: CMTime(seconds: clamped, preferredTimescale: CMTimeScale(EditClock.timescale)),
                    toleranceBefore: .zero, toleranceAfter: .zero)
    }

    public func step(frames: Int) {
        pause()
        seek(to: currentTime + Double(frames) / session.document.settings.frameRate.fps)
    }
}
