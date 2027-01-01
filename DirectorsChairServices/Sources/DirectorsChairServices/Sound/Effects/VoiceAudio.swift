// DirectorsChairServices/Sound/Effects/VoiceAudio.swift
//
// DC-0199: getting sound in and out of memory for the effects: reading any
// file macOS can read into plain samples, folding to one channel, changing
// the sample rate without shifting the sound in time, and writing a WAV.

import Accelerate
import AVFAudio
import Foundation

enum VoiceAudio {

    struct Sound {
        var channels: [[Float]]
        var sampleRate: Double
        /// True when the file holds plain samples (not a compressed format).
        var isPlainSamples: Bool

        var frames: Int { channels.first?.count ?? 0 }
    }

    // MARK: Reading

    static func read(_ url: URL) throws -> Sound {
        let name = url.lastPathComponent
        guard FileManager.default.fileExists(atPath: url.path) else {
            throw VoiceRenderError.unreadable("There is no file called “\(name)” to read.")
        }
        let file: AVAudioFile
        do { file = try AVAudioFile(forReading: url) } catch {
            throw VoiceRenderError.unreadable("“\(name)” could not be read as sound.")
        }
        let format = file.processingFormat
        let frames = AVAudioFrameCount(max(0, min(file.length, Int64(UInt32.max - 1))))
        guard frames > 0, format.sampleRate > 0, format.channelCount > 0 else {
            throw VoiceRenderError.empty("“\(name)” has no sound in it.")
        }
        guard let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: frames) else {
            throw VoiceRenderError.unreadable("“\(name)” is too long to open in one piece.")
        }
        do { try file.read(into: buffer) } catch {
            throw VoiceRenderError.unreadable("“\(name)” could not be read as sound.")
        }
        guard buffer.frameLength > 0, let data = buffer.floatChannelData else {
            throw VoiceRenderError.empty("“\(name)” has no sound in it.")
        }
        let count = Int(buffer.frameLength)
        let channels = (0..<Int(format.channelCount)).map { Array(UnsafeBufferPointer(start: data[$0], count: count)) }
        let plain = file.fileFormat.streamDescription.pointee.mFormatID == kAudioFormatLinearPCM
        return Sound(channels: channels, sampleRate: format.sampleRate, isPlainSamples: plain)
    }

    /// One channel from several: their average, so a voice that is the same
    /// in both channels keeps its level.
    static func mono(_ channels: [[Float]]) -> [Float] {
        guard let first = channels.first else { return [] }
        guard channels.count > 1 else { return first }
        let frames = channels.map(\.count).min() ?? 0
        var sum = [Float](repeating: 0, count: frames)
        for channel in channels {
            vDSP_vadd(sum, 1, channel, 1, &sum, 1, vDSP_Length(frames))
        }
        var scale = 1 / Float(channels.count)
        vDSP_vsmul(sum, 1, &scale, &sum, 1, vDSP_Length(frames))
        return sum
    }

    // MARK: Buffers

    static func format(sampleRate: Double, channels: Int = 1) -> AVAudioFormat {
        AVAudioFormat(standardFormatWithSampleRate: sampleRate, channels: AVAudioChannelCount(channels))!
    }

    static func buffer(_ channels: [[Float]], sampleRate: Double) -> AVAudioPCMBuffer? {
        let frames = channels.map(\.count).min() ?? 0
        guard !channels.isEmpty,
              let buffer = AVAudioPCMBuffer(pcmFormat: format(sampleRate: sampleRate, channels: channels.count),
                                            frameCapacity: AVAudioFrameCount(max(1, frames))),
              let data = buffer.floatChannelData else { return nil }
        buffer.frameLength = AVAudioFrameCount(frames)
        for (index, channel) in channels.enumerated() where frames > 0 {
            channel.withUnsafeBufferPointer { data[index].update(from: $0.baseAddress!, count: frames) }
        }
        return buffer
    }

    static func samples(_ buffer: AVAudioPCMBuffer, channel: Int = 0) -> [Float] {
        guard let data = buffer.floatChannelData, channel < Int(buffer.format.channelCount) else { return [] }
        return Array(UnsafeBufferPointer(start: data[channel], count: Int(buffer.frameLength)))
    }

    // MARK: Sample rate

    /// The same sound at another sample rate. The result is exactly
    /// `frames × to ÷ from` long and is not shifted in time: the converter
    /// runs without a lead-in (measured: a click stays on its frame).
    ///
    /// The system's "mastering" converter is used. Its ordinary one starts
    /// to roll off well below the top of the range: a 24 kHz take taken to
    /// 48 kHz and back lost 0.6 dB at 10 kHz and 21 dB at 11 kHz. The
    /// mastering one was flat to 11.6 kHz on the same trip, at about 15 ms
    /// of work for each second of sound.
    static func resample(_ channels: [[Float]], from: Double, to: Double) throws -> [[Float]] {
        let frames = channels.map(\.count).min() ?? 0
        guard from != to, frames > 0, from > 0, to > 0 else { return channels }
        guard let input = buffer(channels, sampleRate: from),
              let converter = AVAudioConverter(from: input.format, to: format(sampleRate: to, channels: channels.count)) else {
            throw VoiceRenderError.engine("The sound could not be converted from \(Int(from)) Hz to \(Int(to)) Hz.")
        }
        converter.sampleRateConverterAlgorithm = AVSampleRateConverterAlgorithm_Mastering
        converter.sampleRateConverterQuality = AVAudioQuality.max.rawValue
        let wanted = Int((Double(frames) * to / from).rounded())
        guard let output = AVAudioPCMBuffer(pcmFormat: converter.outputFormat, frameCapacity: AVAudioFrameCount(wanted + 4_096)) else {
            throw VoiceRenderError.engine("The sound is too long to convert in one piece.")
        }
        var result = [[Float]](repeating: [], count: channels.count)
        for index in result.indices { result[index].reserveCapacity(wanted + 4_096) }
        var fed = false
        for _ in 0..<64 {
            var failure: NSError?
            let status = converter.convert(to: output, error: &failure) { _, state in
                if fed { state.pointee = .endOfStream; return nil }
                fed = true
                state.pointee = .haveData
                return input
            }
            if status == .error {
                throw VoiceRenderError.engine("The sound could not be converted from \(Int(from)) Hz to \(Int(to)) Hz.")
            }
            let got = Int(output.frameLength)
            if got > 0, let data = output.floatChannelData {
                for index in result.indices {
                    result[index].append(contentsOf: UnsafeBufferPointer(start: data[index], count: got))
                }
            }
            if status != .haveData || got == 0 { break }
        }
        for index in result.indices {
            if result[index].count > wanted { result[index].removeLast(result[index].count - wanted) }
            if result[index].count < wanted { result[index].append(contentsOf: [Float](repeating: 0, count: wanted - result[index].count)) }
        }
        return result
    }

    // MARK: Writing

    /// Writes a WAV of whole-number samples (16 or 24 bits) or, with 32,
    /// floating-point ones.
    static func writeWAV(_ channels: [[Float]], sampleRate: Double, bitDepth: Int, to url: URL) throws {
        let name = url.lastPathComponent
        guard let buffer = buffer(channels, sampleRate: sampleRate) else {
            throw VoiceRenderError.cannotWrite("There is no sound to write to “\(name)”.")
        }
        let settings: [String: Any] = [
            AVFormatIDKey: kAudioFormatLinearPCM,
            AVSampleRateKey: sampleRate,
            AVNumberOfChannelsKey: channels.count,
            AVLinearPCMBitDepthKey: bitDepth,
            AVLinearPCMIsFloatKey: bitDepth == 32,
            AVLinearPCMIsBigEndianKey: false,
            AVLinearPCMIsNonInterleaved: false
        ]
        do {
            try autoreleasepool {
                let file = try AVAudioFile(forWriting: url, settings: settings,
                                           commonFormat: .pcmFormatFloat32, interleaved: false)
                try file.write(from: buffer)
                if #available(macOS 15.0, *) { file.close() }
            }
        } catch {
            throw VoiceRenderError.cannotWrite("“\(name)” could not be written: \(error.localizedDescription)")
        }
    }
}
