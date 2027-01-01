import Foundation
import Combine
import simd

/// The Stage screen's model: which project, which model is open, and what the screen says about it.
///
/// It is built from parts that can be stood in for, so every path is tested without a window,
/// a file of a real format or Blender.
@MainActor
public final class StageDesk: ObservableObject {
    @Published public private(set) var state = StageScreenState()

    /// Draws the open model. Nil on a Mac that cannot draw it.
    public let renderer: StageRenderer?
    /// The open model as the renderer has it, for finding what is under the pointer.
    public private(set) var geometry = StageGeometry()

    private let reader: StageLibrary.Reader
    private let defaults: UserDefaults
    private let drawsThumbs: Bool
    private var projectFolder: URL?
    private var book = StageBook()
    private var selectedID: String?
    private var selectedPart: Int?
    private var checks: [String: StageCheck] = [:]
    private var loading: Task<Void, Never>?
    private var watcher: NSObjectProtocol?
    /// Counts the model openings, so a slow one that was overtaken does not land.
    private var opening = 0

    /// - Parameters:
    ///   - reader: turns a file into a model.
    ///   - renderer: draws it; nil in tests and on a Mac without Metal.
    ///   - hasBlender: whether Blender is on this Mac.
    ///   - readable: the file endings that can be brought in.
    ///   - drawsThumbs: whether shelf pictures are drawn after a model is brought in.
    public init(reader: @escaping StageLibrary.Reader, renderer: StageRenderer?, hasBlender: Bool,
                readable: [String], defaults: UserDefaults = .standard, drawsThumbs: Bool = true) {
        self.reader = reader
        self.renderer = renderer
        self.defaults = defaults
        self.drawsThumbs = drawsThumbs
        state.canDraw = renderer != nil
        state.hasBlender = hasBlender
        state.readable = readable
        if let look = defaults.string(forKey: "stage.look").flatMap(StageLook.init(rawValue:)) {
            state.look = look
            renderer?.look = look
        }
        watcher = NotificationCenter.default.addObserver(forName: StageLibrary.changed, object: nil, queue: .main) { [weak self] note in
            let path = note.object as? String
            Task { @MainActor in self?.libraryChanged(path) }
        }
    }

    deinit {
        if let watcher { NotificationCenter.default.removeObserver(watcher) }
    }

    private func selectionKey(_ folder: URL) -> String { "stage.selected." + folder.path }

    // MARK: The project

    /// Shows this project's models. Nil for a project that has no folder yet.
    public func open(projectFolder folder: URL?) {
        guard folder?.standardizedFileURL != projectFolder?.standardizedFileURL || folder == nil else {
            reload()
            return
        }
        projectFolder = folder
        selectedID = nil
        selectedPart = nil
        checks = [:]
        state.problem = nil
        state.notice = nil
        state.hasProject = folder != nil
        guard let folder else {
            book = StageBook()
            show(nil, geometry: StageGeometry())
            publish()
            return
        }
        book = StageLibrary.book(projectFolder: folder)
        let remembered = defaults.string(forKey: selectionKey(folder)).flatMap { book.item($0) }
        if let first = remembered ?? book.items.first {
            state.kind = first.kind
            publish()
            select(first.id)
        } else {
            show(nil, geometry: StageGeometry())
            publish()
        }
    }

    /// Reads the list again, after an agent or another window changed it.
    private func libraryChanged(_ path: String?) {
        guard let folder = projectFolder, path == nil || path == folder.path else { return }
        reload()
    }

    private func reload() {
        guard let folder = projectFolder else { return }
        let before = selectedID.flatMap { book.item($0) }
        book = StageLibrary.book(projectFolder: folder)
        if let id = selectedID {
            if let now = book.item(id) {
                // The file, the scale or the lift changed under the open model: open it again where the view is.
                if now.file != before?.file || now.scale != before?.scale || now.lift != before?.lift || now.updated != before?.updated {
                    load(now, keepingCamera: true)
                }
            } else {
                selectedID = nil
                selectedPart = nil
                show(nil, geometry: StageGeometry())
            }
        }
        publish()
        // With nothing open, the newest model opens: an agent's first model is seen without a click.
        if selectedID == nil, state.busy == nil, let newest = book.items.max(by: { $0.added < $1.added }) {
            select(newest.id)
        }
    }

