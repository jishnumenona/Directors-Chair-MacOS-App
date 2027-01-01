import Foundation
import simd

/// What a model in the Stage view is for.
public enum StageKind: String, Codable, CaseIterable, Sendable {
    /// A location: a room, a building, a street.
    case set
    /// An object.
    case prop
    /// A stand-in for a person.
    case figure

    public var title: String {
        switch self {
        case .set: return "Set"
        case .prop: return "Prop"
        case .figure: return "Figure"
        }
    }

    public var plural: String {
        switch self {
        case .set: return "Sets"
        case .prop: return "Props"
        case .figure: return "Figures"
        }
    }

    /// The starting budget of triangles from the design. A model over it is reported, never reduced unasked.
    public var triangleBudget: Int {
        switch self {
        case .set: return 200_000
        case .prop: return 20_000
        case .figure: return 25_000
        }
    }

    /// The kind named by a word an agent or a person might use.
    public init?(word: String) {
        switch word.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() {
        case "set", "sets", "location", "room": self = .set
        case "prop", "props", "object": self = .prop
        case "figure", "figures", "character", "person": self = .figure
        default: return nil
        }
    }
}

/// One model kept with the project.
public struct StageItem: Codable, Identifiable, Equatable, Sendable {
    public var id: String
    public var name: String
    public var kind: StageKind
    /// The model as it is kept, from the project folder: `assets/stage/<id>/<file>`.
    public var file: String
    /// The file it was brought in from, for Update from File.
    public var source: String?
    /// Every point is multiplied by this. Absent means 1.
    public var scale: Float?
    /// Metres the model is raised by. Absent means 0.
    public var lift: Float?
    public var added: Date
    public var updated: Date?
    /// Width (X), height (Y) and depth (Z) in metres as placed, kept so the shelf need not open the file.
    public var size: [Float]?
    public var triangles: Int?
    public var parts: Int?
    /// The size on disk of everything kept for this model.
    public var bytes: Int?

    public init(id: String, name: String, kind: StageKind, file: String, source: String? = nil, scale: Float? = nil,
                lift: Float? = nil, added: Date, updated: Date? = nil, size: [Float]? = nil, triangles: Int? = nil,
                parts: Int? = nil, bytes: Int? = nil) {
        self.id = id
        self.name = name
        self.kind = kind
        self.file = file
        self.source = source
        self.scale = scale
        self.lift = lift
        self.added = added
        self.updated = updated
        self.size = size
        self.triangles = triangles
        self.parts = parts
        self.bytes = bytes
    }

    /// The small picture for the shelf, from the project folder.
    public var thumb: String { "\(StageLibrary.folder)/\(id)/thumb.jpg" }
}

/// The list of a project's models: `assets/stage/stage.json`.
public struct StageBook: Codable, Equatable, Sendable {
    public var items: [StageItem]

    public init(items: [StageItem] = []) {
        self.items = items
    }

    public func item(_ id: String) -> StageItem? { items.first { $0.id == id } }

    /// The model an agent or a person means by an id or a name. Names are matched without regard to case.
    public func find(_ word: String) -> StageItem? {
        let wanted = word.trimmingCharacters(in: .whitespacesAndNewlines)
        if let byID = item(wanted) { return byID }
        let matches = items.filter { $0.name.compare(wanted, options: [.caseInsensitive, .diacriticInsensitive]) == .orderedSame }
        return matches.count == 1 ? matches[0] : nil
    }
}

public struct StageLibraryError: LocalizedError, Equatable {
    public var message: String
    public var errorDescription: String? { message }

    public init(_ message: String) {
        self.message = message
    }
}

/// A project's 3D models on disk.
///
/// Each model is kept as it was made, in its own folder under `assets/stage`, and the list of
/// them is `assets/stage/stage.json`. The project file is not touched, and sync carries the
/// folder as it carries every other file of the project.
public enum StageLibrary {
    public static let folder = "assets/stage"
    /// Posted on the main thread when a project's models change on disk. The object is the project folder's path.
    public static let changed = Notification.Name("StageLibraryChanged")

