// Qwen3-TTS (VoiceDesign and Base): loading, prompt assembly, sampling and the generation loop.
// The voice-copying prompt of the Base model lives in Qwen3TTSVoiceCopy.swift.
// Portions adapted from mlx-audio-swift, © 2025 Prince Canuma, MIT License.

#if arch(arm64)
import Foundation
import MLX
import MLXNN
import MLXRandom
import Tokenizers

final class Qwen3TTSModel {
    let config: Qwen3TTSModelConfig
    /// Read from `config.json`: a model either designs voices or copies them.
    let kind: Qwen3TTSModelKind
    let sampling: Qwen3TTSSamplingConfig
    let talker: Qwen3TTSTalker
    let speechDecoder: Qwen3TTSSpeechDecoder
    let decodeUpsampleRate: Int
    let sampleRate: Int
    let tokenizer: any Tokenizer
    /// Present on the voice-copying model only.
    let speakerEncoder: Qwen3TTSSpeakerEncoder?
    let speechEncoder: Qwen3TTSSpeechEncoder?
    /// The last reference take that was analysed (takes are reused line after line).
    var referenceCache: (key: Int, reference: Qwen3TTSReference)?

    /// Hard ceiling on generated codec frames (12.5 per second → about 2.7 minutes).
    static let maxFrames = 2048

    // MARK: - Loading

    init(directory: URL) throws {
        let fm = FileManager.default
        func data(_ path: String) throws -> Data {
            guard let data = try? Data(contentsOf: directory.appendingPathComponent(path)) else {
                throw Qwen3TTSError.missingFile(path)
            }
            return data
        }

        let config = try JSONDecoder().decode(Qwen3TTSModelConfig.self, from: data("config.json"))
        self.config = config
        kind = config.kind
        if let samplingData = try? data("generation_config.json"),
           let sampling = try? JSONDecoder().decode(Qwen3TTSSamplingConfig.self, from: samplingData) {
            self.sampling = sampling
        } else {
            self.sampling = Qwen3TTSSamplingConfig()
        }

        tokenizer = try Qwen3TTSTextTokenizer.load(from: directory)

        // Talker weights (and, on the voice-copying model, the speaker encoder beside them).
        var talkerWeights = [String: MLXArray]()
        var speakerWeights = [String: MLXArray]()
        let files = (try? fm.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil)) ?? []
        let weightFiles = files.filter { $0.pathExtension == "safetensors" }
        guard !weightFiles.isEmpty else { throw Qwen3TTSError.missingFile("model.safetensors") }
        for file in weightFiles {
            for (key, value) in try MLX.loadArrays(url: file) {
                if key.hasPrefix("talker.") {
                    talkerWeights[String(key.dropFirst("talker.".count))] = value
                } else if key.hasPrefix("speaker_encoder.") {
                    speakerWeights[key] = value
                }
            }
        }
        guard !talkerWeights.isEmpty else {
            throw Qwen3TTSError.unsupportedModel("no talker weights in model.safetensors")
        }

        let talker = Qwen3TTSTalker(config: config.talker)
        // Quantized checkpoints store packed weights plus `.scales` / `.biases` companions:
        // swap exactly those layers for their quantized counterparts before loading.
        if talkerWeights.keys.contains(where: { $0.hasSuffix(".scales") }) {
            let groupSize = config.quantization?.groupSize ?? 64
            let bits = config.quantization?.bits ?? 8
            let mode: QuantizationMode = config.quantization?.mode == "mxfp4" ? .mxfp4 : .affine
            quantize(model: talker, filter: { path, _ in
                talkerWeights["\(path).scales"] != nil ? (groupSize: groupSize, bits: bits, mode: mode) : nil
            })
        }
        try talker.update(parameters: ModuleParameters.unflattened(talkerWeights), verify: .all)
        eval(talker.parameters())
        self.talker = talker

