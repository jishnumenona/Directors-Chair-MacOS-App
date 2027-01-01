// DC-0180: the Stage tools as an agent calls them, and the screen's model.
// A project folder of the test's own; the file reader is stood in for, so no
// real model file and no Blender is needed here. The real readers have their
// own tests on files Blender made.

import DirectorsChairCore
import XCTest
import simd
@testable import DirectorsChairServices

@MainActor
final class StageToolsTests: XCTestCase {

    private var folder: URL!
    private var outside: URL!
    private var before: StageLibrary.Reader!
    private var bridges: [FakeBridge] = []

    /// Every file is the sample desk, scaled by the number written in it and raised by a second number.
    private static let reader: StageLibrary.Reader = { file, _ in
        let words = ((try? String(contentsOf: file, encoding: .utf8)) ?? "").split(separator: " ")
        guard let factor = words.first.flatMap({ Float($0) }) else { throw StageLibraryError("That file is not a model.") }
        var item = StageItem(id: "x", name: "x", kind: .prop, file: "x", added: Date())
        item.scale = factor
        item.lift = words.count > 1 ? Float(words[1]) : nil
        return (StageLibrary.placed(.sampleDesk, as: item), nil)
    }

    override func setUp() {
        let base = FileManager.default.temporaryDirectory.appendingPathComponent("stage-tools-\(UUID().uuidString)")
        folder = base.appendingPathComponent("project")
        outside = base.appendingPathComponent("outside")
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try? FileManager.default.createDirectory(at: outside, withIntermediateDirectories: true)
        before = StageTools.reader
        StageTools.reader = StageToolsTests.reader
    }

    override func tearDown() {
        StageTools.reader = before
        try? FileManager.default.removeItem(at: folder.deletingLastPathComponent())
    }

    private func file(_ name: String, _ text: String = "1") -> String {
        let url = outside.appendingPathComponent(name)
        try? text.write(to: url, atomically: true, encoding: .utf8)
        return url.path
    }

    private func host() -> (EditorToolHost, FakeBridge) {
        let bridge = FakeBridge(project: Project(name: "Film"), folder: folder)
        bridges.append(bridge)   // the host holds its bridge weakly
        let host = EditorToolHost(session: EditSession(projectFolder: folder))
        host.sound = bridge
        return (host, bridge)
    }

    private func call(_ host: EditorToolHost, _ tool: String, _ args: EditValue = .object([:])) async throws -> (value: EditValue, images: [Data]) {
        let outcome = await host.call(tool, arguments: args, actor: "test")
        if outcome.isError { throw StageLibraryError(outcome.text) }
        return (try JSONDecoder().decode(EditValue.self, from: Data(outcome.text.utf8)), outcome.images)
    }

    private func refused(_ host: EditorToolHost, _ tool: String, _ args: EditValue, saying said: String,
                         file: StaticString = #filePath, line: UInt = #line) async {
        do {
            _ = try await call(host, tool, args)
            XCTFail("should have been refused: \(said)", file: file, line: line)
        } catch {
            XCTAssertTrue(error.localizedDescription.contains(said), error.localizedDescription, file: file, line: line)
        }
    }

    func testTheToolsAreListedAndSayWhichOnesOnlyRead() {
        XCTAssertEqual(StageTools.specs.map(\.id), ["stage_read", "stage_import", "stage_adjust", "stage_look", "stage_measure", "stage_check"])
        XCTAssertEqual(StageTools.specs.filter(\.readOnly).map(\.id), ["stage_read", "stage_look", "stage_measure", "stage_check"])
        XCTAssertTrue(EditorToolHost.hostSpecs.contains { $0.id == "stage_import" })
    }

