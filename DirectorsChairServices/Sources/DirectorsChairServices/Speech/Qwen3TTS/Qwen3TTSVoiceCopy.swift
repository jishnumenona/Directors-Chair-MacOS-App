// Qwen3-TTS Base: copying a voice from a reference take (in-context voice cloning).
// The talker is shown the reference's words and its codec codes, then continues with new words.
// Portions adapted from mlx-audio-swift, © 2025 Prince Canuma, MIT License.

#if arch(arm64)
import Foundation
import MLX
import MLXNN

/// What the model keeps of a reference take.
struct Qwen3TTSReference {
    /// `[frames][numCodeGroups]` codec codes of the take.
    let codes: [[Int32]]
    /// `[1, hidden]` voice vector of the take.
    let speaker: MLXArray
}

extension Qwen3TTSModel {
    /// Longer references are cut here: they slow every line down and drift more.
    static let maxReferenceSeconds = 15.0
    static let minReferenceSeconds = 0.5
    /// The copying path repeats itself (and runs on) below this; the reference uses the same floor.
    static let copyRepetitionPenalty: Float = 1.5
    /// The repetition penalty looks at this many of the latest frames (about five seconds).
    static let copyPenaltyWindow = 64

    // MARK: - Reference take

    /// Brings a mono take to the model's sample rate and the allowed length.
    func conditionedReference(samples: [Float], sampleRate: Int) throws -> [Float] {
        guard sampleRate > 0 else { throw Qwen3TTSError.reference("no sample rate") }
        guard samples.allSatisfy(\.isFinite) else { throw Qwen3TTSError.reference("it holds invalid samples") }
        // Cut before resampling, so a long file costs nothing extra.
        let kept = Array(samples.prefix(Int(Self.maxReferenceSeconds * Double(sampleRate))))
        let resampled = Qwen3TTSResampler.resample(kept, from: sampleRate, to: self.sampleRate)
        guard Double(resampled.count) >= Self.minReferenceSeconds * Double(self.sampleRate) else {
            throw Qwen3TTSError.reference("it is shorter than half a second")
        }
        return resampled
    }

    /// Codec codes and voice vector of a reference take (remembered for the next line).
    func reference(samples: [Float], sampleRate: Int) throws -> Qwen3TTSReference {
        guard let speakerEncoder, let speechEncoder else {
            throw Qwen3TTSError.wrongModel(
                "this folder holds the voice-design model; copying a voice needs the Base model."
            )
        }
        var hasher = Hasher()
        hasher.combine(sampleRate)
        samples.withUnsafeBytes { hasher.combine(bytes: $0) }
        let key = hasher.finalize()
        if let cached = referenceCache, cached.key == key {
            return cached.reference
        }

        let audio = try conditionedReference(samples: samples, sampleRate: sampleRate)
        let reference = Qwen3TTSReference(
            codes: speechEncoder.encode(samples: audio),
            speaker: speakerEncoder.embedding(samples: audio)
        )
        guard !reference.codes.isEmpty else { throw Qwen3TTSError.reference("it is too short") }
        referenceCache = (key, reference)
        return reference
    }

    /// The voice vector of a take: what the copying model hears as "who is speaking".
    func voiceVector(samples: [Float], sampleRate: Int) throws -> [Float] {
        guard let speakerEncoder else {
            throw Qwen3TTSError.wrongModel("this folder holds the voice-design model; a voice vector needs the Base model.")
        }
        let audio = try conditionedReference(samples: samples, sampleRate: sampleRate)
        return speakerEncoder.embedding(samples: audio).asArray(Float.self)
    }

    // MARK: - Prompt

