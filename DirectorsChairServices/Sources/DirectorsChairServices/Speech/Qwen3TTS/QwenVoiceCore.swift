// Public entry point: Qwen3-TTS 1.7B (MLX weights) on Apple Silicon —
// VoiceDesign (a voice from a description) and Base (a voice copied from a reference take).
// Portions adapted from mlx-audio-swift, © 2025 Prince Canuma, MIT License.

#if arch(arm64)
import Foundation
import MLX

public actor QwenVoiceCore {
    private var model: Qwen3TTSModel?
    private var loadedDirectory: URL?

    /// Touches no MLX state; the model loads on the first `speak`.
    public init() {}

    /// Speaks `text` in a voice designed from `instruct`.
    /// Loads lazily from `weightsDirectory` on first use (and reloads if the directory changes).
    ///
    /// - Parameters:
    ///   - language: Qwen's language name ("English", "Chinese", … or "Auto").
    ///   - instruct: the voice description plus emotion.
    ///   - seed: makes the result reproducible when set.
    /// - Returns: mono Float32 samples in -1…1 and their sample rate (24 kHz).
    public func speak(
        text: String, language: String, instruct: String, seed: UInt64?, weightsDirectory: URL
    ) async throws -> (samples: [Float], sampleRate: Int) {
        let model = try loadedModel(at: weightsDirectory)
        let codes = try model.generateCodes(text: text, language: language, instruct: instruct, seed: seed)
        try Task.checkCancellation()
        return (try model.decode(codes: codes), model.sampleRate)
    }

    /// Speaks `text` in the voice of a reference take (the Base model's in-context voice copying).
    /// Loads lazily from `modelDirectory` on first use (and reloads if the directory changes);
    /// which model a folder holds is read from its `config.json`.
    ///
    /// - Parameters:
    ///   - language: Qwen's language name ("English", "Chinese", … or "Auto").
    ///   - referenceSamples: the take to copy, mono, -1…1. Resampled to 24 kHz when needed; only the
    ///     first 15 seconds are used, so `referenceText` should cover no more than that.
    ///   - referenceText: the words spoken in the reference take.
    ///   - instruct: experimental — a delivery note placed in front of the prompt as a user turn.
    ///     `nil` gives the reference behaviour.
    ///   - seed: the same seed gives the same take.
    /// - Returns: only the new speech — mono Float32 samples in -1…1 at 24 kHz.
    public func speak(
        text: String, language: String, referenceSamples: [Float], referenceSampleRate: Int,
        referenceText: String, instruct: String?, seed: UInt64, modelDirectory: URL
    ) async throws -> [Float] {
        let model = try loadedModel(at: modelDirectory)
        return try model.copyVoice(
            text: text, language: language, referenceSamples: referenceSamples,
            referenceSampleRate: referenceSampleRate, referenceText: referenceText,
            instruct: instruct, seed: seed
        )
    }

    /// How alike the voices in two takes are, by the copying model's own
    /// measure of who is speaking. The scale is narrow: on takes measured
    /// on this Mac (28 Dec 2026) a man against a woman scored 0.93 to
    /// 0.95, another voice made from the same description 0.97, and a
    /// line copied from the take 0.99. For checks; nothing in the app
    /// decides by it.
    public func likeness(of first: [Float], sampleRate firstRate: Int, to second: [Float], sampleRate secondRate: Int,
                         modelDirectory: URL) throws -> Float {
        let model = try loadedModel(at: modelDirectory)
        let a = try model.voiceVector(samples: first, sampleRate: firstRate)
        let b = try model.voiceVector(samples: second, sampleRate: secondRate)
        var dot: Float = 0, lengthA: Float = 0, lengthB: Float = 0
        for index in 0..<min(a.count, b.count) {
            dot += a[index] * b[index]; lengthA += a[index] * a[index]; lengthB += b[index] * b[index]
        }
        return lengthA > 0 && lengthB > 0 ? dot / (lengthA.squareRoot() * lengthB.squareRoot()) : 0
    }

    /// Drops the model so memory is returned.
    public func unload() {
        guard model != nil else { return }
        model = nil
        loadedDirectory = nil
        // Hand MLX's recycled buffers back to the system (safe: a model was loaded, so MLX is up).
        GPU.clearCache()
    }

    private func loadedModel(at directory: URL) throws -> Qwen3TTSModel {
        let standardized = directory.standardizedFileURL
        if let model, loadedDirectory == standardized {
            return model
        }
        if model != nil {
            unload()
        }
        let loaded = try Qwen3TTSModel(directory: standardized)
        model = loaded
        loadedDirectory = standardized
        return loaded
    }
}
#endif
