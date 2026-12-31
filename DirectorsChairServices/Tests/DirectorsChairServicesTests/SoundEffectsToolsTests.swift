//
//  SoundEffectsToolsTests.swift
//  DirectorsChairServicesTests
//
//  The effects an agent can read and put on any sound file (DC-0199):
//  sound_effects and sound_effects_file, and the words and settings behind
//  them. Real sound goes through the real audio units; nothing is played.
//

import XCTest
import DirectorsChairCore
@testable import DirectorsChairServices

@MainActor
final class SoundEffectsToolsTests: XCTestCase {

    private var folder: URL!

    override func setUp() {
        folder = VoiceFX.temporaryFolder()
    }

    override func tearDown() {
        try? FileManager.default.removeItem(at: folder)
    }

    private func call(_ host: EditorToolHost, _ tool: String, _ args: EditValue = [:]) async throws -> EditValue {
        let outcome = await host.call(tool, arguments: args, actor: "test")
        if outcome.isError { throw SoundDesk.Problem(outcome.text) }
        return try JSONDecoder().decode(EditValue.self, from: Data(outcome.text.utf8))
    }

    private func refused(_ host: EditorToolHost, _ tool: String, _ args: EditValue, saying said: String,
                         file: StaticString = #filePath, line: UInt = #line) async {
        do {
            _ = try await call(host, tool, args)
            XCTFail("should have been refused: \(said)", file: file, line: line)
        } catch {
            let message = (error as? SoundDesk.Problem)?.message ?? "\(error)"
            XCTAssertTrue(message.contains(said), message, file: file, line: line)
        }
    }

    /// A voice-like take of three seconds at 24 kHz, quieter than the effects leave it.
    private func take(_ name: String = "narration.wav", seconds: Double = 3) throws -> URL {
        let voice = VoiceFX.normalised(VoiceFX.voiceLike(seconds: seconds, sampleRate: 24_000), peakDB: -12)
        return try VoiceFX.write([voice], sampleRate: 24_000, to: folder.appendingPathComponent(name))
    }

    /// No project is open: these tools need none.
    private var host: EditorToolHost { EditorToolHost(session: EditSession(projectFolder: folder)) }

    // MARK: - Words and settings

    func testEverySoundSaysWhatItIsAndWhatItDoes() {
        XCTAssertEqual(VoiceSound.all.map(\.name),
                       ["As recorded", "Clean voice", "Warm narrator", "Small room", "Large hall", "Telephone", "Radio", "Echo"])
        for sound in VoiceSound.all {
            XCTAssertNotEqual(sound.says, "Settings of your own.", "\(sound.name) has a sentence of its own")
            XCTAssertFalse(sound.does.isEmpty, sound.name)
        }
        XCTAssertEqual(VoiceSound.asRecorded.does, ["nothing: the sound is kept exactly as it is"])
        XCTAssertEqual(VoiceSound.cleanVoice.does, [
            "level: brought to a working level first",
            "rumble cut: everything below 80 Hz is removed",
            "tone: -2 dB at 300 Hz, +2 dB at 4 kHz, +1.5 dB at 10 kHz",
            "harsh \"s\" sounds softened (an approximation: macOS has no true de-esser)",
            "evened out: loud and quiet brought closer, 40 %",
            "loudness: brought to -16 LUFS, with no sample above -1 dBFS"
        ])
        XCTAssertTrue(VoiceSound.largeHall.does.contains("room: large hall, 22 % room sound"))
        XCTAssertTrue(VoiceSound.echo.does.contains("echo: 0.28 s behind the voice, 18 % as loud, each repeat 30 % of the one before"))
        XCTAssertTrue(VoiceSound.telephone.does.contains("character: telephone"))
        XCTAssertTrue(VoiceSound.warmNarrator.does.contains("evened out: loud and quiet brought closer, 70 % with exact figures"))
        // A sound is found by its name, whatever its case.
        XCTAssertEqual(VoiceSound.named("  warm NARRATOR "), .warmNarrator)
        XCTAssertNil(VoiceSound.named("Stadium"))
    }

