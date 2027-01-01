// DC-0172: `--open-project` names the project the app opens at launch.

import XCTest
@testable import DirectorsChair_Desktop

final class LaunchRequestTests: XCTestCase {

    func testTheFlagNamesAProjectFileOrItsFolder() throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("dc-launch-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let file = folder.appendingPathComponent("project.json")
        try Data("{}".utf8).write(to: file)

        XCTAssertNil(LaunchRequest.projectToOpen(arguments: ["app"]))
        XCTAssertNil(LaunchRequest.projectToOpen(arguments: ["app", "--open-project"]), "the flag with no path")
        XCTAssertEqual(LaunchRequest.projectToOpen(arguments: ["app", "--open-project", file.path])?.standardizedFileURL, file.standardizedFileURL)
        XCTAssertEqual(LaunchRequest.projectToOpen(arguments: ["app", "-x", "--open-project", folder.path])?.standardizedFileURL,
                       file.standardizedFileURL, "a folder means the project.json inside it")
        XCTAssertNil(LaunchRequest.projectToOpen(arguments: ["app", "--open-project", folder.appendingPathComponent("nothing").path]))
        try FileManager.default.removeItem(at: file)
        XCTAssertNil(LaunchRequest.projectToOpen(arguments: ["app", "--open-project", folder.path]), "a folder with no project in it")
    }
}
