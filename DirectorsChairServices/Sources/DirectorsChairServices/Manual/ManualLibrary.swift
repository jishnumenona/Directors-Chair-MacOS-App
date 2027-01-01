// DirectorsChairServices/Manual/ManualLibrary.swift
//
// DC-0168: the user manual, one set of Markdown chapters shipped inside
// the app. The same text is shown in the app's Help, handed to agents
// over MCP (manual_index / manual_read / manual_search) and published on
// the website, so the three can never say different things.
//
// A chapter is a Markdown file with a small front matter (id, title,
// summary, order). A section is everything under one `##` heading; it is
// addressed as "chapter-id#heading-slug".

import Foundation

public struct ManualSection: Equatable, Sendable {
    /// The heading turned into an address: "voice-a-line".
    public let slug: String
    public let title: String
    /// The section's Markdown, without its own heading line.
    public let body: String
}

public struct ManualChapter: Equatable, Sendable, Identifiable {
    public let id: String
    public let title: String
    public let summary: String
    public let order: Int
    /// The file it came from, "06-sound.md": how chapters link to each other.
    public let file: String
    /// The chapter's Markdown after the front matter.
    public let markdown: String
    /// What comes before the first `##` heading: the title and opening.
    public let opening: String
    public let sections: [ManualSection]

    public func section(_ slug: String) -> ManualSection? {
        sections.first { $0.slug == slug } ?? sections.first { $0.slug == ManualLibrary.slug(slug) }
    }
}

public struct ManualHit: Equatable, Sendable {
    public let chapter: String
    public let chapterTitle: String
    /// nil when the match is in the chapter's opening.
    public let section: String?
    public let sectionTitle: String
    /// A sentence or two around the first match.
    public let excerpt: String
    public let score: Int
    /// "sound#voice-a-line", or "sound" for the opening.
    public var address: String { section.map { "\(chapter)#\($0)" } ?? chapter }
}

public final class ManualLibrary: @unchecked Sendable {

    /// The manual shipped with this build.
    public static let shared = ManualLibrary(directory: bundledDirectory)

    /// The chapters folder inside the package's resources.
    public static var bundledDirectory: URL? {
        Bundle.module.url(forResource: "Chapters", withExtension: nil)
    }

    public let chapters: [ManualChapter]

    public init(directory: URL?) {
        guard let directory,
              let names = try? FileManager.default.contentsOfDirectory(atPath: directory.path) else {
            chapters = []
            return
        }
        chapters = names.filter { $0.hasSuffix(".md") && !$0.hasPrefix("_") }.sorted()
            .compactMap { name in
                (try? String(contentsOf: directory.appendingPathComponent(name), encoding: .utf8))
                    .flatMap { Self.chapter(file: name, text: $0) }
            }
            .sorted { ($0.order, $0.file) < ($1.order, $1.file) }
    }

    public init(chapters: [ManualChapter]) {
        self.chapters = chapters.sorted { ($0.order, $0.file) < ($1.order, $1.file) }
    }

    public var isEmpty: Bool { chapters.isEmpty }

    /// A chapter by its id, or by the file name other chapters link to.
    public func chapter(_ id: String) -> ManualChapter? {
        let wanted = id.trimmingCharacters(in: .whitespaces)
        return chapters.first { $0.id == wanted } ?? chapters.first { $0.file == wanted }
            ?? chapters.first { $0.id.caseInsensitiveCompare(wanted) == .orderedSame }
    }

    /// "sound#voice-a-line" → the chapter and the section (nil for a bare chapter id).
    public func resolve(_ address: String) -> (chapter: ManualChapter, section: ManualSection?)? {
        let parts = address.split(separator: "#", maxSplits: 1).map(String.init)
        guard let first = parts.first, let chapter = chapter(first) else { return nil }
        guard parts.count > 1 else { return (chapter, nil) }
        guard let section = chapter.section(parts[1]) else { return nil }
        return (chapter, section)
    }

    // MARK: - Reading a file

    /// A heading as an address: lower case, letters and digits kept, every
    /// run of anything else one hyphen.
    public static func slug(_ heading: String) -> String {
        var out = ""
        var gap = false
        for scalar in heading.lowercased().unicodeScalars {
            // An apostrophe joins its word: "line's" is "lines", as on the web.
            if scalar == "'" || scalar == "\u{2019}" { continue }
            if CharacterSet.alphanumerics.contains(scalar) {
                if gap, !out.isEmpty { out.append("-") }
                out.unicodeScalars.append(scalar)
                gap = false
            } else {
                gap = true
            }
        }
        return out
    }