    func testAFewSettingsAreLaidOverAOneClickSound() throws {
        // Nothing given: the sound itself, still under its own name.
        XCTAssertEqual(try VoiceSound.cleanVoice.with(changes: [:]), .cleanVoice)
        // Only what differs is named; the rest stays.
        let cathedral = try VoiceSound.cleanVoice.with(changes: ["room": ["on": true, "kind": "cathedral", "amount": 0.3]])
        XCTAssertEqual(cathedral.room, VoiceSound.Room(on: true, kind: .cathedral, amount: 0.3))
        XCTAssertEqual(cathedral.tone, VoiceSound.cleanVoice.tone)
        XCTAssertEqual(cathedral.compressor, VoiceSound.cleanVoice.compressor)
        XCTAssertEqual(cathedral.name, "Custom", "it is no longer Clean voice")
        XCTAssertTrue(cathedral.does.contains("room: cathedral, 30 % room sound"))
        // A name of its own is kept.
        XCTAssertEqual(try VoiceSound.cleanVoice.with(changes: ["name": "Chapel", "room": ["on": true]]).name, "Chapel")
        // The same settings again change nothing, name included.
        XCTAssertEqual(try VoiceSound.echo.with(changes: ["echo": ["timeSeconds": 0.28]]), .echo)
        // The compressor's exact figures are cleared with null, and set as a group.
        XCTAssertNil(try VoiceSound.warmNarrator.with(changes: ["compressor": ["exact": NSNull()]]).compressor.exact)
        let exact = try VoiceSound.cleanVoice.with(changes: ["compressor": ["exact": ["thresholdDB": -30, "headroomDB": 5, "attackSeconds": 0.01, "releaseSeconds": 0.2]]])
        XCTAssertEqual(exact.compressor.exact?.thresholdDB, -30)
    }

    func testASettingThatIsNotOneIsRefusedByName() {
        func problem(_ changes: [String: Any]) -> String {
            do {
                _ = try VoiceSound.cleanVoice.with(changes: changes)
                return "accepted"
            } catch {
                return (error as? LocalizedError)?.errorDescription ?? "\(error)"
            }
        }
        XCTAssertEqual(problem(["reverb": ["on": true]]),
                       "reverb is not a setting of a voice sound. Here the settings are: ceilingDB, character, cleanUp, compressor, deEss, echo, level, name, room, targetLoudness, tone, untouched.")
        XCTAssertEqual(problem(["room": ["size": "big"]]), "room.size is not a setting of a voice sound. Here the settings are: amount, kind, on.")
        XCTAssertEqual(problem(["room": ["kind": "stadium"]]),
                       "room.kind must be one of smallRoom, mediumRoom, largeRoom, mediumHall, largeHall, plate, mediumChamber, largeChamber, cathedral, largeRoom2, mediumHall2, mediumHall3, largeHall2.")
        XCTAssertEqual(problem(["character": ["kind": "robot"]]), "character.kind must be one of off, telephone, radio.")
        XCTAssertEqual(problem(["echo": ["on": "yes"]]), "echo.on must be true or false.")
        XCTAssertEqual(problem(["echo": ["amount": "lots"]]), "echo.amount must be a number.")
        XCTAssertEqual(problem(["echo": ["amount": true]]), "echo.amount must be a number.")
        XCTAssertEqual(problem(["echo": true]), "echo must be a group of settings (amount, lowPassHz, on, repeats, timeSeconds).")
        XCTAssertEqual(problem(["room": NSNull()]), "room must be a group of settings (amount, kind, on).")
        XCTAssertEqual(problem(["name": 4]), "name must be a word in quotes.")
    }

