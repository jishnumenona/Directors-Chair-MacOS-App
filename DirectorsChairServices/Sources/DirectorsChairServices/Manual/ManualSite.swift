// DirectorsChairServices/Manual/ManualSite.swift
//
// DC-0168 / DC-0169: the manual as a small set of web pages. The app's
// Help window shows these pages from a folder on this Mac; the website
// serves the same pages. They are made from the bundled chapters, so the
// two cannot drift apart.
//
// Files written: index.html (the contents), one page per chapter,
// manual.css, manual.js, search-index.js, and for agents on the web the
// chapters as plain Markdown plus llms.txt, an index of them.

import Foundation

public enum ManualSite {

    public struct File: Equatable, Sendable {
        public let path: String
        public let text: String
    }

    public enum Place: Sendable {
        /// Inside the app's Help window.
        case app
        /// On the website, under this address ("https://directorschair.app/manual/").
        case web(base: String)
    }

    /// Every file of the site, for the manual given.
    public static func files(for library: ManualLibrary, place: Place = .app) -> [File] {
        var files: [File] = [
            File(path: "manual.css", text: css),
            File(path: "manual.js", text: script),
            File(path: "search-index.js", text: searchIndex(for: library)),
            File(path: "index.html", text: contentsPage(library, place: place))
        ]
        for chapter in library.chapters {
            files.append(File(path: "\(chapter.id).html", text: chapterPage(chapter, in: library, place: place)))
        }
        if case .web(let base) = place {
            for chapter in library.chapters {
                files.append(File(path: "\(chapter.id).md", text: chapter.markdown + "\n"))
            }
            files.append(File(path: "llms.txt", text: agentsIndex(library, base: base)))
        }
        return files
    }

    /// Writes the site into a folder, replacing what it holds of it.
    public static func write(_ library: ManualLibrary, to folder: URL, place: Place = .app) throws {
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        for file in files(for: library, place: place) {
            try file.text.write(to: folder.appendingPathComponent(file.path), atomically: true, encoding: .utf8)
        }
    }

    // MARK: - Pages

    private static func link(_ chapter: String, _ section: String?) -> String {
        "\(chapter).html" + (section.map { "#\($0)" } ?? "")
    }

    private static func page(title: String, description: String, place: Place, sidebar: String, main: String) -> String {
        let isWeb: Bool
        if case .web = place { isWeb = true } else { isWeb = false }
        let home = isWeb ? "<a class=\"home\" href=\"../\">directorschair.app</a>" : ""
        return """
        <!doctype html>
        <html lang="en">
        <head>
        <meta charset="utf-8">
        <meta name="viewport" content="width=device-width, initial-scale=1">
        <title>\(ManualHTML.escape(title))</title>
        <meta name="description" content="\(ManualHTML.escape(description))">
        <link rel="stylesheet" href="manual.css">
        </head>
        <body class="\(isWeb ? "web" : "app")">
        <header class="bar">
          <a class="brand" href="index.html">DirectorsChair <span>Manual</span></a>
          <div class="search"><input id="q" type="search" placeholder="Search the manual" autocomplete="off" aria-label="Search the manual"><div id="results" hidden></div></div>
          \(home)
        </header>
        <div class="frame">
        <nav class="side" aria-label="Chapters">
        \(sidebar)
        </nav>
        <main>
        \(main)
        </main>
        </div>
        <script src="search-index.js"></script>
        <script src="manual.js"></script>
        </body>
        </html>
        """
    }

