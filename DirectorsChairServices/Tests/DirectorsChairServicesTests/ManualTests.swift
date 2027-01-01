// DC-0168: the user manual as a library, as HTML and as agent tools.

import XCTest
import DirectorsChairCore
@testable import DirectorsChairServices

@MainActor
final class ManualTests: XCTestCase {

    private let sound = """
    ---
    id: sound
    title: "Sound: voices and music"
    summary: Cast voices and voice the dialogue.
    order: 60
    ---
    # Sound

    The Sound section is where the film is heard.

    ## At a glance

    | You want to | Read |
    |---|---|
    | Voice a line | [Voice a line](#voice-a-line) |

    ## Voice a line

    Makes a take for one line. **Where:** **Sound › Score**.

    1. Select the line.
    2. Press **New take**.
       It takes a few seconds.
    - On this Mac it is free.
      - Qwen3-TTS speaks it.

    > **For agents:** `sound_lines_voice` (MCP) voices lines; `a|b` is not a column.

    ```
    ## not a heading
    ```

    ## Known limits

    A take does not change the line's length; see [Timing](03-timing.md#how-long-a-line-lasts).

    ## Known limits

    Twice on purpose.
    """

    private let timing = """
    ---
    id: timing
    title: Timing
    summary: How long everything lasts.
    order: 30
    ---
    # Timing

    ## How long a line lasts

    Its hand-set length, else an estimate from its words.
    """

    private func library() throws -> ManualLibrary {
        ManualLibrary(chapters: [try XCTUnwrap(ManualLibrary.chapter(file: "06-sound.md", text: sound)),
                                 try XCTUnwrap(ManualLibrary.chapter(file: "03-timing.md", text: timing))])
    }

    func testAChapterIsReadWithItsSectionsInOrder() throws {
        let manual = try library()
        XCTAssertEqual(manual.chapters.map(\.id), ["timing", "sound"], "chapters come in their stated order")
        let chapter = try XCTUnwrap(manual.chapter("sound"))
        XCTAssertEqual(chapter.title, "Sound: voices and music", "quotes round a title are dropped")
        XCTAssertEqual(chapter.summary, "Cast voices and voice the dialogue.")
        XCTAssertEqual(chapter.sections.map(\.slug), ["at-a-glance", "voice-a-line", "known-limits", "known-limits-2"])
        XCTAssertTrue(chapter.opening.hasPrefix("# Sound"))
        XCTAssertTrue(try XCTUnwrap(chapter.section("voice-a-line")).body.contains("## not a heading"),
                      "a heading inside a code block does not start a section")
        XCTAssertEqual(manual.chapter("06-sound.md")?.id, "sound", "a chapter is also found by its file name")
        XCTAssertEqual(manual.resolve("sound#voice-a-line")?.section?.title, "Voice a line")
        XCTAssertNil(manual.resolve("sound#nothing"))
        XCTAssertNil(ManualLibrary.chapter(file: "x.md", text: "no front matter"))
        XCTAssertEqual(ManualLibrary.slug("Getting consistent pictures — on this Mac!"), "getting-consistent-pictures-on-this-mac")
    }

    func testSearchFindsTheSectionWithEveryWord() throws {
        let manual = try library()
        let hits = manual.search("how to voice a line")
        XCTAssertEqual(hits.first?.address, "sound#voice-a-line", "a word in the heading counts for most")
        XCTAssertEqual(manual.search("take length").map(\.address), ["sound#known-limits"])
        XCTAssertTrue(manual.search("spaceship").isEmpty)
        XCTAssertTrue(manual.search("  ").isEmpty)
        XCTAssertEqual(manual.search("estimate").first?.excerpt.contains("an estimate from its words"), true)
    }