    func testEveryFigureIsKeptInsideTheRangeItIsSaidToHave() throws {
        func nested(_ path: String, _ value: Double) -> [String: Any] {
            var tree: Any = value
            for key in path.split(separator: ".").reversed() { tree = [String(key): tree] }
            return tree as? [String: Any] ?? [:]
        }
        func figure(_ path: String, in sound: VoiceSound) throws -> Double {
            var tree: Any = try VoiceSound.tree(of: sound)
            for key in path.split(separator: ".") { tree = try XCTUnwrap((tree as? [String: Any])?[String(key)], path) }
            return try XCTUnwrap((tree as? NSNumber)?.doubleValue, path)
        }
        XCTAssertEqual(VoiceSound.limits.count, 29)
        XCTAssertEqual(Set(VoiceSound.limits.map(\.path)).count, VoiceSound.limits.count)
        // The exact figures exist only once they are set, so start from a sound that has them.
        let start = VoiceSound.warmNarrator
        for limit in VoiceSound.limits {
            let high = try start.with(changes: nested(limit.path, limit.high + 100_000))
            XCTAssertEqual(try figure(limit.path, in: high), limit.high, accuracy: 1e-9, "\(limit.path) above")
            let low = try start.with(changes: nested(limit.path, limit.low - 100_000))
            XCTAssertEqual(try figure(limit.path, in: low), limit.low, accuracy: 1e-9, "\(limit.path) below")
        }
        // The rumble cut is off at 0 and never lower than 20 Hz when on.
        XCTAssertEqual(try start.with(changes: ["cleanUp": ["rumbleCutHz": 5]]).cleanUp.rumbleCutHz, 20)
    }

    // MARK: - sound_effects

    func testAnAgentReadsTheEffects() async throws {
        let answer = try await call(host, "sound_effects")
        let sounds = try XCTUnwrap(answer["sounds"]?.arrayValue)
        XCTAssertEqual(sounds.map { $0["name"]?.stringValue }, VoiceSound.all.map(\.name))
        let hall = try XCTUnwrap(sounds.first { $0["name"]?.stringValue == "Large hall" })
        XCTAssertEqual(hall["says"]?.stringValue, "Clean voice, placed in a large hall that rings on for about three seconds.")
        XCTAssertEqual(hall["ringsOn"]?.boolValue, true)
        XCTAssertEqual(hall["settings"]?["room"]?["kind"]?.stringValue, "largeHall")
        XCTAssertEqual(hall["settings"]?["room"]?["amount"]?.doubleValue, 0.22)
        XCTAssertEqual(hall["settings"]?["targetLoudness"]?.doubleValue, -16)
        XCTAssertEqual(hall["settings"]?["ceilingDB"]?.doubleValue, -1)
        // What it gives is what sound_effects_file takes: the settings read back as the same sound.
        for (shown, sound) in zip(sounds, VoiceSound.all) {
            let data = try XCTUnwrap(shown["settings"]).data()
            XCTAssertEqual(try JSONDecoder().decode(VoiceSound.self, from: data), sound, sound.name)
        }
        let rooms = try XCTUnwrap(answer["rooms"]?.arrayValue)
        XCTAssertEqual(rooms.count, 13)
        XCTAssertEqual(rooms.first { $0["kind"]?.stringValue == "cathedral" }?["ringsSeconds"]?.doubleValue, 8.6)
        XCTAssertEqual(answer["characters"]?.arrayValue?.map(\.stringValue), ["off", "telephone", "radio"])
        let limits = try XCTUnwrap(answer["limits"]?.arrayValue)
        XCTAssertEqual(limits.count, VoiceSound.limits.count)
        let echo = try XCTUnwrap(limits.first { $0["setting"]?.stringValue == "echo.timeSeconds" })
        XCTAssertEqual([echo["from"]?.doubleValue, echo["to"]?.doubleValue], [0, 2])
        XCTAssertTrue(answer["note"]?.stringValue?.contains("nobody has judged a sound by ear until a person listens") ?? false)
    }

    // MARK: - sound_effects_file