    /// Turns a file into a model. `scratch` is a folder for anything it has to write on the way.
    public typealias Reader = (_ file: URL, _ scratch: URL) throws -> (geometry: StageGeometry, converted: URL?)

    /// The reader the app uses: every format Stage opens, with Blender's help for the two that need it.
    public static let fileReader: Reader = { file, scratch in
        let read = try StageFileReader.read(url: file, scratch: scratch)
        return (read.geometry, read.converted)
    }

    private static func bookURL(_ projectFolder: URL) -> URL {
        projectFolder.appendingPathComponent(folder).appendingPathComponent("stage.json")
    }

    public static func book(projectFolder: URL) -> StageBook {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        guard let data = try? Data(contentsOf: bookURL(projectFolder)),
              let book = try? decoder.decode(StageBook.self, from: data) else { return StageBook() }
        return book
    }

    public static func save(_ book: StageBook, projectFolder: URL) throws {
        let url = bookURL(projectFolder)
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        try encoder.encode(book).write(to: url, options: .atomic)
    }

    static func announce(_ projectFolder: URL) {
        let path = projectFolder.path
        if Thread.isMainThread {
            NotificationCenter.default.post(name: changed, object: path)
        } else {
            DispatchQueue.main.async { NotificationCenter.default.post(name: changed, object: path) }
        }
    }

    // MARK: Bringing in

    /// Copies a model file into the project and lists it.
    ///
    /// The file is read first, so one that cannot be opened leaves nothing behind. A Blender
    /// or FBX file is kept as the GLB that Blender made of it, and stays linked to the original.
    @discardableResult
    public static func bringIn(_ file: URL, kind: StageKind, name: String? = nil, projectFolder: URL,
                               reader: Reader, now: Date = Date()) throws -> (item: StageItem, geometry: StageGeometry) {
        let manager = FileManager.default
        guard manager.fileExists(atPath: file.path) else {
            throw StageLibraryError("There is no file at \(file.path).")
        }
        let scratch = manager.temporaryDirectory.appendingPathComponent("stage-\(UUID().uuidString)")
        try manager.createDirectory(at: scratch, withIntermediateDirectories: true)
        defer { try? manager.removeItem(at: scratch) }
        let read = try reader(file, scratch)
        guard !read.geometry.isEmpty else {
            throw StageLibraryError("\(file.lastPathComponent) holds no surfaces to draw.")
        }

        var book = book(projectFolder: projectFolder)
        let id = UUID().uuidString.lowercased()
        let home = projectFolder.appendingPathComponent(folder).appendingPathComponent(id)
        try manager.createDirectory(at: home, withIntermediateDirectories: true)
        do {
            let kept = try keep(file, converted: read.converted, in: home)
            var item = StageItem(id: id, name: freeName(name ?? tidy(file.deletingPathExtension().lastPathComponent), in: book),
                                 kind: kind, file: "\(folder)/\(id)/\(kept)", source: file.path, added: now)
            note(read.geometry, on: &item, home: home)
            book.items.append(item)
            try save(book, projectFolder: projectFolder)
            announce(projectFolder)
            return (item, read.geometry)
        } catch {
            try? manager.removeItem(at: home)
            throw error
        }
    }

