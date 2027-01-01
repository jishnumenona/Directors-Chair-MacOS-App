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

    /// N-046: the look also says who draws. The model inside the app draws
    /// only Sketch and Comic; a project that asks for photographs is drawn
    /// by the user's own ComfyUI, whatever Settings › AI Services says.
    func testTheProjectsLookDecidesWhoDrawsItsPictures() {
        let defaults = UserDefaults(suiteName: "dc-look-\(UUID().uuidString)")!
        let selection = AIProviderSelection(defaults: defaults)
        defaults.set("google_imagen", forKey: AIFunction.image.preferenceKey)
        XCTAssertEqual(selection.provider(for: .image), .googleImagen, "no project look: the app's service")

        ProjectImageDefaults.shared.look = "realistic"
        XCTAssertEqual(selection.provider(for: .image), .googleImagen, "photographs with no ComfyUI set up: the app's service")
        defaults.set("/Users/someone/comfy/workflows", forKey: ComfySettings.Key.workflowsFolder)
        XCTAssertEqual(selection.provider(for: .image), .comfyUI)
        XCTAssertEqual(selection.wireId(for: .image), "google_imagen", "the app's setting is not touched")

        ProjectImageDefaults.shared.look = "comic"
        XCTAssertEqual(selection.provider(for: .image), .onDevice, "a drawn look is drawn by the model inside the app")
        defaults.set("comfyui", forKey: AIFunction.image.preferenceKey)
        XCTAssertEqual(selection.provider(for: .image), .onDevice)

        ProjectImageDefaults.shared.look = nil
        XCTAssertEqual(selection.provider(for: .image), .comfyUI, "back to the app's service")
        ProjectImageDefaults.shared.look = "realistic"
        XCTAssertNotEqual(selection.provider(for: .text), .comfyUI, "only pictures follow the look")
    }

    func testTheLooksOfferedSayWhoDrawsEach() {
        let ready = PictureLooks.choices(appService: "On-device", appServiceIsInApp: true, appLook: .sketch,
                                         comfyModel: "flux3-image-klein-bf16")
        XCTAssertEqual(ready.map(\.value), ["", "sketch", "comic", "realistic"])
        XCTAssertEqual(ready[0].detail, "Settings › AI Services: On-device, Sketch")
        XCTAssertEqual(ready[3].name, "Realistic")
        XCTAssertTrue(ready[3].detail.contains("FLUX 3 (flux3-image-klein-bf16) in your ComfyUI"), ready[3].detail)
        XCTAssertTrue(ready.allSatisfy(\.available))

        let none = PictureLooks.choices(appService: "ComfyUI", appServiceIsInApp: false, appLook: .comic, comfyModel: nil)
        XCTAssertEqual(none[0].detail, "Settings › AI Services: ComfyUI", "a look is only named for the model inside the app")
        XCTAssertFalse(none[3].available, "photographs cannot be chosen with no ComfyUI")
        XCTAssertTrue(none[3].detail.contains("Settings › AI Services"))
        XCTAssertEqual(PictureLooks.modelLabel("flux-2-klein-4b"), "FLUX 2 (flux-2-klein-4b)")
        XCTAssertEqual(PictureLooks.modelLabel("z_image_turbo_bf16"), "z_image_turbo_bf16")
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
