// Qwen3-TTS 12 Hz speech tokenizer — decode side only (codec codes → 24 kHz waveform).
// Portions adapted from mlx-audio-swift, © 2025 Prince Canuma, MIT License.

#if arch(arm64)
import Foundation
import MLX
import MLXFast
import MLXNN

// MARK: - Vector quantization (decode only)

/// Codebook lookup table. `embedding` is derived at load time from the checkpoint's
/// `embedding_sum / cluster_usage` statistics (see `Qwen3TTSSpeechDecoder.sanitize`).
final class Qwen3TTSCodebook: Module {
    var embedding: MLXArray

    init(dim: Int, codebookSize: Int) {
        embedding = MLXArray.zeros([codebookSize, dim])
    }

    /// `[batch, time]` codes → `[batch, time, dim]`.
    func decode(_ codes: MLXArray) -> MLXArray {
        take(embedding, codes.flattened(), axis: 0).reshaped(codes.shape + [embedding.dim(1)])
    }
}

final class Qwen3TTSVectorQuantization: Module {
    @ModuleInfo var codebook: Qwen3TTSCodebook

    init(dim: Int, codebookSize: Int) {
        _codebook.wrappedValue = Qwen3TTSCodebook(dim: dim, codebookSize: codebookSize)
    }
}

final class Qwen3TTSResidualVectorQuantization: Module {
    @ModuleInfo var layers: [Qwen3TTSVectorQuantization]

    init(numQuantizers: Int, dim: Int, codebookSize: Int) {
        _layers.wrappedValue = (0 ..< numQuantizers).map { _ in
            Qwen3TTSVectorQuantization(dim: dim, codebookSize: codebookSize)
        }
    }
}

final class Qwen3TTSResidualVectorQuantizer: Module {
    @ModuleInfo(key: "output_proj") var outputProj: Conv1d
    @ModuleInfo var vq: Qwen3TTSResidualVectorQuantization

    init(dimension: Int, outputDimension: Int, numQuantizers: Int, bins: Int) {
        _outputProj.wrappedValue = Conv1d(
            inputChannels: dimension, outputChannels: outputDimension, kernelSize: 1, bias: false
        )
        _vq.wrappedValue = Qwen3TTSResidualVectorQuantization(
            numQuantizers: numQuantizers, dim: dimension, codebookSize: bins
        )
    }

    /// `[batch, quantizers, time]` codes → `[batch, time, outputDimension]`.
    func decode(_ codes: MLXArray) -> MLXArray {
        var quantized: MLXArray?
        for (index, layer) in vq.layers.enumerated() where index < codes.dim(1) {
            let layerCodes = codes[0..., index ..< (index + 1), 0...].squeezed(axis: 1)
            let decoded = layer.codebook.decode(layerCodes)
            quantized = quantized.map { $0 + decoded } ?? decoded
        }
        return outputProj(quantized!)
    }
}

final class Qwen3TTSSplitResidualVectorQuantizer: Module {
    let numSemantic: Int
    @ModuleInfo(key: "rvq_first") var rvqFirst: Qwen3TTSResidualVectorQuantizer
    @ModuleInfo(key: "rvq_rest") var rvqRest: Qwen3TTSResidualVectorQuantizer

    init(numQuantizers: Int, numSemantic: Int, dimension: Int, outputDimension: Int, bins: Int) {
        self.numSemantic = numSemantic
        _rvqFirst.wrappedValue = Qwen3TTSResidualVectorQuantizer(
            dimension: dimension, outputDimension: outputDimension, numQuantizers: numSemantic, bins: bins
        )
        _rvqRest.wrappedValue = Qwen3TTSResidualVectorQuantizer(
            dimension: dimension, outputDimension: outputDimension,
            numQuantizers: numQuantizers - numSemantic, bins: bins
        )
    }

    /// `[batch, quantizers, time]` codes → `[batch, codebookDim, time]`.
    func decode(_ codes: MLXArray) -> MLXArray {
        var quantized = rvqFirst.decode(codes[0..., ..<numSemantic, 0...])
        if codes.dim(1) > numSemantic {
            quantized = quantized + rvqRest.decode(codes[0..., numSemantic..., 0...])
        }
        return quantized.transposed(0, 2, 1)
    }
}