    // MARK: Choosing

    public func showKind(_ kind: StageKind) {
        state.kind = kind
        publish()
    }

    public func select(_ id: String) {
        guard let item = book.item(id) else { return }
        if selectedID == id, !geometry.isEmpty, state.busy == nil { return }
        selectedID = id
        selectedPart = nil
        state.kind = item.kind
        state.problem = nil
        if let folder = projectFolder { defaults.set(id, forKey: selectionKey(folder)) }
        load(item, keepingCamera: false)
    }

    public func selectPart(_ index: Int?) {
        let valid = index.flatMap { geometry.parts.indices.contains($0) ? $0 : nil }
        selectedPart = valid
        renderer?.selectedPart = valid
        publish()
    }

    /// Selects what is under a place in the 3D view. (0, 0) is its top left and (1, 1) its bottom right.
    public func pick(at place: SIMD2<Float>, aspect: Float) {
        guard let renderer, !geometry.isEmpty else { return }
        let ray = renderer.camera.ray(through: place, aspect: aspect)
        selectPart(StagePick.hit(origin: ray.origin, direction: ray.direction, in: geometry)?.part)
    }

    public func setLook(_ look: StageLook) {
        state.look = look
        renderer?.look = look
        defaults.set(look.rawValue, forKey: "stage.look")
    }

    public func setView(_ view: StageCamera.View) {
        state.view = view
        guard let renderer else { return }
        var camera = renderer.camera
        camera.view = view
        camera.zoom = 1
        camera.target = camera.subject.centre
        renderer.camera = camera
    }

    public func reframe() {
        guard let renderer else { return }
        var camera = renderer.camera
        camera.reframe()
        renderer.camera = camera
    }

    // MARK: Bringing in and changing

    /// Brings model files into the project as the shelf's kind, and opens the last one.
    public func bringIn(_ files: [URL]) {
        guard let folder = projectFolder else {
            state.problem = "Save the project first. A model is kept in the project's folder."
            return
        }
        let wanted = files.filter { !$0.hasDirectoryPath }
        guard !wanted.isEmpty, state.busy == nil else { return }
        let unreadable = wanted.filter { !state.readable.contains($0.pathExtension.lowercased()) }
        if let first = unreadable.first, unreadable.count == wanted.count {
            state.problem = "Stage cannot open \(first.lastPathComponent). It opens \(StageDesk.list(state.readable)) files."
            return
        }
        let readable = wanted.filter { state.readable.contains($0.pathExtension.lowercased()) }
        let needsBlender = readable.contains { ["blend", "fbx"].contains($0.pathExtension.lowercased()) }
        let kind = state.kind
        let reader = self.reader
        state.problem = nil
        state.notice = nil
        state.busy = readable.count == 1
            ? (needsBlender ? "Asking Blender to open \(readable[0].lastPathComponent)…" : "Bringing in \(readable[0].lastPathComponent)…")
            : "Bringing in \(readable.count) models…"
        loading?.cancel()
        loading = Task { [weak self] in
            let outcome = await Task.detached(priority: .userInitiated) { () -> (made: [(StageItem, StageGeometry)], failed: [String]) in
                var made: [(StageItem, StageGeometry)] = []
                var failed: [String] = []
                for file in readable {
                    do {
                        let one = try StageLibrary.bringIn(file, kind: kind, projectFolder: folder, reader: reader)
                        made.append((one.item, one.geometry))
                    } catch {
                        failed.append("\(file.lastPathComponent): \(error.localizedDescription)")
                    }
                }
                return (made, failed)
            }.value
            guard let self else { return }
            self.state.busy = nil
            self.book = StageLibrary.book(projectFolder: folder)
            for (item, geometry) in outcome.made {
                self.checks[item.id] = StageCheck.report(on: geometry, kind: item.kind, name: item.name, bytes: item.bytes)
                self.drawThumb(item, geometry: geometry)
            }
            if !outcome.failed.isEmpty {
                self.state.problem = outcome.failed.joined(separator: "\n")
            }
            if let last = outcome.made.last {
                let names = outcome.made.map(\.0.name)
                self.state.notice = names.count == 1
                    ? "\(names[0]) is in the project as a \(kind.title.lowercased())."
                    : "\(names.count) models are in the project as \(kind.plural.lowercased())."
                self.selectedID = last.0.id
                self.selectedPart = nil
                self.defaults.set(last.0.id, forKey: self.selectionKey(folder))
                self.show(last.0, geometry: last.1, keepingCamera: false)
            }
            self.publish()
        }
    }

