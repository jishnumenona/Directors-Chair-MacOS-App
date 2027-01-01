// DC-0144: a cloud-only project draws as a card beside the local ones.
// With TEST_RUNNER_DC_SHELF_SNAPSHOT=<folder> the rendering is written
// there as project-shelf-cards.png, to be looked at.

import AppKit
import SwiftUI
import XCTest
@testable import DirectorsChair_Desktop
@testable import DirectorsChairServices

@MainActor
final class ProjectShelfCardTests: XCTestCase {
    private func entry(_ name: String, role: String?, revision: Int, archived: Bool = false) -> CloudShelfEntry {
        CloudShelfEntry(project: SyncProject(id: name, name: name, headRevision: revision, bytesTotal: 48_000_000,
                                             archivedAt: archived ? "2026-12-01T00:00:00Z" : nil,
                                             updatedAt: "2026-12-01T00:00:00Z", orgID: "o", myRole: role,
                                             orgSlug: nil, orgName: nil, posterSha: nil),
                        orgTitle: "Personal")
    }

    func testCloudCardsLayOutBesideALocalCard() throws {
        let local = ProjectInfo(id: UUID(), name: "Nutovia Ad", path: URL(fileURLWithPath: "/tmp/none"),
                                lastModified: Date(), iconPath: nil, sceneCount: 2, characterCount: 5, genre: "",
                                status: "Pre-production", tagline: "", projectType: "Skit", posterPath: nil,
                                shotCount: 11, isExample: false, cloudProjectID: "p1")
        let row = HStack(alignment: .top, spacing: 20) {
            ProjectCard(project: local, isHovered: false, onOpen: {}).frame(width: 280)
            CloudProjectCard(entry: entry("Aaranyaka", role: "owner", revision: 4), isHovered: true, isBusy: false, onOpen: {})
                .frame(width: 280)
            CloudProjectCard(entry: entry("Shared Cut", role: nil, revision: 4), isHovered: false, isBusy: false, onOpen: {})
                .frame(width: 280)
            CloudProjectCard(entry: entry("Downloading", role: "editor", revision: 2), isHovered: false, isBusy: true, onOpen: {})
                .frame(width: 280)
        }
        .padding(24)
        .background(Color(nsColor: .textBackgroundColor))
        .preferredColorScheme(.dark)
        let hosting = NSHostingView(rootView: row)
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 1300, height: 400),
                              styleMask: [.borderless], backing: .buffered, defer: false)
        window.appearance = NSAppearance(named: .darkAqua)
        window.contentView = hosting
        let size = hosting.fittingSize
        XCTAssertGreaterThan(size.width, 1200)
        XCTAssertGreaterThan(size.height, 250)
        hosting.frame = NSRect(origin: .zero, size: size)
        window.setContentSize(size)
        hosting.layoutSubtreeIfNeeded()

        guard let folder = ProcessInfo.processInfo.environment["DC_SHELF_SNAPSHOT"] else { return }
        let bitmap = try XCTUnwrap(hosting.bitmapImageRepForCachingDisplay(in: hosting.bounds))
        hosting.cacheDisplay(in: hosting.bounds, to: bitmap)
        let png = try XCTUnwrap(bitmap.representation(using: .png, properties: [:]))
        try png.write(to: URL(fileURLWithPath: folder).appendingPathComponent("project-shelf-cards.png"))
    }
}