// MARK: - Causal convolutions (all take and return NCL)

/// Holder matching the checkpoint key layout of a depthwise convolution (`conv.weight` / `conv.bias`).
final class Qwen3TTSDepthwiseConvWeight: Module {
    var weight: MLXArray
    var bias: MLXArray

    init(channels: Int, kernelSize: Int) {
        weight = MLXArray.zeros([channels, kernelSize, 1])
        bias = MLXArray.zeros([channels])
    }
}

final class Qwen3TTSCausalConv1d: Module {
    let groups: Int
    let stride: Int
    let effectiveKernelSize: Int
    let paddingAmount: Int

    @ModuleInfo var conv: Module

    init(inChannels: Int, outChannels: Int, kernelSize: Int, stride: Int = 1, dilation: Int = 1, groups: Int = 1) {
        precondition(groups == 1 || (groups == inChannels && inChannels == outChannels && stride == 1 && dilation == 1))
        self.groups = groups
        self.stride = stride
        self.effectiveKernelSize = (kernelSize - 1) * dilation + 1
        self.paddingAmount = effectiveKernelSize - stride

        if groups == 1 {
            _conv.wrappedValue = Conv1d(
                inputChannels: inChannels, outputChannels: outChannels,
                kernelSize: kernelSize, stride: stride, padding: 0, dilation: dilation
            )
        } else {
            _conv.wrappedValue = Qwen3TTSDepthwiseConvWeight(channels: outChannels, kernelSize: kernelSize)
        }
    }

    private func extraPadding(_ length: Int) -> Int {
        let frames = Float(length - effectiveKernelSize + paddingAmount) / Float(stride) + 1
        let ideal = (Int(frames.rounded(.up)) - 1) * stride + (effectiveKernelSize - paddingAmount)
        return ideal - length
    }

    func callAsFunction(_ x: MLXArray) -> MLXArray {
        let extra = extraPadding(x.dim(-1))
        let input = padded(x, widths: [.init(0), .init(0), .init((paddingAmount, extra))])

        if let conv = conv as? Conv1d {
            return conv(input.transposed(0, 2, 1)).transposed(0, 2, 1)
        }

        let depthwise = conv as! Qwen3TTSDepthwiseConvWeight
        let channels = input.dim(1)
        let kernel = depthwise.weight.dim(1)
        let outputTime = input.dim(2) - kernel + 1
        let windows = stacked((0 ..< kernel).map { input[0..., 0..., $0 ..< ($0 + outputTime)] }, axis: -1)
        let weight = depthwise.weight.squeezed(axis: -1).reshaped(1, channels, 1, kernel)
        return (windows * weight).sum(axis: -1) + depthwise.bias.reshaped(1, channels, 1)
    }
}

/// Transposed convolution with the non-causal tail trimmed. Checkpoint keys: `conv.weight` / `conv.bias`.
final class Qwen3TTSCausalTransposeConv1d: Module {
    @ModuleInfo var conv: ConvTransposed1d
    let trimRight: Int

    init(inChannels: Int, outChannels: Int, kernelSize: Int, stride: Int) {
        _conv.wrappedValue = ConvTransposed1d(
            inputChannels: inChannels, outputChannels: outChannels,
            kernelSize: kernelSize, stride: stride, padding: 0
        )
        trimRight = kernelSize - stride
    }

    func callAsFunction(_ x: MLXArray) -> MLXArray {
        let h = conv(x.transposed(0, 2, 1)).transposed(0, 2, 1)
        return trimRight > 0 ? h[0..., 0..., ..<(-trimRight)] : h
    }
}

/// Plain left-padded convolution (first and last layer of the vocoder). Keys: `conv.weight` / `conv.bias`.
final class Qwen3TTSLeftPaddedConv1d: Module {
    @ModuleInfo var conv: Conv1d
    let kernelSize: Int

    init(inChannels: Int, outChannels: Int, kernelSize: Int) {
        _conv.wrappedValue = Conv1d(
            inputChannels: inChannels, outputChannels: outChannels, kernelSize: kernelSize, padding: 0
        )
        self.kernelSize = kernelSize
    }

