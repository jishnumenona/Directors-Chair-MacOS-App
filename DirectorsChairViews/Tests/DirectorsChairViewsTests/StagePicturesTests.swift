// DC-0180: the Stage screen lays out and draws from plain values, in each
// of its states and at three window sizes. With STAGE_SCREEN_PICTURES=<folder>
// the test also writes a PNG of each at 2x, to set beside the approved
// mock-up (reports/3D Stage design 2026-12-29/stage-mockup).
//
// The 3D view in these pictures is a real picture from the renderer, with
// the small plan drawn where the renderer draws it in the app.

import AppKit
import SwiftUI
import XCTest
import simd
@testable import DirectorsChairServices
@testable import DirectorsChairViews

@MainActor
final class StagePicturesTests: XCTestCase {

    // MARK: The sample states

    static let readable = ["glb", "gltf", "usdz", "usd", "usda", "usdc", "obj", "stl", "ply", "abc", "blend", "fbx"]

    /// A project with a desk open, as the desk writes it.
    static func deskOpen() -> StageScreenState {
        var state = StageScreenState()
        state.kind = .prop
        state.counts = [.set: 1, .prop: 3]
        state.readable = readable
        state.items = [
            .init(id: "desk", name: "Desk", detail: "1.8 × 0.9 × 0.75 m", isSelected: true),
            .init(id: "lamp", name: "Desk lamp", detail: "0.3 × 0.3 × 0.45 m"),
            .init(id: "cert", name: "Framed certificate, walnut and brass", detail: "0.5 × 0.03 × 0.7 m", needsLook: true)
        ]
        state.selected = .init(id: "desk", name: "Desk", kind: .prop, says: "1.8 × 0.9 × 0.75 m",
                               from: "desk.blend, through Blender", canUpdate: true)
        state.facts = [
            .init("size", "1.8 × 0.9 × 0.75 m"), .init("wide", "1.8 m"), .init("deep", "0.9 m"), .init("tall", "0.75 m"),
            .init("from", "desk.blend, through Blender"), .init("kept as", "desk.glb · 38 KB"),
            .init("parts", "3"), .init("materials", "3")
        ]
        state.parts = [
            .init(id: 0, name: "Top", detail: "1.8 × 0.9 × 0.05 m · Oak", swatch: SIMD3(0.68, 0.55, 0.42)),
            .init(id: 1, name: "Legs", detail: "1.7 × 0.8 × 0.7 m · Dark oak", swatch: SIMD3(0.48, 0.38, 0.29)),
            .init(id: 2, name: "Drawer", detail: "0.6 × 0.8 × 0.2 m · Dark oak", swatch: SIMD3(0.48, 0.38, 0.29))
        ]
        state.check = [
            .init(id: "size", isGood: true, text: "Real size 1.8 × 0.9 × 0.75 m"),
            .init(id: "floor", isGood: true, text: "Stands on the floor"),
            .init(id: "weight", isGood: true, text: "Light enough to draw: 60 triangles")
        ]
        state.weight = .init(triangles: "60", drawCalls: "5", files: "38 KB", fraction: 0.003, isOver: false,
                             note: "Starting budget for a prop: 20,000 triangles.")
        return state
    }

    static func partSelected() -> StageScreenState {
        var state = deskOpen()
        state.parts[2].isSelected = true
        state.look = .colour
        return state
    }

    /// A desk that came in a hundred times too large and heavy, with the fix offered.
    static func needsAFix() -> StageScreenState {
        var state = deskOpen()
        state.items[0].needsLook = true
        state.items[0].detail = "180 × 90 × 75 m"
        state.selected?.says = "180 × 90 × 75 m"
        state.facts[0] = .init("size", "180 × 90 × 75 m")
        state.facts[1] = .init("wide", "180 m")
        state.facts[2] = .init("deep", "90 m")
        state.facts[3] = .init("tall", "75 m")
        state.check = [
            .init(id: "size", isGood: false,
                  text: "This prop is 180 m along its longest side. That is large for a prop. It may have been made in centimetres.",
                  fix: .scale(0.01), fixTitle: "Make it 1.8 m"),
            .init(id: "weight", isGood: false,
                  text: "48,200 triangles. The starting budget for a prop is 20,000. It is kept as you made it.")
        ]
        state.weight = .init(triangles: "48,200", drawCalls: "212", files: "6.4 MB", fraction: 1, isOver: true,
                             note: "Starting budget for a prop: 20,000 triangles.")
        state.look = .outline
        return state
    }

    static func emptyProject() -> StageScreenState {
        var state = StageScreenState()
        state.readable = readable
        return state
    }

    static func noProjectFolder() -> StageScreenState {
        var state = StageScreenState()
        state.hasProject = false
        state.readable = readable
        return state
    }

    static func busy() -> StageScreenState {
        var state = deskOpen()
        state.busy = "Asking Blender to open directors_office.blend…"
        return state
    }