    /// Does what a check line of the open model offers.
    public func fix(_ line: String) {
        guard let folder = projectFolder, let id = selectedID, let item = book.item(id),
              let offered = state.check.first(where: { $0.id == line })?.fix else { return }
        do {
            let changed = try StageLibrary.change(id, projectFolder: folder) { item in
                switch offered {
                case .scale(let factor):
                    item.scale = (item.scale ?? 1) * factor
                    // A lift was measured at the old size.
                    item.lift = item.lift.map { $0 * factor }
                case .lift(let metres):
                    item.lift = (item.lift ?? 0) + metres
                }
            }
            switch offered {
            case .scale: state.notice = "\(item.name) is now \(changed.size.flatMap(StageDesk.size) ?? "the new size"). Its file is as you made it."
            case .lift: state.notice = "\(item.name) stands on the floor. Its file is as you made it."
            }
            // The list's change brings the open model in again at its new place.
        } catch {
            state.problem = error.localizedDescription
        }
    }

    public func rename(_ id: String, to name: String) {
        change(id) { $0.name = name }
    }

    public func setKind(_ id: String, _ kind: StageKind) {
        change(id) { $0.kind = kind }
        if selectedID == id {
            state.kind = kind
            checks[id] = nil
            if let item = book.item(id), !geometry.isEmpty {
                checks[id] = StageCheck.report(on: geometry, kind: kind, name: item.name, bytes: item.bytes)
            }
            publish()
        }
    }

    private func change(_ id: String, _ edit: (inout StageItem) -> Void) {
        guard let folder = projectFolder else { return }
        do {
            _ = try StageLibrary.change(id, projectFolder: folder, edit)
        } catch {
            state.problem = error.localizedDescription
        }
    }

    /// Reads a model again from the file it came from, or from `file`.
    public func updateFromFile(_ id: String, from file: URL? = nil) {
        guard let folder = projectFolder, let item = book.item(id), state.busy == nil else { return }
        let reader = self.reader
        state.problem = nil
        state.busy = "Reading \(item.name) again…"
        loading?.cancel()
        loading = Task { [weak self] in
            let outcome = await Task.detached(priority: .userInitiated) { () -> Result<(StageItem, StageGeometry), Error> in
                Result { () -> (StageItem, StageGeometry) in
                    let made = try StageLibrary.update(id, from: file, projectFolder: folder, reader: reader)
                    return (made.item, StageLibrary.placed(made.geometry, as: made.item))
                }
            }.value
            guard let self else { return }
            self.state.busy = nil
            switch outcome {
            case .success(let made):
                self.book = StageLibrary.book(projectFolder: folder)
                self.checks[id] = StageCheck.report(on: made.1, kind: made.0.kind, name: made.0.name, bytes: made.0.bytes)
                self.drawThumb(made.0, geometry: made.1)
                self.state.notice = "\(made.0.name) is up to date with its file."
                if self.selectedID == id { self.show(made.0, geometry: made.1, keepingCamera: true) }
            case .failure(let error):
                self.state.problem = error.localizedDescription
            }
            self.publish()
        }
    }

    /// Takes a model out of the project, with its files.
    public func remove(_ id: String) {
        guard let folder = projectFolder, let item = book.item(id) else { return }
        do {
            try StageLibrary.remove(id, projectFolder: folder)
            checks[id] = nil
            state.notice = "\(item.name) is out of the project."
        } catch {
            state.problem = error.localizedDescription
        }
    }

