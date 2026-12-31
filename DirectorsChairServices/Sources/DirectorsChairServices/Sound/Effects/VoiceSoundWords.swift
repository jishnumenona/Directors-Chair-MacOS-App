//
//  VoiceSoundWords.swift
//  DirectorsChairServices
//
//  A voice sound said in plain words, found by its name, and changed by a
//  few named settings: what a person reads beside a one-click sound and
//  what an agent sends to shape one (DC-0199).
//

import Foundation

public extension VoiceSound {

    /// One sentence on each one-click sound, for a person choosing between them.
    var says: String {
        switch name {
        case VoiceSound.asRecorded.name: return "The sound exactly as it is. Nothing is done to it, not even the limiter."
        case VoiceSound.cleanVoice.name: return "Rumble out, a little less boxiness, a little more clarity and air, harsh \"s\" softened, gently evened out."
        case VoiceSound.warmNarrator.name: return "A fuller low end and a softer top, evened out more firmly and more slowly than Clean voice."
        case VoiceSound.smallRoom.name: return "Clean voice, placed in a small room."
        case VoiceSound.largeHall.name: return "Clean voice, placed in a large hall that rings on for about three seconds."
        case VoiceSound.telephone.name: return "Only the narrow band a telephone line passes, slightly gritty, squashed hard."
        case VoiceSound.radio.name: return "The low and the top end cut, overdriven a little, squashed hard."
        case VoiceSound.echo.name: return "Clean voice with a fading echo a little over a quarter of a second behind."
        default: return "Settings of your own."
        }
    }

    /// What the settings do, stage by stage, in the order the sound passes
    /// through them. Read from the figures, so it is true of any sound.
    var does: [String] {
        let s = normalised
        guard !s.untouched else { return ["nothing: the sound is kept exactly as it is"] }
        func hz(_ value: Double) -> String {
            value >= 1_000 ? String(format: "%g kHz", (value / 100).rounded() / 10) : String(format: "%g Hz", value.rounded())
        }
        func db(_ value: Double) -> String { String(format: "%@%g dB", value > 0 ? "+" : "", (value * 10).rounded() / 10) }
        func percent(_ value: Double) -> String { "\(Int((value * 100).rounded())) %" }
        var lines: [String] = []
        if s.level.auto {
            lines.append("level: brought to a working level first" + (s.level.trimDB != 0 ? ", then \(db(s.level.trimDB))" : ""))
        } else if s.level.trimDB != 0 {
            lines.append("level: \(db(s.level.trimDB))")
        }
        if s.usesRumbleCut { lines.append("rumble cut: everything below \(hz(s.cleanUp.rumbleCutHz)) is removed") }
        if s.usesVoiceIsolation { lines.append("voice only: background noise removed, \(percent(s.cleanUp.voiceIsolation))") }
        if s.usesPitchOrSpeed {
            var parts: [String] = []
            if s.character.pitchCents != 0 { parts.append(String(format: "pitch %@%g semitones", s.character.pitchCents > 0 ? "+" : "", s.character.pitchCents / 100)) }
            if s.character.speed != 1 { parts.append(String(format: "speed %g times", s.character.speed)) }
            lines.append(parts.joined(separator: ", "))
        }
        if s.usesTone {
            let bands = [s.tone.low, s.tone.lowMid, s.tone.presence, s.tone.air].filter { $0.gainDB != 0 }
            lines.append("tone: " + bands.map { "\(db($0.gainDB)) at \(hz($0.frequencyHz))" }.joined(separator: ", "))
        }
        if s.deEss.on { lines.append("harsh \"s\" sounds softened (an approximation: macOS has no true de-esser)") }
        if s.compressor.on {
            lines.append("evened out: loud and quiet brought closer, \(percent(s.compressor.amount))" + (s.compressor.exact == nil ? "" : " with exact figures"))
        }
        if s.usesCharacter { lines.append("character: \(s.character.kind.title.lowercased())") }
        if s.usesEcho {
            lines.append(String(format: "echo: %g s behind the voice, %@ as loud, each repeat %@ of the one before", s.echo.timeSeconds,
                                percent(s.echo.amount), percent(s.echo.repeats)))
        }
        if s.usesRoom { lines.append("room: \(s.room.kind.title.lowercased()), \(percent(s.room.amount)) room sound") }
        lines.append(String(format: "loudness: brought to %g LUFS, with no sample above %g dBFS", s.targetLoudness, s.ceilingDB))
        return lines
    }

