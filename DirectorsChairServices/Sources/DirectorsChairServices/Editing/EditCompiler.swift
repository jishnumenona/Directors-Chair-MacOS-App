// DirectorsChairServices/Editing/EditCompiler.swift
//
// DC-0137 Editor: the edit document, compiled. One function turns the
// timeline into the three things AVFoundation plays and exports — a
// composition (which source frames and samples exist when), a video
// composition whose custom compositor draws every frame, and an audio mix
// (volume over time). Preview, stills and export all use this one result.

import AVFoundation
import CoreImage
import DirectorsChairCore
import Foundation

public struct EditCompiled: @unchecked Sendable {
    public let composition: AVMutableComposition
    public let videoComposition: AVVideoComposition
    public let audioMix: AVAudioMix?
    public let duration: CMTime
    public let renderSize: CGSize
    /// Things that could not be honoured (missing files, unreadable tracks).
    public let warnings: [String]
    /// Changes when clips, sources or timing change — not when only looks do.
    public let structure: String
    /// "sdr", "hlg" or "pq".
    public var dynamicRange: String = "sdr"
}

public enum EditCompileError: Error, LocalizedError {
    case noBlankMedia(String)

    public var errorDescription: String? {
        switch self {
        case .noBlankMedia(let reason): return "Could not prepare the Editor's base video: \(reason)"
        }
    }
}

public extension CMTime {
    init(ticks: EditTicks) { self.init(value: ticks, timescale: CMTimeScale(EditClock.timescale)) }

    var editTicks: EditTicks {
        guard isNumeric else { return 0 }
        return CMTimeConvertScale(self, timescale: CMTimeScale(EditClock.timescale), method: .roundHalfAwayFromZero).value
    }
}

public enum EditCompiler {
    /// A signature of everything that decides the composition's structure.
    public static func structure(of document: EditDocument) -> String {
        var parts: [String] = ["\(document.settings.frameRate.numerator)/\(document.settings.frameRate.denominator)", document.settings.range]
        for track in document.tracks {
            parts.append("T\(track.id):\(track.kind.rawValue):\(track.enabled):\(track.muted):\(track.solo)")
            for clip in track.clips {
                parts.append("\(clip.id):\(clip.kind.rawValue):\(clip.sourceId ?? "-"):\(clip.start):\(clip.duration):\(clip.sourceIn):\(clip.speed):\(clip.enabled):\(clip.isReversed):\(clip.pan)")
                if let ramp = clip.keyframes["speed"], !ramp.isEmpty { parts.append(ramp.map { "\($0.time)=\($0.value)\($0.interpolation.rawValue)" }.joined(separator: ",")) }
                if let pan = clip.keyframes["pan"], !pan.isEmpty { parts.append("P" + pan.map { "\($0.time)=\($0.value)" }.joined(separator: ",")) }
                if let steady = clip.stabilization { parts.append("Z\(steady.analysisId):\(steady.strength):\(steady.smoothing):\(steady.zoom)") }
            }
            for transition in track.transitions {
                parts.append("X\(transition.id):\(transition.fromClipId ?? "-"):\(transition.toClipId ?? "-"):\(transition.duration)")
            }
        }
        for source in document.sources { parts.append("S\(source.id):\(source.path):\(source.missing)") }
        return parts.joined(separator: "|")
    }

    /// How far a clip's media is extended on each side to feed transitions.
    static func extensions(for clip: EditClip, on track: EditTrack) -> (head: EditTicks, tail: EditTicks) {
        var head: EditTicks = 0, tail: EditTicks = 0
        for transition in track.transitions where transition.fromClipId != nil && transition.toClipId != nil {
            let half = transition.duration / 2
            if transition.toClipId == clip.id { head = half }
            if transition.fromClipId == clip.id { tail = transition.duration - half }
        }
        return (head, tail)
    }

