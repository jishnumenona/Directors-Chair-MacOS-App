// Qwen3-TTS (VoiceDesign and Base) configuration.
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

/// ECAPA-TDNN speaker encoder (Base model only).
struct Qwen3TTSSpeakerEncoderConfig: Decodable {
    var melDim = 128
    var encDim = 1024
    var encChannels = [512, 512, 512, 512, 1536]
    var encKernelSizes = [5, 3, 3, 3, 1]
    var encDilations = [1, 2, 3, 4, 1]
    var encAttentionChannels = 128
    var encRes2netScale = 8
    var encSeChannels = 128
    var sampleRate = 24_000

    enum CodingKeys: String, CodingKey {
        case melDim = "mel_dim", encDim = "enc_dim", encChannels = "enc_channels"
        case encKernelSizes = "enc_kernel_sizes", encDilations = "enc_dilations"
        case encAttentionChannels = "enc_attention_channels", encRes2netScale = "enc_res2net_scale"
        case encSeChannels = "enc_se_channels", sampleRate = "sample_rate"
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        melDim = qwen3TTSValue(c, .melDim, melDim)
        encDim = qwen3TTSValue(c, .encDim, encDim)
        encChannels = qwen3TTSValue(c, .encChannels, encChannels)
        encKernelSizes = qwen3TTSValue(c, .encKernelSizes, encKernelSizes)
        encDilations = qwen3TTSValue(c, .encDilations, encDilations)
        encAttentionChannels = qwen3TTSValue(c, .encAttentionChannels, encAttentionChannels)
        encRes2netScale = qwen3TTSValue(c, .encRes2netScale, encRes2netScale)
        encSeChannels = qwen3TTSValue(c, .encSeChannels, encSeChannels)
        sampleRate = qwen3TTSValue(c, .sampleRate, sampleRate)
    }
}

/// What a model folder can do, read from its `config.json`.
enum Qwen3TTSModelKind: Equatable {
    /// Designs a voice from a written description.
    case voiceDesign
    /// Copies the voice of a reference take ("Base").
    case voiceCopy
}

struct Qwen3TTSModelConfig: Decodable {
    var talker = Qwen3TTSTalkerConfig()
    var quantization: Qwen3TTSQuantizationConfig?
    var speakerEncoder: Qwen3TTSSpeakerEncoderConfig?
    var ttsModelType = "voice_design"
    var ttsBosTokenId = 151_672
    var ttsEosTokenId = 151_673
    var ttsPadTokenId = 151_671
    var sampleRate = 24_000

    enum CodingKeys: String, CodingKey {
        case talker = "talker_config", quantization
        case speakerEncoder = "speaker_encoder_config"
        case ttsModelType = "tts_model_type"
        case ttsBosTokenId = "tts_bos_token_id", ttsEosTokenId = "tts_eos_token_id"
        case ttsPadTokenId = "tts_pad_token_id", sampleRate = "sample_rate"
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        talker = qwen3TTSValue(c, .talker, talker)
        quantization = qwen3TTSValue(c, .quantization, Qwen3TTSQuantizationConfig?.none)
        speakerEncoder = qwen3TTSValue(c, .speakerEncoder, Qwen3TTSSpeakerEncoderConfig?.none)
        ttsModelType = qwen3TTSValue(c, .ttsModelType, ttsModelType)
        ttsBosTokenId = qwen3TTSValue(c, .ttsBosTokenId, ttsBosTokenId)
        ttsEosTokenId = qwen3TTSValue(c, .ttsEosTokenId, ttsEosTokenId)
        ttsPadTokenId = qwen3TTSValue(c, .ttsPadTokenId, ttsPadTokenId)
        sampleRate = qwen3TTSValue(c, .sampleRate, sampleRate)
    }

