// Qwen3-TTS Base speaker encoder (ECAPA-TDNN): reference take → one voice vector.
// Portions adapted from mlx-audio-swift, © 2025 Prince Canuma, MIT License.

#if arch(arm64)
import Foundation
import MLX
import MLXNN

// MARK: - Mel spectrogram

/// Log-mel front end of the speaker encoder (1024-point STFT, hop 256, 128 slaney mel bands
/// up to 12 kHz). The transform is a plain matrix product, so no FFT module is needed.
enum Qwen3TTSSpeakerMel {
    static let fftSize = 1024
    static let hop = 256
    static let maxFrequency = 12_000.0

    /// Mono samples at `sampleRate` → `[1, frames, melBands]`.
    static func spectrogram(_ samples: [Float], sampleRate: Int, melBands: Int) -> MLXArray {
        let pad = (fftSize - hop) / 2
        precondition(samples.count > pad + 1, "reference take is too short")

        // Reflect padding, as the reference does by hand (center = false).
        var signal = [Float]()
        signal.reserveCapacity(samples.count + 2 * pad)
        signal.append(contentsOf: samples[1 ... pad].reversed())
        signal.append(contentsOf: samples)
        signal.append(contentsOf: samples[(samples.count - pad - 1) ..< (samples.count - 1)].reversed())

        // Periodic Hann window.
        let window = (0 ..< fftSize).map { Float(0.5 * (1 - cos(2 * Double.pi * Double($0) / Double(fftSize)))) }
        let frameCount = 1 + (signal.count - fftSize) / hop
        var frames = [Float](repeating: 0, count: frameCount * fftSize)
        for frame in 0 ..< frameCount {
            let source = frame * hop
            let target = frame * fftSize
            for index in 0 ..< fftSize {
                frames[target + index] = signal[source + index] * window[index]
            }
        }

        // Real DFT as two matrix products: cos/sin of 2π·k·n / N, looked up by (k·n) mod N.
        let bins = fftSize / 2 + 1
        let cosTable = (0 ..< fftSize).map { Float(cos(2 * Double.pi * Double($0) / Double(fftSize))) }
        let sinTable = (0 ..< fftSize).map { Float(sin(2 * Double.pi * Double($0) / Double(fftSize))) }
        var cosBasis = [Float](repeating: 0, count: fftSize * bins)
        var sinBasis = [Float](repeating: 0, count: fftSize * bins)
        for n in 0 ..< fftSize {
            for k in 0 ..< bins {
                let phase = (n * k) % fftSize
                cosBasis[n * bins + k] = cosTable[phase]
                sinBasis[n * bins + k] = sinTable[phase]
            }
        }
        let frameArray = MLXArray(frames, [frameCount, fftSize])
        let real = matmul(frameArray, MLXArray(cosBasis, [fftSize, bins]))
        let imaginary = matmul(frameArray, MLXArray(sinBasis, [fftSize, bins]))
        let magnitude = sqrt(real * real + imaginary * imaginary + 1e-9)

        let filters = MLXArray(melFilters(sampleRate: sampleRate, melBands: melBands), [bins, melBands])
        let mel = log(maximum(matmul(magnitude, filters), 1e-5))
        return mel.reshaped(1, frameCount, melBands)
    }

    /// Slaney-scale, slaney-normalised triangular filters, laid out `[bins][melBands]` row-major.
    private static func melFilters(sampleRate: Int, melBands: Int) -> [Float] {
        let bins = fftSize / 2 + 1
        let step = 200.0 / 3
        let logStart = 1000.0
        let logStartMel = logStart / step
        let logStep = log(6.4) / 27.0
        func melFromHz(_ hz: Double) -> Double {
            hz >= logStart ? logStartMel + log(hz / logStart) / logStep : hz / step
        }
        func hzFromMel(_ mel: Double) -> Double {
            mel >= logStartMel ? logStart * exp(logStep * (mel - logStartMel)) : step * mel
        }

        let nyquist = Double(sampleRate / 2)
        let melMin = melFromHz(0)
        let melMax = melFromHz(maxFrequency)
        let points = (0 ..< melBands + 2).map {
            hzFromMel(melMin + (melMax - melMin) * Double($0) / Double(melBands + 1))
        }

        var filters = [Float](repeating: 0, count: bins * melBands)
        for bin in 0 ..< bins {
            let frequency = nyquist * Double(bin) / Double(bins - 1)
            for band in 0 ..< melBands {
                let rising = (frequency - points[band]) / (points[band + 1] - points[band])
                let falling = (points[band + 2] - frequency) / (points[band + 2] - points[band + 1])
                let norm = 2.0 / (points[band + 2] - points[band])
                filters[bin * melBands + band] = Float(max(0, min(rising, falling)) * norm)
            }
        }
        return filters
    }
}

// MARK: - Blocks (all take and return `[batch, time, channels]`)