    /// - Parameters:
    ///   - renderScale: 1 = the document's size; smaller for quick previews.
    ///   - resolve: where a source's file is.
    public static func compile(_ document: EditDocument, renderScale: Double = 1, resources: EditRenderResources,
                               resolve: (EditSource) -> URL?) async throws -> EditCompiled {
        let composition = AVMutableComposition()
        var warnings: [String] = []
        let frame = document.frame
        let rate = document.settings.frameRate
        var assets: [String: AVURLAsset] = [:]

        func asset(for source: EditSource) -> AVURLAsset? {
            if let cached = assets[source.id] { return cached }
            guard let url = resolve(source), FileManager.default.fileExists(atPath: url.path) else { return nil }
            let asset = AVURLAsset(url: url, options: [AVURLAssetPreferPreciseDurationAndTimingKey: true])
            assets[source.id] = asset
            return asset
        }

        // ---- Base track: guarantees a frame is requested at every moment --
        let timelineEnd = max(document.duration, frame)
        let blankURL: URL
        do { blankURL = try await EditBlankMedia.url() } catch { throw EditCompileError.noBlankMedia(error.localizedDescription) }
        let blank = AVURLAsset(url: blankURL)
        guard let blankTrack = try await blank.loadTracks(withMediaType: .video).first,
              let baseTrack = composition.addMutableTrack(withMediaType: .video, preferredTrackID: kCMPersistentTrackID_Invalid) else {
            throw EditCompileError.noBlankMedia("no video track in the base clip")
        }
        let blankDuration = try await blank.load(.duration)
        try baseTrack.insertTimeRange(CMTimeRange(start: .zero, duration: blankDuration), of: blankTrack, at: .zero)
        baseTrack.scaleTimeRange(CMTimeRange(start: .zero, duration: blankDuration), toDuration: CMTime(ticks: timelineEnd))

        // ---- Picture ------------------------------------------------------
        struct Placement { var trackID: Int32; var transform: CGAffineTransform }
        var placements: [String: Placement] = [:]
        var imageURLs: [String: URL] = [:]
        var steadies: [String: EditSteadyPath] = [:]

        /// Where a clip's frames or samples are read from. `offset` turns the
        /// clip's source time into the file's time; `lower…upper` is the
        /// stretch of source time the file can supply.
        struct Feed { var track: AVAssetTrack?; var offset: EditTicks; var lower: EditTicks; var upper: EditTicks }

        /// The stretch of source time a clip reads, transitions included.
        func reach(of clip: EditClip, on track: EditTrack, limit: EditTicks) -> (start: EditTicks, end: EditTicks) {
            let ext = extensions(for: clip, on: track)
            let start = clip.sourceIn - EditTicks(Double(ext.head) * clip.speed(at: 0))
            let end = clip.sourceOut + EditTicks(Double(ext.tail) * clip.speed(at: clip.duration))
            return (max(0, start), limit > 0 ? min(limit, end) : end)
        }

        /// Places a clip on a composition track: one piece at constant speed,
        /// many short pieces when its speed ramps, plus the extra media a
        /// transition needs before and after.
        func insert(_ clip: EditClip, track: EditTrack, feed: Feed, into target: AVMutableCompositionTrack) throws {
            let ext = extensions(for: clip, on: track)
            var pieces: [(t0: EditTicks, t1: EditTicks, s0: EditTicks, s1: EditTicks)] = []
            if ext.head > 0 {
                pieces.append((clip.start - ext.head, clip.start,
                               clip.sourceIn - EditTicks(Double(ext.head) * clip.speed(at: 0)), clip.sourceIn))
            }
            let table = clip.speedTable(step: frame * 2)
            for index in table.indices.dropLast() {
                pieces.append((clip.start + table[index].local, clip.start + table[index + 1].local,
                               clip.sourceIn + table[index].offset, clip.sourceIn + table[index + 1].offset))
            }
            if ext.tail > 0 {
                pieces.append((clip.end, clip.end + ext.tail, clip.sourceOut,
                               clip.sourceOut + EditTicks(Double(ext.tail) * clip.speed(at: clip.duration))))
            }
            guard let feedTrack = feed.track else { return }
            for var piece in pieces {
                // Never read outside what the file has; give the shortfall back to the timeline side.
                let speed = max(0.0001, Double(piece.s1 - piece.s0) / Double(max(1, piece.t1 - piece.t0)))
                if piece.s0 < feed.lower { piece.t0 += EditTicks(Double(feed.lower - piece.s0) / speed); piece.s0 = feed.lower }
                if feed.upper > 0, piece.s1 > feed.upper { piece.t1 -= EditTicks(Double(piece.s1 - feed.upper) / speed); piece.s1 = feed.upper }
                guard piece.s1 > piece.s0, piece.t1 > piece.t0 else { continue }
                let sourceRange = CMTimeRange(start: CMTime(ticks: piece.s0 + feed.offset), duration: CMTime(ticks: piece.s1 - piece.s0))
                let at = CMTime(ticks: piece.t0)
                try target.insertTimeRange(sourceRange, of: feedTrack, at: at)
                let wanted = CMTime(ticks: piece.t1 - piece.t0)
                if wanted != sourceRange.duration {
                    target.scaleTimeRange(CMTimeRange(start: at, duration: sourceRange.duration), toDuration: wanted)
                }
            }
        }

        /// A reversed clip reads a reversed copy of the stretch it uses.
        /// Source time here counts from the file's end, so the copy's time
        /// is that minus where the copy begins.
        func reversedStretch(_ clip: EditClip, on track: EditTrack, source: EditSource) -> (realStart: EditTicks, realEnd: EditTicks, feedOffset: EditTicks, lower: EditTicks, upper: EditTicks) {
            let needed = reach(of: clip, on: track, limit: source.duration)
            let padded = EditProxyStore.padded(source.duration - needed.end, source.duration - needed.start, limit: source.duration)
            let lower = source.duration - padded.end
            return (padded.start, padded.end, -lower, lower, source.duration - padded.start)
        }

        let videoTracks = document.videoTracks.filter(\.enabled)
        for track in videoTracks {
            var pair: [AVMutableCompositionTrack] = []
            for (index, clip) in track.clips.enumerated() where clip.enabled && clip.kind == .media {
                guard let source = document.source(clip.sourceId) else {
                    warnings.append("Clip \(clip.name) has no source."); continue
                }
                if source.kind == .image {
                    if let url = resolve(source), FileManager.default.fileExists(atPath: url.path) { imageURLs[clip.id] = url }
                    else { warnings.append("Missing file for \(source.name).") }
                    continue
                }
                guard source.kind == .video, let media = asset(for: source) else {
                    warnings.append("Missing file for \(source.name)."); continue
                }
                var feedAsset = media
                var feed = Feed(track: nil, offset: 0, lower: 0, upper: source.duration)
                if clip.isReversed, source.duration > 0 {
                    let stretch = reversedStretch(clip, on: track, source: source)
                    do {
                        let copy = try await EditProxyStore.reversedVideo(of: media.url, start: stretch.realStart, end: stretch.realEnd)
                        feedAsset = AVURLAsset(url: copy, options: [AVURLAssetPreferPreciseDurationAndTimingKey: true])
                        feed.offset = stretch.feedOffset; feed.lower = stretch.lower; feed.upper = stretch.upper
                    } catch {
                        warnings.append("Could not reverse \(clip.name): \(error.localizedDescription)"); continue
                    }
                }
                guard let assetTrack = try? await feedAsset.loadTracks(withMediaType: .video).first else {
                    warnings.append("\(source.name) has no readable picture."); continue
                }
                feed.track = assetTrack
                while pair.count < 2 {
                    guard let created = composition.addMutableTrack(withMediaType: .video, preferredTrackID: kCMPersistentTrackID_Invalid) else { break }
                    pair.append(created)
                }
                guard pair.count == 2 else { continue }
                let target = pair[index % 2]
                do {
                    try insert(clip, track: track, feed: feed, into: target)
                    let transform = (try? await assetTrack.load(.preferredTransform)) ?? .identity
                    placements[clip.id] = Placement(trackID: target.trackID, transform: transform)
                    if let steady = clip.stabilization, let analysis = resources.stabilization(steady.analysisId) {
                        steadies[clip.id] = EditSteadyPath(analysis: analysis, settings: steady, clip: clip, sourceDuration: source.duration)
                    } else if clip.stabilization != nil {
                        warnings.append("The stabilisation analysis for \(clip.name) is missing; run clip_stabilize again.")
                    }
                } catch {
                    warnings.append("Could not place \(clip.name): \(error.localizedDescription)")
                }
            }
        }

        // ---- Sound --------------------------------------------------------
        let soloing = document.audioTracks.contains { $0.solo && $0.enabled }
        var mixInputs: [AVMutableAudioMixInputParameters] = []
        for track in document.audioTracks where track.enabled && !track.muted && (!soloing || track.solo) {
            var pair: [AVMutableCompositionTrack] = []
            var envelopes: [[(EditTicks, Float)]] = [[], []]
            var pans: [[(EditTicks, Float)]] = [[], []]
            let trackGain = track.gainDb <= -96 ? 0 : pow(10, track.gainDb / 20)
            // Pan needs two channels all the way along the track.
            let panned = track.clips.contains { $0.enabled && $0.kind == .media && EditAudioPan.isPanned($0) }
            for (index, clip) in track.clips.enumerated() where clip.enabled && clip.kind == .media {
                guard let source = document.source(clip.sourceId), source.hasAudio, let media = asset(for: source) else { continue }
                var feedAsset = media
                var feed = Feed(track: nil, offset: 0, lower: 0, upper: source.duration)
                do {
                    if clip.isReversed, source.duration > 0 {
                        let stretch = reversedStretch(clip, on: track, source: source)
                        let copy = try await EditProxyStore.stereoAudio(of: media.url, start: stretch.realStart, end: stretch.realEnd, reversed: true)
                        feedAsset = AVURLAsset(url: copy, options: [AVURLAssetPreferPreciseDurationAndTimingKey: true])
                        feed.offset = stretch.feedOffset; feed.lower = stretch.lower; feed.upper = stretch.upper
                    } else if panned, source.audioChannels != 2 {
                        let copy = try await EditProxyStore.stereoAudio(of: media.url)
                        feedAsset = AVURLAsset(url: copy, options: [AVURLAssetPreferPreciseDurationAndTimingKey: true])
                    }
                } catch {
                    warnings.append("Could not prepare the sound of \(clip.name): \(error.localizedDescription)"); continue
                }
                guard let assetTrack = try? await feedAsset.loadTracks(withMediaType: .audio).first else { continue }
                feed.track = assetTrack
                while pair.count < 2 {
                    guard let created = composition.addMutableTrack(withMediaType: .audio, preferredTrackID: kCMPersistentTrackID_Invalid) else { break }
                    pair.append(created)
                }
                guard pair.count == 2 else { continue }
                do {
                    try insert(clip, track: track, feed: feed, into: pair[index % 2])
                    envelopes[index % 2] += envelope(for: clip, on: track, trackGain: trackGain, frame: frame)
                    if panned { pans[index % 2] += EditAudioPan.envelope(for: clip, frame: frame) }
                } catch {
                    warnings.append("Could not place the sound of \(clip.name): \(error.localizedDescription)")
                }
            }
            for (slot, compositionTrack) in pair.enumerated() {
                let parameters = AVMutableAudioMixInputParameters(track: compositionTrack)
                let points = envelopes[slot].sorted { $0.0 < $1.0 }
                parameters.setVolume(points.first?.1 ?? 1, at: .zero)
                for index in points.indices.dropLast() {
                    let a = points[index], b = points[index + 1]
                    guard b.0 > a.0 else { continue }
                    parameters.setVolumeRamp(fromStartVolume: a.1, toEndVolume: b.1,
                                             timeRange: CMTimeRange(start: CMTime(ticks: a.0), end: CMTime(ticks: b.0)))
                }
                if pans[slot].contains(where: { $0.1 != 0 }) {
                    if let tap = EditAudioPan.tap(for: EditPanEnvelope(points: pans[slot])) {
                        parameters.audioTapProcessor = tap
                    } else {
                        warnings.append("Pan could not be applied on track \(track.name).")
                    }
                }
                mixInputs.append(parameters)
            }
        }
        var audioMix: AVMutableAudioMix?
        if !mixInputs.isEmpty {
            audioMix = AVMutableAudioMix()
            audioMix?.inputParameters = mixInputs
        }

        // ---- Instructions: one per stretch where the layer stack is constant --
        func renderClip(_ clip: EditClip) -> EditRenderClip {
            var item = EditRenderClip(clip: clip, trackID: placements[clip.id]?.trackID ?? 0,
                                      preferredTransform: placements[clip.id]?.transform ?? .identity, imageURL: imageURLs[clip.id])
            item.steady = steadies[clip.id]
            return item
        }
        let total = max(timelineEnd, composition.duration.editTicks)
        var cuts: Set<EditTicks> = [0, total]
        for track in videoTracks {
            for clip in track.clips where clip.enabled { cuts.insert(clip.start); cuts.insert(clip.end) }
            for transition in track.transitions {
                if let window = document.window(of: transition, on: track) { cuts.insert(window.start); cuts.insert(window.end) }
            }
        }
        let times = cuts.filter { $0 >= 0 && $0 <= total }.sorted()
        let size = CGSize(width: max(2, (Double(document.settings.width) * renderScale / 2).rounded() * 2),
                          height: max(2, (Double(document.settings.height) * renderScale / 2).rounded() * 2))
        var instructions: [EditInstruction] = []
        for index in times.indices.dropLast() {
            let start = times[index], end = times[index + 1]
            guard end > start else { continue }
            let middle = start + (end - start) / 2
            var layers: [EditRenderLayer] = []
            for track in videoTracks {
                var handled = false
                for transition in track.transitions {
                    guard let window = document.window(of: transition, on: track), middle >= window.start, middle < window.end else { continue }
                    let from = transition.fromClipId.flatMap { id in track.clips.first { $0.id == id && $0.enabled } }
                    let to = transition.toClipId.flatMap { id in track.clips.first { $0.id == id && $0.enabled } }
                    guard from != nil || to != nil else { continue }
                    layers.append(EditRenderLayer(from: from.map(renderClip), to: to.map(renderClip), transition: transition,
                                                  start: window.start, end: window.end))
                    handled = true
                    break
                }
                if !handled, let clip = track.clip(at: middle), clip.enabled {
                    layers.append(EditRenderLayer(clip: renderClip(clip)))
                }
            }
            var ids = Set(layers.flatMap(\.trackIDs))
            ids.insert(baseTrack.trackID)
            instructions.append(EditInstruction(timeRange: CMTimeRange(start: CMTime(ticks: start), end: CMTime(ticks: end)),
                                                layers: layers, settings: document.settings, renderSize: size,
                                                resources: resources, trackIDs: ids.sorted()))
        }
        // The composition can run a tick past the last cut after time-scaling; cover it.
        if let last = instructions.last, CMTimeCompare(last.timeRange.end, composition.duration) < 0 {
            instructions[instructions.count - 1] = last.extended(to: composition.duration)
        }

        let videoComposition = AVMutableVideoComposition()
        videoComposition.customVideoCompositorClass = document.settings.isHDR ? EditHDRVideoCompositor.self : EditVideoCompositor.self
        videoComposition.renderSize = size
        videoComposition.frameDuration = CMTime(value: CMTimeValue(rate.denominator), timescale: CMTimeScale(rate.numerator))
        videoComposition.instructions = instructions
        if document.settings.isHDR {
            videoComposition.colorPrimaries = AVVideoColorPrimaries_ITU_R_2020
            videoComposition.colorTransferFunction = document.settings.range == "pq"
                ? AVVideoTransferFunction_SMPTE_ST_2084_PQ : AVVideoTransferFunction_ITU_R_2100_HLG
            videoComposition.colorYCbCrMatrix = AVVideoYCbCrMatrix_ITU_R_2020
        } else {
            videoComposition.colorPrimaries = AVVideoColorPrimaries_ITU_R_709_2
            videoComposition.colorTransferFunction = AVVideoTransferFunction_ITU_R_709_2
            videoComposition.colorYCbCrMatrix = AVVideoYCbCrMatrix_ITU_R_709_2
        }

        return EditCompiled(composition: composition, videoComposition: videoComposition, audioMix: audioMix,
                            duration: composition.duration, renderSize: size, warnings: warnings,
                            structure: structure(of: document), dynamicRange: document.settings.range)
    }

