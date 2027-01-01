import XCTest
import simd
@testable import DirectorsChairServices

/// Models kept with a project, the check report and the pictures for agents.
final class StageLibraryTests: XCTestCase {
    private var project: URL!
    private var outside: URL!

    override func setUpWithError() throws {
        let base = FileManager.default.temporaryDirectory.appendingPathComponent("stage-tests-\(UUID().uuidString)")
        project = base.appendingPathComponent("project")
        outside = base.appendingPathComponent("outside")
        try FileManager.default.createDirectory(at: project, withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: outside, withIntermediateDirectories: true)
    }

    override func tearDownWithError() throws {
        try? FileManager.default.removeItem(at: project.deletingLastPathComponent())
    }

    /// A stand-in for the file readers: every file is the sample desk, scaled by the number written in it.
    private let reader: StageLibrary.Reader = { file, _ in
        let text = (try? String(contentsOf: file, encoding: .utf8)) ?? "1"
        guard let factor = Float(text.trimmingCharacters(in: .whitespacesAndNewlines)) else {
            throw StageLibraryError("Not a model.")
        }
        return (factor == 0 ? StageGeometry() : StageGeometry.sampleDesk.scaled(by: factor), nil)
    }

    private func file(_ name: String, _ text: String = "1") throws -> URL {
        let url = outside.appendingPathComponent(name)
        try text.write(to: url, atomically: true, encoding: .utf8)
        return url
    }

    private let day = Date(timeIntervalSince1970: 1_800_000_000)

    func testAModelBroughtInIsCopiedIntoTheProjectAndListedWithItsFacts() throws {
        let made = try StageLibrary.bringIn(file("office_desk-v2.glb"), kind: .prop, projectFolder: project, reader: reader, now: day)
        XCTAssertEqual(made.item.name, "Office desk v2")
        XCTAssertEqual(made.item.kind, .prop)
        XCTAssertEqual(made.item.file, "assets/stage/\(made.item.id)/office_desk-v2.glb")
        XCTAssertTrue(FileManager.default.fileExists(atPath: project.appendingPathComponent(made.item.file).path))
        XCTAssertEqual(made.item.triangles, 60)
        XCTAssertEqual(made.item.parts, 3)
        XCTAssertEqual(made.item.size?[0] ?? 0, 1.8, accuracy: 0.001)
        XCTAssertEqual(made.item.size?[1] ?? 0, 0.75, accuracy: 0.001)
        XCTAssertEqual(made.item.size?[2] ?? 0, 0.9, accuracy: 0.001)
        XCTAssertEqual(made.item.source, outside.appendingPathComponent("office_desk-v2.glb").path)

        let book = StageLibrary.book(projectFolder: project)
        XCTAssertEqual(book.items, [made.item])
        XCTAssertEqual(book.find("office DESK v2")?.id, made.item.id)
        XCTAssertEqual(book.find(made.item.id)?.id, made.item.id)
    }

    func testASecondModelOfTheSameNameGetsANumber() throws {
        _ = try StageLibrary.bringIn(file("desk.glb"), kind: .prop, projectFolder: project, reader: reader, now: day)
        let second = try StageLibrary.bringIn(file("desk.glb"), kind: .prop, projectFolder: project, reader: reader, now: day)
        XCTAssertEqual(second.item.name, "Desk 2")
        XCTAssertEqual(StageLibrary.book(projectFolder: project).items.count, 2)
    }

    func testAFileThatCannotBeReadLeavesNothingBehind() throws {
        XCTAssertThrowsError(try StageLibrary.bringIn(file("broken.glb", "not a number"), kind: .prop, projectFolder: project, reader: reader))
        XCTAssertThrowsError(try StageLibrary.bringIn(file("empty.glb", "0"), kind: .prop, projectFolder: project, reader: reader))
        XCTAssertThrowsError(try StageLibrary.bringIn(outside.appendingPathComponent("missing.glb"), kind: .prop, projectFolder: project, reader: reader))
        XCTAssertTrue(StageLibrary.book(projectFolder: project).items.isEmpty)
        let left = (try? FileManager.default.contentsOfDirectory(atPath: project.appendingPathComponent("assets/stage").path)) ?? []
        XCTAssertTrue(left.isEmpty, "left behind: \(left)")
    }

