// Qwen3-TTS (VoiceDesign) configuration.
// Portions adapted from mlx-audio-swift, © 2025 Prince Canuma, MIT License.

import Foundation

/// Reads a value with a fallback, so partially filled configs still decode.
private func qwen3TTSValue<T: Decodable, K: CodingKey>(
    _ container: KeyedDecodingContainer<K>, _ key: K, _ fallback: T
) -> T {
    ((try? container.decodeIfPresent(T.self, forKey: key)) ?? nil) ?? fallback
}

struct Qwen3TTSCodePredictorConfig: Decodable {
    var vocabSize = 2048
    var hiddenSize = 1024
    var intermediateSize = 3072
    var numHiddenLayers = 5
    var numAttentionHeads = 16
    var numKeyValueHeads = 8
    var headDim = 128
    var rmsNormEps: Float = 1e-6
    var ropeTheta: Float = 1_000_000
    var numCodeGroups = 16
    var attentionBias = false

    enum CodingKeys: String, CodingKey {
        case vocabSize = "vocab_size", hiddenSize = "hidden_size"
        case intermediateSize = "intermediate_size", numHiddenLayers = "num_hidden_layers"
        case numAttentionHeads = "num_attention_heads", numKeyValueHeads = "num_key_value_heads"
        case headDim = "head_dim", rmsNormEps = "rms_norm_eps", ropeTheta = "rope_theta"
        case numCodeGroups = "num_code_groups", attentionBias = "attention_bias"
    }

    init() {}

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        vocabSize = qwen3TTSValue(c, .vocabSize, vocabSize)
        hiddenSize = qwen3TTSValue(c, .hiddenSize, hiddenSize)
        intermediateSize = qwen3TTSValue(c, .intermediateSize, intermediateSize)
        numHiddenLayers = qwen3TTSValue(c, .numHiddenLayers, numHiddenLayers)
        numAttentionHeads = qwen3TTSValue(c, .numAttentionHeads, numAttentionHeads)
        numKeyValueHeads = qwen3TTSValue(c, .numKeyValueHeads, numKeyValueHeads)
        headDim = qwen3TTSValue(c, .headDim, hiddenSize / max(numAttentionHeads, 1))
        rmsNormEps = qwen3TTSValue(c, .rmsNormEps, rmsNormEps)
        ropeTheta = qwen3TTSValue(c, .ropeTheta, ropeTheta)
        numCodeGroups = qwen3TTSValue(c, .numCodeGroups, numCodeGroups)
        attentionBias = qwen3TTSValue(c, .attentionBias, attentionBias)
    }
}

struct Qwen3TTSTalkerConfig: Decodable {
    struct RopeScaling: Decodable {
        var mropeSection: [Int]?
        enum CodingKeys: String, CodingKey { case mropeSection = "mrope_section" }
    }

    var codePredictor = Qwen3TTSCodePredictorConfig()
    var vocabSize = 3072
    var hiddenSize = 2048
    var intermediateSize = 6144
    var numHiddenLayers = 28
    var numAttentionHeads = 16
    var numKeyValueHeads = 8
    var headDim = 128
    var rmsNormEps: Float = 1e-6
    var ropeTheta: Float = 1_000_000
    var mropeSection = [24, 20, 20]
    var attentionBias = false
    var numCodeGroups = 16
    var textHiddenSize = 2048
    var textVocabSize = 151_936
    var codecEosTokenId = 2150
    var codecThinkId = 2154
    var codecNothinkId = 2155
    var codecThinkBosId = 2156
    var codecThinkEosId = 2157
    var codecPadId = 2148
    var codecBosId = 2149
    var codecLanguageId: [String: Int] = [:]

    enum CodingKeys: String, CodingKey {
        case codePredictor = "code_predictor_config"
        case vocabSize = "vocab_size", hiddenSize = "hidden_size"
        case intermediateSize = "intermediate_size", numHiddenLayers = "num_hidden_layers"
        case numAttentionHeads = "num_attention_heads", numKeyValueHeads = "num_key_value_heads"
        case headDim = "head_dim", rmsNormEps = "rms_norm_eps", ropeTheta = "rope_theta"
        case ropeScaling = "rope_scaling", attentionBias = "attention_bias"
        case numCodeGroups = "num_code_groups", textHiddenSize = "text_hidden_size"
        case textVocabSize = "text_vocab_size", codecEosTokenId = "codec_eos_token_id"
        case codecThinkId = "codec_think_id", codecNothinkId = "codec_nothink_id"
        case codecThinkBosId = "codec_think_bos_id", codecThinkEosId = "codec_think_eos_id"
        case codecPadId = "codec_pad_id", codecBosId = "codec_bos_id"
        case codecLanguageId = "codec_language_id"
    }