    /// Qwen's in-context layout (the reference's `generate_icl_prompt`):
    ///
    ///     [instruct] [<|im_start|>assistant\n] [tts_pad×(k-1), tts_bos] + codec prefix (… voice vector, pad)
    ///     [reference words, new words, tts_eos] + codec_pad
    ///     [tts_pad] + (codec_bos, reference codes)
    ///
    /// `instruct` is not part of the reference layout: when given, it is embedded as a user turn
    /// and placed in front, the way the voice-design model takes its description.
    func prepareCopyPrompt(
        text: String, language: String, referenceText: String, reference: Qwen3TTSReference, instruct: String?
    ) throws -> Prompt {
        let talkerConfig = config.talker
        let referenceIds = tokenizer.encode(
            text: "<|im_start|>assistant\n\(referenceText)<|im_end|>\n", addSpecialTokens: false
        )
        // 3 role tokens + words + 2 trailing tokens (<|im_end|>\n).
        guard referenceIds.count > 5 else { throw Qwen3TTSError.reference("its words are missing") }
        let targetIds = tokenizer.encode(
            text: "<|im_start|>assistant\n\(text)<|im_end|>\n<|im_start|>assistant\n", addSpecialTokens: false
        )
        guard targetIds.count > 8 else { throw Qwen3TTSError.emptyText }

        let ttsEmbeds = talker.embedText([config.ttsBosTokenId, config.ttsEosTokenId, config.ttsPadTokenId])
        let ttsBosEmbed = ttsEmbeds[0..., 0 ..< 1, 0...]
        let ttsEosEmbed = ttsEmbeds[0..., 1 ..< 2, 0...]
        let ttsPadEmbed = ttsEmbeds[0..., 2 ..< 3, 0...]

        // Reference words then new words, over codec_pad.
        let wordIds = Array(referenceIds[3 ..< (referenceIds.count - 2)])
            + Array(targetIds[3 ..< (targetIds.count - 5)])
        let codecSuffix = talker.embedCodec([talkerConfig.codecPadId, talkerConfig.codecBosId])
        let codecPadEmbed = codecSuffix[0..., 0 ..< 1, 0...]
        let codecBosEmbed = codecSuffix[0..., 1 ..< 2, 0...]
        let words = concatenated([talker.embedText(wordIds), ttsEosEmbed], axis: 1) + codecPadEmbed

        // codec_bos then the reference frames (each the sum of its code-group embeddings), over tts_pad.
        let frames = reference.codes.count
        func group(_ index: Int) -> MLXArray {
            MLXArray(reference.codes.map { $0[index] }).reshaped(1, frames)
        }
        var referenceEmbed = talker.codecEmbedding(group(0))
        for index in 1 ..< talkerConfig.numCodeGroups {
            referenceEmbed = referenceEmbed + talker.codePredictor.codecEmbedding[index - 1](group(index))
        }
        let spoken = concatenated([codecBosEmbed, referenceEmbed], axis: 1) + ttsPadEmbed

        // Codec prefix: language, the voice vector, pad, bos.
        let languageKey = language.trimmingCharacters(in: .whitespaces).lowercased()
        let codecPrefill: [Int]
        if languageKey != "auto", !languageKey.isEmpty, let languageId = talkerConfig.codecLanguageId[languageKey] {
            codecPrefill = [
                talkerConfig.codecThinkId, talkerConfig.codecThinkBosId, languageId, talkerConfig.codecThinkEosId,
            ]
        } else {
            codecPrefill = [talkerConfig.codecNothinkId, talkerConfig.codecThinkBosId, talkerConfig.codecThinkEosId]
        }
        let prefillEmbed = talker.embedCodec(codecPrefill)
        let codecEmbed = concatenated(
            [prefillEmbed, reference.speaker.asType(prefillEmbed.dtype).reshaped(1, 1, -1), codecSuffix], axis: 1
        )
        let padCount = codecEmbed.dim(1) - 2
        let padEmbeds = broadcast(ttsPadEmbed, to: [1, padCount, ttsPadEmbed.dim(-1)])
        let prefix = concatenated([padEmbeds, ttsBosEmbed], axis: 1) + codecEmbed[0..., ..<(-1), 0...]

        var parts = [MLXArray]()
        if let instruct, !instruct.isEmpty {
            parts.append(talker.embedText(
                tokenizer.encode(text: "<|im_start|>user\n\(instruct)<|im_end|>\n", addSpecialTokens: false)
            ))
        }
        parts.append(talker.embedText(Array(targetIds[..<3])))
        parts.append(prefix)
        parts.append(words)
        parts.append(spoken)

        return Prompt(
            inputEmbeds: concatenated(parts, axis: 1),
            ttsPadEmbed: ttsPadEmbed,
            textTokenCount: targetIds.count - 8
        )
    }

