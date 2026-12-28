//
//  ManualWindow.swift
//  DirectorsChair-Desktop
//
//  DC-0168: the Help window. It shows the user manual that is bundled in
//  the app: the same chapters agents read over MCP and the website
//  serves, drawn by the same converter, so the three cannot disagree.
//  Help › DirectorsChair Manual (⌘?) opens it; any screen can open it at
//  a chapter or section with `ManualHelp.shared.open("sound#voice-lines")`.
//

import SwiftUI
import WebKit
import DirectorsChairServices

/// Where the manual's pages are on this Mac, and which one is wanted.
@MainActor
final class ManualHelp: ObservableObject {
    static let shared = ManualHelp()

    /// The address asked for last: "sound", "sound#voice-lines", or nil for the contents.
    @Published private(set) var wanted: String?
    /// Changes on every request, so asking for the same page twice shows it again.
    @Published private(set) var request = 0

    func open(_ address: String? = nil) {
        wanted = address
        request += 1
    }

    /// The folder the pages are written to: one per app build, so a new
    /// version of the app never shows an old manual.
    static var pagesFolder: URL {
        let info = Bundle.main.infoDictionary
        let build = "\(info?["CFBundleShortVersionString"] as? String ?? "0")-\(info?["CFBundleVersion"] as? String ?? "0")"
        return FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("DirectorsChair/Manual/\(build)", isDirectory: true)
    }

    /// Writes the pages (they are small; every launch writes them once, so
    /// a build under development always shows its own chapters).
    private static var written = false
    static func preparePages(in place: URL? = nil, library: ManualLibrary = .shared) throws -> URL {
        let folder = place ?? pagesFolder
        if !written || !FileManager.default.fileExists(atPath: folder.appendingPathComponent("index.html").path) {
            try ManualSite.write(library, to: folder, place: .app)
            written = true
        }
        return folder
    }

    /// The page for an address: a chapter's page, with the section as its fragment.
    static func page(for address: String?, in folder: URL, library: ManualLibrary = .shared) -> URL {
        guard let address, let found = library.resolve(address) else { return folder.appendingPathComponent("index.html") }
        var parts = URLComponents(url: folder.appendingPathComponent("\(found.chapter.id).html"), resolvingAgainstBaseURL: false)
        parts?.fragment = found.section?.slug
        return parts?.url ?? folder.appendingPathComponent("index.html")
    }
}

/// The window's content: the pages, with back, forward and contents in the toolbar.
struct ManualWindowView: View {
    @ObservedObject private var help = ManualHelp.shared
    @StateObject private var browser = ManualBrowser()

    var body: some View {
        Group {
            if let problem = browser.problem {
                ContentUnavailableView("The manual could not be shown", systemImage: "book.closed", description: Text(problem))
            } else {
                ManualWebView(browser: browser)
            }
        }
        .frame(minWidth: 760, minHeight: 520)
        .toolbar {
            ToolbarItemGroup(placement: .navigation) {
                Button { browser.web.goBack() } label: { Label("Back", systemImage: "chevron.left") }
                    .disabled(!browser.canGoBack)
                    .help("Back")
                Button { browser.web.goForward() } label: { Label("Forward", systemImage: "chevron.right") }
                    .disabled(!browser.canGoForward)
                    .help("Forward")
                Button { browser.show(nil) } label: { Label("Contents", systemImage: "list.bullet") }
                    .help("The manual's contents")
            }
        }
        .navigationTitle(browser.title.isEmpty ? "DirectorsChair Manual" : browser.title)
        .onAppear { browser.show(help.wanted) }
        .onChange(of: help.request) { _, _ in browser.show(help.wanted) }
    }
}

/// Holds the web view and follows where it is.
@MainActor
final class ManualBrowser: NSObject, ObservableObject, WKNavigationDelegate {
    let web: WKWebView
    @Published var canGoBack = false
    @Published var canGoForward = false
    @Published var title = ""
    @Published var problem: String?
    private var watching: [NSKeyValueObservation] = []

    override init() {
        let configuration = WKWebViewConfiguration()
        configuration.websiteDataStore = .nonPersistent()
        web = WKWebView(frame: .zero, configuration: configuration)
        super.init()
        web.navigationDelegate = self
        web.allowsBackForwardNavigationGestures = true
        web.setValue(false, forKey: "drawsBackground")
        watching = [
            web.observe(\.canGoBack) { [weak self] view, _ in Task { @MainActor in self?.canGoBack = view.canGoBack } },
            web.observe(\.canGoForward) { [weak self] view, _ in Task { @MainActor in self?.canGoForward = view.canGoForward } },
            web.observe(\.title) { [weak self] view, _ in Task { @MainActor in self?.title = view.title ?? "" } }
        ]
    }

    func show(_ address: String?) {
        do {
            let folder = try ManualHelp.preparePages()
            problem = nil
            web.loadFileURL(ManualHelp.page(for: address, in: folder), allowingReadAccessTo: folder)
        } catch {
            problem = error.localizedDescription
        }
    }

    /// The manual's own pages open here; a link to the web opens in the browser.
    nonisolated func webView(_ webView: WKWebView, decidePolicyFor action: WKNavigationAction) async -> WKNavigationActionPolicy {
        guard let url = action.request.url else { return .cancel }
        if url.isFileURL { return .allow }
        if ["http", "https", "mailto"].contains(url.scheme?.lowercased() ?? "") {
            await MainActor.run { _ = NSWorkspace.shared.open(url) }
        }
        return .cancel
    }
}

private struct ManualWebView: NSViewRepresentable {
    let browser: ManualBrowser
    func makeNSView(context: Context) -> WKWebView { browser.web }
    func updateNSView(_ view: WKWebView, context: Context) {}
}

/// Help › DirectorsChair Manual.
struct HelpCommands: Commands {
    @Environment(\.openWindow) private var openWindow

    var body: some Commands {
        CommandGroup(replacing: .help) {
            Button("DirectorsChair Manual") {
                ManualHelp.shared.open()
                openWindow(id: ManualWindowID.manual)
            }
            .keyboardShortcut("?", modifiers: .command)
            Button("Making a Film: the Order of Work") {
                ManualHelp.shared.open("making-a-film")
                openWindow(id: ManualWindowID.manual)
            }
            Button("For AI Agents") {
                ManualHelp.shared.open("agents")
                openWindow(id: ManualWindowID.manual)
            }
        }
    }
}

enum ManualWindowID {
    static let manual = "manual"
}
