//
//  TakeExport.swift
//  DirectorsChairServices
//
//  The film's voice takes as plain files (DC-0195): one WAV per line or one
//  per scene, all 24 kHz mono 16-bit, with a list of what each file is. For
//  a sound editor, a voice-conversion tool, or any work outside the app.
//

import Foundation
import DirectorsChairCore

public enum TakeExport {

    public enum Grouping: String, CaseIterable, Sendable {
        case line, scene
    }

    /// Every file is written at this rate, mono, 16-bit.
    public static let sampleRate = 24_000
    /// The silence between two lines in a scene's file, in seconds.
    public static let gap = 0.4
    /// The list written beside the files.
    public static let listName = "lines.csv"

    public struct Row: Equatable, Sendable {
        /// The line's number in the film, from 1.
        public var number: Int
        public var line: String
        public var scene: String
        public var speaker: String
        public var text: String
        public var marked: String
        public var direction: String
        public var voice: String
        /// The file the line is in, "" when it has none.
        public var file: String
        /// Where the line starts and ends in that file, in seconds.
        public var start: Double
        public var end: Double
        /// "exported", "no take" or "take file missing".
        public var status: String
    }

    public struct Result: Equatable, Sendable {
        public var folder: URL
        public var list: URL
        public var rows: [Row]
        /// How many sound files were written.
        public var files: Int

        public var exported: Int { rows.filter { $0.status == "exported" }.count }
        public var withoutTake: Int { rows.count - exported }
    }

    /// A name that is safe as part of a file name on any disk, in any script.
    public static func safe(_ name: String, fallback: String) -> String {
        let unsafe = CharacterSet(charactersIn: "/\\:*?\"<>|").union(.controlCharacters)
        let cleaned = String(String.UnicodeScalarView(name.unicodeScalars.map { unsafe.contains($0) ? "-" : $0 }))
        // Words are joined by one dash, however many spaces or unsafe marks were between them.
        let joined = cleaned.split(whereSeparator: { $0.isWhitespace || $0 == "-" }).joined(separator: "-")
            .trimmingCharacters(in: CharacterSet(charactersIn: "-._"))
        return joined.isEmpty ? fallback : String(joined.prefix(60))
    }

    /// "03-The-Forest": the scene's number in the film and its name.
    static func sceneName(_ name: String, number: Int) -> String {
        String(format: "%02d-", number) + safe(name, fallback: "scene")
    }

    static func csv(_ rows: [Row]) -> String {
        let head = ["#", "Line id", "Scene", "Speaker", "Text", "Marked text", "Direction", "Voice", "File",
                    "Starts at (s)", "Ends at (s)", "Status"]
        return SoundDesk.csv([head] + rows.map { row in
            ["\(row.number)", row.line, row.scene, row.speaker, row.text, row.marked, row.direction, row.voice, row.file,
             row.file.isEmpty ? "" : String(format: "%.2f", row.start), row.file.isEmpty ? "" : String(format: "%.2f", row.end),
             row.status]
        })
    }

    /// Writes the takes of the lines asked for into `folder`, and the list
    /// beside them. Files of the same name are written over; nothing else
    /// in the folder is touched. A line with no take is in the list with
    /// its status and no file. The project is not changed.
    public static func export(project: Project, projectFolder: URL, to folder: URL, by grouping: Grouping = .line,
                              scene: String? = nil, character: String? = nil) throws -> Result {
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let wanted = Set(SoundDesk.lines(in: project, scene: scene, character: character).map(\.uuid))
        let voices = VoiceCasting.assignments(for: project.characters)
        var sceneNumbers: [String: Int] = [:]
        for (index, item) in project.sequences.flatMap(\.scenes).enumerated() { sceneNumbers[item.uuid] = index + 1 }

        var rows: [Row] = []
        var files = 0
        // What a scene's file holds so far.
        var open: (name: String, samples: [Float], rows: [Int])?

        func closeScene() throws {
            guard let scene = open else { return }
            open = nil
            guard !scene.samples.isEmpty else { return }
            try LocalVoiceSound.wav(samples: scene.samples, sampleRate: sampleRate)
                .write(to: folder.appendingPathComponent(scene.name), options: .atomic)
            files += 1
        }

        var lastScene = ""
        for (index, line) in SoundDesk.lines(in: project).enumerated() where wanted.contains(line.uuid) {
            let person = SoundDesk.characterIndex(line.character, in: project).map { project.characters[$0] }
            let cast = person.flatMap { VoiceCasting.isCast($0) ? $0.voice : voices[$0.characterId] } ?? ""
            let voice = person.map { VoiceChoice.isRecording($0) ? "a recording (\($0.voiceReferenceRecording ?? ""))" : cast } ?? cast
            var row = Row(number: index + 1, line: line.uuid, scene: line.sceneName, speaker: line.character, text: line.text,
                          marked: line.marked, direction: line.emotion, voice: voice, file: "", start: 0, end: 0, status: "no take")
            let sceneFile = sceneName(line.sceneName, number: sceneNumbers[line.sceneUUID] ?? 0)
            if grouping == .scene, line.sceneUUID != lastScene {
                try closeScene()
                open = (sceneFile + ".wav", [], [])
            }
            lastScene = line.sceneUUID

            if line.hasTake {
                let take = projectFolder.appendingPathComponent(line.take)
                if let sound = try? LocalVoiceSound.read(take), !sound.samples.isEmpty {
                    let samples = Qwen3TTSResampler.resample(sound.samples, from: sound.sampleRate, to: sampleRate)
                    let seconds = Double(samples.count) / Double(sampleRate)
                    switch grouping {
                    case .line:
                        let name = "\(sceneFile)_\(String(format: "%03d", index + 1))_\(safe(line.character, fallback: "speaker")).wav"
                        try LocalVoiceSound.wav(samples: samples, sampleRate: sampleRate)
                            .write(to: folder.appendingPathComponent(name), options: .atomic)
                        files += 1
                        row.file = name
                        row.end = seconds
                    case .scene:
                        if var scene = open {
                            if !scene.samples.isEmpty {
                                scene.samples.append(contentsOf: [Float](repeating: 0, count: Int(gap * Double(sampleRate))))
                            }
                            row.file = scene.name
                            row.start = Double(scene.samples.count) / Double(sampleRate)
                            row.end = row.start + seconds
                            scene.samples.append(contentsOf: samples)
                            open = scene
                        }
                    }
                    row.status = "exported"
                } else {
                    row.status = "take file missing"
                }
            }
            rows.append(row)
        }
        try closeScene()

        let list = folder.appendingPathComponent(listName)
        try csv(rows).write(to: list, atomically: true, encoding: .utf8)
        return Result(folder: folder, list: list, rows: rows, files: files)
    }
}
