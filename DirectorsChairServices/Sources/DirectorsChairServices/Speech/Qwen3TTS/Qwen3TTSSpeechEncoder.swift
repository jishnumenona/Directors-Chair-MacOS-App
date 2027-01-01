// Qwen3-TTS 12 Hz speech tokenizer — encode side (24 kHz waveform → codec codes).
// A Mimi-style encoder: convolutional stack → causal transformer → 2× downsample → residual VQ.
// Portions adapted from mlx-audio-swift, © 2025 Prince Canuma, MIT License
// (its Mimi modules © Kyutai, MIT License).

#if arch(arm64)
import Foundation
import MLX
import MLXFast
import MLXNN

private func qwen3TTSELU(_ x: MLXArray) -> MLXArray {
    which(x .> 0, x, exp(minimum(x, 0)) - 1)
}

// MARK: - Convolutional stack (all take and return NCL)

final class Qwen3TTSEncoderResidualBlock: Module {
    @ModuleInfo var conv1: Qwen3TTSCausalConv1d
    @ModuleInfo var conv2: Qwen3TTSCausalConv1d

    init(dim: Int, hidden: Int, kernelSize: Int) {
        _conv1.wrappedValue = Qwen3TTSCausalConv1d(inChannels: dim, outChannels: hidden, kernelSize: kernelSize)
        _conv2.wrappedValue = Qwen3TTSCausalConv1d(inChannels: hidden, outChannels: dim, kernelSize: 1)
    }

    func callAsFunction(_ x: MLXArray) -> MLXArray {
        x + conv2(qwen3TTSELU(conv1(qwen3TTSELU(x))))
    }
}

/// One residual block followed by a strided convolution that doubles the channels.
final class Qwen3TTSEncoderStage: Module {
    @ModuleInfo var residual: Qwen3TTSEncoderResidualBlock
    @ModuleInfo var downsample: Qwen3TTSCausalConv1d

    init(dim: Int, ratio: Int, compress: Int, residualKernelSize: Int) {
        _residual.wrappedValue = Qwen3TTSEncoderResidualBlock(
            dim: dim, hidden: dim / compress, kernelSize: residualKernelSize
        )
        _downsample.wrappedValue = Qwen3TTSCausalConv1d(
            inChannels: dim, outChannels: dim * 2, kernelSize: ratio * 2, stride: ratio
        )
    }

    func callAsFunction(_ x: MLXArray) -> MLXArray {
        let out = downsample(qwen3TTSELU(residual(x)))
        eval(out)
        return out
    }
}

/// Strided, bias-free convolution padded by repeating the edge samples. Key: `conv.weight`.
final class Qwen3TTSEncoderDownsample: Module {
    @ModuleInfo var conv: Conv1d
    let stride: Int

    init(dim: Int, stride: Int) {
        self.stride = stride
        _conv.wrappedValue = Conv1d(
            inputChannels: dim, outputChannels: dim, kernelSize: 2 * stride, stride: stride, bias: false
        )
    }

    func callAsFunction(_ x: MLXArray) -> MLXArray {
        let length = x.dim(-1)
        let extra = (stride - length % stride) % stride
        var parts = [MLXArray](repeating: x[0..., 0..., ..<1], count: stride)
        parts.append(x)
        parts += [MLXArray](repeating: x[0..., 0..., (length - 1)...], count: extra)
        return conv(concatenated(parts, axis: -1).transposed(0, 2, 1)).transposed(0, 2, 1)
    }
}

// MARK: - Transformer (takes and returns NLC)

final class Qwen3TTSEncoderAttention: Module {
    let numHeads: Int
    let headDim: Int

    @ModuleInfo(key: "q_proj") var qProj: Linear
    @ModuleInfo(key: "k_proj") var kProj: Linear
    @ModuleInfo(key: "v_proj") var vProj: Linear
    @ModuleInfo(key: "o_proj") var oProj: Linear

    init(hiddenSize: Int, numHeads: Int) {
        self.numHeads = numHeads
        headDim = hiddenSize / numHeads
        _qProj.wrappedValue = Linear(hiddenSize, hiddenSize, bias: false)
        _kProj.wrappedValue = Linear(hiddenSize, hiddenSize, bias: false)
        _vProj.wrappedValue = Linear(hiddenSize, hiddenSize, bias: false)
        _oProj.wrappedValue = Linear(hiddenSize, hiddenSize, bias: false)
    }