    init() {}

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        codePredictor = qwen3TTSValue(c, .codePredictor, codePredictor)
        vocabSize = qwen3TTSValue(c, .vocabSize, vocabSize)
        hiddenSize = qwen3TTSValue(c, .hiddenSize, hiddenSize)
        intermediateSize = qwen3TTSValue(c, .intermediateSize, intermediateSize)
        numHiddenLayers = qwen3TTSValue(c, .numHiddenLayers, numHiddenLayers)
        numAttentionHeads = qwen3TTSValue(c, .numAttentionHeads, numAttentionHeads)
        numKeyValueHeads = qwen3TTSValue(c, .numKeyValueHeads, numKeyValueHeads)
        headDim = qwen3TTSValue(c, .headDim, hiddenSize / max(numAttentionHeads, 1))
        rmsNormEps = qwen3TTSValue(c, .rmsNormEps, rmsNormEps)
        ropeTheta = qwen3TTSValue(c, .ropeTheta, ropeTheta)
        if let scaling: RopeScaling = qwen3TTSValue(c, .ropeScaling, RopeScaling?.none),
           let section = scaling.mropeSection, section.count == 3 {
            mropeSection = section
        }
        attentionBias = qwen3TTSValue(c, .attentionBias, attentionBias)
        numCodeGroups = qwen3TTSValue(c, .numCodeGroups, numCodeGroups)
        textHiddenSize = qwen3TTSValue(c, .textHiddenSize, textHiddenSize)
        textVocabSize = qwen3TTSValue(c, .textVocabSize, textVocabSize)
        codecEosTokenId = qwen3TTSValue(c, .codecEosTokenId, codecEosTokenId)
        codecThinkId = qwen3TTSValue(c, .codecThinkId, codecThinkId)
        codecNothinkId = qwen3TTSValue(c, .codecNothinkId, codecNothinkId)
        codecThinkBosId = qwen3TTSValue(c, .codecThinkBosId, codecThinkBosId)
        codecThinkEosId = qwen3TTSValue(c, .codecThinkEosId, codecThinkEosId)
        codecPadId = qwen3TTSValue(c, .codecPadId, codecPadId)
        codecBosId = qwen3TTSValue(c, .codecBosId, codecBosId)
        codecLanguageId = qwen3TTSValue(c, .codecLanguageId, codecLanguageId)
    }
}

struct Qwen3TTSQuantizationConfig: Decodable {
    var groupSize = 64
    var bits = 8
    var mode: String?

    enum CodingKeys: String, CodingKey {
        case groupSize = "group_size", bits, mode
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        groupSize = qwen3TTSValue(c, .groupSize, groupSize)
        bits = qwen3TTSValue(c, .bits, bits)
        mode = qwen3TTSValue(c, .mode, String?.none)
    }
}

struct Qwen3TTSModelConfig: Decodable {
    var talker = Qwen3TTSTalkerConfig()
    var quantization: Qwen3TTSQuantizationConfig?
    var ttsModelType = "voice_design"
    var ttsBosTokenId = 151_672
    var ttsEosTokenId = 151_673
    var ttsPadTokenId = 151_671
    var sampleRate = 24_000

    enum CodingKeys: String, CodingKey {
        case talker = "talker_config", quantization
        case ttsModelType = "tts_model_type"
        case ttsBosTokenId = "tts_bos_token_id", ttsEosTokenId = "tts_eos_token_id"
        case ttsPadTokenId = "tts_pad_token_id", sampleRate = "sample_rate"
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        talker = qwen3TTSValue(c, .talker, talker)
        quantization = qwen3TTSValue(c, .quantization, Qwen3TTSQuantizationConfig?.none)
        ttsModelType = qwen3TTSValue(c, .ttsModelType, ttsModelType)
        ttsBosTokenId = qwen3TTSValue(c, .ttsBosTokenId, ttsBosTokenId)
        ttsEosTokenId = qwen3TTSValue(c, .ttsEosTokenId, ttsEosTokenId)
        ttsPadTokenId = qwen3TTSValue(c, .ttsPadTokenId, ttsPadTokenId)
        sampleRate = qwen3TTSValue(c, .sampleRate, sampleRate)
    }
}

struct Qwen3TTSSpeechDecoderConfig: Decodable {
    var latentDim = 1024
    var codebookDim = 512
    var codebookSize = 2048
    var decoderDim = 1536
    var hiddenSize = 512
    var intermediateSize = 1024
    var layerScaleInitialScale: Float = 0.01
    var headDim = 64
    var numAttentionHeads = 16
    var numHiddenLayers = 8
    var numKeyValueHeads = 16
    var numQuantizers = 16
    var numSemanticQuantizers = 1
    var rmsNormEps: Float = 1e-5
    var ropeTheta: Float = 10_000
    var slidingWindow = 72
    var upsampleRates = [8, 5, 4, 3]
    var upsamplingRatios = [2, 2]
    var attentionBias = false