    static func chapter(file: String, text: String) -> ManualChapter? {
        let (meta, body) = frontMatter(of: text)
        guard let id = meta["id"], !id.isEmpty else { return nil }
        var opening: [String] = []
        var sections: [ManualSection] = []
        var title: String?
        var lines: [String] = []
        var seen: [String: Int] = [:]
        var fenced = false
        func close() {
            let text = lines.joined(separator: "\n").trimmingCharacters(in: .whitespacesAndNewlines)
            if let heading = title {
                var slug = Self.slug(heading)
                // Two sections with one heading: the second is "name-2".
                let count = (seen[slug] ?? 0) + 1
                seen[slug] = count
                if count > 1 { slug += "-\(count)" }
                sections.append(ManualSection(slug: slug, title: heading, body: text))
            } else {
                opening = lines
            }
            lines = []
        }
        for line in body.components(separatedBy: "\n") {
            if line.hasPrefix("```") { fenced.toggle() }
            if !fenced, line.hasPrefix("## ") {
                close()
                title = String(line.dropFirst(3)).trimmingCharacters(in: .whitespaces)
            } else {
                lines.append(line)
            }
        }
        close()
        return ManualChapter(
            id: id, title: meta["title"] ?? id, summary: meta["summary"] ?? "", order: Int(meta["order"] ?? "") ?? 1_000,
            file: file, markdown: body.trimmingCharacters(in: .whitespacesAndNewlines),
            opening: opening.joined(separator: "\n").trimmingCharacters(in: .whitespacesAndNewlines), sections: sections)
    }

    /// The `key: value` lines between the two `---` lines at the top, and
    /// the text after them. Quotes round a value are dropped.
    static func frontMatter(of text: String) -> (meta: [String: String], body: String) {
        let lines = text.components(separatedBy: "\n")
        guard lines.first?.trimmingCharacters(in: .whitespaces) == "---",
              let end = lines.dropFirst().firstIndex(where: { $0.trimmingCharacters(in: .whitespaces) == "---" }) else {
            return ([:], text)
        }
        var meta: [String: String] = [:]
        for line in lines[1..<end] {
            guard let colon = line.firstIndex(of: ":") else { continue }
            let key = line[..<colon].trimmingCharacters(in: .whitespaces)
            var value = line[line.index(after: colon)...].trimmingCharacters(in: .whitespaces)
            if value.count >= 2, let first = value.first, let last = value.last, first == last, first == "\"" || first == "'" {
                value = String(value.dropFirst().dropLast())
            }
            meta[key] = value
        }
        return (meta, lines[(end + 1)...].joined(separator: "\n"))
    }

    // MARK: - Search

    /// The sections that best match the words asked for. Every word must
    /// appear in the section; a word in a heading counts for more.
    public func search(_ query: String, limit: Int = 8) -> [ManualHit] {
        let words = Self.words(in: query)
        guard !words.isEmpty else { return [] }
        let phrase = query.lowercased().trimmingCharacters(in: .whitespacesAndNewlines)
        var hits: [ManualHit] = []
        for chapter in chapters {
            var parts: [(slug: String?, title: String, body: String)] = [(nil, chapter.title, chapter.summary + "\n" + chapter.opening)]
            parts += chapter.sections.map { ($0.slug, $0.title, $0.body) }
            for part in parts {
                let title = part.title.lowercased(), body = part.body.lowercased()
                var score = 0
                var all = true
                for word in words {
                    let inTitle = Self.count(of: word, in: title), inBody = Self.count(of: word, in: body)
                    if inTitle + inBody == 0 { all = false; break }
                    score += inTitle * 12 + min(inBody, 8)
                }
                guard all else { continue }
                if words.count > 1, body.contains(phrase) || title.contains(phrase) { score += 20 }
                hits.append(ManualHit(chapter: chapter.id, chapterTitle: chapter.title, section: part.slug,
                                      sectionTitle: part.title, excerpt: Self.excerpt(of: part.body, around: words[0]), score: score))
            }
        }
        return Array(hits.sorted { ($0.score, $1.address) > ($1.score, $0.address) }.prefix(max(1, limit)))
    }

    static func words(in query: String) -> [String] {
        let dull: Set<String> = ["the", "and", "for", "how", "can", "does", "what", "with", "into", "from", "that", "this", "are", "you",
                                 "to", "of", "in", "on", "is", "it", "do", "an", "or", "as", "at", "be", "by", "my", "me", "we", "if", "so"]
        var seen = Set<String>()
        return query.lowercased().components(separatedBy: CharacterSet.alphanumerics.inverted)
            .filter { $0.count >= 2 && !dull.contains($0) && seen.insert($0).inserted }
    }

    private static func count(of word: String, in text: String) -> Int {
        guard !word.isEmpty else { return 0 }
        var count = 0
        var from = text.startIndex
        while let range = text.range(of: word, range: from..<text.endIndex) {
            count += 1
            from = range.upperBound
        }
        return count
    }

    /// About 240 characters of plain text round the first place a word appears.
    static func excerpt(of markdown: String, around word: String) -> String {
        let plain = markdown.replacingOccurrences(of: "\n", with: " ")
            .replacingOccurrences(of: "**", with: "").replacingOccurrences(of: "`", with: "")
            .replacingOccurrences(of: "|", with: " ").replacingOccurrences(of: "  ", with: " ")
            .trimmingCharacters(in: .whitespaces)
        guard let found = plain.range(of: word, options: .caseInsensitive) else { return String(plain.prefix(240)) }
        let start = plain.index(found.lowerBound, offsetBy: -90, limitedBy: plain.startIndex) ?? plain.startIndex
        let end = plain.index(found.lowerBound, offsetBy: 150, limitedBy: plain.endIndex) ?? plain.endIndex
        return (start > plain.startIndex ? "…" : "") + plain[start..<end].trimmingCharacters(in: .whitespaces)
            + (end < plain.endIndex ? "…" : "")
    }
}