    public func dismissProblem() {
        state.problem = nil
    }

    /// The file a model is kept in, for Show in Finder.
    public func keptFile(_ id: String) -> URL? {
        guard let folder = projectFolder, let item = book.item(id) else { return nil }
        return folder.appendingPathComponent(item.file)
    }

    /// The file a model came from.
    public func sourceFile(_ id: String) -> URL? {
        book.item(id)?.source.map { URL(fileURLWithPath: $0) }
    }

    /// Waits for a model that is being opened or brought in. For tests.
    public func settle() async {
        await loading?.value
    }

    // MARK: Opening a model

    private func load(_ item: StageItem, keepingCamera: Bool) {
        guard let folder = projectFolder else { return }
        let reader = self.reader
        opening += 1
        let mine = opening
        state.busy = "Opening \(item.name)…"
        publish()
        loading?.cancel()
        loading = Task { [weak self] in
            let outcome = await Task.detached(priority: .userInitiated) {
                Result { try StageLibrary.geometry(for: item, projectFolder: folder, reader: reader) }
            }.value
            guard let self, self.opening == mine else { return }
            self.state.busy = nil
            switch outcome {
            case .success(let geometry):
                self.checks[item.id] = StageCheck.report(on: geometry, kind: item.kind, name: item.name, bytes: item.bytes)
                self.show(item, geometry: geometry, keepingCamera: keepingCamera)
                if self.drawsThumbs, !FileManager.default.fileExists(atPath: folder.appendingPathComponent(item.thumb).path) {
                    self.drawThumb(item, geometry: geometry)
                }
            case .failure(let error):
                self.state.problem = error.localizedDescription
                self.show(nil, geometry: StageGeometry())
            }
            self.publish()
        }
    }

    private func show(_ item: StageItem?, geometry: StageGeometry, keepingCamera: Bool = false) {
        self.geometry = geometry
        if selectedPart.map({ $0 >= geometry.parts.count }) ?? false { selectedPart = nil }
        guard let renderer else { return }
        renderer.load(geometry, keepingCamera: keepingCamera && item != nil)
        renderer.selectedPart = selectedPart
        if !(keepingCamera && item != nil) {
            var camera = renderer.camera
            camera.view = state.view
            renderer.camera = camera
        }
    }

    private func drawThumb(_ item: StageItem, geometry: StageGeometry) {
        guard drawsThumbs, let folder = projectFolder else { return }
        let url = folder.appendingPathComponent(item.thumb)
        Task.detached(priority: .utility) { [weak self] in
            guard let image = StagePictures.thumb(of: geometry), let data = StagePictures.jpeg(image, quality: 0.8) else { return }
            try? data.write(to: url, options: .atomic)
            await self?.publish()
        }
    }

    // MARK: What the screen says

    static func size(_ size: [Float]) -> String? {
        size.count == 3 ? StageWords.size(SIMD3(size[0], size[1], size[2])) : nil
    }

    /// "GLB, USDZ and OBJ".
    static func list(_ endings: [String]) -> String {
        let upper = endings.map { $0.uppercased() }
        guard let last = upper.last, upper.count > 1 else { return upper.first ?? "" }
        return upper.dropLast().joined(separator: ", ") + " and " + last
    }

    private static func swatch(_ linear: SIMD4<Float>) -> SIMD3<Float> {
        func encode(_ c: Float) -> Float {
            let c = min(max(c, 0), 1)
            return c <= 0.0031308 ? c * 12.92 : 1.055 * pow(c, 1 / 2.4) - 0.055
        }
        return SIMD3(encode(linear.x), encode(linear.y), encode(linear.z))
    }

