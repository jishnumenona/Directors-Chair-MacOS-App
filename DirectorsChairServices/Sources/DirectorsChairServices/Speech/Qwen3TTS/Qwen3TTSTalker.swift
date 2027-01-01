// Qwen3-TTS talker (28-layer codec language model) and its code predictor.
// Portions adapted from mlx-audio-swift, © 2025 Prince Canuma, MIT License.

#if arch(arm64)
import Foundation
import MLX
import MLXFast
import MLXNN

// MARK: - Shared helpers

/// Grow-by-concatenation key/value cache for one attention layer.
final class Qwen3TTSKVCache {
    private var keys: MLXArray?
    private var values: MLXArray?
    private(set) var offset = 0

    func update(keys newKeys: MLXArray, values newValues: MLXArray) -> (MLXArray, MLXArray) {
        if let keys, let values {
            self.keys = concatenated([keys, newKeys], axis: 2)
            self.values = concatenated([values, newValues], axis: 2)
        } else {
            keys = newKeys
            values = newValues
        }
        offset += newKeys.dim(2)
        return (keys!, values!)
    }

    func reset() {
        keys = nil
        values = nil
        offset = 0
    }
}

func qwen3TTSRotateHalf(_ x: MLXArray) -> MLXArray {
    let half = x.dim(-1) / 2
    return concatenated([-x[.ellipsis, half...], x[.ellipsis, ..<half]], axis: -1)
}

/// Applies rotary position embeddings to `[batch, heads, time, headDim]` queries and keys.
func qwen3TTSApplyRotary(
    _ q: MLXArray, _ k: MLXArray, _ position: (cos: MLXArray, sin: MLXArray)
) -> (MLXArray, MLXArray) {
    let cosE = expandedDimensions(position.cos, axis: 1)
    let sinE = expandedDimensions(position.sin, axis: 1)
    return (q * cosE + qwen3TTSRotateHalf(q) * sinE, k * cosE + qwen3TTSRotateHalf(k) * sinE)
}

func qwen3TTSInverseFrequencies(dim: Int, base: Float) -> MLXArray {
    let values = stride(from: 0, to: dim, by: 2).map { index in
        1.0 / Foundation.pow(base, Float(index) / Float(dim))
    }
    return MLXArray(values)
}

/// Standard 1-D rotary embedding (code predictor and speech decoder). Not a Module: no weights.
final class Qwen3TTSRotaryEmbedding {
    private let invFreq: MLXArray

    init(dim: Int, base: Float) {
        invFreq = qwen3TTSInverseFrequencies(dim: dim, base: base)
    }

    /// `positionIds`: `[batch, time]` → cos/sin `[batch, time, dim]`.
    func callAsFunction(dtype: DType, positionIds: MLXArray) -> (cos: MLXArray, sin: MLXArray) {
        let inv = invFreq.reshaped(1, -1, 1)
        let pos = expandedDimensions(positionIds.asType(.float32), axis: 1)
        let freqs = matmul(inv, pos).transposed(0, 2, 1)
        let emb = concatenated([freqs, freqs], axis: -1)
        return (MLX.cos(emb).asType(dtype), MLX.sin(emb).asType(dtype))
    }
}

/// Interleaved 3-D multimodal rotary embedding used by the talker. Not a Module: no weights.
final class Qwen3TTSTalkerRotaryEmbedding {
    private let invFreq: MLXArray
    private let mropeSection: [Int]

    init(dim: Int, base: Float, mropeSection: [Int]) {
        invFreq = qwen3TTSInverseFrequencies(dim: dim, base: base)
        self.mropeSection = mropeSection
    }

    private func interleave(_ freqs: MLXArray) -> MLXArray {
        let half = freqs.dim(-1)
        let freqsT = freqs[0 ..< 1].squeezed(axis: 0)
        let freqsH = freqs[1 ..< 2].squeezed(axis: 0)
        let freqsW = freqs[2 ..< 3].squeezed(axis: 0)

        let hLength = mropeSection[1] * 3
        let wLength = mropeSection[2] * 3
        let hMask = MLXArray((0 ..< half).map { $0 % 3 == 1 && $0 < hLength }).reshaped(1, 1, half)
        let wMask = MLXArray((0 ..< half).map { $0 % 3 == 2 && $0 < wLength }).reshaped(1, 1, half)

        return which(wMask, freqsW, which(hMask, freqsH, freqsT))
    }

