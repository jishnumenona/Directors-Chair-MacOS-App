// DC-0168: the Help window's pages: written from the bundled manual, and
// found by chapter and section.

import XCTest
import DirectorsChairServices
@testable import DirectorsChair_Desktop

@MainActor
final class ManualHelpTests: XCTestCase {

    func testThePagesAreWrittenFromTheManualInThisBuild() throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("dc-manual-help-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: folder) }
        let pages = try ManualHelp.preparePages(in: folder)
        XCTAssertFalse(ManualLibrary.shared.isEmpty, "the app carries the manual")
        for chapter in ManualLibrary.shared.chapters {
            XCTAssertTrue(FileManager.default.fileExists(atPath: pages.appendingPathComponent("\(chapter.id).html").path), chapter.id)
        }
        for file in ["index.html", "manual.css", "manual.js", "search-index.js"] {
            XCTAssertTrue(FileManager.default.fileExists(atPath: pages.appendingPathComponent(file).path), file)
        }
        XCTAssertFalse(FileManager.default.fileExists(atPath: pages.appendingPathComponent("llms.txt").path),
                       "the website's files for agents are not part of the Help window")
    }

    func testAnAddressOpensItsChapterAtItsSection() throws {
        let folder = URL(fileURLWithPath: "/tmp/manual")
        XCTAssertEqual(ManualHelp.page(for: nil, in: folder).lastPathComponent, "index.html")
        XCTAssertEqual(ManualHelp.page(for: "timing", in: folder).lastPathComponent, "timing.html")
        let section = ManualHelp.page(for: "timing#how-long-everything-lasts", in: folder)
        XCTAssertEqual(section.lastPathComponent, "timing.html")
        XCTAssertEqual(section.fragment, "how-long-everything-lasts")
        XCTAssertEqual(ManualHelp.page(for: "no-such-chapter", in: folder).lastPathComponent, "index.html", "an address that leads nowhere shows the contents")

        ManualHelp.shared.open("sound")
        let first = ManualHelp.shared.request
        ManualHelp.shared.open("sound")
        XCTAssertEqual(ManualHelp.shared.wanted, "sound")
        XCTAssertGreaterThan(ManualHelp.shared.request, first, "asking for the same page again is still a request")
    }
}