/// Convolution with "same" reflect padding and ReLU. Checkpoint keys: `conv.weight` / `conv.bias`.
final class Qwen3TTSTimeDelayBlock: Module {
    let pad: Int
    @ModuleInfo var conv: Conv1d

    init(inChannels: Int, outChannels: Int, kernelSize: Int, dilation: Int) {
        pad = (kernelSize - 1) * dilation / 2
        _conv.wrappedValue = Conv1d(
            inputChannels: inChannels, outputChannels: outChannels,
            kernelSize: kernelSize, stride: 1, padding: 0, dilation: dilation
        )
    }

    func callAsFunction(_ x: MLXArray) -> MLXArray {
        let time = x.dim(1)
        guard pad > 0, time > pad else { return relu(conv(x)) }
        var indices = [Int32]()
        indices.reserveCapacity(time + 2 * pad)
        for offset in stride(from: pad, through: 1, by: -1) { indices.append(Int32(offset)) }
        for index in 0 ..< time { indices.append(Int32(index)) }
        for offset in 1 ... pad { indices.append(Int32(time - 1 - offset)) }
        return relu(conv(take(x, MLXArray(indices), axis: 1)))
    }
}

final class Qwen3TTSRes2NetBlock: Module {
    let scale: Int
    @ModuleInfo var blocks: [Qwen3TTSTimeDelayBlock]

    init(channels: Int, scale: Int, kernelSize: Int, dilation: Int) {
        self.scale = scale
        _blocks.wrappedValue = (0 ..< scale - 1).map { _ in
            Qwen3TTSTimeDelayBlock(
                inChannels: channels / scale, outChannels: channels / scale,
                kernelSize: kernelSize, dilation: dilation
            )
        }
    }

    func callAsFunction(_ x: MLXArray) -> MLXArray {
        let chunks = split(x, parts: scale, axis: -1)
        var outputs = [chunks[0]]
        for index in 1 ..< scale {
            let input = index == 1 ? chunks[index] : chunks[index] + outputs[index - 1]
            outputs.append(blocks[index - 1](input))
        }
        return concatenated(outputs, axis: -1)
    }
}

final class Qwen3TTSSqueezeExcitationBlock: Module {
    @ModuleInfo var conv1: Conv1d
    @ModuleInfo var conv2: Conv1d

    init(channels: Int, seChannels: Int) {
        _conv1.wrappedValue = Conv1d(inputChannels: channels, outputChannels: seChannels, kernelSize: 1)
        _conv2.wrappedValue = Conv1d(inputChannels: seChannels, outputChannels: channels, kernelSize: 1)
    }

    func callAsFunction(_ x: MLXArray) -> MLXArray {
        x * sigmoid(conv2(relu(conv1(mean(x, axis: 1, keepDims: true)))))
    }
}

final class Qwen3TTSSERes2NetBlock: Module {
    @ModuleInfo var tdnn1: Qwen3TTSTimeDelayBlock
    @ModuleInfo(key: "res2net_block") var res2net: Qwen3TTSRes2NetBlock
    @ModuleInfo var tdnn2: Qwen3TTSTimeDelayBlock
    @ModuleInfo(key: "se_block") var squeezeExcitation: Qwen3TTSSqueezeExcitationBlock

    init(inChannels: Int, outChannels: Int, scale: Int, seChannels: Int, kernelSize: Int, dilation: Int) {
        _tdnn1.wrappedValue = Qwen3TTSTimeDelayBlock(
            inChannels: inChannels, outChannels: outChannels, kernelSize: 1, dilation: 1
        )
        _res2net.wrappedValue = Qwen3TTSRes2NetBlock(
            channels: outChannels, scale: scale, kernelSize: kernelSize, dilation: dilation
        )
        _tdnn2.wrappedValue = Qwen3TTSTimeDelayBlock(
            inChannels: outChannels, outChannels: outChannels, kernelSize: 1, dilation: 1
        )
        _squeezeExcitation.wrappedValue = Qwen3TTSSqueezeExcitationBlock(channels: outChannels, seChannels: seChannels)
    }

    func callAsFunction(_ x: MLXArray) -> MLXArray {
        squeezeExcitation(tdnn2(res2net(tdnn1(x)))) + x
    }
}

/// Attention-weighted mean and standard deviation over time → `[batch, 1, 2 * channels]`.
final class Qwen3TTSAttentiveStatisticsPooling: Module {
    private let eps: Float = 1e-12
    @ModuleInfo var tdnn: Qwen3TTSTimeDelayBlock
    @ModuleInfo var conv: Conv1d

    init(channels: Int, attentionChannels: Int) {
        _tdnn.wrappedValue = Qwen3TTSTimeDelayBlock(
            inChannels: channels * 3, outChannels: attentionChannels, kernelSize: 1, dilation: 1
        )
        _conv.wrappedValue = Conv1d(inputChannels: attentionChannels, outputChannels: channels, kernelSize: 1)
    }