    func testAnAgentPutsEffectsOnAnySoundFileWithNoProjectOpen() async throws {
        let host = host
        let source = try take()
        let before = try Data(contentsOf: source)
        let out = folder.appendingPathComponent("made/in a new folder/narration warm.wav")

        var answer = try await call(host, "sound_effects_file", ["source": .string(source.path), "path": .string(out.path), "sound": "Warm narrator"])
        XCTAssertEqual(answer["ok"]?.boolValue, true)
        XCTAssertEqual(answer["made"]?.boolValue, true)
        XCTAssertEqual(answer["sound"]?.stringValue, "Warm narrator")
        XCTAssertEqual(answer["sampleRate"]?.intValue, 24_000, "at the source's own rate")
        XCTAssertEqual(answer["channels"]?.intValue, 1)
        XCTAssertEqual(answer["seconds"]?.doubleValue ?? 0, 3, accuracy: 0.01)
        XCTAssertEqual(answer["ringsOnSeconds"]?.doubleValue, 0)
        XCTAssertEqual(answer["loudness"]?.doubleValue ?? 0, -16, accuracy: VoiceRenderer.loudnessTolerance)
        XCTAssertLessThanOrEqual(answer["peakDb"]?.doubleValue ?? 0, -1)
        XCTAssertEqual(answer["reachedLoudness"]?.boolValue, true)
        XCTAssertTrue(answer["note"]?.stringValue?.hasSuffix("Nobody has listened to it yet.") ?? false)
        XCTAssertEqual(answer["settings"]?["tone"]?["low"]?["gainDB"]?.doubleValue, 3)
        // The file is what the answer says, and the source was only read.
        let written = try SoundMeasure.measure(file: out)
        XCTAssertEqual(written.loudness ?? 0, answer["loudness"]?.doubleValue ?? 1, accuracy: 0.06)
        XCTAssertEqual(try VoiceFX.format(of: out).bits, 16)
        XCTAssertEqual(try Data(contentsOf: source), before)

        // A file already there is kept, so a list can be resumed.
        let made = try Data(contentsOf: out)
        answer = try await call(host, "sound_effects_file", ["source": .string(source.path), "path": .string(out.path), "sound": "Telephone"])
        XCTAssertEqual(answer["made"]?.boolValue, false)
        XCTAssertEqual(try Data(contentsOf: out), made)
        answer = try await call(host, "sound_effects_file", ["source": .string(source.path), "path": .string(out.path), "sound": "Telephone", "overwrite": true])
        XCTAssertEqual(answer["made"]?.boolValue, true)
        XCTAssertNotEqual(try Data(contentsOf: out), made)

        // With no sound named it is Clean voice.
        let plain = folder.appendingPathComponent("plain.wav")
        answer = try await call(host, "sound_effects_file", ["source": .string(source.path), "path": .string(plain.path)])
        XCTAssertEqual(answer["sound"]?.stringValue, "Clean voice")
    }

    func testARoomRingsOnAndSettingsThatDifferAreTaken() async throws {
        let host = host
        let source = try take()
        let hall = folder.appendingPathComponent("hall.wav")
        var answer = try await call(host, "sound_effects_file", ["source": .string(source.path), "path": .string(hall.path), "sound": "large hall"])
        XCTAssertEqual(answer["sound"]?.stringValue, "Large hall", "found whatever its case")
        let rings = try XCTUnwrap(answer["ringsOnSeconds"]?.doubleValue)
        XCTAssertGreaterThan(rings, 1)
        XCTAssertEqual(answer["seconds"]?.doubleValue ?? 0, 3 + rings, accuracy: 0.02)
        XCTAssertTrue(answer["note"]?.stringValue?.contains("It rings on for") ?? false)

        // Clean voice with an echo of its own, and quieter than usual.
        let echo = folder.appendingPathComponent("echo.wav")
        let settings: EditValue = ["echo": ["on": true, "timeSeconds": 0.5, "amount": 0.3], "targetLoudness": -23]
        answer = try await call(host, "sound_effects_file", ["source": .string(source.path), "path": .string(echo.path), "settings": settings])
        XCTAssertEqual(answer["sound"]?.stringValue, "Custom")
        XCTAssertEqual(answer["settings"]?["echo"]?["timeSeconds"]?.doubleValue, 0.5)
        XCTAssertEqual(answer["loudness"]?.doubleValue ?? 0, -23, accuracy: VoiceRenderer.loudnessTolerance)
        XCTAssertTrue(answer["does"]?.arrayValue?.contains { $0.stringValue == "echo: 0.5 s behind the voice, 30 % as loud, each repeat 30 % of the one before" } ?? false)

        // As recorded copies a WAV byte for byte.
        let same = folder.appendingPathComponent("same.wav")
        answer = try await call(host, "sound_effects_file", ["source": .string(source.path), "path": .string(same.path), "sound": "As recorded"])
        XCTAssertEqual(try Data(contentsOf: same), try Data(contentsOf: source))
        XCTAssertTrue(answer["note"]?.stringValue?.contains("The file was copied as it is.") ?? false)
        XCTAssertEqual(answer["reachedLoudness"]?.boolValue, true)

        // A loudness that cannot be reached under the ceiling is said, not hidden.
        let loud = folder.appendingPathComponent("loud.wav")
        answer = try await call(host, "sound_effects_file", ["source": .string(source.path), "path": .string(loud.path), "settings": ["targetLoudness": -5]])
        XCTAssertLessThanOrEqual(answer["peakDb"]?.doubleValue ?? 0, -1)
        if answer["reachedLoudness"]?.boolValue == false {
            XCTAssertTrue(answer["note"]?.stringValue?.contains("-5 LUFS could not be reached under the ceiling") ?? false)
        } else {
            XCTAssertEqual(answer["loudness"]?.doubleValue ?? 0, -5, accuracy: VoiceRenderer.loudnessTolerance)
        }
    }

