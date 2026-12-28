// DC-0173: a project keeps its own look for pictures drawn on this Mac.

import XCTest
import DirectorsChairCore
@testable import DirectorsChairServices

final class ProjectLookTests: XCTestCase {

    override func tearDown() { ProjectImageDefaults.shared.look = nil }

    func testAProjectsOwnLookWinsOverTheAppsSetting() {
        let defaults = UserDefaults(suiteName: "dc-look-\(UUID().uuidString)")!
        let selection = AIProviderSelection(defaults: defaults)
        selection.visualStyle = .comic
        XCTAssertEqual(selection.lookForDrawing, .comic, "no project look: the app's setting")
        ProjectImageDefaults.shared.look = "sketch"
        XCTAssertEqual(selection.lookForDrawing, .sketch)
        XCTAssertEqual(selection.visualStyle, .comic, "the app's setting is not touched")
        ProjectImageDefaults.shared.look = "oil painting"
        XCTAssertEqual(selection.lookForDrawing, .comic, "a look this version does not know falls back to the app's setting")
    }

    func testTheLookIsSavedWithTheProject() throws {
        var project = Project(name: "Looks")
        XCTAssertNil(project.pictureLook)
        project.pictureLook = "comic"
        let data = try JSONEncoder().encode(project)
        XCTAssertTrue(String(decoding: data, as: UTF8.self).contains("\"picture_look\":\"comic\""))
        XCTAssertEqual(try JSONDecoder().decode(Project.self, from: data).pictureLook, "comic")
    }
}
