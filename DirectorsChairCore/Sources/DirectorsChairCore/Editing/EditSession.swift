// DirectorsChairCore/Editing/EditSession.swift
//
// DC-0137 Editor: the one place the edit document changes. A person's click
// and an agent's tool call both arrive here as (tool, arguments); the session
// applies the tool to a copy, checks the result is a possible timeline, and
// only then commits it — bumping the revision, recording an undo step,
// saving the file and telling whoever is watching (the Live tab, the
// renderer). A failed tool changes nothing.

import Foundation
import Combine

/// One committed change, for the activity view and the renderer.
public struct EditChange: Identifiable, Equatable, Sendable {
    public let id: Int
    public let revision: Int
    /// The tools applied, in order (one for a single call, several for a batch).
    public let tools: [String]
    public let label: String
    /// Who made it: "user", "claude", "undo", "redo".
    public let actor: String
    public let date: Date
    public let before: EditDocument
    public let after: EditDocument

    public static func == (lhs: EditChange, rhs: EditChange) -> Bool { lhs.id == rhs.id }
}

@MainActor
public final class EditSession: ObservableObject {
    @Published public private(set) var document: EditDocument
    @Published public private(set) var changes: [EditChange] = []
    @Published public private(set) var canUndo = false
    @Published public private(set) var canRedo = false

    /// Where the edit is saved. nil = not saved (tests, previews).
    public private(set) var fileURL: URL?
    /// The project folder that relative source paths resolve against.
    public var projectFolder: URL?

    /// Called after every commit, on the main actor.
    public var onChange: ((EditChange) -> Void)?

    private var undoStack: [(document: EditDocument, label: String)] = []
    private var redoStack: [(document: EditDocument, label: String)] = []
    private var changeCounter = 0
    private let historyLimit = 200
    private var recentRequests: [String: EditValue] = [:]
    private var recentRequestOrder: [String] = []

    public init(document: EditDocument = EditDocument(), fileURL: URL? = nil, projectFolder: URL? = nil) {
        self.document = document
        self.fileURL = fileURL
        self.projectFolder = projectFolder
    }

    // MARK: Persistence

    /// The edit file inside a project folder.
    public static func fileURL(inProject folder: URL) -> URL {
        folder.appendingPathComponent("editor", isDirectory: true).appendingPathComponent("edit.json")
    }

    /// Opens the project's edit, or starts an empty one named after the project.
    public static func open(projectFolder: URL, projectName: String) -> EditSession {
        let url = fileURL(inProject: projectFolder)
        if let data = try? Data(contentsOf: url), let document = try? JSONDecoder().decode(EditDocument.self, from: data) {
            return EditSession(document: document, fileURL: url, projectFolder: projectFolder)
        }
        return EditSession(document: EditDocument(name: projectName.isEmpty ? "Edit" : projectName),
                           fileURL: url, projectFolder: projectFolder)
    }

    public func save() {
        guard let fileURL else { return }
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
        guard let data = try? encoder.encode(document) else { return }
        try? FileManager.default.createDirectory(at: fileURL.deletingLastPathComponent(), withIntermediateDirectories: true)
        try? data.write(to: fileURL, options: .atomic)
    }

    /// Absolute location of a source's file.
    public func url(for source: EditSource) -> URL? {
        guard !source.path.isEmpty else { return nil }
        if source.path.hasPrefix("/") { return URL(fileURLWithPath: source.path) }
        return projectFolder?.appendingPathComponent(source.path)
    }

    // MARK: Editing

    /// Applies one tool. Throws EditError with a message that says what to fix.
    @discardableResult
    public func perform(_ tool: String, _ arguments: EditValue? = nil, actor: String = "user") throws -> EditValue {
        try run([(tool, arguments)], label: EditCatalog.spec(tool)?.title ?? tool, actor: actor, single: true)
    }

    /// Applies several tools as one step: all succeed or none do, and the
    /// whole group is one undo.
    @discardableResult
    public func batch(_ edits: [(tool: String, arguments: EditValue?)], label: String = "", actor: String = "user") throws -> EditValue {
        guard !edits.isEmpty else { throw EditError.invalid("timeline_apply_edits: \"edits\" must list at least one edit.") }
        return try run(edits.map { ($0.tool, $0.arguments) },
                       label: label.isEmpty ? "\(edits.count) edits" : label, actor: actor, single: false)
    }

