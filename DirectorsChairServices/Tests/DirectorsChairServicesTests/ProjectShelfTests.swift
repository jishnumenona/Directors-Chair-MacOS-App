// DC-0144: the rules behind showing the projects on this Mac and the
// ones only in the cloud in one grid.

import XCTest
@testable import DirectorsChairServices

final class ProjectShelfTests: XCTestCase {
    private func project(_ id: String, name: String? = nil, role: String? = "owner", revision: Int = 3,
                         updated: String = "2026-12-01T10:00:00Z", archived: Bool = false,
                         bytes: Int? = nil) -> SyncProject {
        SyncProject(id: id, name: name ?? id, headRevision: revision, bytesTotal: bytes,
                    archivedAt: archived ? "2026-12-02T00:00:00Z" : nil, updatedAt: updated,
                    orgID: "o1", myRole: role, orgSlug: nil, orgName: nil, posterSha: nil)
    }

    private func listing(_ name: String, kind: String = "team", _ projects: [SyncProject]) -> SyncEngine.CloudOrgListing {
        .init(org: SyncOrg(id: name, slug: name, name: name, kind: kind, myRole: "owner"), projects: projects)
    }

    func testProjectsAlreadyOnThisMacAreLeftOut() {
        let entries = ProjectShelf.cloudOnly([listing("me", kind: "personal", [project("a"), project("b")])],
                                             onThisMac: ["a"])
        XCTAssertEqual(entries.map(\.id), ["b"])
        XCTAssertEqual(entries.first?.orgTitle, "Personal")
    }

    func testAProjectListedTwiceAppearsOnce() {
        let entries = ProjectShelf.cloudOnly([listing("Studio", [project("a")]), listing("Shared", [project("a")])],
                                             onThisMac: [])
        XCTAssertEqual(entries.count, 1)
        XCTAssertEqual(entries.first?.orgTitle, "Studio")
    }

    func testNewestFirstAndArchivedLast() {
        let entries = ProjectShelf.cloudOnly([listing("Studio", [
            project("old", updated: "2026-10-01T00:00:00Z"),
            project("gone", updated: "2026-12-09T00:00:00Z", archived: true),
            project("new", updated: "2026-12-05T00:00:00Z"),
        ])], onThisMac: [])
        XCTAssertEqual(entries.map(\.id), ["new", "old", "gone"])
    }

    func testWhyAProjectCannotBeDownloaded() {
        let entry = { CloudShelfEntry(project: $0, orgTitle: "Studio") }
        XCTAssertNil(entry(project("a")).blockedReason)
        XCTAssertEqual(entry(project("a", role: nil)).blockedReason, "No access — listed only")
        XCTAssertEqual(entry(project("a", revision: 0)).blockedReason, "Empty — never pushed")
    }

    func testDetailNamesTheRoleAndSize() {
        XCTAssertEqual(CloudShelfEntry(project: project("a", role: "editor"), orgTitle: "S").detail, "Editor")
        XCTAssertTrue(CloudShelfEntry(project: project("a", bytes: 48_000_000), orgTitle: "S").detail.hasPrefix("Owner · 48"))
        XCTAssertEqual(CloudShelfEntry(project: project("a", role: nil), orgTitle: "S").detail, "")
    }

    func testFilters() {
        XCTAssertTrue(ProjectShelfFilter.all.showsLocal(synced: false))
        XCTAssertTrue(ProjectShelfFilter.thisMac.showsLocal(synced: false))
        XCTAssertFalse(ProjectShelfFilter.cloud.showsLocal(synced: false))
        XCTAssertTrue(ProjectShelfFilter.cloud.showsLocal(synced: true))
        XCTAssertFalse(ProjectShelfFilter.thisMac.showsCloudOnly)
        XCTAssertTrue(ProjectShelfFilter.all.showsCloudOnly)
        XCTAssertTrue(ProjectShelfFilter.cloud.showsCloudOnly)
    }

    func testSummaryLine() {
        XCTAssertEqual(ProjectShelf.summary(local: 12, cloudOnly: 3, state: .ready), "12 projects on this Mac · 3 more in the cloud")
        XCTAssertEqual(ProjectShelf.summary(local: 1, cloudOnly: 0, state: .ready), "1 project on this Mac · none only in the cloud")
        XCTAssertEqual(ProjectShelf.summary(local: 2, cloudOnly: 0, state: .signedOut), "2 projects on this Mac · sign in to see your cloud projects")
        XCTAssertEqual(ProjectShelf.summary(local: 2, cloudOnly: 0, state: .failed("x")), "2 projects on this Mac · the cloud could not be reached")
    }
}
