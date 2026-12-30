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
}