    func callAsFunction(_ x: MLXArray, position: (cos: MLXArray, sin: MLXArray), mask: MLXArray?) -> MLXArray {
        let (batch, seqLen) = (x.dim(0), x.dim(1))
        var q = qProj(x).reshaped(batch, seqLen, numHeads, headDim).transposed(0, 2, 1, 3)
        var k = kProj(x).reshaped(batch, seqLen, numHeads, headDim).transposed(0, 2, 1, 3)
        let v = vProj(x).reshaped(batch, seqLen, numHeads, headDim).transposed(0, 2, 1, 3)
        (q, k) = qwen3TTSApplyRotary(q, k, position)

        let output = MLXFast.scaledDotProductAttention(
            queries: q, keys: k, values: v, scale: 1.0 / Foundation.sqrt(Float(headDim)), mask: mask
        )
        return oProj(output.transposed(0, 2, 1, 3).reshaped(batch, seqLen, -1))
    }
}

final class Qwen3TTSEncoderMLP: Module {
    @ModuleInfo var fc1: Linear
    @ModuleInfo var fc2: Linear

    init(hiddenSize: Int, intermediateSize: Int) {
        _fc1.wrappedValue = Linear(hiddenSize, intermediateSize, bias: false)
        _fc2.wrappedValue = Linear(intermediateSize, hiddenSize, bias: false)
    }

    func callAsFunction(_ x: MLXArray) -> MLXArray {
        // tanh-approximated GELU, as the reference uses.
        let h = fc1(x)
        let activated = 0.5 * h * (1 + tanh(Foundation.sqrt(2 / Float.pi) * (h + 0.044715 * h * h * h)))
        return fc2(activated)
    }
}

final class Qwen3TTSEncoderTransformerLayer: Module {
    @ModuleInfo(key: "self_attn") var selfAttn: Qwen3TTSEncoderAttention
    @ModuleInfo var mlp: Qwen3TTSEncoderMLP
    @ModuleInfo(key: "input_layernorm") var inputLayernorm: LayerNorm
    @ModuleInfo(key: "post_attention_layernorm") var postAttentionLayernorm: LayerNorm
    @ModuleInfo(key: "self_attn_layer_scale") var selfAttnLayerScale: Qwen3TTSLayerScale
    @ModuleInfo(key: "mlp_layer_scale") var mlpLayerScale: Qwen3TTSLayerScale

    init(config: Qwen3TTSSpeechEncoderConfig) {
        _selfAttn.wrappedValue = Qwen3TTSEncoderAttention(
            hiddenSize: config.hiddenSize, numHeads: config.numAttentionHeads
        )
        _mlp.wrappedValue = Qwen3TTSEncoderMLP(
            hiddenSize: config.hiddenSize, intermediateSize: config.intermediateSize
        )
        _inputLayernorm.wrappedValue = LayerNorm(dimensions: config.hiddenSize, eps: 1e-5)
        _postAttentionLayernorm.wrappedValue = LayerNorm(dimensions: config.hiddenSize, eps: 1e-5)
        _selfAttnLayerScale.wrappedValue = Qwen3TTSLayerScale(channels: config.hiddenSize, initialScale: 0.01)
        _mlpLayerScale.wrappedValue = Qwen3TTSLayerScale(channels: config.hiddenSize, initialScale: 0.01)
    }

    func callAsFunction(_ x: MLXArray, position: (cos: MLXArray, sin: MLXArray), mask: MLXArray?) -> MLXArray {
        let out = x + selfAttnLayerScale(selfAttn(inputLayernorm(x), position: position, mask: mask))
        return out + mlpLayerScale(mlp(postAttentionLayernorm(out)))
    }
}

final class Qwen3TTSEncoderTransformer: Module {
    let layers: [Qwen3TTSEncoderTransformerLayer]
    private let rotary: Qwen3TTSRotaryEmbedding

    init(config: Qwen3TTSSpeechEncoderConfig) {
        layers = (0 ..< config.numHiddenLayers).map { _ in Qwen3TTSEncoderTransformerLayer(config: config) }
        rotary = Qwen3TTSRotaryEmbedding(
            dim: config.hiddenSize / config.numAttentionHeads, base: config.ropeTheta
        )
    }

    func callAsFunction(_ inputs: MLXArray) -> MLXArray {
        let (batch, seqLen) = (inputs.dim(0), inputs.dim(1))
        let pos = broadcast(MLXArray(Int32(0) ..< Int32(seqLen)).reshaped(1, seqLen), to: [batch, seqLen])
        let position = rotary(dtype: inputs.dtype, positionIds: pos)
        // Plain causal attention over the whole take, as the reference encodes.
        let mask = seqLen > 1
            ? MultiHeadAttention.createAdditiveCausalMask(seqLen).asType(inputs.dtype)
            : nil
        var x = inputs
        for layer in layers {
            x = layer(x, position: position, mask: mask)
        }
        return x
    }
}