    /// Volume over time for one audio clip, as (timeline time, linear gain)
    /// points: constant stretches get two points, moving ones are sampled.
    static func envelope(for clip: EditClip, on track: EditTrack, trackGain: Double, frame: EditTicks) -> [(EditTicks, Float)] {
        let ext = extensions(for: clip, on: track)
        let hasCrossfade = ext.head > 0 || ext.tail > 0
        // Single-sided audio fades declared as transitions.
        var fadeInWindow: EditTicks = 0, fadeOutWindow: EditTicks = 0
        for transition in track.transitions {
            if transition.toClipId == clip.id, transition.fromClipId == nil { fadeInWindow = transition.duration }
            if transition.fromClipId == clip.id, transition.toClipId == nil { fadeOutWindow = transition.duration }
        }
        func gain(at local: EditTicks) -> Float {
            var value = clip.audioGain(at: min(max(local, 0), clip.duration)) * trackGain
            if ext.head > 0 {            // crossfade in: from −head to +head around the clip's start
                value *= min(1, max(0, Double(local + ext.head) / Double(ext.head * 2)))
            }
            if ext.tail > 0 {
                value *= min(1, max(0, Double(clip.duration + ext.tail - local) / Double(ext.tail * 2)))
            }
            if fadeInWindow > 0 { value *= min(1, max(0, Double(local) / Double(fadeInWindow))) }
            if fadeOutWindow > 0 { value *= min(1, max(0, Double(clip.duration - local) / Double(fadeOutWindow))) }
            return Float(value)
        }
        let start = -ext.head, end = clip.duration + ext.tail
        let animated = hasCrossfade || clip.fadeIn > 0 || clip.fadeOut > 0 || fadeInWindow > 0 || fadeOutWindow > 0
            || !(clip.keyframes["gainDb"] ?? []).isEmpty
        guard animated else {
            return [(clip.start + start, gain(at: 0)), (clip.start + end, gain(at: 0))]
        }
        // Sample 20 times a second: smooth to the ear, cheap to build.
        let step = max(frame, EditClock.timescale / 20)
        var points: [(EditTicks, Float)] = []
        var local = start
        while local < end {
            points.append((clip.start + local, gain(at: local)))
            local += step
        }
        points.append((clip.start + end, gain(at: end)))
        return points
    }
}