    func callAsFunction(_ x: MLXArray) -> MLXArray {
        let h = padded(x, widths: [.init(0), .init(0), .init((kernelSize - 1, 0))])
        return conv(h.transposed(0, 2, 1)).transposed(0, 2, 1)
    }
}

final class Qwen3TTSSnakeBeta: Module {
    var alpha: MLXArray
    var beta: MLXArray

    init(channels: Int) {
        alpha = MLXArray.zeros([channels])
        beta = MLXArray.zeros([channels])
    }

    func callAsFunction(_ x: MLXArray) -> MLXArray {
        let a = exp(alpha).reshaped(1, -1, 1)
        let b = exp(beta).reshaped(1, -1, 1)
        let sinVal = MLX.sin(x * a)
        return x + (1.0 / (b + 1e-9)) * sinVal * sinVal
    }
}

final class Qwen3TTSConvNeXtBlock: Module {
    @ModuleInfo var dwconv: Qwen3TTSCausalConv1d
    @ModuleInfo var norm: LayerNorm
    @ModuleInfo var pwconv1: Linear
    @ModuleInfo var pwconv2: Linear
    var gamma: MLXArray

    init(dim: Int) {
        _dwconv.wrappedValue = Qwen3TTSCausalConv1d(inChannels: dim, outChannels: dim, kernelSize: 7, groups: dim)
        _norm.wrappedValue = LayerNorm(dimensions: dim, eps: 1e-6)
        _pwconv1.wrappedValue = Linear(dim, 4 * dim)
        _pwconv2.wrappedValue = Linear(4 * dim, dim)
        gamma = MLXArray.ones([dim]) * 1e-6
    }

    func callAsFunction(_ x: MLXArray) -> MLXArray {
        var h = dwconv(x).transposed(0, 2, 1)
        h = gamma * pwconv2(gelu(pwconv1(norm(h))))
        return x + h.transposed(0, 2, 1)
    }
}

// MARK: - Decoder transformer

final class Qwen3TTSSpeechRMSNorm: Module {
    var weight: MLXArray
    let eps: Float

    init(dims: Int, eps: Float) {
        weight = MLXArray.ones([dims])
        self.eps = eps
    }

    func callAsFunction(_ x: MLXArray) -> MLXArray {
        let xf = x.asType(.float32)
        let variance = mean(xf * xf, axis: -1, keepDims: true)
        return (weight * (xf * rsqrt(variance + eps))).asType(x.dtype)
    }
}

final class Qwen3TTSLayerScale: Module {
    var scale: MLXArray

    init(channels: Int, initialScale: Float) {
        scale = MLXArray.ones([channels]) * initialScale
    }

    func callAsFunction(_ x: MLXArray) -> MLXArray { scale * x }
}

final class Qwen3TTSSpeechAttention: Module {
    let headDim: Int
    let numHeads: Int
    let numKvHeads: Int
    let scale: Float

    @ModuleInfo(key: "q_proj") var qProj: Linear
    @ModuleInfo(key: "k_proj") var kProj: Linear
    @ModuleInfo(key: "v_proj") var vProj: Linear
    @ModuleInfo(key: "o_proj") var oProj: Linear

    init(config: Qwen3TTSSpeechDecoderConfig) {
        headDim = config.headDim
        numHeads = config.numAttentionHeads
        numKvHeads = config.numKeyValueHeads
        scale = 1.0 / Foundation.sqrt(Float(config.headDim))

        _qProj.wrappedValue = Linear(config.hiddenSize, numHeads * headDim, bias: config.attentionBias)
        _kProj.wrappedValue = Linear(config.hiddenSize, numKvHeads * headDim, bias: config.attentionBias)
        _vProj.wrappedValue = Linear(config.hiddenSize, numKvHeads * headDim, bias: config.attentionBias)
        _oProj.wrappedValue = Linear(numHeads * headDim, config.hiddenSize, bias: config.attentionBias)
    }

