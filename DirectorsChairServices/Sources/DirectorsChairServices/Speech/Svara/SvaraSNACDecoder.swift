// SvaraSNACDecoder.swift
//
// Decode-only SNAC (24 kHz) audio codec for svara-TTS / Orpheus-style models, on MLX.
//
// Portions adapted from mlx-audio-swift, © 2025 Prince Canuma, MIT License
// (https://github.com/Blaizzy/mlx-audio-swift — Sources/MLXAudioCodecs/SNAC).
//
// Unlike upstream this is not an `MLXNN.Module` tree: the weights are read by key from the
// safetensors file, weight normalisation is folded in once at load, and everything runs
// channels-last (N, T, C), so no transposes are needed around the convolutions.

#if arch(arm64)
import Foundation
import MLX
import MLXRandom

struct SvaraSNACConfig: Decodable {
    let samplingRate: Int
    let encoderDim: Int
    let encoderRates: [Int]
    let latentDim: Int?
    let decoderDim: Int
    let decoderRates: [Int]
    let attnWindowSize: Int?
    let codebookSize: Int
    let codebookDim: Int
    let vqStrides: [Int]
    let noise: Bool
    let depthwise: Bool

    enum CodingKeys: String, CodingKey {
        case samplingRate = "sampling_rate"
        case encoderDim = "encoder_dim"
        case encoderRates = "encoder_rates"
        case latentDim = "latent_dim"
        case decoderDim = "decoder_dim"
        case decoderRates = "decoder_rates"
        case attnWindowSize = "attn_window_size"
        case codebookSize = "codebook_size"
        case codebookDim = "codebook_dim"
        case vqStrides = "vq_strides"
        case noise
        case depthwise
    }
}

enum SvaraSNACError: Error, LocalizedError {
    case missingFile(String)
    case missingWeight(String)
    case unsupported(String)

    var errorDescription: String? {
        switch self {
        case .missingFile(let path): return "SNAC codec file not found: \(path)"
        case .missingWeight(let key): return "SNAC codec weight missing: \(key)"
        case .unsupported(let what): return "Unsupported SNAC codec: \(what)"
        }
    }
}

/// One weight-normalised 1-D convolution (or transposed convolution) with the normalisation folded in.
private struct SvaraSNACConv {
    let weight: MLXArray  // (out, kernel, in / groups)
    let bias: MLXArray?
    var stride = 1
    var padding = 0
    var dilation = 1
    var groups = 1
    var transposed = false

    func callAsFunction(_ x: MLXArray) -> MLXArray {
        var y: MLXArray
        if transposed {
            y = convTransposed1d(x, weight, stride: stride, padding: padding, dilation: dilation, groups: groups)
        } else {
            y = conv1d(x, weight, stride: stride, padding: padding, dilation: dilation, groups: groups)
        }
        if let bias { y = y + bias }
        return y
    }
}

private indirect enum SvaraSNACOp {
    case conv(SvaraSNACConv)
    /// Snake activation: x + sin²(αx) / α, with α and 1/(α + 1e-9) shaped (1, 1, C).
    case snake(alpha: MLXArray, reciprocal: MLXArray)
    /// x + noise · linear(x), noise ~ N(0, 1) of shape (B, T, 1).
    case noise(SvaraSNACConv)
    /// x + block(x)
    case residual([SvaraSNACOp])
    case tanh
}

/// SNAC decoder: three layers of codes in, mono waveform out.
final class SvaraSNACDecoder {
    let sampleRate: Int
    /// Samples produced per code of the finest layer.
    let hopLength: Int
    let vqStrides: [Int]
    let codebookSize: Int
    /// Samples per frame (one code of the coarsest layer).
    var frameSamples: Int { hopLength * vqStrides[0] }

    private let codebooks: [MLXArray]  // (codebookSize, codebookDim)
    private let outProjections: [SvaraSNACConv]
    private let ops: [SvaraSNACOp]

