// DirectorsChairServices/Editing/EditAudioPan.swift
//
// DC-0137 Editor: left–right placement of a sound. AVFoundation's audio mix
// has volume but no pan, so pan is done by a small processor (an audio tap)
// on each composition track that carries a panned clip. It reads the pan
// position for the moment being played and scales the two channels. The same
// processor runs for playback, loudness measurement and export.

import AVFoundation
import DirectorsChairCore
import Foundation
import MediaToolbox

/// Pan over timeline time for one composition track: sorted points, linear between them.
final class EditPanEnvelope: @unchecked Sendable {
    let times: [Double]
    let values: [Float]
    var interleaved = false
    var channels = 2
    var isFloat = true

    init(points: [(EditTicks, Float)]) {
        let sorted = points.sorted { $0.0 < $1.0 }
        times = sorted.map { EditClock.seconds($0.0) }
        values = sorted.map(\.1)
    }

    func pan(at seconds: Double) -> Float {
        guard let first = times.first else { return 0 }
        if seconds <= first { return values[0] }
        guard let last = times.last, seconds < last else { return values[values.count - 1] }
        var low = 0, high = times.count - 1
        while high - low > 1 {
            let middle = (low + high) / 2
            if times[middle] <= seconds { low = middle } else { high = middle }
        }
        let span = times[high] - times[low]
        guard span > 0 else { return values[high] }
        return values[low] + (values[high] - values[low]) * Float((seconds - times[low]) / span)
    }

    /// Channel gains for a position: equal at the centre (1, 1), all of the
    /// sound's power on one side at the ends.
    static func gains(_ pan: Float) -> (left: Float, right: Float) {
        let angle = (min(1, max(-1, pan)) + 1) * .pi / 4
        let root = Float(2).squareRoot()
        return (cos(angle) * root, sin(angle) * root)
    }
}

enum EditAudioPan {
    /// The processor for one composition track, or nil if it cannot be made.
    static func tap(for envelope: EditPanEnvelope) -> MTAudioProcessingTap? {
        var callbacks = MTAudioProcessingTapCallbacks(
            version: kMTAudioProcessingTapCallbacksVersion_0,
            clientInfo: UnsafeMutableRawPointer(Unmanaged.passRetained(envelope).toOpaque()),
            init: { _, clientInfo, storageOut in storageOut.pointee = clientInfo },
            finalize: { tap in
                Unmanaged<EditPanEnvelope>.fromOpaque(MTAudioProcessingTapGetStorage(tap)).release()
            },
            prepare: { tap, _, format in
                let envelope = Unmanaged<EditPanEnvelope>.fromOpaque(MTAudioProcessingTapGetStorage(tap)).takeUnretainedValue()
                let description = format.pointee
                envelope.channels = Int(description.mChannelsPerFrame)
                envelope.interleaved = description.mFormatFlags & kAudioFormatFlagIsNonInterleaved == 0
                envelope.isFloat = description.mFormatFlags & kAudioFormatFlagIsFloat != 0 && description.mBitsPerChannel == 32
            },
            unprepare: { _ in },
            process: { tap, frameCount, _, bufferList, framesOut, flagsOut in
                var range = CMTimeRange.zero
                let status = MTAudioProcessingTapGetSourceAudio(tap, frameCount, bufferList, flagsOut, &range, framesOut)
                guard status == noErr else { return }
                let envelope = Unmanaged<EditPanEnvelope>.fromOpaque(MTAudioProcessingTapGetStorage(tap)).takeUnretainedValue()
                guard envelope.isFloat, envelope.channels == 2, range.start.isNumeric else { return }
                let frames = Int(framesOut.pointee)
                guard frames > 0 else { return }
                let start = EditAudioPan.gainsAt(envelope, CMTimeGetSeconds(range.start))
                let end = EditAudioPan.gainsAt(envelope, CMTimeGetSeconds(range.end))
                if start.left == 1, start.right == 1, end.left == 1, end.right == 1 { return }
                let buffers = UnsafeMutableAudioBufferListPointer(bufferList)
                let stepLeft = (end.left - start.left) / Float(frames), stepRight = (end.right - start.right) / Float(frames)
                if envelope.interleaved, let data = buffers.first?.mData?.assumingMemoryBound(to: Float.self) {
                    var left = start.left, right = start.right
                    for frame in 0..<frames {
                        data[frame * 2] *= left; data[frame * 2 + 1] *= right
                        left += stepLeft; right += stepRight
                    }
                } else if buffers.count >= 2,
                          let leftData = buffers[0].mData?.assumingMemoryBound(to: Float.self),
                          let rightData = buffers[1].mData?.assumingMemoryBound(to: Float.self) {
                    var left = start.left, right = start.right
                    for frame in 0..<frames {
                        leftData[frame] *= left; rightData[frame] *= right
                        left += stepLeft; right += stepRight
                    }
                }
            })
        // The macOS 27 SDK hands the tap back already managed; earlier SDKs hand it back unmanaged and retained.
        #if compiler(>=6.4)
        var tap: MTAudioProcessingTap?
        #else
        var tap: Unmanaged<MTAudioProcessingTap>?
        #endif
        let status = MTAudioProcessingTapCreate(kCFAllocatorDefault, &callbacks, kMTAudioProcessingTapCreationFlag_PostEffects, &tap)
        guard status == noErr, let tap else {
            Unmanaged<EditPanEnvelope>.fromOpaque(callbacks.clientInfo!).release()
            return nil
        }
        #if compiler(>=6.4)
        return tap
        #else
        return tap.takeRetainedValue()
        #endif
    }

    private static func gainsAt(_ envelope: EditPanEnvelope, _ seconds: Double) -> (left: Float, right: Float) {
        let pan = envelope.pan(at: seconds)
        return pan == 0 ? (1, 1) : EditPanEnvelope.gains(pan)
    }

    /// Pan over time for one clip, as (timeline time, position) points.
    static func envelope(for clip: EditClip, frame: EditTicks) -> [(EditTicks, Float)] {
        let keyed = !(clip.keyframes["pan"] ?? []).isEmpty
        guard keyed else {
            let value = Float(min(1, max(-1, clip.pan)))
            return [(clip.start, value), (clip.end - 1, value), (clip.end, 0)]
        }
        let step = max(frame, EditClock.timescale / 30)
        var points: [(EditTicks, Float)] = []
        var local: EditTicks = 0
        while local < clip.duration {
            points.append((clip.start + local, Float(min(1, max(-1, clip.value("pan", at: local))))))
            local += step
        }
        points.append((clip.end - 1, Float(min(1, max(-1, clip.value("pan", at: clip.duration))))))
        points.append((clip.end, 0))
        return points
    }

    static func isPanned(_ clip: EditClip) -> Bool {
        clip.pan != 0 || !(clip.keyframes["pan"] ?? []).isEmpty
    }
}
