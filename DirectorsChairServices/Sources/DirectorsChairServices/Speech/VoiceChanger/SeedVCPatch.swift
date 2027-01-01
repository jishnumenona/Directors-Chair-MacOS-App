// DirectorsChairServices/Speech/VoiceChanger/SeedVCPatch.swift
//
// DC-0196 (phase 2): applying a correction to a downloaded program, and
// knowing a downloaded file is the one that was expected.
//
// A correction is an ordinary patch file (a unified diff, the kind
// `git diff` writes and patch(1) reads). It is applied here, in the app,
// so that a Mac without developer tools can do it, and strictly: every
// line the patch expects must be there exactly, or nothing is changed.

import CryptoKit
import Foundation

public enum SeedVCPatchError: LocalizedError, Equatable {
    /// The patch file itself cannot be read as a patch.
    case unreadable(String)
    /// The file to change is not what the patch was written for.
    case doesNotApply(file: String)

    public var errorDescription: String? {
        switch self {
        case .unreadable(let name): return "The correction “\(name)” that came with the app cannot be read."
        case .doesNotApply(let file): return "A correction for this Mac no longer fits \(file)."
        }
    }
}

public enum SeedVCPatch {

    /// One place a file changes: the lines there now, and the lines to have instead.
    struct Hunk: Equatable {
        var start: Int
        var old: [String]
        var new: [String]
    }

    /// The changes a patch makes, by the path of the file they are made to.
    /// Text before the first file and between files (a notice, `diff --git`
    /// and `index` lines) is passed over.
    static func parse(_ text: String, named name: String = "patch") throws -> [(file: String, hunks: [Hunk])] {
        var files: [(file: String, hunks: [Hunk])] = []
        var hunk: Hunk?
        var oldLeft = 0, newLeft = 0
        /// "-326,8" or "+12": where the lines begin and how many there are.
        func range(_ word: Substring) -> (start: Int, count: Int)? {
            let numbers = word.dropFirst().split(separator: ",")
            guard let first = numbers.first, let start = Int(first) else { return nil }
            guard numbers.count > 1 else { return (start, 1) }
            guard let count = Int(numbers[1]) else { return nil }
            return (start, count)
        }
        let lines = text.components(separatedBy: "\n")
        var index = 0
        while index < lines.count {
            let line = lines[index]
            index += 1
            if hunk != nil, oldLeft > 0 || newLeft > 0 {
                let body = String(line.dropFirst())
                switch line.first {
                case " ", nil:  // a context line; one that was empty may have lost its leading space
                    hunk?.old.append(body)
                    hunk?.new.append(body)
                    oldLeft -= 1
                    newLeft -= 1
                case "-":
                    hunk?.old.append(body)
                    oldLeft -= 1
                case "+":
                    hunk?.new.append(body)
                    newLeft -= 1
                case "\\":  // "\ No newline at end of file"
                    break
                default:
                    throw SeedVCPatchError.unreadable(name)
                }
                guard oldLeft >= 0, newLeft >= 0 else { throw SeedVCPatchError.unreadable(name) }
                if oldLeft == 0, newLeft == 0, let done = hunk {
                    files[files.count - 1].hunks.append(done)
                    hunk = nil
                }
                continue
            }
            if line.hasPrefix("--- "), index < lines.count, lines[index].hasPrefix("+++ ") {
                var path = String(lines[index].dropFirst(4))
                if let tab = path.firstIndex(of: "\t") { path = String(path[..<tab]) }
                path = path.trimmingCharacters(in: .whitespaces)
                if path.hasPrefix("b/") { path = String(path.dropFirst(2)) }
                files.append((path, []))
                index += 1
            } else if line.hasPrefix("@@ "), !files.isEmpty {
                let parts = line.split(separator: " ")
                guard parts.count >= 3, parts[1].hasPrefix("-"), parts[2].hasPrefix("+"),
                      let old = range(parts[1]), let new = range(parts[2]) else {
                    throw SeedVCPatchError.unreadable(name)
                }
                hunk = Hunk(start: old.start, old: [], new: [])
                oldLeft = old.count
                newLeft = new.count
            }
        }
        guard hunk == nil, !files.isEmpty, files.allSatisfy({ !$0.hunks.isEmpty }) else {
            throw SeedVCPatchError.unreadable(name)
        }
        return files
    }