        if kind == .voiceCopy {
            guard let speakerConfig = config.speakerEncoder, !speakerWeights.isEmpty else {
                throw Qwen3TTSError.unsupportedModel("the voice-copying model has no speaker encoder")
            }
            guard speakerConfig.encDim == config.talker.hiddenSize else {
                throw Qwen3TTSError.unsupportedModel("speaker encoder size does not match the talker")
            }
            let speakerEncoder = Qwen3TTSSpeakerEncoder(config: speakerConfig)
            try speakerEncoder.update(
                parameters: ModuleParameters.unflattened(Qwen3TTSSpeakerEncoder.sanitize(weights: speakerWeights)),
                verify: .all
            )
            eval(speakerEncoder.parameters())
            self.speakerEncoder = speakerEncoder
        } else {
            speakerEncoder = nil
        }

        // Speech tokenizer (the decoder always; the encoder on the voice-copying model).
        let speechDirectory = directory.appendingPathComponent("speech_tokenizer")
        var speechConfig = Qwen3TTSSpeechTokenizerConfig()
        if let speechData = try? data("speech_tokenizer/config.json") {
            speechConfig = try JSONDecoder().decode(Qwen3TTSSpeechTokenizerConfig.self, from: speechData)
        }
        var speechWeights = [String: MLXArray]()
        let speechFiles = ((try? fm.contentsOfDirectory(at: speechDirectory, includingPropertiesForKeys: nil)) ?? [])
            .filter { $0.pathExtension == "safetensors" }
        guard !speechFiles.isEmpty else { throw Qwen3TTSError.missingFile("speech_tokenizer/model.safetensors") }
        for file in speechFiles {
            speechWeights.merge(try MLX.loadArrays(url: file)) { _, new in new }
        }
        let speechDecoder = Qwen3TTSSpeechDecoder(config: speechConfig.decoder)
        try speechDecoder.update(
            parameters: ModuleParameters.unflattened(Qwen3TTSSpeechDecoder.sanitize(weights: speechWeights)),
            verify: .all
        )
        eval(speechDecoder.parameters())
        self.speechDecoder = speechDecoder
        decodeUpsampleRate = speechConfig.decodeUpsampleRate
        sampleRate = speechConfig.outputSampleRate