    /// Reads a model's file again from where it was brought in, or from another file, and keeps its name, kind and place.
    @discardableResult
    public static func update(_ id: String, from file: URL? = nil, projectFolder: URL, reader: Reader,
                              now: Date = Date()) throws -> (item: StageItem, geometry: StageGeometry) {
        var book = book(projectFolder: projectFolder)
        guard let index = book.items.firstIndex(where: { $0.id == id }) else {
            throw StageLibraryError("That model is not in this project any more.")
        }
        var item = book.items[index]
        guard let source = file ?? item.source.map({ URL(fileURLWithPath: $0) }) else {
            throw StageLibraryError("\(item.name) has no file to update from. Choose the file.")
        }
        let manager = FileManager.default
        guard manager.fileExists(atPath: source.path) else {
            throw StageLibraryError("The file \(item.name) came from is no longer at \(source.path). Choose where it is now.")
        }
        let scratch = manager.temporaryDirectory.appendingPathComponent("stage-\(UUID().uuidString)")
        try manager.createDirectory(at: scratch, withIntermediateDirectories: true)
        defer { try? manager.removeItem(at: scratch) }
        let read = try reader(source, scratch)
        guard !read.geometry.isEmpty else {
            throw StageLibraryError("\(source.lastPathComponent) holds no surfaces to draw. \(item.name) is left as it was.")
        }
        // The new copy is complete before the old one goes.
        let home = projectFolder.appendingPathComponent(folder).appendingPathComponent(item.id)
        let fresh = projectFolder.appendingPathComponent(folder).appendingPathComponent(".incoming-\(item.id)")
        try? manager.removeItem(at: fresh)
        try manager.createDirectory(at: fresh, withIntermediateDirectories: true)
        do {
            let kept = try keep(source, converted: read.converted, in: fresh)
            if manager.fileExists(atPath: home.path) { try manager.removeItem(at: home) }
            try manager.moveItem(at: fresh, to: home)
            item.file = "\(folder)/\(item.id)/\(kept)"
            item.source = source.path
            item.updated = now
            note(placed(read.geometry, as: item), on: &item, home: home)
            book.items[index] = item
            try save(book, projectFolder: projectFolder)
            announce(projectFolder)
            return (item, read.geometry)
        } catch {
            try? manager.removeItem(at: fresh)
            throw error
        }
    }

    /// Changes a model's name, kind, scale or lift, and writes the list.
    @discardableResult
    public static func change(_ id: String, projectFolder: URL, _ edit: (inout StageItem) -> Void) throws -> StageItem {
        var book = book(projectFolder: projectFolder)
        guard let index = book.items.firstIndex(where: { $0.id == id }) else {
            throw StageLibraryError("That model is not in this project any more.")
        }
        var item = book.items[index]
        let before = item
        edit(&item)
        item.id = before.id
        item.file = before.file
        item.name = item.name.trimmingCharacters(in: .whitespacesAndNewlines)
        if item.name.isEmpty { item.name = before.name }
        if item.name != before.name {
            var others = book
            others.items.remove(at: index)
            item.name = freeName(item.name, in: others)
        }
        if let scale = item.scale, !(scale.isFinite && scale > 0) { item.scale = before.scale }
        if let lift = item.lift, !lift.isFinite { item.lift = before.lift }
        if item.scale != before.scale || item.lift != before.lift, let size = before.size, size.count == 3 {
            let ratio = (item.scale ?? 1) / (before.scale ?? 1)
            item.size = size.map { $0 * ratio }
        }
        book.items[index] = item
        try save(book, projectFolder: projectFolder)
        announce(projectFolder)
        return item
    }

    /// Takes a model out of the project, with its files.
    public static func remove(_ id: String, projectFolder: URL) throws {
        var book = book(projectFolder: projectFolder)
        guard let index = book.items.firstIndex(where: { $0.id == id }) else { return }
        let item = book.items.remove(at: index)
        try save(book, projectFolder: projectFolder)
        // Only a folder this list made: the id is one of ours, and the folder is directly under assets/stage.
        if item.id.range(of: "^[0-9a-f-]{36}$", options: .regularExpression) != nil {
            let home = projectFolder.appendingPathComponent(folder).appendingPathComponent(item.id)
            try? FileManager.default.removeItem(at: home)
        }
        announce(projectFolder)
    }

    // MARK: Reading back