    /// The one-click sound with this name ("As recorded" included), whatever its case.
    static func named(_ name: String) -> VoiceSound? {
        let wanted = name.trimmingCharacters(in: .whitespacesAndNewlines)
        return all.first { $0.name.caseInsensitiveCompare(wanted) == .orderedSame }
    }

    // MARK: - What each figure may be

    /// One figure of a sound and the range it is kept inside.
    struct Limit: Equatable, Sendable {
        /// Where it is in the settings: "echo.timeSeconds".
        public var path: String
        public var low: Double
        public var high: Double
        public var unit: String
    }

    /// Every figure a sound has, with the range `normalised` keeps it in.
    /// A value outside is brought to the nearer end, never refused.
    static let limits: [Limit] = {
        var all: [Limit] = [
            Limit(path: "level.trimDB", low: -12, high: 12, unit: "dB"),
            Limit(path: "cleanUp.rumbleCutHz", low: 0, high: 400, unit: "Hz (0 is off; otherwise at least 20)"),
            Limit(path: "cleanUp.voiceIsolation", low: 0, high: 1, unit: "0 is off, 1 is the voice alone")
        ]
        for band in ["low", "lowMid", "presence", "air"] {
            all.append(Limit(path: "tone.\(band).frequencyHz", low: 20, high: 20_000, unit: "Hz"))
            all.append(Limit(path: "tone.\(band).gainDB", low: -12, high: 12, unit: "dB"))
            all.append(Limit(path: "tone.\(band).widthOctaves", low: 0.05, high: 5, unit: "octaves"))
        }
        all += [
            Limit(path: "compressor.amount", low: 0, high: 1, unit: "0 is gentle, 1 is squashed hard"),
            Limit(path: "compressor.exact.thresholdDB", low: -100, high: 20, unit: "dB"),
            Limit(path: "compressor.exact.headroomDB", low: 0.1, high: 40, unit: "dB"),
            Limit(path: "compressor.exact.attackSeconds", low: 0.001, high: 0.3, unit: "seconds"),
            Limit(path: "compressor.exact.releaseSeconds", low: 0.01, high: 3, unit: "seconds"),
            Limit(path: "character.pitchCents", low: -2_400, high: 2_400, unit: "hundredths of a semitone"),
            Limit(path: "character.speed", low: 0.5, high: 2, unit: "times"),
            Limit(path: "echo.timeSeconds", low: 0, high: 2, unit: "seconds behind the voice"),
            Limit(path: "echo.repeats", low: 0, high: 0.9, unit: "how much of each repeat feeds the next"),
            Limit(path: "echo.lowPassHz", low: 10, high: 20_000, unit: "Hz (lower is duller)"),
            Limit(path: "echo.amount", low: 0, high: 1, unit: "how loud the echo is beside the voice"),
            Limit(path: "room.amount", low: 0, high: 1, unit: "how much of the sound is the room"),
            Limit(path: "targetLoudness", low: -40, high: -5, unit: "LUFS"),
            Limit(path: "ceilingDB", low: -12, high: 0, unit: "dBFS")
        ]
        return all
    }()

    // MARK: - Changing a few settings

    /// Why a change to a sound's settings was refused, by the path it was given at.
    enum SettingProblem: Error, Equatable, LocalizedError {
        /// Not a setting at all.
        case unknown(path: String, known: [String])
        /// A setting, given something it cannot take.
        case wrong(path: String, wants: String)