    /// "base" is Qwen's name for the voice-copying model; everything else is driven by a description.
    var kind: Qwen3TTSModelKind {
        ttsModelType == "base" ? .voiceCopy : .voiceDesign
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

/// Encode side of the speech tokenizer (waveform → codec codes), a Mimi-style encoder.
struct Qwen3TTSSpeechEncoderConfig: Decodable {
    var audioChannels = 1
    var hiddenSize = 512
    var numFilters = 64
    var numResidualLayers = 1
    var upsamplingRatios = [8, 6, 5, 4]
    var kernelSize = 7
    var residualKernelSize = 3
    var lastKernelSize = 3
    var compress = 2
    var useConvShortcut = false
    var numHiddenLayers = 8
    var numAttentionHeads = 8
    var intermediateSize = 2048
    var ropeTheta: Float = 10_000
    var samplingRate = 24_000
    var frameRate = 12.5
    var codebookDim = 256
    var codebookSize = 2048
    var numQuantizers = 32
    var numSemanticQuantizers = 1

    enum CodingKeys: String, CodingKey {
        case audioChannels = "audio_channels", hiddenSize = "hidden_size", numFilters = "num_filters"
        case numResidualLayers = "num_residual_layers", upsamplingRatios = "upsampling_ratios"
        case kernelSize = "kernel_size", residualKernelSize = "residual_kernel_size"
        case lastKernelSize = "last_kernel_size", compress, useConvShortcut = "use_conv_shortcut"
        case numHiddenLayers = "num_hidden_layers", numAttentionHeads = "num_attention_heads"
        case intermediateSize = "intermediate_size", ropeTheta = "rope_theta"
        case samplingRate = "sampling_rate", frameRate = "_frame_rate"
        case codebookDim = "codebook_dim", codebookSize = "codebook_size"
        case numQuantizers = "num_quantizers", numSemanticQuantizers = "num_semantic_quantizers"
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        audioChannels = qwen3TTSValue(c, .audioChannels, audioChannels)
        hiddenSize = qwen3TTSValue(c, .hiddenSize, hiddenSize)
        numFilters = qwen3TTSValue(c, .numFilters, numFilters)
        numResidualLayers = qwen3TTSValue(c, .numResidualLayers, numResidualLayers)
        upsamplingRatios = qwen3TTSValue(c, .upsamplingRatios, upsamplingRatios)
        kernelSize = qwen3TTSValue(c, .kernelSize, kernelSize)
        residualKernelSize = qwen3TTSValue(c, .residualKernelSize, residualKernelSize)
        lastKernelSize = qwen3TTSValue(c, .lastKernelSize, lastKernelSize)
        compress = qwen3TTSValue(c, .compress, compress)
        useConvShortcut = qwen3TTSValue(c, .useConvShortcut, useConvShortcut)
        numHiddenLayers = qwen3TTSValue(c, .numHiddenLayers, numHiddenLayers)
        numAttentionHeads = qwen3TTSValue(c, .numAttentionHeads, numAttentionHeads)
        intermediateSize = qwen3TTSValue(c, .intermediateSize, intermediateSize)
        ropeTheta = qwen3TTSValue(c, .ropeTheta, ropeTheta)
        samplingRate = qwen3TTSValue(c, .samplingRate, samplingRate)
        frameRate = qwen3TTSValue(c, .frameRate, frameRate)
        codebookDim = qwen3TTSValue(c, .codebookDim, codebookDim)
        codebookSize = qwen3TTSValue(c, .codebookSize, codebookSize)
        numQuantizers = qwen3TTSValue(c, .numQuantizers, numQuantizers)
        numSemanticQuantizers = qwen3TTSValue(c, .numSemanticQuantizers, numSemanticQuantizers)
    }
}

struct Qwen3TTSSpeechTokenizerConfig: Decodable {
    var decoder = Qwen3TTSSpeechDecoderConfig()
    var encoder: Qwen3TTSSpeechEncoderConfig?
    /// How many of the encoder's codebooks the talker understands.
    var encoderValidNumQuantizers = 16
    var decodeUpsampleRate = 1920
    var outputSampleRate = 24_000

    enum CodingKeys: String, CodingKey {
        case decoder = "decoder_config", decodeUpsampleRate = "decode_upsample_rate"
        case outputSampleRate = "output_sample_rate"
        case encoder = "encoder_config", encoderValidNumQuantizers = "encoder_valid_num_quantizers"
    }

    init() {}

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.decoder = qwen3TTSValue(c, .decoder, self.decoder)
        encoder = qwen3TTSValue(c, .encoder, Qwen3TTSSpeechEncoderConfig?.none)
        encoderValidNumQuantizers = qwen3TTSValue(c, .encoderValidNumQuantizers, encoderValidNumQuantizers)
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
    case wrongModel(String)
    case reference(String)

    var errorDescription: String? {
        switch self {
        case .missingFile(let name): return "Qwen3-TTS: \(name) is missing from the voice model folder."
        case .unsupportedModel(let why): return "Qwen3-TTS: unsupported model (\(why))."
        case .tokenizer(let why): return "Qwen3-TTS: the text tokenizer could not be loaded (\(why))."
        case .emptyText: return "Qwen3-TTS: there is no text to speak."
        case .noAudio: return "Qwen3-TTS: the model produced no audio."
        case .wrongModel(let why): return "Qwen3-TTS: \(why)"
        case .reference(let why): return "Qwen3-TTS: the reference take cannot be used (\(why))."
        }
    }
}