    private func publish() {
        var next = state
        next.hasProject = projectFolder != nil
        next.counts = Dictionary(grouping: book.items, by: \.kind).mapValues(\.count)
        next.items = book.items.filter { $0.kind == next.kind }.map { item in
            var thumb: URL?
            var stamp = 0.0
            if let folder = projectFolder {
                let url = folder.appendingPathComponent(item.thumb)
                if let made = try? url.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate {
                    thumb = url
                    stamp = made.timeIntervalSince1970
                }
            }
            return StageScreenState.ShelfItem(id: item.id, name: item.name,
                                              detail: item.size.flatMap(StageDesk.size) ?? "",
                                              thumb: thumb, thumbStamp: stamp, isSelected: item.id == selectedID,
                                              needsLook: (checks[item.id]?.toLookAt ?? 0) > 0)
        }

        if let id = selectedID, let item = book.item(id), !geometry.isEmpty {
            let bounds = geometry.bounds
            let sourceName = item.source.map { URL(fileURLWithPath: $0).lastPathComponent }
            let keptName = URL(fileURLWithPath: item.file).lastPathComponent
            let throughBlender = sourceName.map { ["blend", "fbx"].contains(URL(fileURLWithPath: $0).pathExtension.lowercased()) } ?? false
            let from = sourceName.map { throughBlender ? "\($0), through Blender" : $0 }
            next.selected = StageScreenState.Selected(
                id: item.id, name: item.name, kind: item.kind,
                says: bounds.map { StageWords.size($0.size) } ?? "",
                from: from,
                canUpdate: item.source.map { FileManager.default.fileExists(atPath: $0) } ?? false)

            var facts: [StageScreenState.Fact] = []
            if let bounds {
                facts.append(.init("size", StageWords.size(bounds.size)))
                facts.append(.init("wide", StageWords.metres(bounds.size.x)))
                facts.append(.init("deep", StageWords.metres(bounds.size.z)))
                facts.append(.init("tall", StageWords.metres(bounds.size.y)))
            }
            if let from { facts.append(.init("from", from)) }
            facts.append(.init("kept as", item.bytes.map { "\(keptName) · \(StageWords.bytes($0))" } ?? keptName))
            if let scale = item.scale, scale != 1 { facts.append(.init("scale", "× \(StageWords.number(scale, places: 4))")) }
            if let lift = item.lift, lift != 0 {
                facts.append(.init(lift > 0 ? "raised" : "lowered", StageWords.metres(abs(lift))))
            }
            facts.append(.init("parts", StageWords.count(geometry.parts.count)))
            let pictures = geometry.materials.filter { $0.picture != nil }.count
            facts.append(.init("materials", pictures > 0
                               ? "\(geometry.materials.count), \(pictures) with a picture"
                               : "\(geometry.materials.count)"))
            next.facts = facts

            next.parts = geometry.parts.prefix(StageScreenState.mostParts).enumerated().map { index, part in
                let material = part.pieces.first?.material.flatMap { geometry.materials.indices.contains($0) ? geometry.materials[$0] : nil }
                var detail = part.bounds.map { StageWords.size($0.size) } ?? ""
                if let name = material?.name, !name.isEmpty { detail += detail.isEmpty ? name : " · \(name)" }
                return StageScreenState.Part(id: index, name: part.name, detail: detail,
                                             swatch: material.map { StageDesk.swatch($0.colour) },
                                             isSelected: index == selectedPart)
            }
            next.partsNotListed = max(0, geometry.parts.count - StageScreenState.mostParts)

            let check = checks[item.id] ?? StageCheck.report(on: geometry, kind: item.kind, name: item.name, bytes: item.bytes)
            checks[item.id] = check
            next.check = check.lines

            let triangles = geometry.triangles
            let budget = item.kind.triangleBudget
            next.weight = StageScreenState.Weight(
                triangles: StageWords.count(triangles), drawCalls: StageWords.count(geometry.drawCalls),
                files: item.bytes.map(StageWords.bytes) ?? "",
                fraction: min(1, Double(triangles) / Double(budget)), isOver: triangles > budget,
                note: "Starting budget for a \(item.kind.title.lowercased()): \(StageWords.count(budget)) triangles.")
        } else {
            next.selected = nil
            next.parts = []
            next.partsNotListed = 0
            next.facts = []
            next.check = []
            next.weight = nil
        }
        if next != state { state = next }
    }
}