    static func problem() -> StageScreenState {
        var state = deskOpen()
        state.problem = "statue.glb: This file was saved with Draco compression, which Stage cannot open. Export it again from Blender with compression off.\nnotes.txt: Stage cannot open notes.txt."
        state.notice = "Desk is in the project as a prop."
        state.hasBlender = false
        return state
    }

    static func manyParts() -> StageScreenState {
        var state = deskOpen()
        state.kind = .set
        state.items = [.init(id: "office", name: "Director's office", detail: "6.4 × 4.8 × 3 m", isSelected: true)]
        state.selected = .init(id: "office", name: "Director's office", kind: .set, says: "6.4 × 4.8 × 3 m",
                               from: "directors_office_final_v7_for_stage.usdz", canUpdate: false)
        state.facts = [
            .init("size", "6.4 × 4.8 × 3 m"), .init("wide", "6.4 m"), .init("deep", "4.8 m"), .init("tall", "3 m"),
            .init("from", "directors_office_final_v7_for_stage.usdz"),
            .init("kept as", "directors_office_final_v7_for_stage.usdz · 4.2 MB"),
            .init("raised", "0.12 m"), .init("parts", "340"), .init("materials", "14, 6 with a picture")
        ]
        let names = ["North wall", "West wall", "East wall", "Floor boards", "Window frame", "Window glass", "Door", "Door handle",
                     "Bookcase, left bay with the long name that runs on", "Ceiling rose"]
        state.parts = (0..<40).map { index in
            .init(id: index, name: index < names.count ? names[index] : "Book \(index - names.count + 1)",
                  detail: "0.\(index + 2) × 0.2 × 0.3 m · Plaster",
                  swatch: SIMD3(0.3 + Float(index % 5) * 0.12, 0.5, 0.45), isSelected: index == 4)
        }
        state.partsNotListed = 300
        state.check = [
            .init(id: "size", isGood: true, text: "Real size 6.4 × 4.8 × 3 m"),
            .init(id: "floor", isGood: false, text: "Its lowest point is 0.12 m above the floor.", fix: .lift(-0.12), fixTitle: "Stand it on the floor"),
            .init(id: "weight", isGood: true, text: "Light enough to draw: 182,400 triangles")
        ]
        state.weight = .init(triangles: "182,400", drawCalls: "352", files: "4.2 MB", fraction: 0.91, isOver: false,
                             note: "Starting budget for a set: 200,000 triangles.")
        state.view = .front
        return state
    }

    // MARK: The 3D view, stood in for by a real picture of it

    /// What the app's Metal view shows: the model, and the small plan in the corner.
    private struct Stand: View {
        let renderer: StageRenderer
        let state: StageScreenState

        var body: some View {
            GeometryReader { room in
                let size = room.size
                ZStack(alignment: .topLeading) {
                    if let image = draw(view: state.view, width: size.width, height: size.height) {
                        Image(decorative: image, scale: 2)
                    }
                    if StageLayout.showsPlan(view: state.view, hasModel: state.selected != nil, canDraw: true, width: size.width) {
                        let rect = StageRenderer.planInset(in: size)
                        if let plan = draw(view: .plan, width: rect.width, height: rect.height, zoom: 1.12, inset: true) {
                            Image(decorative: plan, scale: 2)
                                .clipShape(RoundedRectangle(cornerRadius: 8))
                                .offset(x: rect.minX, y: rect.minY)
                        }
                    }
                }
            }
        }

        private func draw(view: StageCamera.View, width: CGFloat, height: CGFloat, zoom: Float = 1, inset: Bool = false) -> CGImage? {
            guard width >= 8, height >= 8 else { return nil }
            renderer.look = state.look
            renderer.selectedPart = state.selectedPart?.id
            var camera = StageCamera.framing(renderer.bounds, view: view)
            camera.zoom = zoom
            renderer.camera = camera
            return renderer.picture(width: Int(width * 2), height: Int(height * 2))
        }
    }

    // MARK: Drawing