    // MARK: - Generation

    /// Speaks `text` in the voice of the reference take; returns only the new speech.
    func copyVoice(
        text: String, language: String, referenceSamples: [Float], referenceSampleRate: Int,
        referenceText: String, instruct: String?, seed: UInt64?
    ) throws -> [Float] {
        let reference = try reference(samples: referenceSamples, sampleRate: referenceSampleRate)
        let prompt = try prepareCopyPrompt(
            text: text, language: language, referenceText: referenceText, reference: reference, instruct: instruct
        )
        // Runaway guard, as in the reference: about half a second per text token.
        let generated = try generateCodes(
            prompt: prompt, seed: seed,
            maxFrames: min(Self.maxFrames, max(75, prompt.textTokenCount * 6)),
            repetitionPenalty: max(sampling.repetitionPenalty, Self.copyRepetitionPenalty),
            penaltyWindow: Self.copyPenaltyWindow
        )
        try Task.checkCancellation()

        // The decoder is given the reference frames as lead-in, so the new speech starts from the
        // same acoustic state as in the reference implementation; their audio is then dropped.
        let samples = try decode(codes: reference.codes + generated)
        return Array(samples.dropFirst(reference.codes.count * decodeUpsampleRate))
    }
}

// MARK: - Resampling

/// Band-limited (Hann-windowed sinc) sample-rate conversion for mono audio.
enum Qwen3TTSResampler {
    static func resample(_ samples: [Float], from sourceRate: Int, to targetRate: Int) -> [Float] {
        guard sourceRate != targetRate, sourceRate > 0, targetRate > 0, !samples.isEmpty else { return samples }

        func gcd(_ a: Int, _ b: Int) -> Int { b == 0 ? a : gcd(b, a % b) }
        let divisor = gcd(sourceRate, targetRate)
        let up = targetRate / divisor
        let down = sourceRate / divisor

        // Cut-off at the lower of the two Nyquist rates, 16 zero crossings either side.
        let cutoff = min(1.0, Double(targetRate) / Double(sourceRate))
        let halfWidth = 16.0 / cutoff
        let reach = Int(halfWidth.rounded(.up))
        let tapCount = 2 * reach

        // One filter per fractional position (output sample m sits at input position m·down / up).
        var filters = [Float](repeating: 0, count: up * tapCount)
        for phase in 0 ..< up {
            let fraction = Double(phase) / Double(up)
            var taps = [Double](repeating: 0, count: tapCount)
            for tap in 0 ..< tapCount {
                let distance = Double(tap - reach + 1) - fraction
                guard abs(distance) < halfWidth else { continue }
                let x = Double.pi * cutoff * distance
                let sinc = abs(x) < 1e-12 ? 1.0 : sin(x) / x
                taps[tap] = cutoff * sinc * 0.5 * (1 + cos(Double.pi * distance / halfWidth))
            }
            let gain = taps.reduce(0, +)
            for tap in 0 ..< tapCount {
                filters[phase * tapCount + tap] = Float(taps[tap] / gain)
            }
        }

        let outputCount = Int((Double(samples.count) * Double(up) / Double(down)).rounded())
        var output = [Float](repeating: 0, count: outputCount)
        samples.withUnsafeBufferPointer { input in
            filters.withUnsafeBufferPointer { filters in
                for index in 0 ..< outputCount {
                    let position = index * down
                    let first = position / up - reach + 1
                    let filter = (position % up) * tapCount
                    var sum: Float = 0
                    for tap in max(0, -first) ..< min(tapCount, input.count - first) {
                        sum += input[first + tap] * filters[filter + tap]
                    }
                    output[index] = sum
                }
            }
        }
        return output
    }
}
#endif
