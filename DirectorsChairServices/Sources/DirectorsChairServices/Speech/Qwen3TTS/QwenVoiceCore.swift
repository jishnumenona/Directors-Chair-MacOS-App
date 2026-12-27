// Public entry point: Qwen3-TTS 1.7B VoiceDesign (MLX weights) on Apple Silicon.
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