    func callAsFunction(_ x: MLXArray, position: (cos: MLXArray, sin: MLXArray), mask: MLXArray?) -> MLXArray {
        let (batch, seqLen) = (x.dim(0), x.dim(1))
        var q = qProj(x).reshaped(batch, seqLen, numHeads, headDim).transposed(0, 2, 1, 3)
        var k = kProj(x).reshaped(batch, seqLen, numKvHeads, headDim).transposed(0, 2, 1, 3)
        let v = vProj(x).reshaped(batch, seqLen, numKvHeads, headDim).transposed(0, 2, 1, 3)
        (q, k) = qwen3TTSApplyRotary(q, k, position)

        let output = MLXFast.scaledDotProductAttention(
            queries: q, keys: k, values: v, scale: scale, mask: mask
        )
        return oProj(output.transposed(0, 2, 1, 3).reshaped(batch, seqLen, -1))
    }
}

final class Qwen3TTSSpeechTransformerLayer: Module {
    @ModuleInfo(key: "self_attn") var selfAttn: Qwen3TTSSpeechAttention
    @ModuleInfo var mlp: Qwen3TTSMLP
    @ModuleInfo(key: "input_layernorm") var inputLayernorm: Qwen3TTSSpeechRMSNorm
    @ModuleInfo(key: "post_attention_layernorm") var postAttentionLayernorm: Qwen3TTSSpeechRMSNorm
    @ModuleInfo(key: "self_attn_layer_scale") var selfAttnLayerScale: Qwen3TTSLayerScale
    @ModuleInfo(key: "mlp_layer_scale") var mlpLayerScale: Qwen3TTSLayerScale

    init(config: Qwen3TTSSpeechDecoderConfig) {
        _selfAttn.wrappedValue = Qwen3TTSSpeechAttention(config: config)
        _mlp.wrappedValue = Qwen3TTSMLP(hiddenSize: config.hiddenSize, intermediateSize: config.intermediateSize)
        _inputLayernorm.wrappedValue = Qwen3TTSSpeechRMSNorm(dims: config.hiddenSize, eps: config.rmsNormEps)
        _postAttentionLayernorm.wrappedValue = Qwen3TTSSpeechRMSNorm(dims: config.hiddenSize, eps: config.rmsNormEps)
        _selfAttnLayerScale.wrappedValue = Qwen3TTSLayerScale(
            channels: config.hiddenSize, initialScale: config.layerScaleInitialScale
        )
        _mlpLayerScale.wrappedValue = Qwen3TTSLayerScale(
            channels: config.hiddenSize, initialScale: config.layerScaleInitialScale
        )
    }

    func callAsFunction(_ x: MLXArray, position: (cos: MLXArray, sin: MLXArray), mask: MLXArray?) -> MLXArray {
        let out = x + selfAttnLayerScale(selfAttn(inputLayernorm(x), position: position, mask: mask))
        return out + mlpLayerScale(mlp(postAttentionLayernorm(out)))
    }
}

final class Qwen3TTSSpeechTransformer: Module {
    let slidingWindow: Int
    let layers: [Qwen3TTSSpeechTransformerLayer]
    @ModuleInfo var norm: Qwen3TTSSpeechRMSNorm
    @ModuleInfo(key: "input_proj") var inputProj: Linear
    @ModuleInfo(key: "output_proj") var outputProj: Linear
    private let rotary: Qwen3TTSRotaryEmbedding

    init(config: Qwen3TTSSpeechDecoderConfig) {
        slidingWindow = config.slidingWindow
        layers = (0 ..< config.numHiddenLayers).map { _ in Qwen3TTSSpeechTransformerLayer(config: config) }
        _norm.wrappedValue = Qwen3TTSSpeechRMSNorm(dims: config.hiddenSize, eps: config.rmsNormEps)
        _inputProj.wrappedValue = Linear(config.latentDim, config.hiddenSize)
        _outputProj.wrappedValue = Linear(config.hiddenSize, config.latentDim)
        rotary = Qwen3TTSRotaryEmbedding(dim: config.headDim, base: config.ropeTheta)
    }

