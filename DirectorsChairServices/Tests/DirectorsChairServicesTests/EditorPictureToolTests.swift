// DC-0141: the Editor agent can generate a picture from the project's
// Story Design pictures.

import XCTest
import DirectorsChairCore
@testable import DirectorsChairServices

@MainActor
final class EditorPictureToolTests: XCTestCase {
    func testStoryDesignPicturesAreOfferedAsReferences() {
        var project = Project(name: "Test")
        var noor = Character(name: "Noor")
        noor.baseImage = "assets/characters/Noor/base.png"
        var silent = Character(name: "No picture")
        silent.baseImage = nil
        project.characters = [noor, silent]
        let found = EditSourceScanner.candidates(in: project).filter { $0.role == "reference" }
        XCTAssertEqual(found.map(\.name), ["Noor"])
        XCTAssertEqual(found.first?.origin, "character")
        XCTAssertEqual(found.first?.context["character"], "Noor")
    }

    func testAProjectPictureIsLabelledForTheImageServices() {
        func source(_ origin: String, _ name: String, _ context: [String: String] = [:]) -> EditSource {
            EditSource(kind: .image, name: name, path: "x.png", role: "still", origin: origin, context: context)
        }
        XCTAssertEqual(EditorToolHost.referenceLabel(for: source("character", "Noor", ["character": "Noor"])), "character:Noor")
        XCTAssertEqual(EditorToolHost.referenceLabel(for: source("location", "Scene 2 location", ["location": "Harbour"])), "location:Harbour")
        XCTAssertEqual(EditorToolHost.referenceLabel(for: source("location", "Harbour")), "location:Harbour")
        XCTAssertEqual(EditorToolHost.referenceLabel(for: source("prop", "Brass lamp")), "prop:Brass lamp")
        XCTAssertEqual(EditorToolHost.referenceLabel(for: source("shot", "Sc 4 Sh 4 preview")), "shot:Sc 4 Sh 4 preview")
        XCTAssertEqual(EditorToolHost.referenceLabel(for: source("import", "anything")), "")
    }

    func testTheToolsAreInTheCatalogue() {
        let ids = EditorToolHost.hostSpecs.map(\.id)
        XCTAssertTrue(ids.contains("picture_generate"))
        XCTAssertTrue(ids.contains("sources_rescan"))
        let spec = EditorToolHost.hostSpecs.first { $0.id == "picture_generate" }
        XCTAssertEqual(spec?.params.first { $0.name == "prompt" }?.required, true)
    }
}