    func testScaleAndLiftAreAppliedWhenTheModelIsReadBack() throws {
        let made = try StageLibrary.bringIn(file("desk.glb", "100"), kind: .prop, projectFolder: project, reader: reader, now: day)
        XCTAssertEqual(made.item.size?[0] ?? 0, 180, accuracy: 0.01)
        let changed = try StageLibrary.change(made.item.id, projectFolder: project) {
            $0.scale = 0.01
            $0.lift = 0.5
        }
        XCTAssertEqual(changed.size?[0] ?? 0, 1.8, accuracy: 0.001)
        let geometry = try StageLibrary.geometry(for: changed, projectFolder: project, reader: reader)
        let bounds = try XCTUnwrap(geometry.bounds)
        XCTAssertEqual(bounds.size.x, 1.8, accuracy: 0.001)
        XCTAssertEqual(bounds.low.y, 0.5, accuracy: 0.001)
    }

    func testRenamingKeepsNamesApartAndAnEmptyNameIsRefused() throws {
        let first = try StageLibrary.bringIn(file("desk.glb"), kind: .prop, projectFolder: project, reader: reader, now: day)
        let second = try StageLibrary.bringIn(file("lamp.glb"), kind: .prop, projectFolder: project, reader: reader, now: day)
        let renamed = try StageLibrary.change(second.item.id, projectFolder: project) { $0.name = " desk " }
        XCTAssertEqual(renamed.name, "desk 2")
        let same = try StageLibrary.change(first.item.id, projectFolder: project) { $0.name = "  " }
        XCTAssertEqual(same.name, "Desk")
        let set = try StageLibrary.change(first.item.id, projectFolder: project) { $0.kind = .set }
        XCTAssertEqual(set.kind, .set)
    }

    func testUpdateFromFileKeepsTheNameKindAndPlace() throws {
        let source = try file("desk.glb", "1")
        let made = try StageLibrary.bringIn(source, kind: .set, name: "Director's desk", projectFolder: project, reader: reader, now: day)
        _ = try StageLibrary.change(made.item.id, projectFolder: project) { $0.lift = 0.2 }
        try "2".write(to: source, atomically: true, encoding: .utf8)
        let updated = try StageLibrary.update(made.item.id, projectFolder: project, reader: reader, now: day.addingTimeInterval(60))
        XCTAssertEqual(updated.item.name, "Director's desk")
        XCTAssertEqual(updated.item.kind, .set)
        XCTAssertEqual(updated.item.lift, 0.2)
        XCTAssertEqual(updated.item.size?[0] ?? 0, 3.6, accuracy: 0.001)
        XCTAssertEqual(updated.item.updated, day.addingTimeInterval(60))
        XCTAssertEqual(try String(contentsOf: project.appendingPathComponent(updated.item.file), encoding: .utf8), "2")

        try FileManager.default.removeItem(at: source)
        XCTAssertThrowsError(try StageLibrary.update(made.item.id, projectFolder: project, reader: reader)) { error in
            XCTAssertTrue(error.localizedDescription.contains("no longer at"), error.localizedDescription)
        }
        XCTAssertEqual(StageLibrary.book(projectFolder: project).items.first?.size?[0] ?? 0, 3.6, accuracy: 0.001)
    }

    func testRemovingTakesTheFilesAndOnlyThatModel() throws {
        let first = try StageLibrary.bringIn(file("desk.glb"), kind: .prop, projectFolder: project, reader: reader, now: day)
        let second = try StageLibrary.bringIn(file("lamp.glb"), kind: .prop, projectFolder: project, reader: reader, now: day)
        try StageLibrary.remove(first.item.id, projectFolder: project)
        XCTAssertEqual(StageLibrary.book(projectFolder: project).items.map(\.id), [second.item.id])
        XCTAssertFalse(FileManager.default.fileExists(atPath: project.appendingPathComponent("assets/stage/\(first.item.id)").path))
        XCTAssertTrue(FileManager.default.fileExists(atPath: project.appendingPathComponent(second.item.file).path))
    }

