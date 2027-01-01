// SvaraVoiceCore.swift
//
// svara-TTS v1 on Apple Silicon: text in one of 19 Indian languages → 24 kHz speech.
// A Llama-3.2-3B language model (MLXLLM) writes SNAC codec tokens; the SNAC decoder turns them
// into a waveform.
//
// Portions adapted from mlx-audio-swift, © 2025 Prince Canuma, MIT License.

#if arch(arm64)
import Foundation
import MLX
import MLXRandom

public actor SvaraVoiceCore {
    private var speech: SvaraSpeechModel?
    private var codec: SvaraSNACDecoder?
    private var loadedWeights: URL?
    private var loadedCodec: URL?

    /// Touches no MLX state, so a core can be made in a process that has no Metal library.
    public init() {}

    /// Speaks `text` in `voice` and returns mono samples in -1…1.
    ///
    /// Loads lazily on first use (and reloads if a directory changes).
    /// `text` may end with an emotion tag such as "<sad>". `voice` e.g. "Malayalam (Female)".
    /// With a `seed` the same line gives the same audio every time.
    public func speak(
        text: String, voice: String, seed: UInt64?, weightsDirectory: URL, codecDirectory: URL
    ) async throws -> (samples: [Float], sampleRate: Int) {
        let result = try synthesize(
            text: text, voice: voice, seed: seed, weightsDirectory: weightsDirectory,
            codecDirectory: codecDirectory)
        return (result.samples, result.sampleRate)
    }

    /// Drops the models so memory is returned.
    public func unload() {
        let hadModels = speech != nil || codec != nil
        speech = nil
        codec = nil
        loadedWeights = nil
        loadedCodec = nil
        if hadModels { GPU.clearCache() }
    }

    // MARK: - Internals

    struct SvaraSegmentReport {
        let text: String
        let promptTokens: [Int]
        let generatedTokens: Int
        let frames: Int
        let reachedEnd: Bool
        let generationSeconds: Double
        let decodeSeconds: Double
    }

    struct SvaraSynthesis {
        let samples: [Float]
        let sampleRate: Int
        let segments: [SvaraSegmentReport]
    }

    /// Tokens allowed for one piece of text: the reference's 80 per text token and floor of 1,200,
    /// capped at about 30 s of audio (82 tokens a second) so a line that never ends cannot run on.
    static func maxTokens(textTokens: Int) -> Int {
        min(max(1200, 80 * textTokens), 2520)
    }

    private func loadIfNeeded(weightsDirectory: URL, codecDirectory: URL) throws
        -> (SvaraSpeechModel, SvaraSNACDecoder)
    {
        let weights = weightsDirectory.standardizedFileURL
        let codecURL = codecDirectory.standardizedFileURL
        if loadedWeights != weights {
            speech = nil
            loadedWeights = nil
            GPU.clearCache()
        }
        if loadedCodec != codecURL {
            codec = nil
            loadedCodec = nil
        }
        let speechModel: SvaraSpeechModel
        if let speech {
            speechModel = speech
        } else {
            speechModel = try SvaraSpeechModel(directory: weights)
            speech = speechModel
            loadedWeights = weights
        }
        let decoder: SvaraSNACDecoder
        if let codec {
            decoder = codec
        } else {
            decoder = try SvaraSNACDecoder(directory: codecURL)
            codec = decoder
            loadedCodec = codecURL
        }
        return (speechModel, decoder)
    }

    func synthesize(
        text: String, voice: String, seed: UInt64?, weightsDirectory: URL, codecDirectory: URL,
        sampling: SvaraSampling = SvaraSampling()
    ) throws -> SvaraSynthesis {
        let pieces = SvaraTextSegmenter.segments(for: text)
        guard !pieces.isEmpty else { throw SvaraSpeechError.emptyText }
        let (speechModel, decoder) = try loadIfNeeded(
            weightsDirectory: weightsDirectory, codecDirectory: codecDirectory)

        var random = SvaraRandom(seed: seed)
        var noiseKey = MLXRandom.key(random.next())
        var samples: [Float] = []
        var reports: [SvaraSegmentReport] = []

        for piece in pieces {
            try Task.checkCancellation()
            let prompt = speechModel.promptTokens(text: piece, voice: voice)
            let limit = Self.maxTokens(textTokens: speechModel.textTokens(piece).count)
            let started = Date()
            let (tokens, reachedEnd) = speechModel.generate(
                prompt: prompt, maxTokens: limit, sampling: sampling, random: &random)
            try Task.checkCancellation()
            let generated = Date()
            let layers = SvaraSpeechModel.codeLayers(from: tokens)
            let (use, next) = MLXRandom.split(key: noiseKey)
            noiseKey = next
            if !layers[0].isEmpty {
                samples.append(contentsOf: decoder.decode(layers: layers, noiseKey: use))
            }
            GPU.clearCache()
            reports.append(
                SvaraSegmentReport(
                    text: piece, promptTokens: prompt, generatedTokens: tokens.count,
                    frames: layers[0].count, reachedEnd: reachedEnd,
                    generationSeconds: generated.timeIntervalSince(started),
                    decodeSeconds: Date().timeIntervalSince(generated)))
        }
        guard !samples.isEmpty else { throw SvaraSpeechError.noAudio }
        return SvaraSynthesis(samples: samples, sampleRate: decoder.sampleRate, segments: reports)
    }

    /// Decodes a flat list of codec codes (seven per frame, the audio-token base already removed) —
    /// used to check the decoder against the Python reference.
    func decodeCodes(_ codes: [Int], seed: UInt64?, codecDirectory: URL) throws -> (samples: [Float], sampleRate: Int) {
        let decoder = try SvaraSNACDecoder(directory: codecDirectory)
        var random = SvaraRandom(seed: seed)
        let layers = SvaraSpeechModel.codeLayers(from: codes.map { $0 + SvaraTokens.audioBase })
        return (decoder.decode(layers: layers, noiseKey: MLXRandom.key(random.next())), decoder.sampleRate)
    }
}
#endif