    /// The model as it stands in the project: read from its kept file, at its scale and lift.
    public static func geometry(for item: StageItem, projectFolder: URL, reader: Reader) throws -> StageGeometry {
        let url = projectFolder.appendingPathComponent(item.file)
        guard FileManager.default.fileExists(atPath: url.path) else {
            throw StageLibraryError("The file of \(item.name) is missing from the project folder (\(item.file)). Bring the model in again.")
        }
        let scratch = FileManager.default.temporaryDirectory.appendingPathComponent("stage-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: scratch, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: scratch) }
        return placed(try reader(url, scratch).geometry, as: item)
    }

    /// The file's model at the item's scale and lift.
    public static func placed(_ geometry: StageGeometry, as item: StageItem) -> StageGeometry {
        let scale = item.scale ?? 1, lift = item.lift ?? 0
        guard scale != 1 || lift != 0 else { return geometry }
        var copy = geometry
        let rise = SIMD3<Float>(0, lift, 0)
        for part in copy.parts.indices {
            for piece in copy.parts[part].pieces.indices {
                copy.parts[part].pieces[piece].positions = copy.parts[part].pieces[piece].positions.map { $0 * scale + rise }
            }
        }
        return copy
    }

    // MARK: Pieces

    /// Copies what is kept of a model into its folder and returns the kept file's name.
    private static func keep(_ file: URL, converted: URL?, in home: URL) throws -> String {
        let manager = FileManager.default
        if let converted {
            let name = safe(file.deletingPathExtension().lastPathComponent) + ".glb"
            try manager.copyItem(at: converted, to: home.appendingPathComponent(name))
            return name
        }
        let name = safe(file.deletingPathExtension().lastPathComponent) + "." + file.pathExtension.lowercased()
        try manager.copyItem(at: file, to: home.appendingPathComponent(name))
        // The files a model points at beside itself come with it, at the same places.
        for beside in companions(of: file) {
            let from = file.deletingLastPathComponent().appendingPathComponent(beside)
            let to = home.appendingPathComponent(beside)
            guard manager.fileExists(atPath: from.path), !manager.fileExists(atPath: to.path) else { continue }
            try? manager.createDirectory(at: to.deletingLastPathComponent(), withIntermediateDirectories: true)
            try? manager.copyItem(at: from, to: to)
        }
        return name
    }

    /// The other files a glTF or OBJ file names, as paths beside it. Nothing outside its own folder.
    static func companions(of file: URL) -> [String] {
        var found: [String] = []
        func add(_ raw: String) {
            let path = (raw.removingPercentEncoding ?? raw).replacingOccurrences(of: "\\", with: "/")
            guard !path.isEmpty, !path.hasPrefix("/"), !path.hasPrefix("data:"), !path.contains("://"),
                  !path.split(separator: "/").contains(".."), !found.contains(path) else { return }
            found.append(path)
        }
        switch file.pathExtension.lowercased() {
        case "gltf":
            guard let data = try? Data(contentsOf: file),
                  let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { return [] }
            for key in ["buffers", "images"] {
                for entry in json[key] as? [[String: Any]] ?? [] {
                    if let uri = entry["uri"] as? String { add(uri) }
                }
            }
        case "obj":
            guard let text = (try? String(contentsOf: file, encoding: .utf8)) ?? (try? String(contentsOf: file, encoding: .isoLatin1)) else { return [] }
            var libraries: [String] = []
            for line in text.split(whereSeparator: \.isNewline) where line.hasPrefix("mtllib ") {
                libraries.append(String(line.dropFirst(7)).trimmingCharacters(in: .whitespaces))
            }
            for library in libraries {
                add(library)
                let url = file.deletingLastPathComponent().appendingPathComponent(library)
                guard let materials = try? String(contentsOf: url, encoding: .utf8) else { continue }
                for line in materials.split(whereSeparator: \.isNewline) {
                    let words = line.split(separator: " ", omittingEmptySubsequences: true)
                    guard let first = words.first, first.lowercased().hasPrefix("map_") || first.lowercased() == "bump",
                          let last = words.last, words.count > 1 else { continue }
                    add(String(last))
                }
            }
        default:
            break
        }
        return found
    }

    /// Writes the model's facts on its list entry.
    private static func note(_ geometry: StageGeometry, on item: inout StageItem, home: URL) {
        if let size = geometry.bounds?.size {
            item.size = [size.x, size.y, size.z]
        }
        item.triangles = geometry.triangles
        item.parts = geometry.parts.count
        item.bytes = bytes(in: home)
    }

    static func bytes(in folder: URL) -> Int {
        guard let walker = FileManager.default.enumerator(at: folder, includingPropertiesForKeys: [.fileSizeKey]) else { return 0 }
        var total = 0
        for case let url as URL in walker where url.lastPathComponent != "thumb.jpg" {
            total += (try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0
        }
        return total
    }

    /// A file name with nothing in it that a folder or another system would trip on.
    static func safe(_ name: String) -> String {
        let allowed = CharacterSet.alphanumerics.union(CharacterSet(charactersIn: "-_ ."))
        let cleaned = String(String.UnicodeScalarView(name.unicodeScalars.map { allowed.contains($0) ? $0 : "-" }))
            .trimmingCharacters(in: CharacterSet(charactersIn: " ."))
        return cleaned.isEmpty ? "model" : String(cleaned.prefix(80))
    }

    /// A file's base name as a name a person would give the thing: "office_desk-v2" reads "Office desk v2".
    static func tidy(_ base: String) -> String {
        let spaced = base.replacingOccurrences(of: "_", with: " ").replacingOccurrences(of: "-", with: " ")
            .split(separator: " ", omittingEmptySubsequences: true).joined(separator: " ")
        guard let first = spaced.first else { return "Model" }
        return first.uppercased() + spaced.dropFirst()
    }

    /// The name itself when no model has it, or the name with the next free number.
    static func freeName(_ wanted: String, in book: StageBook) -> String {
        let base = wanted.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? "Model" : wanted.trimmingCharacters(in: .whitespacesAndNewlines)
        func taken(_ name: String) -> Bool {
            book.items.contains { $0.name.compare(name, options: .caseInsensitive) == .orderedSame }
        }
        guard taken(base) else { return base }
        var number = 2
        while taken("\(base) \(number)") { number += 1 }
        return "\(base) \(number)"
    }
}

/// How the Stage view writes sizes.
public enum StageWords {
    /// "1.8 m", "0.75 m", "4 mm".
    public static func metres(_ value: Float) -> String {
        let size = abs(value)
        if size > 0, size < 0.01 {
            return "\(number(value * 1000, places: 1)) mm"
        }
        return "\(number(value, places: size >= 100 ? 0 : size >= 10 ? 1 : 2)) m"
    }

    /// "1.8 × 0.9 × 0.75 m": width, depth, height, as a film-maker says a desk's size.
    public static func size(_ size: SIMD3<Float>) -> String {
        let largest = max(size.x, size.y, size.z)
        if largest > 0, largest < 0.01 {
            return "\(number(size.x * 1000, places: 1)) × \(number(size.z * 1000, places: 1)) × \(number(size.y * 1000, places: 1)) mm"
        }
        let places = largest >= 100 ? 0 : largest >= 10 ? 1 : 2
        return "\(number(size.x, places: places)) × \(number(size.z, places: places)) × \(number(size.y, places: places)) m"
    }

    /// A number with at most `places` decimals and no trailing zeros.
    public static func number(_ value: Float, places: Int) -> String {
        var text = String(format: "%.\(places)f", Double(value))
        if text.contains(".") {
            while text.hasSuffix("0") { text.removeLast() }
            if text.hasSuffix(".") { text.removeLast() }
        }
        return text == "-0" ? "0" : text
    }

    /// "12,400".
    public static func count(_ value: Int) -> String {
        let formatter = NumberFormatter()
        formatter.numberStyle = .decimal
        formatter.locale = Locale(identifier: "en_GB")
        return formatter.string(from: NSNumber(value: value)) ?? "\(value)"
    }

    /// "340 KB", "2.1 MB".
    public static func bytes(_ value: Int) -> String {
        if value < 1_000_000 { return "\(max(1, Int((Double(value) / 1000).rounded()))) KB" }
        return "\(number(Float(Double(value) / 1_000_000), places: 1)) MB"
    }
}