    /// Causal mask limited to the sliding window, as an additive float mask.
    private func windowedCausalMask(_ seqLen: Int, dtype: DType) -> MLXArray? {
        guard seqLen > 1 else { return nil }
        let rows = MLXArray(Int32(0) ..< Int32(seqLen)).reshaped(seqLen, 1)
        let cols = MLXArray(Int32(0) ..< Int32(seqLen)).reshaped(1, seqLen)
        let allowed = (rows .>= cols) .&& (rows .<= cols + Int32(slidingWindow))
        return which(allowed, MLXArray(Float(0)), MLXArray(Float(-1e9))).asType(dtype)
    }

    /// `[batch, time, latentDim]` → `[batch, time, latentDim]`.
    func callAsFunction(_ inputsEmbeds: MLXArray) -> MLXArray {
        let (batch, seqLen) = (inputsEmbeds.dim(0), inputsEmbeds.dim(1))
        var x = inputProj(inputsEmbeds)
        let pos = broadcast(MLXArray(Int32(0) ..< Int32(seqLen)).reshaped(1, seqLen), to: [batch, seqLen])
        let position = rotary(dtype: x.dtype, positionIds: pos)
        let mask = windowedCausalMask(seqLen, dtype: x.dtype)
        for layer in layers {
            x = layer(x, position: position, mask: mask)
        }
        return outputProj(norm(x))
    }
}

// MARK: - Vocoder blocks

final class Qwen3TTSResidualUnit: Module {
    @ModuleInfo var act1: Qwen3TTSSnakeBeta
    @ModuleInfo var conv1: Qwen3TTSCausalConv1d
    @ModuleInfo var act2: Qwen3TTSSnakeBeta
    @ModuleInfo var conv2: Qwen3TTSCausalConv1d

    init(dim: Int, dilation: Int) {
        _act1.wrappedValue = Qwen3TTSSnakeBeta(channels: dim)
        _conv1.wrappedValue = Qwen3TTSCausalConv1d(inChannels: dim, outChannels: dim, kernelSize: 7, dilation: dilation)
        _act2.wrappedValue = Qwen3TTSSnakeBeta(channels: dim)
        _conv2.wrappedValue = Qwen3TTSCausalConv1d(inChannels: dim, outChannels: dim, kernelSize: 1)
    }

    func callAsFunction(_ x: MLXArray) -> MLXArray {
        x + conv2(act2(conv1(act1(x))))
    }
}

/// Runs one of the heterogeneous vocoder / upsample layers.
private func qwen3TTSApplyLayer(_ layer: Module, _ x: MLXArray) -> MLXArray {
    switch layer {
    case let l as Qwen3TTSSnakeBeta: return l(x)
    case let l as Qwen3TTSCausalTransposeConv1d: return l(x)
    case let l as Qwen3TTSResidualUnit: return l(x)
    case let l as Qwen3TTSConvNeXtBlock: return l(x)
    case let l as Qwen3TTSLeftPaddedConv1d: return l(x)
    case let l as Qwen3TTSVocoderBlock: return l(x)
    default: fatalError("Qwen3TTS: unexpected decoder layer \(type(of: layer))")
    }
}

final class Qwen3TTSVocoderBlock: Module {
    @ModuleInfo var block: [Module]

    init(config: Qwen3TTSSpeechDecoderConfig, layerIndex: Int) {
        let inDim = config.decoderDim / (1 << layerIndex)
        let outDim = config.decoderDim / (1 << (layerIndex + 1))
        let rate = config.upsampleRates[layerIndex]
        _block.wrappedValue = [
            Qwen3TTSSnakeBeta(channels: inDim),
            Qwen3TTSCausalTransposeConv1d(inChannels: inDim, outChannels: outDim, kernelSize: 2 * rate, stride: rate),
            Qwen3TTSResidualUnit(dim: outDim, dilation: 1),
            Qwen3TTSResidualUnit(dim: outDim, dilation: 3),
            Qwen3TTSResidualUnit(dim: outDim, dilation: 9),
        ]
    }

    /// Evaluates after every sub-layer: left as one lazy graph, the vocoder holds every
    /// intermediate waveform at once and peaks several GB higher for the same result.
    func callAsFunction(_ x: MLXArray) -> MLXArray {
        block.reduce(x) {
            let out = qwen3TTSApplyLayer($1, $0)
            eval(out)
            return out
        }
    }
}

