// SvaraSpeechModel.swift
//
// The language-model half of svara-TTS: a Llama-3.2-3B (run by MLXLLM) that reads
// "<voice>: <text>" and writes SNAC audio-codec tokens.
//
// Prompt format, special token ids, sampling and the token → codec-code mapping follow
// mlx-audio (tts/models/llama/llama.py) and mlx-audio-swift (Models/Llama/LlamaTTS.swift).
// Portions adapted from mlx-audio-swift, © 2025 Prince Canuma, MIT License.

#if arch(arm64)
import Foundation
import MLX
import MLXLLM
import MLXLMCommon

enum SvaraSpeechError: Error, LocalizedError {
    case missingFile(String)
    case emptyText
    case noAudio

    var errorDescription: String? {
        switch self {
        case .missingFile(let path): return "Voice model file not found: \(path)"
        case .emptyText: return "There is no text to speak."
        case .noAudio: return "The voice model produced no audio for this line."
        }
    }
}

/// Token ids of the Orpheus / svara vocabulary.
enum SvaraTokens {
    static let beginOfText = 128_000
    static let endOfText = 128_009
    static let startOfSpeech = 128_257
    static let endOfSpeech = 128_258
    static let startOfHuman = 128_259
    static let endOfHuman = 128_260
    static let endOfAudio = 128_262
    /// The first audio token: token = audioBase + position-in-frame · 4096 + code.
    static let audioBase = 128_266
    static let codebookSize = 4096
    static let codesPerFrame = 7  // 1 + 2 + 4 codes of the three SNAC layers
    static let stops: Set<Int> = [endOfSpeech, endOfAudio, endOfText, 128_001]
}

struct SvaraSampling {
    var temperature: Float = 0.75
    var topP: Float = 0.9
    var topK: Int = 40
    var repetitionPenalty: Float = 1.1
    var repetitionContext: Int = 20
}

/// SplitMix64 — a small seedable generator, so a seed gives the same speech every time without
/// touching MLX's global random state.
struct SvaraRandom: RandomNumberGenerator {
    private var state: UInt64

    init(seed: UInt64?) {
        if let seed {
            state = seed
        } else {
            var system = SystemRandomNumberGenerator()
            state = system.next()
        }
    }

    mutating func next() -> UInt64 {
        state &+= 0x9E37_79B9_7F4A_7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return z ^ (z >> 31)
    }
}

final class SvaraSpeechModel {
    private let model: LlamaModel
    private let tokenizer: SvaraTokenizer

    init(directory: URL) throws {
        let configURL = directory.appendingPathComponent("config.json")
        for url in [configURL, directory.appendingPathComponent("model.safetensors")]
        where !FileManager.default.fileExists(atPath: url.path) {
            throw SvaraSpeechError.missingFile(url.path)
        }

        tokenizer = try SvaraTokenizer(directory: directory)

        // Model
        let configData = try Data(contentsOf: configURL)
        let llamaConfig = try JSONDecoder().decode(LlamaConfiguration.self, from: configData)
        let baseConfig = try JSONDecoder().decode(BaseConfiguration.self, from: configData)
        model = LlamaModel(llamaConfig)
        try loadWeights(
            modelDirectory: directory, model: model,
            perLayerQuantization: baseConfig.perLayerQuantization)
    }

    /// Token ids of the text alone (no special tokens).
    func textTokens(_ text: String) -> [Int] {
        tokenizer.encode(text)
    }

    /// [start of human] [begin of text] "<voice>: <text>" [end of text] [end of human]
    func promptTokens(text: String, voice: String) -> [Int] {
        let spoken = voice.isEmpty ? text : "\(voice): \(text)"
        return [SvaraTokens.startOfHuman, SvaraTokens.beginOfText] + textTokens(spoken)
            + [SvaraTokens.endOfText, SvaraTokens.endOfHuman]
    }

    /// Runs the model on `prompt` and returns the tokens it wrote, up to (not including) the end of
    /// speech. `reachedEnd` is false when it was still talking at `maxTokens`.
    func generate(
        prompt: [Int], maxTokens: Int, sampling: SvaraSampling, random: inout SvaraRandom
    ) -> (tokens: [Int], reachedEnd: Bool) {
        let cache = model.newCache(parameters: nil)
        var history = prompt
        var generated: [Int] = []
        var reachedEnd = false

        var logits = model(MLXArray(prompt.map { Int32($0) }).reshaped([1, prompt.count]), cache: cache)
        for step in 0 ..< maxTokens {
            if Task.isCancelled { break }
            let token = Self.sample(
                logits: logits[0, -1], history: history, sampling: sampling, random: &random)
            if SvaraTokens.stops.contains(token) {
                reachedEnd = true
                break
            }
            generated.append(token)
            history.append(token)
            if step % 64 == 63 { GPU.clearCache() }
            logits = model(MLXArray([Int32(token)]).reshaped([1, 1]), cache: cache)
        }
        GPU.clearCache()
        return (generated, reachedEnd)
    }