    func testTheFilesAnObjNamesComeWithItAndNothingFromOutsideItsFolder() throws {
        try "newmtl wood\nKd 0.5 0.3 0.1\nmap_Kd wood.png\nmap_Bump -bm 1 ../secret.png\n".write(
            to: outside.appendingPathComponent("desk.mtl"), atomically: true, encoding: .utf8)
        try "picture".write(to: outside.appendingPathComponent("wood.png"), atomically: true, encoding: .utf8)
        let obj = outside.appendingPathComponent("desk.obj")
        try "mtllib desk.mtl\nv 0 0 0\n".write(to: obj, atomically: true, encoding: .utf8)
        XCTAssertEqual(StageLibrary.companions(of: obj), ["desk.mtl", "wood.png"])

        let gltf = outside.appendingPathComponent("desk.gltf")
        try #"{"buffers":[{"uri":"desk.bin"},{"uri":"data:application/octet-stream;base64,AAAA"}],"images":[{"uri":"tex/wood%20one.png"},{"uri":"/etc/passwd"},{"uri":"../up.png"}]}"#
            .write(to: gltf, atomically: true, encoding: .utf8)
        XCTAssertEqual(StageLibrary.companions(of: gltf), ["desk.bin", "tex/wood one.png"])
    }

    // MARK: The check

    func testADeskOnTheFloorIsAllGood() {
        let check = StageCheck.report(on: .sampleDesk, kind: .prop, name: "Desk", bytes: 40_000)
        XCTAssertEqual(check.toLookAt, 0, "\(check.lines)")
        XCTAssertEqual(check.summary, "All good.")
        XCTAssertEqual(check.lines.map(\.id), ["size", "floor", "weight"])
        XCTAssertEqual(check.lines[0].text, "Real size 1.8 × 0.9 × 0.75 m")
    }

    func testAModelMadeInCentimetresIsNamedWithTheFix() {
        let check = StageCheck.report(on: StageGeometry.sampleDesk.scaled(by: 100), kind: .prop, name: "Desk")
        let size = check.lines.first { $0.id == "size" }
        XCTAssertEqual(size?.isGood, false)
        XCTAssertEqual(size?.fix, .scale(0.01))
        XCTAssertEqual(size?.fixTitle, "Make it 1.8 m")
        XCTAssertTrue(size?.text.contains("centimetres") ?? false)
        XCTAssertNil(check.lines.first { $0.id == "floor" }, "the floor is judged once the size is right")
    }

    func testAFloatingModelIsNamedWithTheFix() {
        var item = StageItem(id: "x", name: "Desk", kind: .prop, file: "f", added: day)
        item.lift = 0.12
        let check = StageCheck.report(on: StageLibrary.placed(.sampleDesk, as: item), kind: .prop, name: "Desk")
        let floor = check.lines.first { $0.id == "floor" }
        XCTAssertEqual(floor?.text, "It floats 0.12 m above the floor.")
        guard case .lift(let by)? = floor?.fix else { return XCTFail("no fix") }
        XCTAssertEqual(by, -0.12, accuracy: 0.0001)
        XCTAssertEqual(check.summary, "1 thing to look at.")
    }

    func testAHeavyModelIsReportedAndNotChanged() {
        var heavy = StageGeometry.sampleDesk
        let piece = heavy.parts[0].pieces[0]
        heavy.parts[0].pieces = Array(repeating: piece, count: 2_000)
        let check = StageCheck.report(on: heavy, kind: .prop, name: "Desk")
        let weight = check.lines.first { $0.id == "weight" }
        XCTAssertEqual(weight?.isGood, false)
        XCTAssertTrue(weight?.text.contains("kept as you made it") ?? false)
        XCTAssertNil(weight?.fix)
    }

    func testSizesAreWrittenAsAFilmMakerSaysThem() {
        XCTAssertEqual(StageWords.metres(1.8), "1.8 m")
        XCTAssertEqual(StageWords.metres(0.75), "0.75 m")
        XCTAssertEqual(StageWords.metres(0.004), "4 mm")
        XCTAssertEqual(StageWords.metres(12.34), "12.3 m")
        XCTAssertEqual(StageWords.metres(0), "0 m")
        XCTAssertEqual(StageWords.size(SIMD3(6.4, 3, 4.8)), "6.4 × 4.8 × 3 m")
        XCTAssertEqual(StageWords.count(12400), "12,400")
        XCTAssertEqual(StageWords.bytes(340_000), "340 KB")
        XCTAssertEqual(StageWords.bytes(2_100_000), "2.1 MB")
    }

    // MARK: Pictures for agents