    enum CodingKeys: String, CodingKey {
        case latentDim = "latent_dim", codebookDim = "codebook_dim", codebookSize = "codebook_size"
        case decoderDim = "decoder_dim", hiddenSize = "hidden_size"
        case intermediateSize = "intermediate_size"
        case layerScaleInitialScale = "layer_scale_initial_scale", headDim = "head_dim"
        case numAttentionHeads = "num_attention_heads", numHiddenLayers = "num_hidden_layers"
        case numKeyValueHeads = "num_key_value_heads", numQuantizers = "num_quantizers"
        case numSemanticQuantizers = "num_semantic_quantizers", rmsNormEps = "rms_norm_eps"
        case ropeTheta = "rope_theta", slidingWindow = "sliding_window"
        case upsampleRates = "upsample_rates", upsamplingRatios = "upsampling_ratios"
        case attentionBias = "attention_bias"
    }

    init() {}

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        latentDim = qwen3TTSValue(c, .latentDim, latentDim)
        codebookDim = qwen3TTSValue(c, .codebookDim, codebookDim)
        codebookSize = qwen3TTSValue(c, .codebookSize, codebookSize)
        decoderDim = qwen3TTSValue(c, .decoderDim, decoderDim)
        hiddenSize = qwen3TTSValue(c, .hiddenSize, hiddenSize)
        intermediateSize = qwen3TTSValue(c, .intermediateSize, intermediateSize)
        layerScaleInitialScale = qwen3TTSValue(c, .layerScaleInitialScale, layerScaleInitialScale)
        headDim = qwen3TTSValue(c, .headDim, headDim)
        numAttentionHeads = qwen3TTSValue(c, .numAttentionHeads, numAttentionHeads)
        numHiddenLayers = qwen3TTSValue(c, .numHiddenLayers, numHiddenLayers)
        numKeyValueHeads = qwen3TTSValue(c, .numKeyValueHeads, numKeyValueHeads)
        numQuantizers = qwen3TTSValue(c, .numQuantizers, numQuantizers)
        numSemanticQuantizers = qwen3TTSValue(c, .numSemanticQuantizers, numSemanticQuantizers)
        rmsNormEps = qwen3TTSValue(c, .rmsNormEps, rmsNormEps)
        ropeTheta = qwen3TTSValue(c, .ropeTheta, ropeTheta)
        slidingWindow = qwen3TTSValue(c, .slidingWindow, slidingWindow)
        upsampleRates = qwen3TTSValue(c, .upsampleRates, upsampleRates)
        upsamplingRatios = qwen3TTSValue(c, .upsamplingRatios, upsamplingRatios)
        attentionBias = qwen3TTSValue(c, .attentionBias, attentionBias)
    }
}

struct Qwen3TTSSpeechTokenizerConfig: Decodable {
    var decoder = Qwen3TTSSpeechDecoderConfig()
    var decodeUpsampleRate = 1920
    var outputSampleRate = 24_000

    enum CodingKeys: String, CodingKey {
        case decoder = "decoder_config", decodeUpsampleRate = "decode_upsample_rate"
        case outputSampleRate = "output_sample_rate"
    }

    init() {}

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.decoder = qwen3TTSValue(c, .decoder, self.decoder)
        decodeUpsampleRate = qwen3TTSValue(c, .decodeUpsampleRate, decodeUpsampleRate)
        outputSampleRate = qwen3TTSValue(c, .outputSampleRate, outputSampleRate)
    }
}

/// Sampling settings; `generation_config.json` overrides the defaults when present.
struct Qwen3TTSSamplingConfig: Decodable {
    var temperature: Float = 0.9
    var topK = 50
    var repetitionPenalty: Float = 1.05
    var subtalkerTemperature: Float = 0.9
    var subtalkerTopK = 50

    enum CodingKeys: String, CodingKey {
        case temperature, topK = "top_k", repetitionPenalty = "repetition_penalty"
        case subtalkerTemperature = "subtalker_temperature", subtalkerTopK = "subtalker_top_k"
    }

    init() {}

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        temperature = qwen3TTSValue(c, .temperature, temperature)
        topK = qwen3TTSValue(c, .topK, topK)
        repetitionPenalty = qwen3TTSValue(c, .repetitionPenalty, repetitionPenalty)
        subtalkerTemperature = qwen3TTSValue(c, .subtalkerTemperature, subtalkerTemperature)
        subtalkerTopK = qwen3TTSValue(c, .subtalkerTopK, subtalkerTopK)
    }
}

enum Qwen3TTSError: Error, LocalizedError {
    case missingFile(String)
    case unsupportedModel(String)
    case tokenizer(String)
    case emptyText
    case noAudio

    var errorDescription: String? {
        switch self {
        case .missingFile(let name): return "Qwen3-TTS: \(name) is missing from the voice model folder."
        case .unsupportedModel(let why): return "Qwen3-TTS: unsupported model (\(why))."
        case .tokenizer(let why): return "Qwen3-TTS: the text tokenizer could not be loaded (\(why))."
        case .emptyText: return "Qwen3-TTS: there is no text to speak."
        case .noAudio: return "Qwen3-TTS: the model produced no audio."
        }
    }
}