    private static func sidebar(_ library: ManualLibrary, current: ManualChapter?) -> String {
        var html = "<ol class=\"chapters\">"
        for chapter in library.chapters {
            let here = chapter.id == current?.id
            html += "<li\(here ? " class=\"here\"" : "")><a href=\"\(chapter.id).html\">\(ManualHTML.escape(chapter.title))</a>"
            if here {
                html += "<ul class=\"sections\">"
                for section in chapter.sections {
                    html += "<li><a href=\"#\(section.slug)\">\(ManualHTML.escape(section.title))</a></li>"
                }
                html += "</ul>"
            }
            html += "</li>"
        }
        return html + "</ol>"
    }

    private static func contentsPage(_ library: ManualLibrary, place: Place) -> String {
        var main = """
        <h1>DirectorsChair Manual</h1>
        <p class="lede">Everything the app can do, how to do it, and what it cannot do yet. Written for filmmakers, and for AI agents that drive the app: each task names the tool that does it.</p>
        <div class="cards">
        """
        for chapter in library.chapters {
            main += """
            <a class="card" href="\(chapter.id).html">
              <h2>\(ManualHTML.escape(chapter.title))</h2>
              <p>\(ManualHTML.escape(chapter.summary))</p>
              <span>\(chapter.sections.count) sections</span>
            </a>
            """
        }
        main += "</div>"
        if case .web = place {
            main += "<p class=\"agents-note\">For AI agents: <a href=\"llms.txt\">llms.txt</a> lists every chapter as plain Markdown. Inside the app, the same manual is read with the MCP tools <code>manual_index</code>, <code>manual_read</code> and <code>manual_search</code>.</p>"
        }
        return page(title: "DirectorsChair Manual", description: "The DirectorsChair user manual: every part of the app, for filmmakers and for AI agents.",
                    place: place, sidebar: sidebar(library, current: nil), main: main)
    }

    private static func chapterPage(_ chapter: ManualChapter, in library: ManualLibrary, place: Place) -> String {
        let body = ManualHTML.body(of: chapter, in: library, link: link)
        let index = library.chapters.firstIndex { $0.id == chapter.id } ?? 0
        var foot = "<footer class=\"turn\">"
        if index > 0 {
            let before = library.chapters[index - 1]
            foot += "<a class=\"prev\" href=\"\(before.id).html\"><span>Previous</span>\(ManualHTML.escape(before.title))</a>"
        } else {
            foot += "<span></span>"
        }
        if index + 1 < library.chapters.count {
            let after = library.chapters[index + 1]
            foot += "<a class=\"next\" href=\"\(after.id).html\"><span>Next</span>\(ManualHTML.escape(after.title))</a>"
        }
        foot += "</footer>"
        return page(title: "\(chapter.title) · DirectorsChair Manual", description: chapter.summary, place: place,
                    sidebar: sidebar(library, current: chapter), main: "<article>\(body)</article>\(foot)")
    }

    // MARK: - Search and agents

    /// The sections as a script the pages load, so search works from a
    /// folder as well as from a server.
    static func searchIndex(for library: ManualLibrary) -> String {
        var rows: [[String: String]] = []
        for chapter in library.chapters {
            rows.append(["c": chapter.title, "t": chapter.title, "u": "\(chapter.id).html", "x": plain(chapter.summary + " " + chapter.opening)])
            for section in chapter.sections {
                rows.append(["c": chapter.title, "t": section.title, "u": "\(chapter.id).html#\(section.slug)", "x": plain(section.body)])
            }
        }
        let data = (try? JSONSerialization.data(withJSONObject: rows, options: [.sortedKeys])) ?? Data("[]".utf8)
        // "</" inside a script would end it early.
        let json = String(decoding: data, as: UTF8.self).replacingOccurrences(of: "</", with: "<\\/")
        return "window.MANUAL_INDEX = \(json);\n"
    }

    private static func plain(_ markdown: String) -> String {
        var text = markdown
        for mark in ["**", "`", "|", "> ", "#"] { text = text.replacingOccurrences(of: mark, with: " ") }
        return text.split(whereSeparator: { $0 == "\n" || $0 == " " }).joined(separator: " ")
    }

    private static func agentsIndex(_ library: ManualLibrary, base: String) -> String {
        let root = base.hasSuffix("/") ? base : base + "/"
        var text = "# DirectorsChair Manual\n\n> The user manual of DirectorsChair, a macOS film pre-production app. Each chapter is plain Markdown. \"For agents\" blocks name the tool for a task, or say that no tool exists.\n\n## Chapters\n\n"
        for chapter in library.chapters {
            text += "- [\(chapter.title)](\(root)\(chapter.id).md): \(chapter.summary)\n"
        }
        return text
    }

    // MARK: - Look and behaviour

    static let css = """
    :root{--bg:#f6f6f4;--panel:#ffffff;--line:#dcdcd8;--text:#1c1c1e;--soft:#5a5f66;--dim:#8a8f96;--accent:#0a6f7a;--accent-soft:rgba(10,111,122,.10);--code:#efefec;--agents:#eef6f6;--agents-line:#0a6f7a;--mark:#ffe08a}
    @media (prefers-color-scheme:dark){:root{--bg:#1a1a1a;--panel:#1e1e1e;--line:#3a3a3a;--text:#e7eaee;--soft:#a3abb6;--dim:#727a85;--accent:#4fc3cf;--accent-soft:rgba(79,195,207,.12);--code:#2a2a2a;--agents:#17282a;--agents-line:#4fc3cf;--mark:#6b5a1e}}
    *{box-sizing:border-box}
    html{scroll-padding-top:68px;-webkit-text-size-adjust:100%}
    body{margin:0;background:var(--bg);color:var(--text);font:15px/1.6 -apple-system,BlinkMacSystemFont,"SF Pro Text","Segoe UI",Roboto,Helvetica,Arial,sans-serif}
    a{color:var(--accent);text-decoration:none}
    a:hover{text-decoration:underline}
    .bar{position:sticky;top:0;z-index:5;display:flex;align-items:center;gap:16px;height:52px;padding:0 16px;background:var(--panel);border-bottom:1px solid var(--line)}
    .brand{font-weight:700;color:var(--text);white-space:nowrap}
    .brand span{font-weight:400;color:var(--soft)}
    .home{margin-left:auto;font-size:13px;color:var(--soft);white-space:nowrap}
    .search{position:relative;flex:1;max-width:420px}
    .search input{width:100%;height:32px;padding:0 12px;border:1px solid var(--line);border-radius:8px;background:var(--bg);color:var(--text);font:inherit;font-size:14px}
    .search input:focus{outline:2px solid var(--accent);outline-offset:1px}
    #results{position:absolute;top:38px;left:0;right:0;max-height:70vh;overflow:auto;background:var(--panel);border:1px solid var(--line);border-radius:10px;box-shadow:0 12px 32px rgba(0,0,0,.25)}
    #results a{display:block;padding:10px 12px;border-bottom:1px solid var(--line);color:var(--text)}
    #results a:last-child{border-bottom:0}
    #results a:hover,#results a.on{background:var(--accent-soft);text-decoration:none}
    #results b{display:block;font-size:14px}
    #results small{display:block;color:var(--dim);font-size:11px;text-transform:uppercase;letter-spacing:.06em}
    #results span{display:block;color:var(--soft);font-size:12px;line-height:1.45}
    #results p{margin:0;padding:12px;color:var(--soft);font-size:13px}
    .frame{display:flex;align-items:flex-start;max-width:1240px;margin:0 auto}
    .side{position:sticky;top:52px;flex:none;width:280px;max-height:calc(100vh - 52px);overflow:auto;padding:20px 12px 40px 16px;border-right:1px solid var(--line);font-size:13px}
    .side ol,.side ul{list-style:none;margin:0;padding:0}
    .side .chapters>li>a{display:block;padding:6px 10px;border-radius:7px;color:var(--text);font-weight:600}
    .side .chapters>li.here>a{background:var(--accent-soft);color:var(--accent)}
    .side .sections{margin:4px 0 10px 10px;border-left:1px solid var(--line)}
    .side .sections a{display:block;padding:3px 10px;color:var(--soft)}
    .side .sections a:hover{color:var(--text);text-decoration:none}
    main{flex:1;min-width:0;padding:28px 32px 80px}
    article,.lede,.cards,.agents-note,.turn{max-width:820px}
    h1{font-size:30px;line-height:1.2;margin:0 0 14px;letter-spacing:-.01em}
    h2{font-size:21px;line-height:1.3;margin:44px 0 10px;padding-top:18px;border-top:1px solid var(--line)}
    h3{font-size:16px;margin:26px 0 8px}
    h4{font-size:14px;margin:20px 0 6px;color:var(--soft)}
    p{margin:0 0 12px}
    .lede{font-size:17px;color:var(--soft)}
    ul,ol{margin:0 0 12px;padding-left:24px}
    li{margin:3px 0}
    li>ul,li>ol{margin:4px 0}
    strong{font-weight:650}
    code{font:13px/1.4 ui-monospace,"SF Mono",Menlo,Consolas,monospace;background:var(--code);padding:1px 5px;border-radius:4px;overflow-wrap:anywhere}
    pre{background:var(--code);padding:12px 14px;border-radius:8px;overflow:auto;margin:0 0 14px}
    pre code{background:none;padding:0}
    hr{border:0;border-top:1px solid var(--line);margin:28px 0}
    .table{overflow-x:auto;margin:0 0 16px;border:1px solid var(--line);border-radius:8px}
    table{border-collapse:collapse;width:100%;font-size:14px}
    th,td{text-align:left;vertical-align:top;padding:8px 12px;border-bottom:1px solid var(--line)}
    th{background:var(--code);font-weight:650;white-space:nowrap}
    tr:last-child td{border-bottom:0}
    blockquote{margin:0 0 14px;padding:10px 14px;border-left:3px solid var(--line);color:var(--soft)}
    blockquote p:last-child{margin-bottom:0}
    blockquote.agents{background:var(--agents);border-left-color:var(--agents-line);border-radius:0 8px 8px 0;color:var(--text);font-size:14px}
    .cards{display:grid;grid-template-columns:repeat(auto-fill,minmax(250px,1fr));gap:12px;margin:24px 0}
    .card{display:block;padding:16px;background:var(--panel);border:1px solid var(--line);border-radius:10px;color:var(--text)}
    .card:hover{border-color:var(--accent);text-decoration:none}
    .card h2{font-size:15px;margin:0 0 6px;padding:0;border:0}
    .card p{font-size:13px;color:var(--soft);margin:0 0 10px}
    .card span{font-size:11px;color:var(--dim);text-transform:uppercase;letter-spacing:.06em}
    .agents-note{font-size:13px;color:var(--soft)}
    .turn{display:flex;justify-content:space-between;gap:16px;margin-top:56px;padding-top:20px;border-top:1px solid var(--line)}
    .turn a{font-weight:600}
    .turn a span{display:block;font-weight:400;font-size:11px;color:var(--dim);text-transform:uppercase;letter-spacing:.06em}
    .turn .next{text-align:right;margin-left:auto}
    mark{background:var(--mark);color:inherit;border-radius:2px}
    :target{scroll-margin-top:68px}
    @media (max-width:820px){
      .frame{display:block}
      .side{position:static;width:auto;max-height:none;border-right:0;border-bottom:1px solid var(--line);padding:12px 16px}
      .side .chapters>li:not(.here){display:none}
      .side .sections{max-height:180px;overflow:auto}
      main{padding:20px 16px 64px}
      .brand span{display:none}
      .home{display:none}
      h1{font-size:25px}
    }
    """

    static let script = """
    (function () {
      var input = document.getElementById('q'), box = document.getElementById('results');
      var index = window.MANUAL_INDEX || [];
      if (!input || !box) return;
      function esc(s) { return s.replace(/[&<>"]/g, function (c) { return {'&':'&amp;','<':'&lt;','>':'&gt;','"':'&quot;'}[c]; }); }
      function words(q) { return q.toLowerCase().split(/[^a-z0-9]+/).filter(function (w) { return w.length > 1; }); }
      function excerpt(text, word) {
        var at = text.toLowerCase().indexOf(word);
        if (at < 0) return esc(text.slice(0, 150));
        var from = Math.max(0, at - 60), to = Math.min(text.length, at + 110);
        return (from > 0 ? '…' : '') + esc(text.slice(from, at)) + '<mark>' + esc(text.slice(at, at + word.length)) + '</mark>' + esc(text.slice(at + word.length, to)) + (to < text.length ? '…' : '');
      }
      function search() {
        var ws = words(input.value);
        if (!ws.length) { box.hidden = true; box.innerHTML = ''; return; }
        var hits = [];
        index.forEach(function (row) {
          var title = row.t.toLowerCase(), body = row.x.toLowerCase(), score = 0;
          for (var i = 0; i < ws.length; i++) {
            var inTitle = title.split(ws[i]).length - 1, inBody = body.split(ws[i]).length - 1;
            if (inTitle + inBody === 0) return;
            score += inTitle * 12 + Math.min(inBody, 8);
          }
          hits.push({ row: row, score: score });
        });
        hits.sort(function (a, b) { return b.score - a.score; });
        box.innerHTML = hits.length ? hits.slice(0, 12).map(function (h) {
          return '<a href="' + h.row.u + '"><small>' + esc(h.row.c) + '</small><b>' + esc(h.row.t) + '</b><span>' + excerpt(h.row.x, ws[0]) + '</span></a>';
        }).join('') : '<p>Nothing in the manual has all of those words.</p>';
        box.hidden = false;
      }
      input.addEventListener('input', search);
      input.addEventListener('focus', search);
      input.addEventListener('keydown', function (e) {
        var links = box.querySelectorAll('a'), on = box.querySelector('a.on');
        var at = Array.prototype.indexOf.call(links, on);
        if (e.key === 'ArrowDown' || e.key === 'ArrowUp') {
          e.preventDefault();
          if (!links.length) return;
          if (on) on.classList.remove('on');
          at = e.key === 'ArrowDown' ? (at + 1) % links.length : (at <= 0 ? links.length - 1 : at - 1);
          links[at].classList.add('on');
          links[at].scrollIntoView({ block: 'nearest' });
        } else if (e.key === 'Enter') {
          var go = on || links[0];
          if (go) location.href = go.getAttribute('href');
        } else if (e.key === 'Escape') {
          box.hidden = true;
        }
      });
      document.addEventListener('click', function (e) { if (!box.contains(e.target) && e.target !== input) box.hidden = true; });
    })();
    """
}