        public var errorDescription: String? {
            switch self {
            case .unknown(let path, let known):
                return "\(path) is not a setting of a voice sound. Here the settings are: \(known.joined(separator: ", "))."
            case .wrong(let path, let wants):
                return "\(path) must be \(wants)."
            }
        }
    }

    /// This sound with `changes` laid over it. `changes` has the shape of the
    /// sound itself (the keys `sound_effects` shows) and names only what
    /// differs: `["room": ["on": true, "kind": "cathedral"]]` puts Clean
    /// voice in a cathedral and leaves the rest alone. A key that is not a
    /// setting is refused, so a misspelt one never passes for a change;
    /// figures outside what the effects accept are brought inside.
    func with(changes: [String: Any]) throws -> VoiceSound {
        guard !changes.isEmpty else { return self }
        let tree = try Self.tree(of: self)
        try Self.check(changes, against: Self.everySetting, at: "")
        let merged = Self.lay(changes, over: tree)
        let data = try JSONSerialization.data(withJSONObject: merged)
        var sound = try JSONDecoder().decode(VoiceSound.self, from: data)
        // A sound that was changed is no longer the one-click sound it started as.
        if changes["name"] == nil, sound != self { sound.name = "Custom" }
        return sound.normalised
    }

    /// The sound as the tree of settings an agent reads and sends.
    static func tree(of sound: VoiceSound) throws -> [String: Any] {
        let data = try JSONEncoder().encode(sound)
        return (try JSONSerialization.jsonObject(with: data)) as? [String: Any] ?? [:]
    }

    /// Every setting there is: a sound with the optional ones filled in.
    private static let everySetting: [String: Any] = {
        var full = VoiceSound.cleanVoice
        full.compressor.exact = Compressor.settings(forAmount: 0.4)
        return (try? tree(of: full)) ?? [:]
    }()

    private static func check(_ changes: [String: Any], against known: [String: Any], at path: String) throws {
        for (key, value) in changes {
            let here = path.isEmpty ? key : "\(path).\(key)"
            guard let settings = known[key] else {
                throw SettingProblem.unknown(path: here, known: known.keys.sorted())
            }
            if let inner = settings as? [String: Any] {
                // null clears an optional group (the compressor's exact figures).
                if value is NSNull, here == "compressor.exact" { continue }
                guard let given = value as? [String: Any] else {
                    throw SettingProblem.wrong(path: here, wants: "a group of settings (\(inner.keys.sorted().joined(separator: ", ")))")
                }
                try check(given, against: inner, at: here)
            } else if isYesOrNo(settings) {
                guard isYesOrNo(value) else { throw SettingProblem.wrong(path: here, wants: "true or false") }
            } else if settings is NSNumber {
                guard let number = value as? NSNumber, !isYesOrNo(value), number.doubleValue.isFinite else {
                    throw SettingProblem.wrong(path: here, wants: "a number")
                }
            } else if settings is String {
                guard let word = value as? String else { throw SettingProblem.wrong(path: here, wants: "a word in quotes") }
                let choices: [String]?
                switch here {
                case "room.kind": choices = RoomKind.allCases.map(\.rawValue)
                case "character.kind": choices = CharacterKind.allCases.map(\.rawValue)
                default: choices = nil
                }
                if let choices, !choices.contains(word) {
                    throw SettingProblem.wrong(path: here, wants: "one of \(choices.joined(separator: ", "))")
                }
            }
        }
    }

    /// JSON's true and false, which arrive as numbers of a kind of their own.
    private static func isYesOrNo(_ value: Any) -> Bool {
        CFGetTypeID(value as CFTypeRef) == CFBooleanGetTypeID()
    }

    private static func lay(_ changes: [String: Any], over tree: [String: Any]) -> [String: Any] {
        var out = tree
        for (key, value) in changes {
            if value is NSNull {
                out[key] = nil
            } else if let given = value as? [String: Any] {
                out[key] = lay(given, over: out[key] as? [String: Any] ?? [:])
            } else {
                out[key] = value
            }
        }
        return out
    }
}