    /// `positionIds`: `[3, batch, time]` → cos/sin `[batch, time, dim]`.
    func callAsFunction(dtype: DType, positionIds: MLXArray) -> (cos: MLXArray, sin: MLXArray) {
        let count = invFreq.dim(0)
        let inv = broadcast(invFreq.reshaped(1, 1, count, 1), to: [3, positionIds.dim(1), count, 1])
        let pos = expandedDimensions(positionIds.asType(.float32), axis: 2)
        let freqs = swappedAxes(matmul(inv, pos), 2, 3)
        let combined = interleave(freqs)
        let emb = concatenated([combined, combined], axis: -1)
        return (MLX.cos(emb).asType(dtype), MLX.sin(emb).asType(dtype))
    }
}

// MARK: - Transformer blocks (shared by talker and code predictor)

final class Qwen3TTSAttention: Module {
    let numHeads: Int
    let numKvHeads: Int
    let headDim: Int
    let scale: Float

    @ModuleInfo(key: "q_proj") var qProj: Linear
    @ModuleInfo(key: "k_proj") var kProj: Linear
    @ModuleInfo(key: "v_proj") var vProj: Linear
    @ModuleInfo(key: "o_proj") var oProj: Linear
    @ModuleInfo(key: "q_norm") var qNorm: RMSNorm
    @ModuleInfo(key: "k_norm") var kNorm: RMSNorm

    init(hiddenSize: Int, numHeads: Int, numKvHeads: Int, headDim: Int, bias: Bool, eps: Float) {
        self.numHeads = numHeads
        self.numKvHeads = numKvHeads
        self.headDim = headDim
        self.scale = 1.0 / Foundation.sqrt(Float(headDim))

        _qProj.wrappedValue = Linear(hiddenSize, numHeads * headDim, bias: bias)
        _kProj.wrappedValue = Linear(hiddenSize, numKvHeads * headDim, bias: bias)
        _vProj.wrappedValue = Linear(hiddenSize, numKvHeads * headDim, bias: bias)
        _oProj.wrappedValue = Linear(numHeads * headDim, hiddenSize, bias: bias)
        _qNorm.wrappedValue = RMSNorm(dimensions: headDim, eps: eps)
        _kNorm.wrappedValue = RMSNorm(dimensions: headDim, eps: eps)
    }

    func callAsFunction(
        _ x: MLXArray,
        position: (cos: MLXArray, sin: MLXArray),
        mask: MLXArray?,
        cache: Qwen3TTSKVCache?
    ) -> MLXArray {
        let (batch, seqLen) = (x.dim(0), x.dim(1))

        var q = qNorm(qProj(x).reshaped(batch, seqLen, numHeads, headDim)).transposed(0, 2, 1, 3)
        var k = kNorm(kProj(x).reshaped(batch, seqLen, numKvHeads, headDim)).transposed(0, 2, 1, 3)
        var v = vProj(x).reshaped(batch, seqLen, numKvHeads, headDim).transposed(0, 2, 1, 3)

        (q, k) = qwen3TTSApplyRotary(q, k, position)
        if let cache {
            (k, v) = cache.update(keys: k, values: v)
        }

        let output = MLXFast.scaledDotProductAttention(
            queries: q, keys: k, values: v, scale: scale, mask: mask
        )
        return oProj(output.transposed(0, 2, 1, 3).reshaped(batch, seqLen, -1))
    }
}

final class Qwen3TTSMLP: Module {
    @ModuleInfo(key: "gate_proj") var gateProj: Linear
    @ModuleInfo(key: "up_proj") var upProj: Linear
    @ModuleInfo(key: "down_proj") var downProj: Linear

    init(hiddenSize: Int, intermediateSize: Int) {
        _gateProj.wrappedValue = Linear(hiddenSize, intermediateSize, bias: false)
        _upProj.wrappedValue = Linear(hiddenSize, intermediateSize, bias: false)
        _downProj.wrappedValue = Linear(intermediateSize, hiddenSize, bias: false)
    }

    func callAsFunction(_ x: MLXArray) -> MLXArray {
        downProj(silu(gateProj(x)) * upProj(x))
    }
}

final class Qwen3TTSDecoderLayer: Module {
    @ModuleInfo(key: "self_attn") var selfAttn: Qwen3TTSAttention
    @ModuleInfo var mlp: Qwen3TTSMLP
    @ModuleInfo(key: "input_layernorm") var inputLayernorm: RMSNorm
    @ModuleInfo(key: "post_attention_layernorm") var postAttentionLayernorm: RMSNorm

    init(
        hiddenSize: Int, intermediateSize: Int, numHeads: Int, numKvHeads: Int, headDim: Int,
        bias: Bool, eps: Float
    ) {
        _selfAttn.wrappedValue = Qwen3TTSAttention(
            hiddenSize: hiddenSize, numHeads: numHeads, numKvHeads: numKvHeads, headDim: headDim,
            bias: bias, eps: eps
        )
        _mlp.wrappedValue = Qwen3TTSMLP(hiddenSize: hiddenSize, intermediateSize: intermediateSize)
        _inputLayernorm.wrappedValue = RMSNorm(dimensions: hiddenSize, eps: eps)
        _postAttentionLayernorm.wrappedValue = RMSNorm(dimensions: hiddenSize, eps: eps)
    }