    func testAChapterBecomesHTMLWithWorkingLinks() throws {
        let manual = try library()
        let html = ManualHTML.body(of: try XCTUnwrap(manual.chapter("sound")), in: manual) { chapter, section in
            "page/\(chapter).html" + (section.map { "#\($0)" } ?? "")
        }
        XCTAssertTrue(html.contains("<h1 id=\"sound\">Sound</h1>"))
        XCTAssertTrue(html.contains("<h2 id=\"voice-a-line\">Voice a line</h2>"))
        XCTAssertTrue(html.contains("<h2 id=\"known-limits-2\">Known limits</h2>"), "a repeated heading keeps a distinct address")
        XCTAssertTrue(html.contains("<th>You want to</th><th>Read</th>"))
        XCTAssertTrue(html.contains("<td><a href=\"#voice-a-line\">Voice a line</a></td>"), "a link inside the chapter is left alone")
        XCTAssertTrue(html.contains("<a href=\"page/timing.html#how-long-a-line-lasts\">Timing</a>"), "a link to another chapter goes through the linker")
        XCTAssertTrue(html.contains("<ol><li>Select the line.</li><li>Press <strong>New take</strong>. It takes a few seconds.</li></ol>"), html)
        XCTAssertTrue(html.contains("<ul><li>On this Mac it is free.<ul><li>Qwen3-TTS speaks it.</li></ul></li></ul>"), html)
        XCTAssertTrue(html.contains("<blockquote class=\"agents\"><p><strong>For agents:</strong> <code>sound_lines_voice</code> (MCP) voices lines; <code>a|b</code> is not a column.</p></blockquote>"), html)
        XCTAssertTrue(html.contains("<pre><code>## not a heading</code></pre>"))
        XCTAssertTrue(html.contains("<strong>Sound › Score</strong>"))
        XCTAssertEqual(ManualHTML.cells(of: "| `a|b` | c \\| d |"), ["`a|b`", "c | d"])
        XCTAssertEqual(ManualHTML.escape("<a href=\"x\">&"), "&lt;a href=&quot;x&quot;&gt;&amp;")
    }

    func testAgentsCanListReadAndSearchTheManual() throws {
        let saved = ManualTools.library
        defer { ManualTools.library = saved }
        ManualTools.library = try library()
        func call(_ name: String, _ arguments: EditValue = [:]) throws -> EditValue {
            try ManualTools.run(name, EditArguments(arguments, tool: name))
        }
        let index = try call("manual_index")
        XCTAssertEqual(index["chapters"]?.arrayValue?.map { $0["id"]?.stringValue }, ["timing", "sound"])
        XCTAssertEqual(index["chapters"]?.arrayValue?[1]["sections"]?.arrayValue?.first?["slug"]?.stringValue, "at-a-glance")

        let whole = try call("manual_read", ["chapter": "timing"])
        XCTAssertEqual(whole["markdown"]?.stringValue?.hasPrefix("# Timing"), true)
        let section = try call("manual_read", ["chapter": "sound", "section": "voice-a-line"])
        XCTAssertEqual(section["markdown"]?.stringValue?.hasPrefix("## Voice a line"), true)
        XCTAssertEqual(try call("manual_read", ["chapter": "sound#known-limits"])["section"]?.stringValue, "known-limits")
        XCTAssertThrowsError(try call("manual_read", ["chapter": "sound", "section": "nowhere"])) {
            XCTAssertTrue("\($0)".contains("voice-a-line"), "the refusal lists the sections there are")
        }
        XCTAssertThrowsError(try call("manual_read", ["chapter": "cooking"]))

        let found = try call("manual_search", ["query": "voice a line"])
        XCTAssertEqual(found["results"]?.arrayValue?.first?["address"]?.stringValue, "sound#voice-a-line")
        XCTAssertEqual(try call("manual_search", ["query": "spaceship"])["results"]?.arrayValue?.count, 0)

        XCTAssertTrue(ManualTools.ids.isSubset(of: Set(EditorToolHost.hostSpecs.map(\.id))), "the server offers the manual tools")
        XCTAssertTrue(ManualTools.specs.allSatisfy(\.readOnly))
        ManualTools.library = ManualLibrary(chapters: [])
        XCTAssertThrowsError(try call("manual_index"))
    }