// MARK: - Residual vector quantizer (encode only)

/// Nearest-codebook search. Group 0 is the semantic codebook; the rest quantize, one after
/// another, what the previous acoustic codebook left over.
final class Qwen3TTSEncoderQuantizer: Module {
    @ModuleInfo(key: "semantic_proj") var semanticProj: Linear
    @ModuleInfo(key: "acoustic_proj") var acousticProj: Linear
    /// `[codeGroups, codebookSize, codebookDim]`, derived at load time from the checkpoint statistics.
    var codebooks: MLXArray

    init(hiddenSize: Int, codebookDim: Int, codebookSize: Int, codeGroups: Int) {
        _semanticProj.wrappedValue = Linear(hiddenSize, codebookDim, bias: false)
        _acousticProj.wrappedValue = Linear(hiddenSize, codebookDim, bias: false)
        codebooks = MLXArray.zeros([codeGroups, codebookSize, codebookDim])
    }

    private func nearest(_ x: MLXArray, group: Int) -> (codes: MLXArray, vectors: MLXArray) {
        let table = codebooks[group]
        let halfNorms = (table * table).sum(axis: -1) / 2
        let codes = argMin(halfNorms - matmul(x, table.transposed(1, 0)), axis: -1)
        return (codes, take(table, codes, axis: 0))
    }

    /// `[time, hiddenSize]` → `[codeGroups, time]` Int32.
    func encode(_ hidden: MLXArray) -> MLXArray {
        let x = hidden.asType(.float32)
        var codes = [nearest(semanticProj(x), group: 0).codes]
        var residual = acousticProj(x)
        for group in 1 ..< codebooks.dim(0) {
            let found = nearest(residual, group: group)
            codes.append(found.codes)
            residual = residual - found.vectors
        }
        return stacked(codes, axis: 0).asType(.int32)
    }
}

// MARK: - Full encoder

final class Qwen3TTSSpeechEncoder: Module {
    @ModuleInfo(key: "init_conv") var initConv: Qwen3TTSCausalConv1d
    @ModuleInfo var stages: [Qwen3TTSEncoderStage]
    @ModuleInfo(key: "final_conv") var finalConv: Qwen3TTSCausalConv1d
    @ModuleInfo var transformer: Qwen3TTSEncoderTransformer
    @ModuleInfo var downsample: Qwen3TTSEncoderDownsample
    @ModuleInfo var quantizer: Qwen3TTSEncoderQuantizer

    /// Input samples per codec frame.
    let samplesPerFrame: Int

    init(config: Qwen3TTSSpeechEncoderConfig, codeGroups: Int) throws {
        guard config.numResidualLayers == 1, !config.useConvShortcut, config.audioChannels == 1,
              config.numSemanticQuantizers == 1, codeGroups <= config.numQuantizers
        else {
            throw Qwen3TTSError.unsupportedModel("unexpected speech tokenizer encoder layout")
        }
        let convRate = config.upsamplingRatios.reduce(1, *)
        let stride = max(1, Int(Double(config.samplingRate) / Double(convRate) / config.frameRate))
        samplesPerFrame = convRate * stride

        _initConv.wrappedValue = Qwen3TTSCausalConv1d(
            inChannels: config.audioChannels, outChannels: config.numFilters, kernelSize: config.kernelSize
        )
        var dim = config.numFilters
        var built = [Qwen3TTSEncoderStage]()
        for ratio in config.upsamplingRatios.reversed() {
            built.append(Qwen3TTSEncoderStage(
                dim: dim, ratio: ratio, compress: config.compress, residualKernelSize: config.residualKernelSize
            ))
            dim *= 2
        }
        _stages.wrappedValue = built
        _finalConv.wrappedValue = Qwen3TTSCausalConv1d(
            inChannels: dim, outChannels: config.hiddenSize, kernelSize: config.lastKernelSize
        )
        _transformer.wrappedValue = Qwen3TTSEncoderTransformer(config: config)
        _downsample.wrappedValue = Qwen3TTSEncoderDownsample(dim: config.hiddenSize, stride: stride)
        _quantizer.wrappedValue = Qwen3TTSEncoderQuantizer(
            hiddenSize: config.hiddenSize, codebookDim: config.codebookDim,
            codebookSize: config.codebookSize, codeGroups: codeGroups
        )
    }