    func testAnAgentBringsInADeskReadsItAndMeasuresIt() async throws {
        let (host, _) = host()
        let empty = try await call(host, "stage_read").value
        XCTAssertEqual(empty["count"]?.intValue, 0)
        XCTAssertTrue(empty["note"]?.stringValue?.contains("stage_import") ?? false)

        let made = try await call(host, "stage_import", ["path": .string(file("office_desk.glb")), "kind": "prop"]).value
        XCTAssertEqual(made["model"]?["name"]?.stringValue, "Office desk")
        XCTAssertEqual(made["model"]?["kind"]?.stringValue, "prop")
        XCTAssertEqual(made["model"]?["size"]?["wide"]?.doubleValue ?? 0, 1.8, accuracy: 0.001)
        XCTAssertEqual(made["model"]?["size"]?["deep"]?.doubleValue ?? 0, 0.9, accuracy: 0.001)
        XCTAssertEqual(made["model"]?["size"]?["tall"]?.doubleValue ?? 0, 0.75, accuracy: 0.001)
        XCTAssertTrue(made["note"]?.stringValue?.contains("All good.") ?? false, made["note"]?.stringValue ?? "")
        let kept = try XCTUnwrap(made["model"]?["file"]?.stringValue)
        XCTAssertTrue(FileManager.default.fileExists(atPath: folder.appendingPathComponent(kept).path))

        let read = try await call(host, "stage_read", ["model": "office desk"]).value
        let parts = try XCTUnwrap(read["parts"]?.arrayValue)
        XCTAssertEqual(parts.compactMap { $0["name"]?.stringValue }, ["Top", "Legs", "Drawer"])
        XCTAssertEqual(parts[0]["size"]?["tall"]?.doubleValue ?? 0, 0.05, accuracy: 0.001)
        XCTAssertEqual(parts[0]["materials"]?.arrayValue?.first?.stringValue, "Oak")
        XCTAssertEqual(read["lowest"]?.doubleValue ?? 1, 0, accuracy: 0.001)
        let outline = try await call(host, "stage_read", ["model": "Office desk", "detail": "outline"]).value
        XCTAssertEqual(outline["parts"]?.intValue, 3)

        let whole = try await call(host, "stage_measure", ["model": "Office desk"]).value
        XCTAssertEqual(whole["size"]?["wide"]?.doubleValue ?? 0, 1.8, accuracy: 0.001)
        let one = try await call(host, "stage_measure", ["model": "Office desk", "from": "top"]).value
        XCTAssertEqual(one["lowest"]?.doubleValue ?? 0, 0.7, accuracy: 0.001)
        let two = try await call(host, "stage_measure", ["model": "Office desk", "from": "Top", "to": "Legs"]).value
        XCTAssertEqual(two["gap"]?["y"]?.doubleValue ?? 1, 0, accuracy: 0.001)
        XCTAssertEqual(two["from_is"]?.stringValue, "above")
        XCTAssertEqual(two["boxes_overlap"]?.boolValue, false)
        XCTAssertTrue(two["note"]?.stringValue?.contains("touch") ?? false, two["note"]?.stringValue ?? "")

        await refused(host, "stage_measure", ["model": "Office desk", "from": "Handle"], saying: "Its parts are: Top, Legs, Drawer")
        await refused(host, "stage_read", ["model": "Chair"], saying: "The models are: Office desk")
        await refused(host, "stage_import", ["path": .string(file("notes.txt"))], saying: "cannot open .txt")
        await refused(host, "stage_import", ["path": .string(file("broken.glb", "no"))], saying: "not a model")
        XCTAssertEqual(StageLibrary.book(projectFolder: folder).items.count, 1)
    }

    func testAModelInCentimetresOffTheFloorIsPutRightWithoutTouchingItsFile() async throws {
        let (host, _) = host()
        let path = file("desk.glb", "100 12")
        let made = try await call(host, "stage_import", ["path": .string(path)]).value
        let lines = try XCTUnwrap(made["check"]?.arrayValue)
        XCTAssertEqual(lines.first?["good"]?.boolValue, false)
        XCTAssertEqual(lines.first?["fix"]?.stringValue, "stage_adjust with scale 0.01")

        let scaled = try await call(host, "stage_adjust", ["model": "Desk", "scale": 0.01]).value
        XCTAssertEqual(scaled["model"]?["size"]?["wide"]?.doubleValue ?? 0, 1.8, accuracy: 0.001)
        let floor = scaled["check"]?.arrayValue?.first { $0["about"]?.stringValue == "floor" }
        XCTAssertEqual(floor?["good"]?.boolValue, false)
        XCTAssertEqual(floor?["fix"]?.stringValue, "stage_adjust with on_floor true")

        let down = try await call(host, "stage_adjust", ["model": "Desk", "on_floor": true, "name": "Director's desk", "kind": "set"]).value
        XCTAssertEqual(down["model"]?["name"]?.stringValue, "Director's desk")
        XCTAssertEqual(down["model"]?["kind"]?.stringValue, "set")
        XCTAssertTrue(down["note"]?.stringValue?.contains("onto the floor") ?? false, down["note"]?.stringValue ?? "")
        let read = try await call(host, "stage_read", ["model": "Director's desk"]).value
        XCTAssertEqual(read["lowest"]?.doubleValue ?? 1, 0, accuracy: 0.001)
        XCTAssertEqual(try String(contentsOfFile: path, encoding: .utf8), "100 12", "the file it came from is not touched")
        let kept = try XCTUnwrap(read["file"]?.stringValue)
        XCTAssertEqual(try String(contentsOf: folder.appendingPathComponent(kept), encoding: .utf8), "100 12", "nor is the kept copy")

        let check = try await call(host, "stage_check").value
        XCTAssertEqual(check["models"]?.arrayValue?.count, 1)
        await refused(host, "stage_adjust", ["model": "Director's desk"], saying: "say what to change")

        try "1".write(toFile: path, atomically: true, encoding: .utf8)
        let again = try await call(host, "stage_adjust", ["model": "Director's desk", "update_from_file": true]).value
        XCTAssertTrue(again["note"]?.stringValue?.contains("read again from desk.glb") ?? false, again["note"]?.stringValue ?? "")
    }