        if kind == .voiceCopy {
            guard let encoderConfig = speechConfig.encoder else {
                throw Qwen3TTSError.unsupportedModel("the voice-copying model has no speech tokenizer encoder")
            }
            let codeGroups = min(speechConfig.encoderValidNumQuantizers, config.talker.numCodeGroups)
            guard codeGroups == config.talker.numCodeGroups else {
                throw Qwen3TTSError.unsupportedModel("speech tokenizer encoder has too few codebooks")
            }
            let speechEncoder = try Qwen3TTSSpeechEncoder(config: encoderConfig, codeGroups: codeGroups)
            try speechEncoder.update(
                parameters: ModuleParameters.unflattened(Qwen3TTSSpeechEncoder.sanitize(
                    weights: speechWeights, stageCount: encoderConfig.upsamplingRatios.count, codeGroups: codeGroups
                )),
                verify: .all
            )
            eval(speechEncoder.parameters())
            self.speechEncoder = speechEncoder
        } else {
            speechEncoder = nil
        }
    }

    // MARK: - Prompt

    struct Prompt {
        /// `[1, n, hidden]` prefill: instruct, role, codec prefix, then all text paired with codec_pad.
        let inputEmbeds: MLXArray
        /// `[1, 1, hidden]` text-side embedding added to every generated frame.
        let ttsPadEmbed: MLXArray
        let textTokenCount: Int
    }

    /// Token ids of the three text segments, exposed for parity checks against the reference.
    func promptTokenIds(text: String, instruct: String) -> (chat: [Int], instruct: [Int]) {
        let chat = tokenizer.encode(
            text: "<|im_start|>assistant\n\(text)<|im_end|>\n<|im_start|>assistant\n", addSpecialTokens: false
        )
        let instructIds = instruct.isEmpty
            ? []
            : tokenizer.encode(text: "<|im_start|>user\n\(instruct)<|im_end|>\n", addSpecialTokens: false)
        return (chat, instructIds)
    }

    /// Qwen's VoiceDesign layout with the whole text prefilled (upstream PR #270):
    ///
    ///     [instruct] [<|im_start|>assistant\n] [tts_pad×(k-1), tts_bos] + codec prefix
    ///     [text…, tts_eos] + codec_pad     [tts_pad + codec_bos]
    func preparePrompt(text: String, language: String, instruct: String) throws -> Prompt {
        let talkerConfig = config.talker
        let ids = promptTokenIds(text: text, instruct: instruct)
        // 3 role tokens + text + 5 trailing tokens (<|im_end|>\n<|im_start|>assistant\n).
        guard ids.chat.count > 8 else { throw Qwen3TTSError.emptyText }

        let textEmbed = talker.embedText(ids.chat)
        let ttsEmbeds = talker.embedText([config.ttsBosTokenId, config.ttsEosTokenId, config.ttsPadTokenId])
        let ttsBosEmbed = ttsEmbeds[0..., 0 ..< 1, 0...]
        let ttsEosEmbed = ttsEmbeds[0..., 1 ..< 2, 0...]
        let ttsPadEmbed = ttsEmbeds[0..., 2 ..< 3, 0...]

        let languageKey = language.trimmingCharacters(in: .whitespaces).lowercased()
        let codecPrefill: [Int]
        if languageKey != "auto", !languageKey.isEmpty, let languageId = talkerConfig.codecLanguageId[languageKey] {
            codecPrefill = [
                talkerConfig.codecThinkId, talkerConfig.codecThinkBosId, languageId, talkerConfig.codecThinkEosId,
            ]
        } else {
            codecPrefill = [talkerConfig.codecNothinkId, talkerConfig.codecThinkBosId, talkerConfig.codecThinkEosId]
        }
        let codecSuffix = talker.embedCodec([talkerConfig.codecPadId, talkerConfig.codecBosId])
        let codecEmbed = concatenated([talker.embedCodec(codecPrefill), codecSuffix], axis: 1)

        let roleEmbed = textEmbed[0..., ..<3, 0...]
        let padCount = codecEmbed.dim(1) - 2
        let padEmbeds = broadcast(ttsPadEmbed, to: [1, padCount, ttsPadEmbed.dim(-1)])
        let combined = concatenated([padEmbeds, ttsBosEmbed], axis: 1) + codecEmbed[0..., ..<(-1), 0...]

        var parts = [MLXArray]()
        if !ids.instruct.isEmpty {
            parts.append(talker.embedText(ids.instruct))
        }
        parts.append(roleEmbed)
        parts.append(combined)
        let textAll = concatenated([textEmbed[0..., 3 ..< (ids.chat.count - 5), 0...], ttsEosEmbed], axis: 1)
        parts.append(textAll + codecSuffix[0..., 0 ..< 1, 0...])
        parts.append(ttsPadEmbed + codecSuffix[0..., 1 ..< 2, 0...])

        return Prompt(
            inputEmbeds: concatenated(parts, axis: 1),
            ttsPadEmbed: ttsPadEmbed,
            textTokenCount: ids.chat.count - 8
        )
    }

    // MARK: - Sampling

    /// Samples one token from the last position of `logits` (`[1, n, vocab]`) → `[1, 1]` Int32.
    private func sampleToken(
        _ logits: MLXArray,
        temperature: Float,
        topK: Int,
        additiveMask: MLXArray? = nil,
        repetitionPenalty: Float = 1.0,
        generatedTokens: [Int] = [],
        eosTokenId: Int? = nil
    ) -> MLXArray {
        var values = logits[0..., (-1)..., 0...].squeezed(axis: 1).asType(.float32)
        if let additiveMask {
            values = values + additiveMask
        }

        if repetitionPenalty != 1.0, !generatedTokens.isEmpty {
            let unique = Array(Set(generatedTokens)).sorted()
            let tokenIds = MLXArray(unique.map { Int32($0) }).reshaped(1, -1)
            let selected = takeAlong(values, tokenIds, axis: -1)
            let penalized = which(selected .< 0, selected * repetitionPenalty, selected / repetitionPenalty)
            values = putAlong(values, tokenIds, values: penalized, axis: -1)
        }

        if temperature <= 0 {
            return argMax(values, axis: -1, keepDims: true).asType(.int32)
        }

        let vocabSize = values.dim(-1)
        var filtered = values
        if topK > 0, topK < vocabSize {
            let threshold = sorted(values, axis: -1)[0..., (vocabSize - topK) ..< (vocabSize - topK + 1)]
            filtered = which(values .< threshold, MLXArray(-Float.infinity), values)
        }
        // Keep end-of-speech reachable even when top-k would drop it.
        if let eosTokenId, eosTokenId >= 0, eosTokenId < vocabSize {
            let eosIndex = MLXArray([Int32(eosTokenId)]).reshaped(1, 1)
            filtered = putAlong(filtered, eosIndex, values: takeAlong(values, eosIndex, axis: -1), axis: -1)
        }

        return MLXRandom.categorical(filtered / temperature).reshaped(1, 1).asType(.int32)
    }

    // MARK: - Generation

    /// Generates codec frames for `text`; returns `[frames][numCodeGroups]` code ids.
    func generateCodes(text: String, language: String, instruct: String, seed: UInt64?) throws -> [[Int32]] {
        guard kind == .voiceDesign else {
            throw Qwen3TTSError.wrongModel(
                "this folder holds the voice-copying model; it needs a reference take, not a voice description."
            )
        }
        let prompt = try preparePrompt(text: text, language: language, instruct: instruct)
        // Runaway guard: speech rarely needs more than ~1 s per text token.
        return try generateCodes(
            prompt: prompt, seed: seed,
            maxFrames: min(Self.maxFrames, max(150, prompt.textTokenCount * 12)),
            repetitionPenalty: sampling.repetitionPenalty, penaltyWindow: nil
        )
    }

    /// The generation loop shared by both models: prefill `prompt`, then one codec frame per step
    /// until end-of-speech or `maxFrames`.
    ///
    /// - Parameter penaltyWindow: how many of the latest frames the repetition penalty looks at
    ///   (`nil` = all of them).
    func generateCodes(
        prompt: Prompt, seed: UInt64?, maxFrames: Int, repetitionPenalty: Float, penaltyWindow: Int?
    ) throws -> [[Int32]] {
        try generateCodes(
            prompt: prompt, seed: seed, maxFrames: maxFrames, repetitionPenalty: repetitionPenalty,
            penaltyWindow: penaltyWindow, minFrames: Self.minFrames(textTokens: prompt.textTokenCount)
        )
    }

    /// How many frames must be spoken before the model may end: one per text token, at least
    /// three, at most a second's worth (12). Copying a long reference take, the model sampled
    /// end-of-speech as its very first token for a one-word line ("Mine.", "Raining." on Echoes
    /// of Tomorrow, 28 Dec 2026), which left the line with no audio at all, every time.
    static func minFrames(textTokens: Int) -> Int {
        min(max(3, textTokens), 12)
    }

    func generateCodes(
        prompt: Prompt, seed: UInt64?, maxFrames: Int, repetitionPenalty: Float, penaltyWindow: Int?, minFrames: Int
    ) throws -> [[Int32]] {
        let talkerConfig = config.talker

        if let seed {
            MLXRandom.seed(seed)
        }

        let eosTokenId = talkerConfig.codecEosTokenId
        let vocabSize = talkerConfig.vocabSize

        // The upper 1024 ids are control tokens; only end-of-speech may be sampled.
        var maskValues = [Float](repeating: 0, count: vocabSize)
        for id in max(0, vocabSize - 1024) ..< vocabSize where id != eosTokenId {
            maskValues[id] = -Float.infinity
        }
        let controlMask = MLXArray(maskValues).reshaped(1, vocabSize)
        // The same mask with end-of-speech shut out too, for the first `minFrames` frames.
        maskValues[eosTokenId] = -Float.infinity
        let startMask = MLXArray(maskValues).reshaped(1, vocabSize)

        let cache = talker.makeCache()
        let codeCache = talker.codePredictor.makeCache()
        let codePredictor = talker.codePredictor
        var inputEmbeds = prompt.inputEmbeds
        var firstCodes = [Int]()
        var frames = [MLXArray]()

        for step in 0 ..< maxFrames {
            try Task.checkCancellation()
            let (logits, hidden) = talker(inputEmbeds, cache: cache)

            let nextToken = sampleToken(
                logits,
                temperature: sampling.temperature,
                topK: sampling.topK,
                additiveMask: step < minFrames ? startMask : controlMask,
                repetitionPenalty: repetitionPenalty,
                generatedTokens: penaltyWindow.map { Array(firstCodes.suffix($0)) } ?? firstCodes,
                eosTokenId: eosTokenId
            )

            // Remaining 15 code groups come from the code predictor, conditioned on the
            // talker's last hidden state and the codes sampled so far in this frame.
            var codeTokens = [nextToken]
            let firstEmbed = talker.codecEmbedding(nextToken)
            var codecEmbed = firstEmbed
            codeCache.forEach { $0.reset() }
            for codeIndex in 0 ..< talkerConfig.numCodeGroups - 1 {
                let codeInput: MLXArray
                if codeIndex == 0 {
                    codeInput = concatenated([hidden[0..., (-1)..., 0...], firstEmbed], axis: 1)
                } else {
                    codeInput = codePredictor.codecEmbedding[codeIndex - 1](codeTokens[codeIndex])
                }
                let codeLogits = codePredictor(codeInput, cache: codeCache, generationStep: codeIndex)
                let nextCode = sampleToken(
                    codeLogits, temperature: sampling.subtalkerTemperature, topK: sampling.subtalkerTopK
                )
                codeTokens.append(nextCode)
                codecEmbed = codecEmbed + codePredictor.codecEmbedding[codeIndex](nextCode)
            }

            let frame = concatenated(codeTokens, axis: 1)
            inputEmbeds = prompt.ttsPadEmbed + codecEmbed
            eval(inputEmbeds, frame)

            let tokenId = Int(nextToken.item(Int32.self))
            if tokenId == eosTokenId {
                break
            }
            firstCodes.append(tokenId)
            frames.append(frame)

            if step > 0, step % 50 == 0 {
                GPU.clearCache()
            }
        }

        guard !frames.isEmpty else { throw Qwen3TTSError.noAudio }
        let flat = concatenated(frames, axis: 0).asArray(Int32.self)
        let groups = talkerConfig.numCodeGroups
        return (0 ..< frames.count).map { Array(flat[($0 * groups) ..< (($0 + 1) * groups)]) }
    }

    /// Decodes `[frames][numCodeGroups]` codec codes to mono Float32 samples.
    func decode(codes: [[Int32]]) throws -> [Float] {
        guard let groups = codes.first?.count, groups > 0 else { throw Qwen3TTSError.noAudio }
        let array = MLXArray(codes.flatMap { $0 }, [1, codes.count, groups]).transposed(0, 2, 1)
        var audio = speechDecoder.decodeWaveform(array)
        let validLength = codes.count * decodeUpsampleRate
        if validLength < audio.dim(0) {
            audio = audio[..<validLength]
        }
        let samples = audio.asArray(Float.self)
        GPU.clearCache()
        return samples
    }
}
#endif