// MARK: - Blank base media

/// A tiny black movie, written once to the caches folder. Stretched across
/// the timeline it makes AVFoundation ask the compositor for every frame,
/// including where the edit has only titles, stills or nothing.
public enum EditBlankMedia {
    private static let gate = Gate()

    private actor Gate {
        var cached: URL?
        func url() async throws -> URL {
            if let cached, FileManager.default.fileExists(atPath: cached.path) { return cached }
            let folder = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0]
                .appendingPathComponent("DirectorsChairEditor", isDirectory: true)
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            let url = folder.appendingPathComponent("blank-v2.mov")
            if !FileManager.default.fileExists(atPath: url.path) {
                let temporary = folder.appendingPathComponent("blank-\(UUID().uuidString).mov")
                try await EditBlankMedia.write(to: temporary)
                if FileManager.default.fileExists(atPath: url.path) { try? FileManager.default.removeItem(at: temporary) }
                else { try FileManager.default.moveItem(at: temporary, to: url) }
            }
            cached = url
            return url
        }
    }

    public static func url() async throws -> URL { try await gate.url() }

    static func write(to url: URL) async throws {
        let writer = try AVAssetWriter(outputURL: url, fileType: .mov)
        let input = AVAssetWriterInput(mediaType: .video, outputSettings: [
            AVVideoCodecKey: AVVideoCodecType.h264, AVVideoWidthKey: 64, AVVideoHeightKey: 64
        ])
        input.expectsMediaDataInRealTime = false
        let adaptor = AVAssetWriterInputPixelBufferAdaptor(assetWriterInput: input, sourcePixelBufferAttributes: [
            kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA,
            kCVPixelBufferWidthKey as String: 64, kCVPixelBufferHeightKey as String: 64
        ])
        writer.add(input)
        guard writer.startWriting() else { throw writer.error ?? CocoaError(.fileWriteUnknown) }
        writer.startSession(atSourceTime: .zero)
        var buffer: CVPixelBuffer?
        CVPixelBufferCreate(nil, 64, 64, kCVPixelFormatType_32BGRA, [kCVPixelBufferIOSurfacePropertiesKey: [:]] as CFDictionary, &buffer)
        guard let buffer else { throw CocoaError(.fileWriteUnknown) }
        CVPixelBufferLockBaseAddress(buffer, [])
        if let base = CVPixelBufferGetBaseAddress(buffer) {
            memset(base, 0, CVPixelBufferGetBytesPerRow(buffer) * CVPixelBufferGetHeight(buffer))
        }
        CVPixelBufferUnlockBaseAddress(buffer, [])
        // 30 frames over one second.
        for frame in 0..<30 {
            while !input.isReadyForMoreMediaData { try await Task.sleep(nanoseconds: 2_000_000) }
            adaptor.append(buffer, withPresentationTime: CMTime(value: CMTimeValue(frame), timescale: 30))
        }
        input.markAsFinished()
        writer.endSession(atSourceTime: CMTime(value: 30, timescale: 30))
        await writer.finishWriting()
        if writer.status != .completed { throw writer.error ?? CocoaError(.fileWriteUnknown) }
    }
}