final class Qwen3TTSUpsampleLayer: Module {
    @ModuleInfo var layers: [Module]

    init(latentDim: Int, factor: Int) {
        _layers.wrappedValue = [
            Qwen3TTSCausalTransposeConv1d(inChannels: latentDim, outChannels: latentDim, kernelSize: factor, stride: factor),
            Qwen3TTSConvNeXtBlock(dim: latentDim),
        ]
    }

    func callAsFunction(_ x: MLXArray) -> MLXArray {
        layers.reduce(x) { qwen3TTSApplyLayer($1, $0) }
    }
}

// MARK: - Full decoder

final class Qwen3TTSSpeechDecoder: Module {
    let totalUpsample: Int
    /// Samples produced per vocoder input step.
    let vocoderUpsample: Int

    @ModuleInfo(key: "pre_transformer") var preTransformer: Qwen3TTSSpeechTransformer
    @ModuleInfo var quantizer: Qwen3TTSSplitResidualVectorQuantizer
    @ModuleInfo(key: "pre_conv") var preConv: Qwen3TTSCausalConv1d
    @ModuleInfo var upsample: [Qwen3TTSUpsampleLayer]
    @ModuleInfo var decoder: [Module]

    init(config: Qwen3TTSSpeechDecoderConfig) {
        totalUpsample = (config.upsampleRates + config.upsamplingRatios).reduce(1, *)
        vocoderUpsample = config.upsampleRates.reduce(1, *)

        _preTransformer.wrappedValue = Qwen3TTSSpeechTransformer(config: config)
        _quantizer.wrappedValue = Qwen3TTSSplitResidualVectorQuantizer(
            numQuantizers: config.numQuantizers, numSemantic: config.numSemanticQuantizers,
            dimension: config.codebookDim / 2, outputDimension: config.codebookDim, bins: config.codebookSize
        )
        _preConv.wrappedValue = Qwen3TTSCausalConv1d(
            inChannels: config.codebookDim, outChannels: config.latentDim, kernelSize: 3
        )
        _upsample.wrappedValue = config.upsamplingRatios.map {
            Qwen3TTSUpsampleLayer(latentDim: config.latentDim, factor: $0)
        }

        let outputDim = config.decoderDim / (1 << config.upsampleRates.count)
        var stack: [Module] = [
            Qwen3TTSLeftPaddedConv1d(inChannels: config.latentDim, outChannels: config.decoderDim, kernelSize: 7)
        ]
        stack += (0 ..< config.upsampleRates.count).map { Qwen3TTSVocoderBlock(config: config, layerIndex: $0) }
        stack += [
            Qwen3TTSSnakeBeta(channels: outputDim),
            Qwen3TTSLeftPaddedConv1d(inChannels: outputDim, outChannels: 1, kernelSize: 7),
        ]
        _decoder.wrappedValue = stack
    }

    /// `[batch, quantizers, time]` codes → `[batch, 1, time * totalUpsample]` waveform in -1…1.
    func callAsFunction(_ codes: MLXArray) -> MLXArray {
        var hidden = preConv(quantizer.decode(codes))
        hidden = preTransformer(hidden.transposed(0, 2, 1)).transposed(0, 2, 1)
        for layer in upsample {
            hidden = layer(hidden)
        }
        eval(hidden)
        return clip(vocode(hidden), min: -1, max: 1)
    }

    /// Runs the convolutional vocoder over `[batch, latentDim, time]` in bounded segments.
    ///
    /// Every vocoder layer is causal with a finite receptive field (about 20 input steps), so
    /// a segment preceded by `context` real input steps yields the same samples as one pass
    /// over the whole sequence — while the peak memory stops growing with the audio length
    /// (one pass over 22 s of audio needs about 3 GB of scratch memory; a segment about 0.6 GB).
    private func vocode(_ hidden: MLXArray, segment: Int = 200, context: Int = 48) -> MLXArray {
        func run(_ input: MLXArray) -> MLXArray {
            decoder.reduce(input) { qwen3TTSApplyLayer($1, $0) }
        }
        let total = hidden.dim(2)
        guard total > segment + context else { return run(hidden) }

        var pieces = [MLXArray]()
        var start = 0
        while start < total {
            let end = min(start + segment, total)
            let lead = min(start, context)
            let wav = run(hidden[0..., 0..., (start - lead) ..< end])
            let piece = wav[0..., 0..., (lead * vocoderUpsample)...]
            eval(piece)
            pieces.append(piece)
            GPU.clearCache()
            start = end
        }
        return concatenated(pieces, axis: -1)
    }