    /// The text with a patch's hunks applied. Every hunk must fit exactly:
    /// where it says, or at the one other place its lines occur.
    static func apply(_ hunks: [Hunk], to text: String, file: String) throws -> String {
        var lines = text.components(separatedBy: "\n")
        var shift = 0
        for hunk in hunks {
            guard !hunk.old.isEmpty else { throw SeedVCPatchError.doesNotApply(file: file) }
            func fits(at position: Int) -> Bool {
                position >= 0 && position + hunk.old.count <= lines.count
                    && Array(lines[position..<(position + hunk.old.count)]) == hunk.old
            }
            var place = hunk.start - 1 + shift
            if !fits(at: place) {
                let others = (0...(max(0, lines.count - hunk.old.count))).filter(fits)
                guard others.count == 1 else { throw SeedVCPatchError.doesNotApply(file: file) }
                place = others[0]
            }
            lines.replaceSubrange(place..<(place + hunk.old.count), with: hunk.new)
            shift += hunk.new.count - hunk.old.count
        }
        return lines.joined(separator: "\n")
    }

    /// Applies a patch file to the files under `folder`. Nothing is written
    /// unless every hunk of every file fits. Returns the paths changed.
    @discardableResult
    public static func apply(_ patch: URL, in folder: URL) throws -> [String] {
        guard let text = try? String(contentsOf: patch, encoding: .utf8) else {
            throw SeedVCPatchError.unreadable(patch.lastPathComponent)
        }
        let changes = try parse(text, named: patch.lastPathComponent)
        var written: [(URL, String)] = []
        for change in changes {
            // A patch never reaches outside the folder it is applied in.
            guard !change.file.hasPrefix("/"), !change.file.components(separatedBy: "/").contains("..") else {
                throw SeedVCPatchError.unreadable(patch.lastPathComponent)
            }
            let target = folder.appendingPathComponent(change.file)
            guard let before = try? String(contentsOf: target, encoding: .utf8) else {
                throw SeedVCPatchError.doesNotApply(file: change.file)
            }
            written.append((target, try apply(change.hunks, to: before, file: change.file)))
        }
        for (target, text) in written { try text.write(to: target, atomically: true, encoding: .utf8) }
        return changes.map(\.file)
    }
}

/// Checking files against the SHA-256 they are expected to have.
public enum SeedVCChecksum {

    /// The SHA-256 of a file, as lowercase hexadecimal. The file is read in
    /// pieces, so a weight of a gigabyte does not have to fit in memory.
    public static func sha256(of file: URL) throws -> String {
        let handle = try FileHandle(forReadingFrom: file)
        defer { try? handle.close() }
        var hasher = SHA256()
        while true {
            let piece = try handle.read(upToCount: 4 * 1024 * 1024) ?? Data()
            if piece.isEmpty { break }
            hasher.update(data: piece)
        }
        return hasher.finalize().map { String(format: "%02x", $0) }.joined()
    }

    public static func sha256(of data: Data) -> String {
        SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
    }

    /// A list of "sha256  path" lines (lines beginning with # are notes).
    public static func manifest(_ text: String) -> [(sha256: String, path: String)] {
        text.components(separatedBy: "\n").compactMap { line in
            guard !line.hasPrefix("#"), let gap = line.range(of: "  ") else { return nil }
            let hash = String(line[..<gap.lowerBound]), path = String(line[gap.upperBound...])
            return hash.count == 64 && !path.isEmpty ? (hash.lowercased(), path) : nil
        }
    }

    /// The files under `folder` that a manifest does not list. A program is
    /// only the expected one when it holds nothing else: a file beside its
    /// own could be loaded in place of a package it uses.
    public static func unlisted(in folder: URL, by manifest: [(sha256: String, path: String)]) -> [String] {
        let listed = Set(manifest.map(\.path))
        let files = FileManager.default
        let all = (try? files.subpathsOfDirectory(atPath: folder.path)) ?? []
        return all.filter { path in
            var isFolder: ObjCBool = false
            let there = files.fileExists(atPath: folder.appendingPathComponent(path).path, isDirectory: &isFolder)
            // A link that leads nowhere is still a file that should not be here.
            return !(there && isFolder.boolValue) && !listed.contains(path)
        }.sorted()
    }

    /// The paths of a manifest that are missing from `folder` or differ there.
    public static func differing(from manifest: [(sha256: String, path: String)], in folder: URL) -> [String] {
        manifest.compactMap { entry in
            let file = folder.appendingPathComponent(entry.path)
            guard let found = try? sha256(of: file) else { return entry.path }
            return found == entry.sha256 ? nil : entry.path
        }
    }
}
