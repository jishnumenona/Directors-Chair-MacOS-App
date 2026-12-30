// DC-0140: the AI Services pane renders from this Mac's real state.
// With TEST_RUNNER_DC_AI_PANE_SNAPSHOT=<folder> the rendering is also
// written there as ai-services-pane.png, to be looked at.

import AppKit
import SwiftUI
import XCTest
@testable import DirectorsChair_Desktop
import DirectorsChairServices

@MainActor
final class AIServicesPaneTests: XCTestCase {
    func testThePaneLaysOutAtThePreferencesWidth() async throws {
        let health = ServiceHealthModel()
        let comfy = ComfySetupModel()
        await comfy.refresh()
        let open: Set<AILocalEngine> = ProcessInfo.processInfo.environment["DC_AI_PANE_SNAPSHOT"] == nil ? [] : [.localVoice, .voiceChanger]
        let pane = AIServicesPane(prefs: .shared, health: health, comfy: comfy, expanded: open)
            .padding(28)
            .frame(width: 600)
            .fixedSize(horizontal: false, vertical: true)
            .background(Color(nsColor: .windowBackgroundColor))
            .preferredColorScheme(.dark)
        let hosting = NSHostingView(rootView: pane)
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 600, height: 400),
                              styleMask: [.borderless], backing: .buffered, defer: false)
        window.appearance = NSAppearance(named: .darkAqua)
        window.contentView = hosting
        // Let the pane's own checks (server, local models, ComfyUI) finish.
        for _ in 0..<40 {
            try await Task.sleep(nanoseconds: 150_000_000)
            if case .checked = health.state { break }
            if case .unreachable = health.state { break }
        }
        try await Task.sleep(nanoseconds: 300_000_000)
        let size = hosting.fittingSize
        XCTAssertEqual(size.width, 600, accuracy: 1)
        XCTAssertGreaterThan(size.height, 600, "six tasks, six engines and the server do not fit in less")
        hosting.frame = NSRect(origin: .zero, size: size)
        window.setContentSize(size)
        hosting.layoutSubtreeIfNeeded()

        guard let folder = ProcessInfo.processInfo.environment["DC_AI_PANE_SNAPSHOT"] else { return }
        let bitmap = try XCTUnwrap(hosting.bitmapImageRepForCachingDisplay(in: hosting.bounds))
        hosting.cacheDisplay(in: hosting.bounds, to: bitmap)
        let png = try XCTUnwrap(bitmap.representation(using: .png, properties: [:]))
        try png.write(to: URL(fileURLWithPath: folder).appendingPathComponent("ai-services-pane.png"))
    }

    /// DC-0196 (phase 2): the voice changer's row with the app's own download
    /// before it starts, while it runs and after it failed. With
    /// TEST_RUNNER_DC_AI_PANE_SNAPSHOT=<folder> each is written there as
    /// voice-changer-row-<state>.png.
    func testTheVoiceChangerRowShowsItsDownloadInEachState() async throws {
        let base = FileManager.default.temporaryDirectory.appendingPathComponent("dc-changer-row-\(UUID().uuidString)", isDirectory: true)
        let suite = "dc-changer-row-\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        let savedDownload = VoiceChangerDownload.shared, savedDefaults = VoiceChangerInstall.defaults
        VoiceChangerInstall.defaults = defaults
        defer {
            VoiceChangerDownload.shared = savedDownload
            VoiceChangerInstall.defaults = savedDefaults
            defaults.removePersistentDomain(forName: suite)
            try? FileManager.default.removeItem(at: base)
        }

        let health = ServiceHealthModel()
        let comfy = ComfySetupModel()
        var heights: [String: CGFloat] = [:]
        for state in ["closed", "before", "running", "failed"] {
            let fetcher = RowFetcher(fails: state == "failed")
            let download = VoiceChangerDownload(root: base.appendingPathComponent(state, isDirectory: true), fetcher: fetcher,
                                                runner: RowRunner(), freeBytes: { _ in 500_000_000_000 }, appleSilicon: true,
                                                selfTest: { _, _, _ in nil }, choose: { _ in })
            VoiceChangerDownload.shared = download
            if state == "running" || state == "failed" { try await download.start() }
            if state == "failed" { await download.wait() }
            if state == "running" {
                for _ in 0..<100 where await download.status().detail.hasSuffix("MB") == false { try await Task.sleep(nanoseconds: 20_000_000) }
            }

            let status = await download.status()
            let row = VoiceChangerDownload.row(for: status, chosenFolder: "")
            switch state {
            case "running":
                XCTAssertEqual(row.pill, "Downloading 0%")
                XCTAssertEqual(row.text, "Step 1 of 5 · Fetching the installer · 5 MB of 14.8 MB")
                XCTAssertEqual(row.actions, [.stop])
            case "failed":
                XCTAssertEqual(row.pill, "Download failed")
                XCTAssertEqual(row.text, "The download stopped at 0%. Fetching the installer did not finish: The Internet connection appears to be offline. Check the connection and download again; what is finished is kept.")
                XCTAssertEqual(row.actions, [.tryAgain, .remove])
            default:
                XCTAssertEqual(row.pill, "Not downloaded · \(VoiceChangerDownload.size(SeedVCRecipe.shipped.downloadBytes))")
                XCTAssertEqual(row.actions, [.download])
            }

            let pane = AIServicesPane(prefs: .shared, health: health, comfy: comfy, expanded: state == "closed" ? [] : [.voiceChanger])
                .defaultAppStorage(defaults)
                .padding(28)
                .frame(width: 600)
                .fixedSize(horizontal: false, vertical: true)
                .background(Color(nsColor: .windowBackgroundColor))
                .preferredColorScheme(.dark)
            let hosting = NSHostingView(rootView: pane)
            let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 600, height: 400),
                                  styleMask: [.borderless], backing: .buffered, defer: false)
            window.appearance = NSAppearance(named: .darkAqua)
            window.contentView = hosting
            // The row reads the download when it appears.
            try await Task.sleep(nanoseconds: 900_000_000)
            let size = hosting.fittingSize
            XCTAssertEqual(size.width, 600, accuracy: 1)
            heights[state] = size.height
            hosting.frame = NSRect(origin: .zero, size: size)
            window.setContentSize(size)
            hosting.layoutSubtreeIfNeeded()
            if let folder = ProcessInfo.processInfo.environment["DC_AI_PANE_SNAPSHOT"] {
                let bitmap = try XCTUnwrap(hosting.bitmapImageRepForCachingDisplay(in: hosting.bounds))
                hosting.cacheDisplay(in: hosting.bounds, to: bitmap)
                let png = try XCTUnwrap(bitmap.representation(using: .png, properties: [:]))
                try png.write(to: URL(fileURLWithPath: folder).appendingPathComponent("voice-changer-row-\(state).png"))
            }
            window.contentView = nil
            await download.cancel()
            await download.wait()
        }
        let closed = try XCTUnwrap(heights["closed"])
        for state in ["before", "running", "failed"] {
            XCTAssertGreaterThan(try XCTUnwrap(heights[state]), closed + 150, "the open row holds the folder, the download and what it costs (\(state))")
        }
        XCTAssertGreaterThan(try XCTUnwrap(heights["running"]), closed + 150)
    }
}

/// A network that brings part of the installer and then waits, or is offline.
private struct RowFetcher: VoiceChangerFetching {
    let fails: Bool

    func fetch(_ url: URL, to file: URL, progress: @escaping @Sendable (Int64) -> Void) async throws {
        if fails {
            throw NSError(domain: NSURLErrorDomain, code: NSURLErrorNotConnectedToInternet,
                          userInfo: [NSLocalizedDescriptionKey: "The Internet connection appears to be offline."])
        }
        progress(5_000_000)
        try await Task.sleep(nanoseconds: 600_000_000_000)
    }
}

/// No program is started by these tests.
private struct RowRunner: VoiceChangerCommandRunning {
    func run(_ command: VoiceChangerCommand, line: @escaping @Sendable (String) -> Void) async throws -> VoiceChangerCommandResult {
        VoiceChangerCommandResult(status: 1, said: "not in a test")
    }
}