    func callAsFunction(
        _ x: MLXArray,
        position: (cos: MLXArray, sin: MLXArray),
        mask: MLXArray?,
        cache: Qwen3TTSKVCache?
    ) -> MLXArray {
        let out = x + selfAttn(inputLayernorm(x), position: position, mask: mask, cache: cache)
        return out + mlp(postAttentionLayernorm(out))
    }
}

private func qwen3TTSCausalMask(_ seqLen: Int, dtype: DType) -> MLXArray? {
    guard seqLen > 1 else { return nil }
    return MultiHeadAttention.createAdditiveCausalMask(seqLen).asType(dtype)
}

// MARK: - Code predictor

final class Qwen3TTSCodePredictorModel: Module {
    @ModuleInfo(key: "codec_embedding") var codecEmbedding: [Embedding]
    let layers: [Qwen3TTSDecoderLayer]
    @ModuleInfo var norm: RMSNorm
    private let rotary: Qwen3TTSRotaryEmbedding

    init(config: Qwen3TTSCodePredictorConfig, talkerHiddenSize: Int) {
        _codecEmbedding.wrappedValue = (0 ..< config.numCodeGroups - 1).map { _ in
            Embedding(embeddingCount: config.vocabSize, dimensions: talkerHiddenSize)
        }
        layers = (0 ..< config.numHiddenLayers).map { _ in
            Qwen3TTSDecoderLayer(
                hiddenSize: config.hiddenSize, intermediateSize: config.intermediateSize,
                numHeads: config.numAttentionHeads, numKvHeads: config.numKeyValueHeads,
                headDim: config.headDim, bias: config.attentionBias, eps: config.rmsNormEps
            )
        }
        _norm.wrappedValue = RMSNorm(dimensions: config.hiddenSize, eps: config.rmsNormEps)
        rotary = Qwen3TTSRotaryEmbedding(dim: config.headDim, base: config.ropeTheta)
    }

    func callAsFunction(_ inputsEmbeds: MLXArray, cache: [Qwen3TTSKVCache]) -> MLXArray {
        let (batch, seqLen) = (inputsEmbeds.dim(0), inputsEmbeds.dim(1))
        let offset = cache.first?.offset ?? 0
        let pos = MLXArray(Int32(offset) ..< Int32(offset + seqLen)).reshaped(1, seqLen)
        let position = rotary(dtype: inputsEmbeds.dtype, positionIds: broadcast(pos, to: [batch, seqLen]))
        let mask = qwen3TTSCausalMask(seqLen, dtype: inputsEmbeds.dtype)

        var x = inputsEmbeds
        for (i, layer) in layers.enumerated() {
            x = layer(x, position: position, mask: mask, cache: cache[i])
        }
        return norm(x)
    }
}

final class Qwen3TTSCodePredictor: Module {
    @ModuleInfo(key: "small_to_mtp_projection") var projection: Linear?
    @ModuleInfo var model: Qwen3TTSCodePredictorModel
    @ModuleInfo(key: "lm_head") var lmHead: [Linear]

    var codecEmbedding: [Embedding] { model.codecEmbedding }

    init(config: Qwen3TTSCodePredictorConfig, talkerHiddenSize: Int) {
        _projection.wrappedValue = config.hiddenSize != talkerHiddenSize
            ? Linear(talkerHiddenSize, config.hiddenSize, bias: true)
            : nil
        _model.wrappedValue = Qwen3TTSCodePredictorModel(config: config, talkerHiddenSize: talkerHiddenSize)
        _lmHead.wrappedValue = (0 ..< config.numCodeGroups - 1).map { _ in
            Linear(config.hiddenSize, config.vocabSize, bias: false)
        }
    }

    /// Returns logits for code group `generationStep + 1`.
    func callAsFunction(_ inputsEmbeds: MLXArray, cache: [Qwen3TTSKVCache], generationStep: Int) -> MLXArray {
        let embeds = projection.map { $0(inputsEmbeds) } ?? inputsEmbeds
        return lmHead[generationStep](model(embeds, cache: cache))
    }

    func makeCache() -> [Qwen3TTSKVCache] {
        model.layers.map { _ in Qwen3TTSKVCache() }
    }
}

// MARK: - Talker

final class Qwen3TTSTextProjection: Module {
    @ModuleInfo(key: "linear_fc1") var fc1: Linear
    @ModuleInfo(key: "linear_fc2") var fc2: Linear

