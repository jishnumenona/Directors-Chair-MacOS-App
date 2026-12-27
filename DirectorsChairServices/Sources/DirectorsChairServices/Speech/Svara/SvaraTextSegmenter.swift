// SvaraTextSegmenter.swift
//
// Splits a long line into pieces the speech model can say in one go. Follows the segmenting of the
// Python reference (mlx-audio, tts/models/llama/llama.py), plus two things svara needs: the Devanagari
// danda counts as a sentence end, and a trailing emotion tag ("<sad>") is carried onto every piece.
//
// Portions adapted from mlx-audio, © 2025 Prince Canuma, MIT License.

import Foundation

enum SvaraTextSegmenter {
    static let maxCharacters = 300
    static let maxSentences = 8

    private static let sentenceEnd = try! NSRegularExpression(
        pattern: #"[.!?।॥]["')\]]*\s+|[。！？]"#)
    private static let clauseEnd = try! NSRegularExpression(pattern: #"[,;:]\s+|[，；：、]"#)
    private static let whitespace = try! NSRegularExpression(pattern: #"\s+"#)
    private static let trailingTag = try! NSRegularExpression(pattern: #"\s*<([A-Za-z_]+)>\s*$"#)

    /// The pieces of `text`, in order, each ending with the line's emotion tag when it has one.
    static func segments(for text: String) -> [String] {
        let unescaped = text.replacingOccurrences(of: "\\n", with: "\n")
            .replacingOccurrences(of: "\\t", with: "\t")
        let (body, tag) = splitEmotionTag(unescaped)
        var pieces: [String] = []
        for line in body.components(separatedBy: "\n") where !line.trimmingCharacters(in: .whitespaces).isEmpty {
            pieces.append(contentsOf: splitLong(line))
        }
        guard let tag else { return pieces }
        // One piece: leave the caller's own spelling of the line untouched.
        if pieces.count == 1, body.components(separatedBy: "\n").count == 1 {
            return [unescaped.trimmingCharacters(in: .whitespacesAndNewlines)]
        }
        return pieces.map { "\($0) <\(tag)>" }
    }

    /// Separates a trailing "<tag>" from the text before it.
    static func splitEmotionTag(_ text: String) -> (body: String, tag: String?) {
        let ns = text as NSString
        guard
            let match = trailingTag.firstMatch(in: text, range: NSRange(location: 0, length: ns.length))
        else { return (text, nil) }
        return (ns.substring(to: match.range.location), ns.substring(with: match.range(at: 1)))
    }

    /// Pieces of at most `maxCharacters` and `maxSentences`, cut at sentence ends where possible, then
    /// at clause ends, then at spaces.
    static func splitLong(
        _ text: String, maxCharacters: Int = maxCharacters, maxSentences: Int = maxSentences
    ) -> [String] {
        var segments: [String] = []
        var rest = text.trimmingCharacters(in: .whitespacesAndNewlines) as NSString

        func lastCut(_ pattern: NSRegularExpression, _ window: NSString, limit: Int? = nil) -> Int {
            var cuts: [Int] = []
            for match in pattern.matches(
                in: window as String, range: NSRange(location: 0, length: window.length))
            {
                let end = match.range.location + match.range.length
                let head = svaraTrimmingTrailingWhitespace(window.substring(to: end)) as NSString
                if head.length <= maxCharacters { cuts.append(end) }
            }
            if let limit { cuts = Array(cuts.prefix(limit)) }
            return cuts.last ?? 0
        }

        while rest.length > maxCharacters
            || sentenceEnd.numberOfMatches(
                in: rest as String, range: NSRange(location: 0, length: rest.length)) >= maxSentences
        {
            let window = rest.substring(to: min(rest.length, maxCharacters + 1)) as NSString
            var cut = lastCut(sentenceEnd, window, limit: maxSentences)
            if cut == 0 { cut = lastCut(clauseEnd, window) }
            if cut == 0 { cut = lastCut(whitespace, window) }
            if cut == 0 {
                // No place to cut: break at the limit, but never inside a composed character.
                cut = min(rest.length, maxCharacters)
                let composed = rest.rangeOfComposedCharacterSequence(at: cut - 1)
                cut = max(composed.location + composed.length, 1)
            }
            let head = svaraTrimmingTrailingWhitespace(rest.substring(to: cut))
            if !head.isEmpty { segments.append(head) }
            rest = rest.substring(from: cut).trimmingCharacters(in: .whitespacesAndNewlines) as NSString
        }
        if rest.length > 0 { segments.append(rest as String) }
        return segments
    }

    private static func svaraTrimmingTrailingWhitespace(_ text: String) -> String {
        var scalars = Substring(text)
        while let last = scalars.unicodeScalars.last, CharacterSet.whitespacesAndNewlines.contains(last) {
            scalars = scalars.dropLast()
        }
        return String(scalars)
    }
}