    func testLookingGivesAPictureAndALegend() async throws {
        guard StageRenderer() != nil else { throw XCTSkip("This Mac has no Metal device.") }
        let (host, _) = host()
        _ = try await call(host, "stage_import", ["path": .string(file("desk.glb"))])
        let looked = try await call(host, "stage_look", ["model": "Desk", "purpose": "sheet", "look": "colour", "width": 640])
        XCTAssertEqual(looked.images.count, 1)
        XCTAssertEqual(looked.value["width"]?.intValue, 640)
        XCTAssertEqual(looked.value["height"]?.intValue, 480)
        XCTAssertTrue(looked.value["legend"]?.stringValue?.contains("Four views.") ?? false)
        XCTAssertEqual(Array(looked.images[0].prefix(2)), [0xFF, 0xD8], "the picture is a JPEG")
        await refused(host, "stage_look", ["model": "Desk", "part": "Wheel"], saying: "no part called")
        await refused(host, "stage_look", ["model": "Desk", "purpose": "under"], saying: "purpose is one of")
    }

    func testWithNoProjectFolderTheToolsSayWhatToDo() async {
        let (host, bridge) = host()
        bridge.projectFolder = nil
        await refused(host, "stage_read", .object([:]), saying: "Open or save a project first")
    }

    // MARK: The screen's model

    private func desk() -> StageDesk {
        let defaults = UserDefaults(suiteName: "stage-tests-\(UUID().uuidString)")!
        return StageDesk(reader: StageToolsTests.reader, renderer: nil, hasBlender: false,
                         readable: ["glb", "blend"], defaults: defaults, drawsThumbs: false)
    }

    func testTheScreenShowsWhatIsBroughtInAndWhatTheCheckSays() async throws {
        let desk = desk()
        desk.open(projectFolder: folder)
        XCTAssertTrue(desk.state.isEmpty)
        XCTAssertFalse(desk.state.canDraw)
        XCTAssertFalse(desk.state.hasBlender)

        desk.bringIn([URL(fileURLWithPath: file("desk.glb", "1 0.2")), URL(fileURLWithPath: file("notes.txt"))])
        XCTAssertEqual(desk.state.busy, "Bringing in desk.glb…")
        await desk.settle()
        XCTAssertNil(desk.state.busy)
        XCTAssertNil(desk.state.problem)
        XCTAssertEqual(desk.state.counts[.prop], 1)
        XCTAssertEqual(desk.state.items.map(\.name), ["Desk"])
        XCTAssertEqual(desk.state.items.first?.isSelected, true)
        XCTAssertEqual(desk.state.items.first?.needsLook, true)
        XCTAssertEqual(desk.state.selected?.says, "1.8 × 0.9 × 0.75 m")
        XCTAssertEqual(desk.state.selected?.from, "desk.glb")
        XCTAssertEqual(desk.state.selected?.canUpdate, true)
        XCTAssertEqual(desk.state.parts.map(\.name), ["Top", "Legs", "Drawer"])
        XCTAssertEqual(desk.state.parts.first?.detail, "1.8 × 0.9 × 0.05 m · Oak")
        XCTAssertEqual(desk.state.facts.first, .init("size", "1.8 × 0.9 × 0.75 m"))
        XCTAssertEqual(desk.state.weight?.triangles, "60")
        XCTAssertEqual(desk.state.weight?.isOver, false)
        let floor = try XCTUnwrap(desk.state.check.first { $0.id == "floor" })
        XCTAssertEqual(floor.text, "It floats 0.2 m above the floor.")

        desk.fix("floor")
        try await Task.sleep(nanoseconds: 50_000_000)
        await desk.settle()
        XCTAssertEqual(desk.state.check.first { $0.id == "floor" }?.isGood, true)
        XCTAssertEqual(desk.state.items.first?.needsLook, false)
        XCTAssertTrue(desk.state.facts.contains(.init("lowered", "0.2 m")))

        desk.selectPart(2)
        XCTAssertEqual(desk.state.selectedPart?.name, "Drawer")
        desk.selectPart(nil)
        XCTAssertNil(desk.state.selectedPart)

        desk.setKind(desk.state.selected!.id, .set)
        try await Task.sleep(nanoseconds: 50_000_000)
        XCTAssertEqual(desk.state.kind, .set)
        XCTAssertEqual(desk.state.counts[.set], 1)
        XCTAssertEqual(desk.state.items.map(\.name), ["Desk"])
        desk.showKind(.prop)
        XCTAssertTrue(desk.state.items.isEmpty)

        let id = desk.state.selected!.id
        desk.rename(id, to: "Director's desk")
        try await Task.sleep(nanoseconds: 50_000_000)
        XCTAssertEqual(desk.state.selected?.name, "Director's desk")

        desk.remove(id)
        try await Task.sleep(nanoseconds: 50_000_000)
        XCTAssertTrue(desk.state.isEmpty)
        XCTAssertNil(desk.state.selected)
        XCTAssertEqual(desk.state.notice, "Director's desk is out of the project.")
    }

