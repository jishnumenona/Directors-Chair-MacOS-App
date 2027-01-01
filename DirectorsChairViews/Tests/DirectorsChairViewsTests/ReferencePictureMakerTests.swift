// DC-0174: which reference pictures a project wants, in what order, what
// each is asked with and where each is kept.

import DirectorsChairCore
import DirectorsChairServices
import XCTest
@testable import DirectorsChairViews

final class ReferencePictureMakerTests: XCTestCase {

    private var folder: URL!

    override func setUpWithError() throws {
        folder = FileManager.default.temporaryDirectory.appendingPathComponent("dc-refs-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    }

    override func tearDownWithError() throws {
        try? FileManager.default.removeItem(at: folder)
    }

    private func write(_ path: String) throws {
        let file = folder.appendingPathComponent(path)
        try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data([1, 2, 3]).write(to: file)
    }

    private func film() -> Project {
        var project = Project(name: "Film")
        var iris = Character(characterId: "c1", name: "Iris Rao")
        iris.gender = "Female"
        iris.costumes = [CharacterCostume(costumeId: "k1", name: "Audit Whites", description: "", garmentTop: "white high-collared tunic")]
        let teo = Character(characterId: "c2", name: "Teo")
        project.characters = [iris, teo]
        var clinic = Location(name: "Echo Clinic: Audit Suite")
        clinic.uuid = "l1"
        clinic.description = "A sunken white theatre around one reclined couch."
        clinic.angles = [LocationAngle(id: "a1", name: "From the mezzanine", description: "High, looking down on the couch.")]
        project.locations = [clinic]
        var spool = Prop(name: "Spool VP-7719")
        spool.id = "p1"
        spool.description = "A palm-sized reel of amber thread in a teal glass case."
        project.props = [spool]
        var night = Scene(name: "The Oath", description: "", dialogues: [])
        night.location = "echo clinic: audit suite"
        night.timeOfDay = "Night"
        var dusk = Scene(name: "Descent", description: "", dialogues: [])
        dusk.location = "Echo Clinic: Audit Suite"
        dusk.timeOfDay = "Golden Hour"
        var elsewhere = Scene(name: "Rooftop", description: "", dialogues: [])
        elsewhere.location = "Rooftop"
        elsewhere.timeOfDay = "Day"
        project.sequences = [Sequence(name: "One", scenes: [night, dusk, elsewhere])]
        return project
    }

    func testEveryMissingPictureIsListedInTheOrderItIsMade() throws {
        var project = film()
        let all = ReferencePictureMaker.jobs(in: project, folder: folder, all: false)
        XCTAssertEqual(all.map(\.name), [
            "Iris Rao", "Teo",
            "Echo Clinic: Audit Suite: primary", "Echo Clinic: Audit Suite: night", "Echo Clinic: Audit Suite: golden hour",
            "Iris Rao: Audit Whites", "Spool VP-7719", "Echo Clinic: Audit Suite: From the mezzanine"],
                       "people, places (the times of day their own scenes use), costumes, props, angles")
        XCTAssertEqual(all.map(\.kind), ["character", "character", "location", "location", "location", "costume", "prop", "angle"])
        XCTAssertEqual(all[3].item, "night")
        XCTAssertEqual(all[4].item, "golden_hour")

        // A picture that is stored and on disk is not asked for again; one whose file is gone is.
        try write("assets/characters/Iris_Rao/base/base.png")
        project.characters[0].baseImage = "assets/characters/Iris_Rao/base/base.png"
        project.characters[1].baseImage = "assets/characters/Teo/base/base.png"
        try write("assets/locations/Echo_Clinic_Audit_Suite/night.png")
        let fewer = ReferencePictureMaker.jobs(in: project, folder: folder, all: false)
        XCTAssertFalse(fewer.contains { $0.name == "Iris Rao" })
        XCTAssertTrue(fewer.contains { $0.name == "Teo" }, "the stored path points at nothing")
        XCTAssertFalse(fewer.contains { $0.item == "night" })
        XCTAssertEqual(ReferencePictureMaker.jobs(in: project, folder: folder, all: true).count, 8, "all: every one, made or not")
    }

    func testACostumeIsDrawnOnItsWearersBasePicture() throws {
        var project = film()
        let job = ReferencePictureJob(kind: "costume", owner: "c1", item: "k1", name: "Iris Rao: Audit Whites")
        XCTAssertThrowsError(try ReferencePictureMaker.request(for: job, in: project, folder: folder, service: .onDevice)) {
            XCTAssertEqual($0 as? ReferencePictureMaker.Problem, .needsBase("Iris Rao"))
        }
        try write("assets/characters/Iris_Rao/base/base.png")
        project.characters[0].baseImage = "assets/characters/Iris_Rao/base/base.png"
        let request = try ReferencePictureMaker.request(for: job, in: project, folder: folder, service: .onDevice)
        XCTAssertEqual(request.referenceImageBase64, Data([1, 2, 3]).base64EncodedString())
        XCTAssertEqual(request.brief?.purpose, .costume)
        XCTAssertTrue(request.prompt.contains("wearing Audit Whites"))
        XCTAssertTrue(request.prompt.hasSuffix(", costume design reference, full body shot"), "the Costumes tab's own words")

        let path = try ReferencePictureMaker.save(Data([9]), for: job, in: project, folder: folder)
        XCTAssertEqual(path, "assets/characters/Iris_Rao/costumes/Audit_Whites/front.png")
        ReferencePictureMaker.store(path, for: job, in: &project)
        XCTAssertEqual(project.characters[0].costumes?[0].imageFront, path)
    }

    func testAPropAndAnAngleAreAskedAndKeptAsTheirScreensDo() throws {
        var project = film()
        let prop = ReferencePictureJob(kind: "prop", owner: "p1", name: "Spool VP-7719")
        let asked = try ReferencePictureMaker.request(for: prop, in: project, folder: folder, service: .onDevice)
        XCTAssertTrue(asked.prompt.hasPrefix("Professional film-production prop concept image: Spool VP-7719. A palm-sized reel"))
        XCTAssertNil(asked.referenceImages)
        let propPath = try ReferencePictureMaker.save(Data([9]), for: prop, in: project, folder: folder)
        XCTAssertTrue(propPath.hasPrefix("assets/props/Spool_VP-7719/concept_"))
        ReferencePictureMaker.store(propPath, for: prop, in: &project)
        XCTAssertEqual(project.props[0].thumbnail, propPath)

        let angle = ReferencePictureJob(kind: "angle", owner: "l1", item: "a1", name: "Echo Clinic: Audit Suite: From the mezzanine")
        XCTAssertThrowsError(try ReferencePictureMaker.request(for: angle, in: project, folder: folder, service: .onDevice)) {
            XCTAssertEqual($0 as? ReferencePictureMaker.Problem, .needsPrimary("Echo Clinic: Audit Suite"))
        }
        try write("assets/locations/Echo_Clinic_Audit_Suite/primary.png")
        project.locations[0].primaryImage = "assets/locations/Echo_Clinic_Audit_Suite/primary.png"
        let view = try ReferencePictureMaker.request(for: angle, in: project, folder: folder, service: .onDevice)
        XCTAssertEqual(view.referenceImages?.map(\.label), ["location:Echo Clinic: Audit Suite"])
        XCTAssertEqual(view.brief?.purpose, .location)
        XCTAssertEqual(view.brief?.subject, "Echo Clinic: Audit Suite: A sunken white theatre around one reclined couch. — seen from the angle \"From the mezzanine\": High, looking down on the couch.")
        XCTAssertEqual(view.prompt, "Establishing view of Echo Clinic: Audit Suite from the angle \"From the mezzanine\". High, looking down on the couch.")
        let anglePath = try ReferencePictureMaker.save(Data([9]), for: angle, in: project, folder: folder)
        XCTAssertTrue(anglePath.hasPrefix("assets/locations/Echo_Clinic_Audit_Suite/angles/a1/preview_"))
        ReferencePictureMaker.store(anglePath, for: angle, in: &project)
        XCTAssertEqual(project.locations[0].angles[0].image, anglePath)
    }
}