    func testRefusalsWriteNothing() async throws {
        let host = host
        let source = try take()
        let before = try Data(contentsOf: source)
        let other = folder.appendingPathComponent("other.wav")
        let base: [String: EditValue] = ["source": .string(source.path), "path": .string(other.path)]
        func with(_ key: String, _ value: EditValue) -> EditValue {
            var changed = base
            changed[key] = value
            return .object(changed)
        }
        await refused(host, "sound_effects_file", with("path", .string(folder.appendingPathComponent("other.mp3").path)), saying: "path must end in .wav")
        await refused(host, "sound_effects_file", with("source", "/nowhere/take.wav"), saying: "there is no source file at /nowhere/take.wav")
        await refused(host, "sound_effects_file", with("path", .string(source.path)), saying: "path must not be the source; it is never written over")
        await refused(host, "sound_effects_file", with("sound", "Stadium"),
                      saying: "there is no sound called \"Stadium\". The sounds are As recorded, Clean voice, Warm narrator, Small room, Large hall, Telephone, Radio, Echo.")
        await refused(host, "sound_effects_file", with("settings", ["reverb": ["on": true]]), saying: "reverb is not a setting of a voice sound.")
        await refused(host, "sound_effects_file", with("settings", ["room": ["kind": "stadium"]]), saying: "room.kind must be one of smallRoom")
        await refused(host, "sound_effects_file", with("settings", "loud"), saying: "settings must be a group such as")
        // The source under another spelling of its path is still the source.
        let link = folder.appendingPathComponent("link.wav")
        try FileManager.default.createSymbolicLink(at: link, withDestinationURL: source)
        await refused(host, "sound_effects_file", with("path", .string(link.path)), saying: "path must not be the source")
        // A file that is not sound.
        let notes = folder.appendingPathComponent("notes.wav")
        try Data("not a sound".utf8).write(to: notes)
        await refused(host, "sound_effects_file", with("source", .string(notes.path)), saying: "“notes.wav” could not be read as sound. Nothing was written.")
        XCTAssertFalse(FileManager.default.fileExists(atPath: other.path))
        XCTAssertEqual(try Data(contentsOf: source), before)
        // Nothing half-made is left beside where the result would have gone.
        let left = try FileManager.default.contentsOfDirectory(atPath: folder.path).filter { $0.hasPrefix(".voice-") }
        XCTAssertEqual(left, [])
    }

    func testTheToolsAndTheGuideNameTheEffects() throws {
        let read = try XCTUnwrap(SoundTools.specs.first { $0.id == "sound_effects" })
        XCTAssertTrue(read.readOnly)
        XCTAssertTrue(read.params.isEmpty)
        let file = try XCTUnwrap(SoundTools.specs.first { $0.id == "sound_effects_file" })
        XCTAssertFalse(file.readOnly)
        XCTAssertEqual(file.params.map(\.name), ["source", "path", "sound", "settings", "overwrite"])
        XCTAssertEqual(file.params.filter(\.required).map(\.name), ["source", "path"])
        XCTAssertEqual(file.params.first { $0.name == "sound" }?.options, VoiceSound.all.map(\.name))
        for id in ["sound_effects", "sound_effects_file"] {
            XCTAssertTrue(EditorGuide.full.contains(id), "the guide names \(id)")
        }
        XCTAssertLessThan(EditorGuide.instructions.count, 4096)
        XCTAssertEqual(SoundTools.specs.count, 47)
        XCTAssertEqual(EditCatalog.operations.count + EditorToolHost.hostSpecs.count, 139)
    }
}