    private func keep(_ image: CGImage, _ name: String) {
        guard let folder = ProcessInfo.processInfo.environment["STAGE_PICTURES"], let data = StagePictures.jpeg(image, quality: 0.9) else { return }
        try? data.write(to: URL(fileURLWithPath: folder).appendingPathComponent(name + ".jpg"))
    }

    func testAPictureForAnAgentNamesThePartsAndComesWithALegend() throws {
        guard StageRenderer() != nil else { throw XCTSkip("This Mac has no Metal device.") }
        let made = try XCTUnwrap(StagePictures.look(at: .sampleDesk, name: "Desk", kind: .prop))
        keep(made.image, "agent-three-quarter")
        XCTAssertEqual(made.image.width, 1024)
        XCTAssertEqual(made.image.height, 768)
        XCTAssertTrue(made.legend.contains("Desk (prop). Three-quarter view, clay look, 1024 × 768 pixels."), made.legend)
        XCTAssertTrue(made.legend.contains("1.8 m wide (X), 0.9 m deep (Z), 0.75 m tall (Y)"), made.legend)
        XCTAssertTrue(made.legend.contains("Top (1.8 × 0.9 × 0.05 m)"), made.legend)
        XCTAssertTrue(made.legend.contains("squares are 0.5 m"), made.legend)
    }

    func testASheetIsFourViewsAndACloseLookBoxesOnePart() throws {
        guard StageRenderer() != nil else { throw XCTSkip("This Mac has no Metal device.") }
        let sheet = try XCTUnwrap(StagePictures.look(at: .sampleDesk, name: "Desk", purpose: .sheet, look: .colour, width: 1280))
        keep(sheet.image, "agent-sheet")
        XCTAssertEqual(sheet.image.width, 1280)
        XCTAssertEqual(sheet.image.height, 960)
        XCTAssertTrue(sheet.legend.contains("Four views."), sheet.legend)

        let plan = try XCTUnwrap(StagePictures.look(at: .sampleDesk, name: "Desk", purpose: .plan, look: .outline))
        keep(plan.image, "agent-plan-outline")

        let close = try XCTUnwrap(StagePictures.look(at: .sampleDesk, name: "Desk", part: "drawer", width: 800))
        keep(close.image, "agent-close-drawer")
        XCTAssertTrue(close.legend.contains("Close on Drawer"), close.legend)
        XCTAssertNil(StagePictures.look(at: .sampleDesk, name: "Desk", part: "no such part"))

        let thumb = try XCTUnwrap(StagePictures.thumb(of: .sampleDesk))
        keep(thumb, "thumb")
        XCTAssertEqual(thumb.width, 320)
    }

    func testEdgesOfABoxAreItsTwelveRims() {
        let box = StageGeometry(parts: [.init(name: "Box", pieces: [.box(low: SIMD3(0, 0, 0), high: SIMD3(1, 1, 1))])])
        XCTAssertEqual(StageEdges.lines(for: box).count, 24)
    }

    func testPickingFindsTheNearestPartUnderTheLineOfSight() {
        let desk = StageGeometry.sampleDesk
        let down = StagePick.hit(origin: SIMD3(0, 5, 0), direction: SIMD3(0, -1, 0), in: desk)
        XCTAssertEqual(down?.part, 0)
        XCTAssertEqual(down?.point.y ?? 0, 0.75, accuracy: 0.001)
        let front = StagePick.hit(origin: SIMD3(0.5, 0.6, 5), direction: SIMD3(0, 0, -1), in: desk)
        XCTAssertEqual(front?.part, 2, "the drawer's handle and front are nearest from the front")
        XCTAssertNil(StagePick.hit(origin: SIMD3(5, 5, 5), direction: SIMD3(0, 1, 0), in: desk))

        let camera = StageCamera.framing(desk.bounds!, view: .plan)
        let ray = camera.ray(through: SIMD2(0.5, 0.5), aspect: 4.0 / 3.0)
        XCTAssertEqual(StagePick.hit(origin: ray.origin, direction: ray.direction, in: desk)?.part, 0)
        let centre = camera.project(desk.bounds!.centre, aspect: 4.0 / 3.0)
        XCTAssertEqual(centre?.x ?? 0, 0.5, accuracy: 0.001)
        XCTAssertEqual(centre?.y ?? 0, 0.5, accuracy: 0.001)
    }
}