    /// Decodes long sequences in chunks with a little left context; returns `[samples]` Float32.
    func decodeWaveform(_ codes: MLXArray, chunkSize: Int = 300, leftContext: Int = 25) -> MLXArray {
        let total = codes.dim(-1)
        var pieces = [MLXArray]()
        var start = 0
        while start < total {
            let end = min(start + chunkSize, total)
            let context = start - leftContext > 0 ? leftContext : start
            let wav = self(codes[0..., 0..., (start - context) ..< end])
            let piece = wav[0, 0, (context * totalUpsample)...].asType(.float32)
            eval(piece)
            pieces.append(piece)
            GPU.clearCache()
            start = end
        }
        return pieces.count == 1 ? pieces[0] : concatenated(pieces, axis: 0)
    }

    // MARK: Weights

    /// Heuristic from upstream: is a 3-D conv weight already in MLX `[out, kernel, in]` layout?
    private static func isMLXConvLayout(_ array: MLXArray) -> Bool {
        let (dim2, dim3) = (array.dim(1), array.dim(2))
        if dim2 == 1 { return dim3 > 64 }
        if dim3 == 1 { return dim2 <= 64 }
        return dim2 < dim3
    }

    /// Maps `speech_tokenizer/model.safetensors` keys onto this module (decoder weights only):
    /// drops the encoder, converts PyTorch conv layouts, and turns the codebook statistics into
    /// embedding tables.
    static func sanitize(weights: [String: MLXArray]) -> [String: MLXArray] {
        var sanitized = [String: MLXArray]()
        var codebooks = [String: (usage: MLXArray?, sum: MLXArray?)]()

        for (rawKey, value) in weights {
            var key = rawKey
            for prefix in ["speech_tokenizer.", "decoder_model."] where key.hasPrefix(prefix) {
                key = String(key.dropFirst(prefix.count))
            }
            guard key.hasPrefix("decoder.") else { continue }
            key = String(key.dropFirst("decoder.".count))

            if let range = key.range(of: "._codebook.", options: .backwards) {
                let base = String(key[..<range.lowerBound])
                let field = String(key[range.upperBound...])
                var entry = codebooks[base] ?? (nil, nil)
                if field == "cluster_usage" { entry.usage = value }
                if field == "embedding_sum" { entry.sum = value }
                codebooks[base] = entry
                continue
            }
            // Only needed for encoding.
            if key.hasPrefix("quantizer."), key.contains("input_proj") { continue }

            var array = value
            let isTransposeConv = (key.hasPrefix("upsample.") && key.contains(".0.conv.weight"))
                || (key.hasPrefix("decoder.") && key.contains("block.1.conv.weight"))
            if array.ndim == 3, !isMLXConvLayout(array) {
                if isTransposeConv {
                    array = array.transposed(1, 2, 0)
                } else if key.contains("conv.weight") || key.contains("_proj.weight") {
                    array = array.transposed(0, 2, 1)
                }
            }

            // upsample.X.Y.rest → upsample.X.layers.Y.rest (Qwen3TTSUpsampleLayer names its children).
            if key.hasPrefix("upsample.") {
                key = key.replacingOccurrences(
                    of: #"^upsample\.(\d+)\.(\d+)"#, with: "upsample.$1.layers.$2", options: .regularExpression
                )
            }
            sanitized[key] = array
        }

        for (base, entry) in codebooks {
            guard let usage = entry.usage, let sum = entry.sum else { continue }
            sanitized["\(base).codebook.embedding"] = sum / maximum(usage, 1e-5).reshaped(-1, 1)
        }
        return sanitized
    }
}
#endif