    init(inputSize: Int, intermediateSize: Int, outputSize: Int) {
        _fc1.wrappedValue = Linear(inputSize, intermediateSize, bias: true)
        _fc2.wrappedValue = Linear(intermediateSize, outputSize, bias: true)
    }

    func callAsFunction(_ x: MLXArray) -> MLXArray {
        fc2(silu(fc1(x)))
    }
}

final class Qwen3TTSTalkerModel: Module {
    @ModuleInfo(key: "codec_embedding") var codecEmbedding: Embedding
    @ModuleInfo(key: "text_embedding") var textEmbedding: Embedding
    let layers: [Qwen3TTSDecoderLayer]
    @ModuleInfo var norm: RMSNorm
    private let rotary: Qwen3TTSTalkerRotaryEmbedding

    init(config: Qwen3TTSTalkerConfig) {
        _codecEmbedding.wrappedValue = Embedding(embeddingCount: config.vocabSize, dimensions: config.hiddenSize)
        _textEmbedding.wrappedValue = Embedding(
            embeddingCount: config.textVocabSize, dimensions: config.textHiddenSize
        )
        layers = (0 ..< config.numHiddenLayers).map { _ in
            Qwen3TTSDecoderLayer(
                hiddenSize: config.hiddenSize, intermediateSize: config.intermediateSize,
                numHeads: config.numAttentionHeads, numKvHeads: config.numKeyValueHeads,
                headDim: config.headDim, bias: config.attentionBias, eps: config.rmsNormEps
            )
        }
        _norm.wrappedValue = RMSNorm(dimensions: config.hiddenSize, eps: config.rmsNormEps)
        rotary = Qwen3TTSTalkerRotaryEmbedding(
            dim: config.headDim, base: config.ropeTheta, mropeSection: config.mropeSection
        )
    }

    func callAsFunction(_ inputsEmbeds: MLXArray, cache: [Qwen3TTSKVCache]) -> MLXArray {
        let (batch, seqLen) = (inputsEmbeds.dim(0), inputsEmbeds.dim(1))
        let offset = cache.first?.offset ?? 0
        let pos = broadcast(
            MLXArray(Int32(offset) ..< Int32(offset + seqLen)).reshaped(1, seqLen), to: [batch, seqLen]
        )
        let position = rotary(dtype: inputsEmbeds.dtype, positionIds: stacked([pos, pos, pos], axis: 0))
        let mask = qwen3TTSCausalMask(seqLen, dtype: inputsEmbeds.dtype)

        var x = inputsEmbeds
        for (i, layer) in layers.enumerated() {
            x = layer(x, position: position, mask: mask, cache: cache[i])
        }
        return norm(x)
    }
}

final class Qwen3TTSTalker: Module {
    @ModuleInfo var model: Qwen3TTSTalkerModel
    @ModuleInfo(key: "text_projection") var textProjection: Qwen3TTSTextProjection
    @ModuleInfo(key: "codec_head") var codecHead: Linear
    @ModuleInfo(key: "code_predictor") var codePredictor: Qwen3TTSCodePredictor

    init(config: Qwen3TTSTalkerConfig) {
        _model.wrappedValue = Qwen3TTSTalkerModel(config: config)
        _textProjection.wrappedValue = Qwen3TTSTextProjection(
            inputSize: config.textHiddenSize, intermediateSize: config.textHiddenSize,
            outputSize: config.hiddenSize
        )
        _codecHead.wrappedValue = Linear(config.hiddenSize, config.vocabSize, bias: false)
        _codePredictor.wrappedValue = Qwen3TTSCodePredictor(
            config: config.codePredictor, talkerHiddenSize: config.hiddenSize
        )
    }

    var codecEmbedding: Embedding { model.codecEmbedding }

    /// Projected text embeddings for `[1, n]` token ids.
    func embedText(_ ids: [Int]) -> MLXArray {
        textProjection(model.textEmbedding(MLXArray(ids.map { Int32($0) }).reshaped(1, -1)))
    }

    func embedCodec(_ ids: [Int]) -> MLXArray {
        model.codecEmbedding(MLXArray(ids.map { Int32($0) }).reshaped(1, -1))
    }

    /// Returns `(logits, hiddenStates)`.
    func callAsFunction(_ inputsEmbeds: MLXArray, cache: [Qwen3TTSKVCache]) -> (MLXArray, MLXArray) {
        let hidden = model(inputsEmbeds, cache: cache)
        return (codecHead(hidden), hidden)
    }

    func makeCache() -> [Qwen3TTSKVCache] {
        model.layers.map { _ in Qwen3TTSKVCache() }
    }
}
#endif