    /// The first model on the shelf gets a real small picture, read from a file as in the app.
    private func withThumb(_ state: StageScreenState, renderer: StageRenderer) -> StageScreenState {
        guard !state.items.isEmpty else { return state }
        var state = state
        renderer.look = .clay
        renderer.selectedPart = nil
        renderer.camera = StageCamera.framing(renderer.bounds)
        let file = FileManager.default.temporaryDirectory.appendingPathComponent("stage-pictures-test-thumb.png")
        if let image = renderer.picture(width: 176, height: 132),
           let data = NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:]),
           (try? data.write(to: file)) != nil {
            state.items[0].thumb = file
            state.items[0].thumbStamp = 1
        }
        return state
    }

    private func screen(_ given: StageScreenState, renderer: StageRenderer, sideOpen: Bool = false) -> some View {
        let state = withThumb(given, renderer: renderer)
        return StageScreen(state: state, actions: StageScreenActions(), sideOpen: sideOpen) {
            Stand(renderer: renderer, state: state)
        }
    }

    /// Lays the screen out in a window of this size; with a folder to write to, also draws it at 2x.
    private func draw(_ state: StageScreenState, named name: String, width: CGFloat = 1440, height: CGFloat = 900,
                      sideOpen: Bool = false) throws {
        guard let renderer = StageRenderer() else { throw XCTSkip("This Mac has no Metal device.") }
        renderer.load(.sampleDesk)

        // Offered this room, the screen must not ask for more: a long name, forty parts
        // or a long message may not push it wider or taller.
        let taken = NSHostingController(rootView: screen(state, renderer: renderer, sideOpen: sideOpen))
            .sizeThatFits(in: CGSize(width: width, height: height))
        XCTAssertLessThanOrEqual(taken.width, width + 0.5, "\(name): the screen fits the width it is given")
        XCTAssertLessThanOrEqual(taken.height, height + 0.5, "\(name): and the height")

        let hosting = NSHostingView(rootView: screen(state, renderer: renderer, sideOpen: sideOpen).frame(width: width, height: height))
        hosting.frame = NSRect(x: 0, y: 0, width: width, height: height)
        let window = NSWindow(contentRect: hosting.frame, styleMask: [.borderless], backing: .buffered, defer: false)
        window.contentView = hosting
        defer { window.contentView = nil }
        hosting.layoutSubtreeIfNeeded()
        XCTAssertEqual(hosting.fittingSize.width, width, accuracy: 0.5, "\(name): laid out at the width it is given")

        guard let folder = ProcessInfo.processInfo.environment["STAGE_SCREEN_PICTURES"], !folder.isEmpty else { return }
        RunLoop.main.run(until: Date().addingTimeInterval(0.4))
        hosting.layoutSubtreeIfNeeded()
        let rep = try XCTUnwrap(NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: Int(width * 2), pixelsHigh: Int(height * 2),
                                                 bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                                                 colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0))
        rep.size = NSSize(width: width, height: height)
        hosting.cacheDisplay(in: hosting.bounds, to: rep)
        try FileManager.default.createDirectory(atPath: folder, withIntermediateDirectories: true)
        let file = URL(fileURLWithPath: folder).appendingPathComponent("\(name).png")
        try XCTUnwrap(rep.representation(using: .png, properties: [:])).write(to: file)
        XCTAssertEqual(rep.pixelsWide, Int(width * 2))
        XCTAssertEqual(rep.pixelsHigh, Int(height * 2))
    }

    func testADeskOpenDraws() throws {
        try draw(Self.deskOpen(), named: "01 A desk open")
    }

    func testAPartSelectedDraws() throws {
        try draw(Self.partSelected(), named: "02 A part selected, colour")
    }

    func testACheckLineWithAFixDraws() throws {
        try draw(Self.needsAFix(), named: "03 A check line with a fix, outline")
    }

    func testTheEmptyProjectDraws() throws {
        try draw(Self.emptyProject(), named: "04 An empty project")
    }

    func testNoProjectFolderDraws() throws {
        try draw(Self.noProjectFolder(), named: "05 No project folder")
    }

    func testBusyDraws() throws {
        try draw(Self.busy(), named: "06 Busy")
    }

    func testAProblemDraws() throws {
        try draw(Self.problem(), named: "07 A problem and a notice, no Blender")
    }

    func testFortyPartsDraw() throws {
        try draw(Self.manyParts(), named: "08 Forty parts, front view")
    }

    func testAMacThatCannotDrawSaysSo() throws {
        var state = Self.deskOpen()
        state.canDraw = false
        try draw(state, named: "09 Cannot draw")
    }

    func testEveryStateFitsTheSmallerWindows() throws {
        let states: [(String, StageScreenState)] = [
            ("desk", Self.deskOpen()), ("part", Self.partSelected()), ("fix", Self.needsAFix()), ("empty", Self.emptyProject()),
            ("no folder", Self.noProjectFolder()), ("busy", Self.busy()), ("problem", Self.problem()), ("forty parts", Self.manyParts())
        ]
        for (label, state) in states {
            try draw(state, named: "10 1180 x 700 \(label)", width: 1180, height: 700)
            try draw(state, named: "11 1100 x 640 \(label)", width: 1100, height: 640)
            try draw(state, named: "12 1000 x 640 \(label)", width: 1000, height: 640)
        }
    }

    func testTheSideOpensOverTheViewInANarrowWindow() throws {
        // Under 980 points the side has no column of its own; the toggle beside the View chips opens it.
        XCTAssertFalse(StageLayout.columns(width: 900).sideHasColumn)
        XCTAssertTrue(StageLayout.columns(width: 1000).sideHasColumn)
        try draw(Self.deskOpen(), named: "13 900 x 640 side closed", width: 900, height: 640)
        try draw(Self.needsAFix(), named: "13 900 x 640 side open", width: 900, height: 640, sideOpen: true)
        try draw(Self.manyParts(), named: "13 900 x 640 forty parts, side open", width: 900, height: 640, sideOpen: true)
    }
}
