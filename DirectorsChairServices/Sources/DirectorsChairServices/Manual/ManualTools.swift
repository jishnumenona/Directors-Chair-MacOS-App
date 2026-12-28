// DirectorsChairServices/Manual/ManualTools.swift
//
// DC-0168: the user manual as agent tools. An agent that connects to the
// app can list the chapters, read one or one section of one, and search
// the whole manual, so it learns what the app can do from the same text a
// person reads in Help. The tools read only; they need no project.

import DirectorsChairCore
import Foundation

public enum ManualTools {

    public static let category = "Manual"

    /// The manual these tools read. Tests put their own in.
    nonisolated(unsafe) public static var library: ManualLibrary = .shared

    public static let specs: [EditToolSpec] = [
        EditToolSpec(id: "manual_index", category: category, title: "The user manual's contents",
                     summary: "The DirectorsChair user manual: every chapter with a one-line summary and its section headings. Read this first to learn what the app can do and where each task is explained; then read a section with manual_read or look something up with manual_search.",
                     symbol: "book", readOnly: true),
        EditToolSpec(id: "manual_read", category: category, title: "Read the manual",
                     summary: "A chapter of the user manual, or one section of it, as Markdown. \"For agents\" blocks name the tool for each task, or say that no tool exists and a person must do it in the app.",
                     params: [
                        EditParamSpec("chapter", .string, "The chapter's id from manual_index, such as sound. An address such as sound#voice-a-line reads that section.", required: true),
                        EditParamSpec("section", .string, "A section of the chapter, by its slug from manual_index. Default: the whole chapter when it is short, else its opening and the list of its sections.")
                     ], symbol: "book.pages", readOnly: true),
        EditToolSpec(id: "manual_search", category: category, title: "Search the manual",
                     summary: "The sections of the user manual that best match some words, each with its address and an excerpt. Every word must appear in the section.",
                     params: [
                        EditParamSpec("query", .string, "What to look for, in a few words: \"fit line length to take\", \"location angle\".", required: true),
                        EditParamSpec("limit", .integer, "How many sections at most.", default: 6, min: 1, max: 20)
                     ], symbol: "magnifyingglass", readOnly: true)
    ]

    public static let ids = Set(specs.map(\.id))

    /// A whole chapter longer than this is answered with its opening and
    /// its section list, so an agent reads the part it needs.
    static let wholeChapterLimit = 24_000

    public static func run(_ name: String, _ args: EditArguments) throws -> EditValue {
        guard !library.isEmpty else {
            throw EditError.notFound("\(name): this build of the app carries no user manual.")
        }
        switch name {
        case "manual_index":
            return [
                "manual": "DirectorsChair user manual",
                "chapters": .array(library.chapters.map { chapter in
                    ["id": .string(chapter.id), "title": .string(chapter.title), "summary": .string(chapter.summary),
                     "sections": .array(chapter.sections.map { ["slug": .string($0.slug), "title": .string($0.title)] })]
                }),
                "note": "Read a chapter or a section with manual_read (chapter, section). Search with manual_search."
            ]

        case "manual_read":
            let wanted = try args.requireString("chapter")
            let address = args.string("section").map { wanted.contains("#") ? wanted : "\(wanted)#\($0)" } ?? wanted
            guard let found = library.resolve(address) else {
                if let chapter = library.chapter(String(address.split(separator: "#").first ?? "")) {
                    throw EditError.notFound("manual_read: \(chapter.id) has no section “\(address.split(separator: "#").last ?? "")”. Its sections: \(chapter.sections.map(\.slug).joined(separator: ", ")).")
                }
                throw EditError.notFound("manual_read: there is no chapter “\(wanted)”. The chapters: \(library.chapters.map(\.id).joined(separator: ", ")).")
            }
            let chapter = found.chapter
            if let section = found.section {
                return ["chapter": .string(chapter.id), "section": .string(section.slug), "title": .string(section.title),
                        "markdown": .string("## \(section.title)\n\n\(section.body)")]
            }
            if chapter.markdown.count <= wholeChapterLimit {
                return ["chapter": .string(chapter.id), "title": .string(chapter.title), "markdown": .string(chapter.markdown)]
            }
            return ["chapter": .string(chapter.id), "title": .string(chapter.title), "markdown": .string(chapter.opening),
                    "sections": .array(chapter.sections.map { ["slug": .string($0.slug), "title": .string($0.title)] }),
                    "note": "This chapter is long: read the section you need with manual_read (chapter, section)."]

        case "manual_search":
            let query = try args.requireString("query")
            let hits = library.search(query, limit: min(20, max(1, args.int("limit") ?? 6)))
            return [
                "query": .string(query),
                "results": .array(hits.map { hit in
                    ["address": .string(hit.address), "chapter": .string(hit.chapterTitle), "section": .string(hit.sectionTitle),
                     "excerpt": .string(hit.excerpt)]
                }),
                "note": .string(hits.isEmpty ? "Nothing in the manual has all of those words. Try fewer words, or manual_index."
                                : "Read a result with manual_read, giving its address as chapter.")
            ]

        default:
            throw EditError.notFound("\(name) is not a manual tool.")
        }
    }
}