    /// Repetition penalty over the recent tokens, then top-k and top-p, then a draw at `temperature`.
    ///
    /// The reference filters by top-p over the whole vocabulary and then by top-k; both keep a prefix of
    /// the tokens ranked by probability, so taking the k best first and applying top-p to them (with
    /// probabilities of the full distribution) keeps exactly the same set.
    private static func sample(
        logits: MLXArray, history: [Int], sampling: SvaraSampling, random: inout SvaraRandom
    ) -> Int {
        let logits = logits.asType(.float32)
        if sampling.repetitionPenalty != 1, sampling.repetitionPenalty > 0, !history.isEmpty {
            let recent = Array(Set(history.suffix(sampling.repetitionContext))).sorted()
            let indices = MLXArray(recent.map { Int32($0) })
            let selected = logits[indices]
            logits[indices] = which(
                selected .< 0, selected * sampling.repetitionPenalty,
                selected / sampling.repetitionPenalty)
        }
        let logProbabilities = logits - logSumExp(logits)

        guard sampling.temperature > 0 else {
            return Int(argMax(logProbabilities).item(Int32.self))
        }

        let vocabulary = logProbabilities.dim(0)
        let k = sampling.topK > 0 ? min(sampling.topK, vocabulary) : vocabulary
        var candidates: MLXArray
        if k < vocabulary {
            candidates = argPartition(-logProbabilities, kth: k - 1, axis: -1)[0 ..< k]
        } else {
            candidates = MLXArray(Int32(0) ..< Int32(vocabulary))
        }
        candidates = candidates.asType(.int32)
        let values = logProbabilities[candidates]
        eval(candidates, values)
        let ids = candidates.asArray(Int32.self)
        let logs = values.asArray(Float.self)

        // Best first; ties broken by token id so the order never depends on the partition.
        let order = ids.indices.sorted { a, b in
            logs[a] != logs[b] ? logs[a] > logs[b] : ids[a] < ids[b]
        }
        var kept: [(id: Int, weight: Double)] = []
        var massAbove = 0.0
        let topP = Double(sampling.topP)
        for index in order {
            let logP = Double(logs[index])
            guard logP.isFinite else { continue }
            if topP > 0, topP < 1, !kept.isEmpty, massAbove >= topP { break }
            kept.append((Int(ids[index]), logP / Double(sampling.temperature)))
            massAbove += exp(logP)
        }
        guard let best = kept.first else { return Int(ids[order[0]]) }
        var total = 0.0
        let weights = kept.map { entry -> Double in
            let w = exp(entry.weight - best.weight)
            total += w
            return w
        }
        var draw = Double.random(in: 0 ..< total, using: &random)
        for (entry, weight) in zip(kept, weights) {
            draw -= weight
            if draw < 0 { return entry.id }
        }
        return kept[kept.count - 1].id
    }

    /// Turns the tokens the model wrote into the three SNAC code layers (1, 2 and 4 codes per frame).
    /// Frames that hold anything but seven in-range codes are left out.
    static func codeLayers(from generated: [Int]) -> [[Int32]] {
        var tokens = generated[...]
        if let start = generated.lastIndex(of: SvaraTokens.startOfSpeech) {
            tokens = generated[(start + 1)...]
        }
        let audio = tokens.filter { $0 >= SvaraTokens.audioBase }.map { $0 - SvaraTokens.audioBase }
        var layers: [[Int32]] = [[], [], []]
        let size = SvaraTokens.codebookSize
        let per = SvaraTokens.codesPerFrame
        for frame in 0 ..< audio.count / per {
            var codes = [Int32](repeating: 0, count: per)
            var valid = true
            for position in 0 ..< per {
                let code = audio[frame * per + position] - position * size
                if code < 0 || code >= size {
                    valid = false
                    break
                }
                codes[position] = Int32(code)
            }
            guard valid else { continue }
            layers[0].append(codes[0])
            layers[1].append(contentsOf: [codes[1], codes[4]])
            layers[2].append(contentsOf: [codes[2], codes[3], codes[5], codes[6]])
        }
        return layers
    }
}
#endif