    init(directory: URL) throws {
        let configURL = directory.appendingPathComponent("config.json")
        let weightsURL = directory.appendingPathComponent("model.safetensors")
        for url in [configURL, weightsURL] where !FileManager.default.fileExists(atPath: url.path) {
            throw SvaraSNACError.missingFile(url.path)
        }
        let config = try JSONDecoder().decode(SvaraSNACConfig.self, from: Data(contentsOf: configURL))
        guard config.attnWindowSize == nil else {
            throw SvaraSNACError.unsupported("local attention (attn_window_size) is not implemented")
        }
        let weights = try loadArrays(url: weightsURL)

        sampleRate = config.samplingRate
        hopLength = config.encoderRates.reduce(1, *)
        vqStrides = config.vqStrides
        codebookSize = config.codebookSize

        func array(_ key: String) throws -> MLXArray {
            guard let value = weights[key] else { throw SvaraSNACError.missingWeight(key) }
            return value.asType(.float32)
        }
        // weight = g · v / ‖v‖, the norm taken over every axis but the first.
        func conv(
            _ prefix: String, stride: Int = 1, padding: Int = 0, dilation: Int = 1, groups: Int = 1,
            transposed: Bool = false
        ) throws -> SvaraSNACConv {
            let v = try array("\(prefix).weight_v")
            let g = try array("\(prefix).weight_g")
            var weight = g * v / sqrt(sum(v * v, axes: [1, 2], keepDims: true))
            // Stored (in, kernel, out) for a transposed convolution; MLX wants (out, kernel, in).
            if transposed { weight = weight.swappedAxes(0, 2) }
            return SvaraSNACConv(
                weight: weight, bias: weights["\(prefix).bias"]?.asType(.float32), stride: stride,
                padding: padding, dilation: dilation, groups: groups, transposed: transposed)
        }
        func snake(_ prefix: String) throws -> SvaraSNACOp {
            let alpha = try array("\(prefix).alpha").reshaped([1, 1, -1])
            return .snake(alpha: alpha, reciprocal: 1 / (alpha + 1e-9))
        }
        func residual(_ prefix: String, dilation: Int, groups: Int) throws -> SvaraSNACOp {
            let p = "\(prefix).block.layers"
            return .residual([
                try snake("\(p).0"),
                .conv(try conv("\(p).1", padding: 3 * dilation, dilation: dilation, groups: groups)),
                try snake("\(p).2"),
                .conv(try conv("\(p).3")),
            ])
        }

        // Quantizer (codes → latent)
        var codebooks: [MLXArray] = []
        var outProjections: [SvaraSNACConv] = []
        for index in config.vqStrides.indices {
            let p = "quantizer.quantizers.\(index)"
            codebooks.append(try array("\(p).codebook.weight"))
            outProjections.append(try conv("\(p).out_proj"))
        }
        self.codebooks = codebooks
        self.outProjections = outProjections

        // Decoder (latent → waveform)
        let latentDim = config.latentDim ?? config.encoderDim * (1 << config.encoderRates.count)
        let root = "decoder.model.layers"
        var ops: [SvaraSNACOp] = []
        var layer = 0
        if config.depthwise {
            ops.append(.conv(try conv("\(root).0", padding: 3, groups: latentDim)))
            ops.append(.conv(try conv("\(root).1")))
            layer = 2
        } else {
            ops.append(.conv(try conv("\(root).0", padding: 3)))
            layer = 1
        }
        for (index, stride) in config.decoderRates.enumerated() {
            let outputDim = config.decoderDim >> (index + 1)
            let groups = config.depthwise ? outputDim : 1
            let p = "\(root).\(layer).block.layers"
            ops.append(try snake("\(p).0"))
            ops.append(
                .conv(try conv("\(p).1", stride: stride, padding: (stride + 1) / 2, transposed: true)))
            var next = 2
            if config.noise {
                ops.append(.noise(try conv("\(p).2.linear")))
                next = 3
            }
            for (offset, dilation) in [1, 3, 9].enumerated() {
                ops.append(try residual("\(p).\(next + offset)", dilation: dilation, groups: groups))
            }
            layer += 1
        }
        ops.append(try snake("\(root).\(layer)"))
        ops.append(.conv(try conv("\(root).\(layer + 1)", padding: 3)))
        ops.append(.tanh)
        self.ops = ops

        var all: [MLXArray] = codebooks + outProjections.flatMap { [$0.weight] + ($0.bias.map { [$0] } ?? []) }
        Self.collect(ops, into: &all)
        eval(all)
    }

    private static func collect(_ ops: [SvaraSNACOp], into arrays: inout [MLXArray]) {
        for op in ops {
            switch op {
            case .conv(let c), .noise(let c):
                arrays.append(c.weight)
                if let bias = c.bias { arrays.append(bias) }
            case .snake(let alpha, let reciprocal):
                arrays.append(alpha)
                arrays.append(reciprocal)
            case .residual(let inner):
                collect(inner, into: &arrays)
            case .tanh:
                break
            }
        }
    }

    private func run(_ ops: [SvaraSNACOp], _ input: MLXArray, key: inout MLXArray) -> MLXArray {
        var x = input
        for op in ops {
            switch op {
            case .conv(let c):
                x = c(x)
            case .snake(let alpha, let reciprocal):
                let s = sin(alpha * x)
                x = x + reciprocal * s * s
            case .noise(let linear):
                let (use, next) = MLXRandom.split(key: key)
                key = next
                let noise = MLXRandom.normal([x.dim(0), x.dim(1), 1], key: use)
                x = x + noise * linear(x)
            case .residual(let inner):
                x = x + run(inner, x, key: &key)
            case .tanh:
                x = tanh(x)
            }
        }
        return x
    }

    /// Decodes whole-sequence codes — `layers[i]` holds `frames · (vqStrides[0] / vqStrides[i])` codes —
    /// and returns `frames · frameSamples` samples in -1…1.
    ///
    /// Like the Python reference, the sequence is decoded a window of frames at a time with a little
    /// context on both sides, which bounds memory for long lines.
    func decode(
        layers: [[Int32]], noiseKey: MLXArray, windowFrames: Int = 32, contextFrames: Int = 2
    ) -> [Float] {
        precondition(layers.count == vqStrides.count)
        let coarsest = vqStrides[0]
        let perFrame = vqStrides.map { coarsest / $0 }
        let frames = layers[0].count / perFrame[0]
        var key = noiseKey
        var samples: [Float] = []
        samples.reserveCapacity(frames * frameSamples)

        var start = 0
        while start < frames {
            let end = min(start + windowFrames, frames)
            let first = max(0, start - contextFrames)
            let last = min(frames, end + contextFrames)

            var z: MLXArray?
            for (index, codes) in layers.enumerated() {
                let slice = Array(codes[(first * perFrame[index]) ..< (last * perFrame[index])])
                let embedded = codebooks[index][MLXArray(slice)].expandedDimensions(axis: 0)  // (1, T, D)
                var projected = outProjections[index](embedded)
                if vqStrides[index] > 1 {
                    projected = repeated(projected, count: vqStrides[index], axis: 1)
                }
                z = z.map { $0 + projected } ?? projected
            }
            guard let latent = z else { break }
            let audio = run(ops, latent, key: &key).reshaped([-1])
            let chunk = audio[((start - first) * frameSamples) ..< ((end - first) * frameSamples)]
            eval(chunk)
            samples.append(contentsOf: chunk.asArray(Float.self))
            start = end
        }
        return samples
    }
}
#endif
