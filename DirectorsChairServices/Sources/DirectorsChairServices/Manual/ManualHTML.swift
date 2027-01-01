// DirectorsChairServices/Manual/ManualHTML.swift
//
// DC-0168: the manual's Markdown as HTML, for the app's Help and for the
// website. One converter for both, so a chapter looks and links the same
// in each. It handles the Markdown the chapters use (see docs/manual/
// _STYLE.md): headings, paragraphs, lists one level deep, tables, quotes,
// fenced code, rules, and bold / italic / code / links inside a line.

import Foundation

public enum ManualHTML {

    /// Where a link to another chapter should go. Given the chapter's id
    /// and an optional section slug, returns the address to write.
    public typealias Linker = @Sendable (_ chapter: String, _ section: String?) -> String

    /// A chapter's body as HTML. Headings carry their slug as `id`, so a
    /// section can be scrolled to. Links to other chapters, written as
    /// `06-sound.md#voice-a-line`, go through `link`.
    public static func body(of chapter: ManualChapter, in library: ManualLibrary, link: Linker) -> String {
        render(chapter.markdown, library: library, link: link)
    }

    public static func escape(_ text: String) -> String {
        text.replacingOccurrences(of: "&", with: "&amp;").replacingOccurrences(of: "<", with: "&lt;")
            .replacingOccurrences(of: ">", with: "&gt;").replacingOccurrences(of: "\"", with: "&quot;")
    }

    // MARK: - Blocks

    static func render(_ markdown: String, library: ManualLibrary, link: Linker) -> String {
        let lines = markdown.components(separatedBy: "\n")
        var html: [String] = []
        var slugs: [String: Int] = [:]
        var index = 0
        func inline(_ text: String) -> String { Self.inline(text, library: library, link: link) }

        while index < lines.count {
            let line = lines[index]
            let trimmed = line.trimmingCharacters(in: .whitespaces)

            if trimmed.isEmpty { index += 1; continue }

            // Fenced code.
            if trimmed.hasPrefix("```") {
                var code: [String] = []
                index += 1
                while index < lines.count, !lines[index].trimmingCharacters(in: .whitespaces).hasPrefix("```") {
                    code.append(lines[index])
                    index += 1
                }
                index += 1
                html.append("<pre><code>\(escape(code.joined(separator: "\n")))</code></pre>")
                continue
            }

            // Headings.
            if let level = headingLevel(of: trimmed) {
                let title = String(trimmed.dropFirst(level + 1)).trimmingCharacters(in: .whitespaces)
                var slug = ManualLibrary.slug(title)
                if level == 2 {
                    let count = (slugs[slug] ?? 0) + 1
                    slugs[slug] = count
                    if count > 1 { slug += "-\(count)" }
                }
                html.append("<h\(level) id=\"\(escape(slug))\">\(inline(title))</h\(level)>")
                index += 1
                continue
            }

            // A rule.
            if trimmed == "---" || trimmed == "***" { html.append("<hr>"); index += 1; continue }

            // A table: a row of cells, then a row of dashes.
            if trimmed.hasPrefix("|"), index + 1 < lines.count, isTableRule(lines[index + 1]) {
                let head = cells(of: trimmed)
                index += 2
                var rows: [[String]] = []
                while index < lines.count, lines[index].trimmingCharacters(in: .whitespaces).hasPrefix("|") {
                    rows.append(cells(of: lines[index]))
                    index += 1
                }
                var table = "<div class=\"table\"><table><thead><tr>"
                table += head.map { "<th>\(inline($0))</th>" }.joined()
                table += "</tr></thead><tbody>"
                for row in rows {
                    table += "<tr>" + (0..<head.count).map { "<td>\(inline($0 < row.count ? row[$0] : ""))</td>" }.joined() + "</tr>"
                }
                html.append(table + "</tbody></table></div>")
                continue
            }

            // A quote. "> **For agents:** …" becomes its own kind of box.
            if trimmed.hasPrefix(">") {
                var quoted: [String] = []
                while index < lines.count, lines[index].trimmingCharacters(in: .whitespaces).hasPrefix(">") {
                    var text = lines[index].trimmingCharacters(in: .whitespaces).dropFirst()
                    if text.hasPrefix(" ") { text = text.dropFirst() }
                    quoted.append(String(text))
                    index += 1
                }
                let forAgents = quoted.first?.hasPrefix("**For agents") ?? false
                let inner = render(quoted.joined(separator: "\n"), library: library, link: link)
                html.append("<blockquote\(forAgents ? " class=\"agents\"" : "")>\(inner)</blockquote>")
                continue
            }

            // A list, one level of nesting.
            if listMarker(of: line) != nil {
                html.append(list(lines, from: &index, indent: indent(of: line), inline: inline))
                continue
            }

            // A paragraph: lines until a blank one or another kind of block.
            var paragraph: [String] = []
            while index < lines.count {
                let next = lines[index].trimmingCharacters(in: .whitespaces)
                if next.isEmpty || next.hasPrefix("```") || next.hasPrefix(">") || headingLevel(of: next) != nil
                    || listMarker(of: lines[index]) != nil
                    || (next.hasPrefix("|") && index + 1 < lines.count && isTableRule(lines[index + 1])) { break }
                paragraph.append(next)
                index += 1
            }
            html.append("<p>\(inline(paragraph.joined(separator: " ")))</p>")
        }
        return html.joined(separator: "\n")
    }