    private func run(_ edits: [(String, EditValue?)], label: String, actor: String, single: Bool) throws -> EditValue {
        // A retried call (same requestId) returns the first answer instead of applying twice.
        let requestId = edits.count == 1 ? edits[0].1?["requestId"]?.stringValue : nil
        if let requestId, let cached = recentRequests[requestId] { return cached }
        if let expected = edits.first?.1?["expectedRevision"]?.intValue, expected != document.revision {
            throw EditError.conflict("The timeline changed since you last read it: it is at revision \(document.revision), you expected \(expected). Call timeline_get_state and try again.")
        }

        var working = document
        var results: [EditValue] = []
        for (index, edit) in edits.enumerated() {
            guard let spec = EditCatalog.spec(edit.0), spec.kind == .operation, EditOperations.handled.contains(edit.0) else {
                throw EditError.notFound(single ? "There is no edit tool called \"\(edit.0)\"."
                                                : "Edit \(index + 1): there is no edit tool called \"\(edit.0)\". Nothing was changed.")
            }
            do {
                results.append(try EditOperations.perform(edit.0, edit.1, on: &working))
                try working.checkInvariants()
            } catch let error as EditError {
                if single { throw error }
                throw EditError.conflict("Edit \(index + 1) of \(edits.count) (\(edit.0)) failed: \(error.message) Nothing was changed.")
            }
        }

        var result: EditValue
        if working == document {
            // Read-only tools, or an edit that changed nothing.
            result = single ? results[0] : ["ok": true, "revision": .number(Double(document.revision)), "results": .array(results)]
        } else {
            working.revision = document.revision + 1
            commit(working, tools: edits.map(\.0), label: label, actor: actor, recordUndo: true)
            if single, case .object(var object) = results[0] {
                object["revision"] = .number(Double(working.revision))
                result = .object(object)
            } else if single {
                result = results[0]
            } else {
                result = ["ok": true, "revision": .number(Double(working.revision)), "results": .array(results),
                          "duration": EditFormat.value(working.duration)]
            }
        }
        if let requestId {
            recentRequests[requestId] = result
            recentRequestOrder.append(requestId)
            if recentRequestOrder.count > 200 { recentRequests[recentRequestOrder.removeFirst()] = nil }
        }
        return result
    }

    private func commit(_ next: EditDocument, tools: [String], label: String, actor: String, recordUndo: Bool) {
        let before = document
        if recordUndo {
            undoStack.append((before, label))
            if undoStack.count > historyLimit { undoStack.removeFirst() }
            redoStack.removeAll()
        }
        document = next
        canUndo = !undoStack.isEmpty
        canRedo = !redoStack.isEmpty
        changeCounter += 1
        let change = EditChange(id: changeCounter, revision: next.revision, tools: tools, label: label,
                                actor: actor, date: Date(), before: before, after: next)
        changes.append(change)
        if changes.count > 500 { changes.removeFirst(changes.count - 500) }
        save()
        onChange?(change)
    }

    /// Steps back one change. Returns what was undone, or nil at the start.
    @discardableResult
    public func undo(actor: String = "user") -> String? {
        guard let previous = undoStack.popLast() else { return nil }
        redoStack.append((document, previous.label))
        var restored = previous.document
        restored.revision = document.revision + 1
        restored.sources = document.sources     // the source list is not part of undo
        commit(restored, tools: ["undo"], label: "Undo \(previous.label)", actor: actor, recordUndo: false)
        return previous.label
    }

    @discardableResult
    public func redo(actor: String = "user") -> String? {
        guard let next = redoStack.popLast() else { return nil }
        undoStack.append((document, next.label))
        var restored = next.document
        restored.revision = document.revision + 1
        restored.sources = document.sources
        commit(restored, tools: ["redo"], label: "Redo \(next.label)", actor: actor, recordUndo: false)
        return next.label
    }

    public var undoLabel: String? { undoStack.last?.label }
    public var redoLabel: String? { redoStack.last?.label }

    // MARK: Sources

    /// Adds or refreshes sources. Not an undo step: sources are material, not edits.
    public func upsertSources(_ sources: [EditSource], actor: String = "user") {
        guard !sources.isEmpty else { return }
        var next = document
        for source in sources {
            if let index = next.sources.firstIndex(where: { $0.id == source.id }) { next.sources[index] = source }
            else if let index = next.sources.firstIndex(where: { !source.path.isEmpty && $0.path == source.path }) {
                var merged = source
                merged.id = next.sources[index].id
                next.sources[index] = merged
            } else { next.sources.append(source) }
        }
        guard next != document else { return }
        next.revision = document.revision + 1
        commit(next, tools: ["sources_update"], label: "Sources updated", actor: actor, recordUndo: false)
    }

    /// Removes sources no clip uses.
    public func removeSources(ids: Set<String>) -> [String] {
        let used = Set(document.allClips.compactMap(\.sourceId))
        let removable = ids.subtracting(used)
        guard !removable.isEmpty else { return [] }
        var next = document
        next.sources.removeAll { removable.contains($0.id) }
        next.revision = document.revision + 1
        commit(next, tools: ["sources_update"], label: "Sources removed", actor: "user", recordUndo: false)
        return Array(removable)
    }

    /// Replaces the whole edit (new project, import). Clears undo.
    public func replace(with document: EditDocument, fileURL: URL?, projectFolder: URL?) {
        self.fileURL = fileURL
        self.projectFolder = projectFolder
        undoStack.removeAll()
        redoStack.removeAll()
        changes.removeAll()
        let before = self.document
        self.document = document
        canUndo = false
        canRedo = false
        changeCounter += 1
        onChange?(EditChange(id: changeCounter, revision: document.revision, tools: ["open"], label: "Opened",
                             actor: "user", date: Date(), before: before, after: document))
    }
}
