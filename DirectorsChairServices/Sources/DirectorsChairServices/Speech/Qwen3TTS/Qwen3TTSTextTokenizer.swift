// Builds the Qwen2 byte-level BPE tokenizer in memory from vocab.json + merges.txt.
// Qwen3-TTS ships only the "slow" tokenizer files (no tokenizer.json), which
// swift-transformers cannot load from a folder, and the model folder must stay read-only.
// Portions adapted from mlx-audio-swift, © 2025 Prince Canuma, MIT License.

import Foundation
import Hub
import Tokenizers

enum Qwen3TTSTextTokenizer {
    /// The Qwen2 / GPT-2 style pre-tokenizer split pattern.
    private static let splitPattern =
        "(?i:'s|'t|'re|'ve|'m|'ll|'d)|[^\\r\\n\\p{L}\\p{N}]?\\p{L}+|\\p{N}{1,3}| ?[^\\s\\p{L}\\p{N}]+[\\r\\n]*|\\s*[\\r\\n]+|\\s+(?!\\S)|\\s+"

    static func load(from directory: URL) throws -> any Tokenizer {
        func json(_ name: String) throws -> [NSString: Any] {
            let url = directory.appendingPathComponent(name)
            guard let data = try? Data(contentsOf: url) else { throw Qwen3TTSError.missingFile(name) }
            guard let object = try JSONSerialization.jsonObject(with: data) as? [NSString: Any] else {
                throw Qwen3TTSError.tokenizer("\(name) is not a JSON object")
            }
            return object
        }

        let vocab = try json("vocab.json")
        var tokenizerConfig = try json("tokenizer_config.json")
        tokenizerConfig["tokenizer_class"] = "Qwen2Tokenizer"
        // No chat templating is needed here; the prompt is assembled by hand.
        tokenizerConfig["chat_template"] = nil

        let mergesURL = directory.appendingPathComponent("merges.txt")
        guard let mergesText = try? String(contentsOf: mergesURL, encoding: .utf8) else {
            throw Qwen3TTSError.missingFile("merges.txt")
        }
        let merges = mergesText.split(whereSeparator: \.isNewline)
            .filter { !$0.hasPrefix("#version") }
            .map { String($0) }

        var addedTokens = [[NSString: Any]]()
        if let decoder = tokenizerConfig["added_tokens_decoder"] as? [NSString: Any] {
            for (idText, info) in decoder {
                guard let id = Int(idText as String), let info = info as? [NSString: Any],
                      let content = info["content"] as? String else { continue }
                addedTokens.append([
                    "id": id,
                    "content": content,
                    "single_word": info["single_word"] as? Bool ?? false,
                    "lstrip": info["lstrip"] as? Bool ?? false,
                    "rstrip": info["rstrip"] as? Bool ?? false,
                    "normalized": info["normalized"] as? Bool ?? false,
                    "special": info["special"] as? Bool ?? true,
                ])
            }
            addedTokens.sort { ($0["id"] as? Int ?? 0) < ($1["id"] as? Int ?? 0) }
        }

        let tokenizerData: [NSString: Any] = [
            "version": "1.0",
            "added_tokens": addedTokens,
            "pre_tokenizer": [
                "type": "Sequence",
                "pretokenizers": [
                    [
                        "type": "Split",
                        "pattern": ["Regex": splitPattern],
                        "behavior": "Isolated",
                        "invert": false,
                    ] as [NSString: Any],
                    [
                        "type": "ByteLevel",
                        "add_prefix_space": false,
                        "trim_offsets": true,
                        "use_regex": false,
                    ] as [NSString: Any],
                ],
            ] as [NSString: Any],
            "decoder": [
                "type": "ByteLevel",
                "add_prefix_space": true,
                "trim_offsets": true,
                "use_regex": true,
            ] as [NSString: Any],
            "model": [
                "type": "BPE",
                "continuing_subword_prefix": "",
                "end_of_word_suffix": "",
                "fuse_unk": false,
                "byte_fallback": false,
                "ignore_merges": false,
                "vocab": vocab,
                "merges": merges,
            ] as [NSString: Any],
        ]

        do {
            return try AutoTokenizer.from(
                tokenizerConfig: Config(tokenizerConfig), tokenizerData: Config(tokenizerData)
            )
        } catch {
            throw Qwen3TTSError.tokenizer(error.localizedDescription)
        }
    }
}