    private static func headingLevel(of line: String) -> Int? {
        let hashes = line.prefix { $0 == "#" }.count
        guard (1...4).contains(hashes), line.dropFirst(hashes).hasPrefix(" ") else { return nil }
        return hashes
    }

    private static func isTableRule(_ line: String) -> Bool {
        let trimmed = line.trimmingCharacters(in: .whitespaces)
        return trimmed.hasPrefix("|") && trimmed.contains("-")
            && trimmed.allSatisfy { "|-: ".contains($0) }
    }

    /// The cells of a table row. A pipe inside `code` or written `\|` is
    /// part of its cell.
    static func cells(of row: String) -> [String] {
        var cells: [String] = []
        var cell = ""
        var inCode = false
        var previous: Swift.Character?
        for character in row.trimmingCharacters(in: .whitespaces) {
            if character == "`" { inCode.toggle() }
            if character == "|", !inCode, previous != "\\" {
                cells.append(cell)
                cell = ""
            } else {
                if character == "|", previous == "\\" { cell.removeLast() }
                cell.append(character)
            }
            previous = character
        }
        cells.append(cell)
        if cells.first?.trimmingCharacters(in: .whitespaces).isEmpty == true { cells.removeFirst() }
        if cells.last?.trimmingCharacters(in: .whitespaces).isEmpty == true { cells.removeLast() }
        return cells.map { $0.trimmingCharacters(in: .whitespaces) }
    }

    private static func indent(of line: String) -> Int { line.prefix { $0 == " " }.count }

    /// "ul" or "ol" and the text after the marker, when a line starts a list item.
    private static func listMarker(of line: String) -> (ordered: Bool, text: String)? {
        let trimmed = line.trimmingCharacters(in: .whitespaces)
        if trimmed.hasPrefix("- ") || trimmed.hasPrefix("* ") { return (false, String(trimmed.dropFirst(2))) }
        let digits = trimmed.prefix { $0.isNumber }
        if !digits.isEmpty, digits.count <= 3, trimmed.dropFirst(digits.count).hasPrefix(". ") {
            return (true, String(trimmed.dropFirst(digits.count + 2)))
        }
        return nil
    }

    private static func list(_ lines: [String], from index: inout Int, indent base: Int, inline: (String) -> String) -> String {
        guard let first = listMarker(of: lines[index]) else { return "" }
        let tag = first.ordered ? "ol" : "ul"
        var html = "<\(tag)>"
        while index < lines.count {
            let line = lines[index]
            if line.trimmingCharacters(in: .whitespaces).isEmpty {
                // A blank line ends the list unless the next line carries it on.
                guard index + 1 < lines.count, indent(of: lines[index + 1]) >= base,
                      listMarker(of: lines[index + 1]) != nil || indent(of: lines[index + 1]) > base else { break }
                index += 1
                continue
            }
            let depth = indent(of: line)
            guard depth >= base, let item = listMarker(of: line), depth < base + 2, item.ordered == first.ordered else { break }
            var text = item.text
            index += 1
            var nested = ""
            while index < lines.count {
                let next = lines[index]
                if next.trimmingCharacters(in: .whitespaces).isEmpty { break }
                let nextDepth = indent(of: next)
                if nextDepth >= base + 2, listMarker(of: next) != nil {
                    nested += list(lines, from: &index, indent: nextDepth, inline: inline)
                } else if nextDepth >= base + 2 {
                    text += " " + next.trimmingCharacters(in: .whitespaces)   // a wrapped line of the same item
                    index += 1
                } else {
                    break
                }
            }
            html += "<li>\(inline(text))\(nested)</li>"
        }
        return html + "</\(tag)>"
    }

    // MARK: - Inside a line

    static func inline(_ text: String, library: ManualLibrary, link: Linker) -> String {
        var out = ""
        var rest = Substring(text)
        func take(_ open: String, _ close: String) -> Substring? {
            guard rest.hasPrefix(open), let end = rest.dropFirst(open.count).range(of: close) else { return nil }
            let inner = rest[rest.index(rest.startIndex, offsetBy: open.count)..<end.lowerBound]
            guard !inner.isEmpty else { return nil }
            rest = rest[end.upperBound...]
            return inner
        }
        while let character = rest.first {
            if character == "`", let code = take("`", "`") {
                out += "<code>\(escape(String(code)))</code>"
            } else if character == "*", let bold = take("**", "**") {
                out += "<strong>\(inline(String(bold), library: library, link: link))</strong>"
            } else if character == "*", let italic = take("*", "*"), !italic.hasPrefix(" ") {
                out += "<em>\(inline(String(italic), library: library, link: link))</em>"
            } else if character == "[", let label = take("[", "]("), let close = rest.firstIndex(of: ")") {
                let target = String(rest[..<close])
                rest = rest[rest.index(after: close)...]
                out += "<a href=\"\(escape(address(for: target, library: library, link: link)))\">\(inline(String(label), library: library, link: link))</a>"
            } else {
                out += escape(String(character))
                rest = rest.dropFirst()
            }
        }
        return out
    }

    /// A link target as written in a chapter. Another chapter's file name
    /// (with or without a section) goes through `link`; a bare `#section`
    /// and anything else is left as it is.
    static func address(for target: String, library: ManualLibrary, link: Linker) -> String {
        let parts = target.split(separator: "#", maxSplits: 1, omittingEmptySubsequences: false).map(String.init)
        guard let file = parts.first, file.hasSuffix(".md"), !file.contains("/"), let chapter = library.chapter(file) else {
            return target
        }
        return link(chapter.id, parts.count > 1 && !parts[1].isEmpty ? parts[1] : nil)
    }
}