    /// Mono samples at the tokenizer's sample rate → `[frames][codeGroups]` code ids.
    func encode(samples: [Float]) -> [[Int32]] {
        var hidden = initConv(MLXArray(samples, [1, 1, samples.count]))
        for stage in stages {
            hidden = stage(hidden)
        }
        hidden = finalConv(qwen3TTSELU(hidden))
        hidden = transformer(hidden.transposed(0, 2, 1)).transposed(0, 2, 1)
        hidden = downsample(hidden).transposed(0, 2, 1)

        let codes = quantizer.encode(hidden[0]).transposed(1, 0)
        let (frames, groups) = (codes.dim(0), codes.dim(1))
        let flat = codes.asArray(Int32.self)
        GPU.clearCache()
        return (0 ..< frames).map { Array(flat[($0 * groups) ..< (($0 + 1) * groups)]) }
    }

    // MARK: Weights

    /// Maps the `encoder.*` entries of `speech_tokenizer/model.safetensors` onto this module:
    /// renames the numbered convolution stack, converts PyTorch conv layouts, and turns the
    /// codebook statistics of the first `codeGroups` quantizers into one embedding table.
    static func sanitize(weights: [String: MLXArray], stageCount: Int, codeGroups: Int) -> [String: MLXArray] {
        var sanitized = [String: MLXArray]()
        var usage = [Int: MLXArray]()
        var sums = [Int: MLXArray]()

        for (rawKey, value) in weights {
            var key = rawKey
            for prefix in ["speech_tokenizer.", "encoder_model."] where key.hasPrefix(prefix) {
                key = String(key.dropFirst(prefix.count))
            }
            guard key.hasPrefix("encoder.") else { continue }
            let parts = key.dropFirst("encoder.".count).split(separator: ".").map(String.init)
            guard let head = parts.first else { continue }
            let convWeight = { (array: MLXArray) in array.ndim == 3 ? array.transposed(0, 2, 1) : array }

            switch head {
            case "encoder":
                // encoder.layers.N.conv.* (plain) or encoder.layers.N.block.B.conv.* (residual).
                guard parts.count >= 5, parts[1] == "layers", let index = Int(parts[2]) else { continue }
                if parts[3] == "block", parts.count >= 7, let block = Int(parts[4]) {
                    let stage = (index - 1) / 3
                    guard (index - 1) % 3 == 0, stage < stageCount, block == 1 || block == 3 else { continue }
                    let name = block == 1 ? "conv1" : "conv2"
                    sanitized["stages.\(stage).residual.\(name).conv.\(parts[6])"] = convWeight(value)
                } else if parts[3] == "conv" {
                    let target: String
                    if index == 0 {
                        target = "init_conv"
                    } else if index == 3 * stageCount + 2 {
                        target = "final_conv"
                    } else if index % 3 == 0, index / 3 - 1 < stageCount {
                        target = "stages.\(index / 3 - 1).downsample"
                    } else {
                        continue
                    }
                    sanitized["\(target).conv.\(parts[4])"] = convWeight(value)
                }

            case "encoder_transformer":
                // Same names as this module, with or without an extra `transformer.` level.
                let rest = parts.dropFirst().drop { $0 == "transformer" }
                sanitized["transformer." + rest.joined(separator: ".")] = value

            case "downsample":
                sanitized["downsample.conv.weight"] = convWeight(value)

            case "quantizer":
                guard parts.count >= 3 else { continue }
                let semantic = parts[1].hasPrefix("semantic") || parts[1] == "rvq_first"
                if parts[2] == "input_proj" {
                    let weight = value.ndim == 3 ? value.reshaped(value.dim(0), -1) : value
                    sanitized[semantic ? "quantizer.semantic_proj.weight" : "quantizer.acoustic_proj.weight"] = weight
                } else if let layersIndex = parts.firstIndex(of: "layers"), layersIndex + 1 < parts.count,
                          let layer = Int(parts[layersIndex + 1]), let field = parts.last {
                    let group = semantic ? layer : layer + 1
                    guard group < codeGroups, semantic ? layer == 0 : true else { continue }
                    if field == "cluster_usage" { usage[group] = value }
                    if field == "embed_sum" || field == "embedding_sum" { sums[group] = value }
                }

            default:
                continue
            }
        }

        let tables = (0 ..< codeGroups).compactMap { group -> MLXArray? in
            guard let usage = usage[group], let sum = sums[group] else { return nil }
            return (sum / maximum(usage, 1e-5).reshaped(-1, 1)).asType(.float32)
        }
        if tables.count == codeGroups {
            sanitized["quantizer.codebooks"] = stacked(tables, axis: 0)
        }
        return sanitized
    }
}
#endif