    /// The manual shipped in this build: every chapter reads, has what the
    /// writer's guide asks for, and every link in it leads somewhere.
    func testTheShippedManualIsWhole() throws {
        let manual = ManualLibrary.shared
        XCTAssertFalse(manual.isEmpty, "the chapters are bundled with the package")
        XCTAssertEqual(Set(manual.chapters.map(\.id)).count, manual.chapters.count, "chapter ids are unique")
        for chapter in manual.chapters {
            XCTAssertFalse(chapter.summary.isEmpty, "\(chapter.file) has a summary")
            XCTAssertLessThanOrEqual(chapter.summary.count, 200, "\(chapter.file): the summary is one sentence")
            XCTAssertTrue(chapter.opening.hasPrefix("# "), "\(chapter.file) opens with its title")
            XCTAssertEqual(Set(chapter.sections.map(\.slug)).count, chapter.sections.count, "\(chapter.file): section addresses are unique")
            XCTAssertNotNil(chapter.section("known-limits"), "\(chapter.file) says what does not work")
            let html = ManualHTML.body(of: chapter, in: manual) { id, section in "ok:\(id)" + (section.map { "#\($0)" } ?? "") }
            // Every link: inside the chapter, to another chapter and section that exist, or to the web.
            var rest = Substring(html)
            while let start = rest.range(of: "<a href=\"") {
                rest = rest[start.upperBound...]
                guard let end = rest.firstIndex(of: "\"") else { break }
                let target = String(rest[..<end])
                if target.hasPrefix("#") {
                    XCTAssertNotNil(chapter.section(String(target.dropFirst())), "\(chapter.file): no section \(target)")
                } else if target.hasPrefix("ok:") {
                    XCTAssertNotNil(manual.resolve(String(target.dropFirst(3))), "\(chapter.file): link to \(target.dropFirst(3)) leads nowhere")
                } else {
                    XCTAssertTrue(target.hasPrefix("https://") || target.hasPrefix("http://"),
                                  "\(chapter.file): link to \(target) is neither a chapter nor a web address")
                }
            }
        }
    }

    func testTheManualIsWrittenAsPagesForHelpAndForTheWebsite() throws {
        let manual = try library()
        let app = ManualSite.files(for: manual, place: .app)
        XCTAssertEqual(app.map(\.path).sorted(), ["index.html", "manual.css", "manual.js", "search-index.js", "sound.html", "timing.html"])
        let page = try XCTUnwrap(app.first { $0.path == "sound.html" }).text
        XCTAssertTrue(page.contains("<title>Sound: voices and music · DirectorsChair Manual</title>"))
        XCTAssertTrue(page.contains("<li class=\"here\"><a href=\"sound.html\">Sound: voices and music</a><ul class=\"sections\">"))
        XCTAssertTrue(page.contains("<a href=\"timing.html#how-long-a-line-lasts\">Timing</a>"), "a link to another chapter is a link to its page")
        XCTAssertTrue(page.contains("<a class=\"prev\" href=\"timing.html\">"))
        XCTAssertFalse(page.contains("directorschair.app"), "the Help window has no link out to the website")
        let index = try XCTUnwrap(app.first { $0.path == "search-index.js" }).text
        XCTAssertTrue(index.hasPrefix("window.MANUAL_INDEX = ["))
        XCTAssertTrue(index.contains("sound.html#voice-a-line"))

        let web = ManualSite.files(for: manual, place: .web(base: "https://example.test/manual"))
        XCTAssertTrue(web.contains { $0.path == "sound.md" }, "the website also serves the chapters as plain Markdown")
        let agents = try XCTUnwrap(web.first { $0.path == "llms.txt" }).text
        XCTAssertTrue(agents.contains("- [Timing](https://example.test/manual/timing.md): How long everything lasts."))
        XCTAssertTrue(try XCTUnwrap(web.first { $0.path == "index.html" }).text.contains("llms.txt"))

        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("dc-manual-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: folder) }
        try ManualSite.write(manual, to: folder)
        XCTAssertTrue(FileManager.default.fileExists(atPath: folder.appendingPathComponent("timing.html").path))
    }

    /// DC_MANUAL_SITE=<folder> writes the shipped manual there as the
    /// website's pages (DC_MANUAL_SITE_BASE sets the address they are
    /// served at); DC_MANUAL_HELP=<folder> writes it as the Help window's.
    func testWritesTheShippedManualWhenAsked() throws {
        let environment = ProcessInfo.processInfo.environment
        if let path = environment["DC_MANUAL_SITE"] {
            try ManualSite.write(.shared, to: URL(fileURLWithPath: path),
                                 place: .web(base: environment["DC_MANUAL_SITE_BASE"] ?? "https://directorschair.app/manual/"))
        }
        if let path = environment["DC_MANUAL_HELP"] {
            try ManualSite.write(.shared, to: URL(fileURLWithPath: path), place: .app)
        }
    }
}