    func callAsFunction(_ x: MLXArray) -> MLXArray {
        let average = mean(x, axis: 1, keepDims: true)
        let centered = x - average
        let deviation = sqrt(mean(centered * centered, axis: 1, keepDims: true) + eps)

        let context = concatenated(
            [x, broadcast(average, to: x.shape), broadcast(deviation, to: x.shape)], axis: -1
        )
        let attention = softmax(conv(tanh(tdnn(context))), axis: 1)

        let weightedMean = sum(attention * x, axis: 1, keepDims: true)
        let spread = x - weightedMean
        let weightedDeviation = sqrt(maximum(sum(attention * spread * spread, axis: 1, keepDims: true), eps))
        return concatenated([weightedMean, weightedDeviation], axis: -1)
    }
}

// MARK: - Speaker encoder

final class Qwen3TTSSpeakerEncoder: Module {
    let sampleRate: Int
    let melBands: Int

    @ModuleInfo var blocks: [Module]
    @ModuleInfo var mfa: Qwen3TTSTimeDelayBlock
    @ModuleInfo var asp: Qwen3TTSAttentiveStatisticsPooling
    @ModuleInfo var fc: Conv1d

    init(config: Qwen3TTSSpeakerEncoderConfig) {
        sampleRate = config.sampleRate
        melBands = config.melDim
        let channels = config.encChannels
        let last = channels.count - 1

        var stack: [Module] = [
            Qwen3TTSTimeDelayBlock(
                inChannels: config.melDim, outChannels: channels[0],
                kernelSize: config.encKernelSizes[0], dilation: config.encDilations[0]
            )
        ]
        for index in 1 ..< last {
            stack.append(Qwen3TTSSERes2NetBlock(
                inChannels: channels[index - 1], outChannels: channels[index],
                scale: config.encRes2netScale, seChannels: config.encSeChannels,
                kernelSize: config.encKernelSizes[index], dilation: config.encDilations[index]
            ))
        }
        _blocks.wrappedValue = stack
        _mfa.wrappedValue = Qwen3TTSTimeDelayBlock(
            inChannels: channels[last], outChannels: channels[last],
            kernelSize: config.encKernelSizes[last], dilation: config.encDilations[last]
        )
        _asp.wrappedValue = Qwen3TTSAttentiveStatisticsPooling(
            channels: channels[last], attentionChannels: config.encAttentionChannels
        )
        _fc.wrappedValue = Conv1d(inputChannels: channels[last] * 2, outputChannels: config.encDim, kernelSize: 1)
    }

    /// `[batch, frames, melBands]` log-mel → `[batch, encDim]` voice vector.
    func callAsFunction(_ mel: MLXArray) -> MLXArray {
        var states = mel
        var collected = [MLXArray]()
        for block in blocks {
            switch block {
            case let layer as Qwen3TTSTimeDelayBlock: states = layer(states)
            case let layer as Qwen3TTSSERes2NetBlock: states = layer(states)
            default: fatalError("Qwen3TTS: unexpected speaker encoder block \(type(of: block))")
            }
            collected.append(states)
        }
        // Multi-layer feature aggregation over the SE-Res2Net outputs.
        states = mfa(concatenated(Array(collected.dropFirst()), axis: -1))
        return fc(asp(states)).squeezed(axis: 1)
    }

    /// The voice vector for a mono take at the encoder's sample rate → `[1, encDim]` Float32.
    func embedding(samples: [Float]) -> MLXArray {
        let mel = Qwen3TTSSpeakerMel.spectrogram(samples, sampleRate: sampleRate, melBands: melBands)
        let vector = self(mel).asType(.float32)
        eval(vector)
        return vector
    }

    /// Picks the `speaker_encoder.*` entries of `model.safetensors` and puts convolution weights
    /// in MLX `[out, kernel, in]` layout. Weights are widened to Float32 (the module is tiny).
    static func sanitize(weights: [String: MLXArray]) -> [String: MLXArray] {
        var sanitized = [String: MLXArray]()
        for (rawKey, value) in weights {
            guard let range = rawKey.range(of: "speaker_encoder.") else { continue }
            let key = String(rawKey[range.upperBound...])
            var array = value.asType(.float32)
            if key.hasSuffix(".weight"), array.ndim == 3, !qwen3TTSIsMLXConvLayout(array) {
                array = array.transposed(0, 2, 1)
            }
            sanitized[key] = array
        }
        return sanitized
    }
}

/// Heuristic from upstream: is a 3-D conv weight already in MLX `[out, kernel, in]` layout?
func qwen3TTSIsMLXConvLayout(_ array: MLXArray) -> Bool {
    let (dim2, dim3) = (array.dim(1), array.dim(2))
    if dim2 == 1 { return dim3 > 64 }
    if dim3 == 1 { return dim2 <= 64 }
    return dim2 < dim3
}
#endif