    func testAFileTheScreenCannotOpenIsRefusedInPlainWords() async {
        let desk = desk()
        desk.open(projectFolder: folder)
        desk.bringIn([URL(fileURLWithPath: file("notes.txt"))])
        XCTAssertEqual(desk.state.problem, "Stage cannot open notes.txt. It opens GLB and BLEND files.")
        desk.bringIn([URL(fileURLWithPath: file("broken.glb", "no"))])
        await desk.settle()
        XCTAssertEqual(desk.state.problem, "broken.glb: That file is not a model.")
        XCTAssertTrue(desk.state.isEmpty)

        let none = self.desk()
        none.open(projectFolder: nil)
        XCTAssertFalse(none.state.hasProject)
        none.bringIn([URL(fileURLWithPath: file("desk.glb"))])
        XCTAssertTrue(none.state.problem?.contains("Save the project first") ?? false)
    }

    func testAModelAnAgentBringsInShowsOnTheOpenScreenAndIsRememberedNextTime() async throws {
        let desk = desk()
        desk.open(projectFolder: folder)
        let (host, _) = host()
        _ = try await call(host, "stage_import", ["path": .string(file("lamp.glb")), "kind": "prop"])
        try await Task.sleep(nanoseconds: 50_000_000)
        await desk.settle()
        XCTAssertEqual(desk.state.items.map(\.name), ["Lamp"])
        XCTAssertEqual(desk.state.selected?.name, "Lamp", "with nothing open, an agent's model opens by itself")

        // A second one does not take the person's view away from the first.
        _ = try await call(host, "stage_import", ["path": .string(file("chair.glb")), "kind": "prop"])
        try await Task.sleep(nanoseconds: 50_000_000)
        await desk.settle()
        XCTAssertEqual(desk.state.items.map(\.name), ["Lamp", "Chair"])
        XCTAssertEqual(desk.state.selected?.name, "Lamp")

        // The model's size changes under the open screen.
        _ = try await call(host, "stage_adjust", ["model": "Lamp", "scale": 2])
        try await Task.sleep(nanoseconds: 80_000_000)
        await desk.settle()
        XCTAssertEqual(desk.state.selected?.says, "3.6 × 1.8 × 1.5 m")
    }

    /// A developer's harness: STAGE_FILE=/path/to/model STAGE_PICTURES=/folder draws the file with the real readers.
    func testDrawTheFileNamedByTheEnvironment() throws {
        let environment = ProcessInfo.processInfo.environment
        guard let path = environment["STAGE_FILE"], let out = environment["STAGE_PICTURES"] else {
            throw XCTSkip("Set STAGE_FILE and STAGE_PICTURES to draw a model file.")
        }
        let file = URL(fileURLWithPath: path)
        let scratch = FileManager.default.temporaryDirectory.appendingPathComponent("stage-draw-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: scratch, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: scratch) }
        let started = Date()
        let read = try StageLibrary.fileReader(file, scratch)
        print("STAGE read \(file.lastPathComponent): \(read.geometry.parts.count) parts, \(read.geometry.triangles) triangles, size \(read.geometry.bounds.map { StageWords.size($0.size) } ?? "none"), lowest \(read.geometry.bounds?.low.y ?? 0), in \(Date().timeIntervalSince(started)) s")
        print("STAGE check: \(StageCheck.report(on: read.geometry, kind: .prop, name: "Model").lines.map(\.text))")
        let base = file.deletingPathExtension().lastPathComponent + "-" + file.pathExtension
        for look in StageLook.allCases {
            let made = try XCTUnwrap(StagePictures.look(at: read.geometry, name: base, purpose: look == .clay ? .sheet : .threeQuarter, look: look, width: 1280))
            try XCTUnwrap(StagePictures.jpeg(made.image, quality: 0.9)).write(to: URL(fileURLWithPath: out).appendingPathComponent("real-\(base)-\(look.rawValue).jpg"))
            if look == .clay { print("STAGE legend:\n\(made.legend)") }
        }
    }
}
