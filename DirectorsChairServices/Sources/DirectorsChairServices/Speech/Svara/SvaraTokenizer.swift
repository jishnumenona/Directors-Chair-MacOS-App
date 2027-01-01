// SvaraTokenizer.swift
//
// The Llama-3 tokenizer of svara-TTS, read from the model folder's tokenizer.json.
//
// swift-transformers 1.0.0 does the byte-pair encoding, but it has no `ignore_merges`: Llama-3 takes a
// pre-token that is itself a vocabulary entry as that one token, without running the merges. The two
// differ on Indic text (a vowel sign followed by a comma, say), and the speech model was trained on the
// former, so the split into pre-tokens and the whole-pre-token lookup are done here.

import Foundation
import Hub
import Tokenizers

enum SvaraTokenizerError: Error, LocalizedError {
    case missingFile(String)
    case invalid

    var errorDescription: String? {
        switch self {
        case .missingFile(let path): return "Voice model file not found: \(path)"
        case .invalid: return "The voice model's tokenizer could not be read."
        }
    }
}

final class SvaraTokenizer {
    private let base: any Tokenizer
    private let split: NSRegularExpression
    private let ignoreMerges: Bool

    /// The Llama-3 pre-tokenizer pattern, used when tokenizer.json does not carry one.
    private static let llama3Pattern =
        #"(?i:'s|'t|'re|'ve|'m|'ll|'d)|[^\r\n\p{L}\p{N}]?\p{L}+|\p{N}{1,3}| ?[^\s\p{L}\p{N}]+[\r\n]*|\s*[\r\n]+|\s+(?!\S)|\s+"#

    /// GPT-2 byte-level alphabet: printable bytes stand for themselves, the rest move to U+0100 onwards.
    private static let byteCharacters: [Swift.Character] = {
        var table = [Swift.Character](repeating: " ", count: 256)
        var shifted = 0
        for byte in 0 ..< 256 {
            let printable = (33 ... 126).contains(byte) || (161 ... 172).contains(byte) || (174 ... 255).contains(byte)
            let scalar = printable ? byte : 256 + shifted
            if !printable { shifted += 1 }
            table[byte] = Swift.Character(Unicode.Scalar(UInt32(scalar))!)
        }
        return table
    }()

    init(directory: URL) throws {
        let dataURL = directory.appendingPathComponent("tokenizer.json")
        guard FileManager.default.fileExists(atPath: dataURL.path) else {
            throw SvaraTokenizerError.missingFile(dataURL.path)
        }
        guard
            let data = try JSONSerialization.jsonObject(with: Data(contentsOf: dataURL)) as? [NSString: Any]
        else { throw SvaraTokenizerError.invalid }

        var config: [NSString: Any] = [:]
        if let raw = try? Data(contentsOf: directory.appendingPathComponent("tokenizer_config.json")),
            let parsed = try? JSONSerialization.jsonObject(with: raw) as? [NSString: Any]
        {
            config = parsed
        }
        // The published config names a class ("TokenizersBackend") swift-transformers does not know;
        // it is a plain byte-level BPE tokenizer.
        config["tokenizer_class"] = "PreTrainedTokenizerFast"
        base = try AutoTokenizer.from(
            tokenizerConfig: Config(config), tokenizerData: Config(data), strict: false)

        let model = data["model"] as? [NSString: Any]
        ignoreMerges = (model?["ignore_merges"] as? Bool) ?? true
        var pattern = Self.llama3Pattern
        if let pre = data["pre_tokenizer"] as? [NSString: Any] {
            let steps = (pre["pretokenizers"] as? [[NSString: Any]]) ?? [pre]
            for step in steps where (step["type"] as? String) == "Split" {
                if let regex = (step["pattern"] as? [NSString: Any])?["Regex"] as? String { pattern = regex }
            }
        }
        if let regex = try? NSRegularExpression(pattern: pattern) {
            split = regex
        } else {
            split = try NSRegularExpression(pattern: Self.llama3Pattern)
        }
    }

    /// Token ids of `text`, without the begin-of-text token.
    func encode(_ text: String) -> [Int] {
        guard ignoreMerges else { return base.encode(text: text, addSpecialTokens: false) }
        let ns = text as NSString
        var ids: [Int] = []
        var position = 0
        func add(_ range: NSRange) {
            guard range.length > 0 else { return }
            let piece = ns.substring(with: range)
            let byteLevel = String(piece.utf8.map { Self.byteCharacters[Int($0)] })
            if let id = base.convertTokenToId(byteLevel), id != base.unknownTokenId {
                ids.append(id)
            } else {
                ids.append(contentsOf: base.encode(text: piece, addSpecialTokens: false))
            }
        }
        for match in split.matches(in: text, range: NSRange(location: 0, length: ns.length)) {
            add(NSRange(location: position, length: match.range.location - position))
            add(match.range)
            position = match.range.location + match.range.length
        }
        add(NSRange(location: position, length: ns.length - position))
        return ids
    }
}
