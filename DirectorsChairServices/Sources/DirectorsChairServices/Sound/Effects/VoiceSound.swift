// DirectorsChairServices/Sound/Effects/VoiceSound.swift
//
// DC-0199: the sound of a take, as data. One value describes every stage a
// recorded or generated line passes through on its way to the finished file:
// level, clean up, tone, de-ess, compressor, character, echo, room, limiter.
// The value is plain data (it saves with a project and travels over MCP);
// `VoiceRenderer` turns it into a file and `VoicePreviewEngine` plays it.
//
// The settings and the seven one-click sounds come from the research report
// "Audio effects built into macOS" (reports/, 30 Dec 2026). They were
// measured for level, clipping and timing. Nobody has judged them by ear.

import Foundation

public struct VoiceSound: Codable, Equatable, Sendable {

    // MARK: Stages

    /// The amplifier. With `auto` on, the finished take sits at the sound's
    /// target loudness plus `trimDB`, so every line matches the others. With
    /// `auto` off the take keeps its own level and `trimDB` is plain gain.
    public struct Level: Codable, Equatable, Sendable {
        public var auto: Bool
        /// −12…+12 dB.
        public var trimDB: Double

        public init(auto: Bool = true, trimDB: Double = 0) {
            self.auto = auto
            self.trimDB = trimDB
        }

        public init(from decoder: Decoder) throws {
            let c = try decoder.container(keyedBy: CodingKeys.self)
            let d = Level()
            auto = c.lenient(.auto, d.auto)
            trimDB = c.lenient(.trimDB, d.trimDB)
        }
    }

    /// Rumble cut and voice isolation.
    public struct CleanUp: Codable, Equatable, Sendable {
        public var on: Bool
        /// Everything below this is removed (24 dB per octave). 0 leaves the
        /// low end alone. 60 suits a deep voice, 80 most voices, 100 a high one.
        public var rumbleCutHz: Double
        /// 0…1: how much of everything that is not a voice is taken away.
        public var voiceIsolation: Double

        public init(on: Bool = false, rumbleCutHz: Double = 80, voiceIsolation: Double = 0) {
            self.on = on
            self.rumbleCutHz = rumbleCutHz
            self.voiceIsolation = voiceIsolation
        }

        public init(from decoder: Decoder) throws {
            let c = try decoder.container(keyedBy: CodingKeys.self)
            let d = CleanUp()
            on = c.lenient(.on, d.on)
            rumbleCutHz = c.lenient(.rumbleCutHz, d.rumbleCutHz)
            voiceIsolation = c.lenient(.voiceIsolation, d.voiceIsolation)
        }
    }

    /// One tone control: where it acts, by how much, and how wide.
    public struct ToneBand: Codable, Equatable, Sendable {
        public var frequencyHz: Double
        /// −12…+12 dB. 0 leaves the band out altogether.
        public var gainDB: Double
        /// Width in octaves, for the two middle bands.
        public var widthOctaves: Double

        public init(frequencyHz: Double, gainDB: Double = 0, widthOctaves: Double = 1) {
            self.frequencyHz = frequencyHz
            self.gainDB = gainDB
            self.widthOctaves = widthOctaves
        }

        public init(from decoder: Decoder) throws {
            let c = try decoder.container(keyedBy: CodingKeys.self)
            frequencyHz = c.lenient(.frequencyHz, 1_000)
            gainDB = c.lenient(.gainDB, 0)
            widthOctaves = c.lenient(.widthOctaves, 1)
        }
    }

    /// Four named tone bands: low (a shelf: warmth), low-mid (boxiness),
    /// presence (clarity) and air (a shelf: brightness).
    public struct Tone: Codable, Equatable, Sendable {
        public var on: Bool
        public var low: ToneBand
        public var lowMid: ToneBand
        public var presence: ToneBand
        public var air: ToneBand

        public init(on: Bool = false,
                    low: ToneBand = ToneBand(frequencyHz: 160),
                    lowMid: ToneBand = ToneBand(frequencyHz: 300),
                    presence: ToneBand = ToneBand(frequencyHz: 4_000),
                    air: ToneBand = ToneBand(frequencyHz: 10_000)) {
            self.on = on
            self.low = low
            self.lowMid = lowMid
            self.presence = presence
            self.air = air
        }

        public init(from decoder: Decoder) throws {
            let c = try decoder.container(keyedBy: CodingKeys.self)
            let d = Tone()
            on = c.lenient(.on, d.on)
            low = c.lenient(.low, d.low)
            lowMid = c.lenient(.lowMid, d.lowMid)
            presence = c.lenient(.presence, d.presence)
            air = c.lenient(.air, d.air)
        }
    }

    /// Softens harsh "s" sounds. An approximation: macOS has no true
    /// de-esser, so this turns down everything above 6 kHz when it gets loud.
    public struct DeEss: Codable, Equatable, Sendable {
        public var on: Bool

        public init(on: Bool = false) { self.on = on }

        public init(from decoder: Decoder) throws {
            let c = try decoder.container(keyedBy: CodingKeys.self)
            on = c.lenient(.on, false)
        }
    }

    /// Evens out loud and quiet. One amount drives all four settings of the
    /// system's compressor; a one-click sound may pin exact figures instead.
    public struct Compressor: Codable, Equatable, Sendable {

        public struct Exact: Codable, Equatable, Sendable {
            public var thresholdDB: Double
            /// Lower means firmer. The system's compressor has no ratio.
            public var headroomDB: Double
            public var attackSeconds: Double
            public var releaseSeconds: Double

            public init(thresholdDB: Double, headroomDB: Double, attackSeconds: Double, releaseSeconds: Double) {
                self.thresholdDB = thresholdDB
                self.headroomDB = headroomDB
                self.attackSeconds = attackSeconds
                self.releaseSeconds = releaseSeconds
            }
        }

        public var on: Bool
        /// 0…1. 0.4 is the gentle setting of "Clean voice", 1 the heavy
        /// setting of "Radio".
        public var amount: Double
        /// Exact figures that replace the ones `amount` would give. A slider
        /// that changes `amount` should clear this.
        public var exact: Exact?

        public init(on: Bool = false, amount: Double = 0.4, exact: Exact? = nil) {
            self.on = on
            self.amount = amount
            self.exact = exact
        }

        public init(from decoder: Decoder) throws {
            let c = try decoder.container(keyedBy: CodingKeys.self)
            on = c.lenient(.on, false)
            amount = c.lenient(.amount, 0.4)
            exact = try? c.decodeIfPresent(Exact.self, forKey: .exact)
        }

        /// The figures the compressor is given.
        public var settings: Exact { exact ?? Self.settings(forAmount: amount) }

        /// A straight line through the report's measured settings: 0.4 gives
        /// −22 dB / 8 dB / 5 ms / 120 ms, 0.7 gives −26 dB / 6 dB, and 1 gives
        /// −30 dB / 4 dB / 3 ms / 80 ms.
        public static func settings(forAmount amount: Double) -> Exact {
            let step = (min(1, max(0, amount)) - 0.4) / 0.6
            return Exact(thresholdDB: -22 - 8 * step,
                         headroomDB: 8 - 4 * step,
                         attackSeconds: 0.005 - 0.002 * step,
                         releaseSeconds: 0.12 - 0.04 * step)
        }
    }

    public enum CharacterKind: String, Codable, CaseIterable, Sendable {
        case off, telephone, radio

        public var title: String {
            switch self {
            case .off: return "Off"
            case .telephone: return "Telephone"
            case .radio: return "Radio"
            }
        }
    }

    /// A telephone or radio colour, and pitch and speed.
    public struct VoiceCharacter: Codable, Equatable, Sendable {
        public var kind: CharacterKind
        /// Hundredths of a semitone, −2,400…+2,400. Beyond about 300 either
        /// way the voice stops sounding like the same speaker.
        public var pitchCents: Double
        /// 0.5…2. Changes the length of the take, not its pitch.
        public var speed: Double

        public init(kind: CharacterKind = .off, pitchCents: Double = 0, speed: Double = 1) {
            self.kind = kind
            self.pitchCents = pitchCents
            self.speed = speed
        }

        public init(from decoder: Decoder) throws {
            let c = try decoder.container(keyedBy: CodingKeys.self)
            kind = c.lenient(.kind, .off)
            pitchCents = c.lenient(.pitchCents, 0)
            speed = c.lenient(.speed, 1)
        }
    }

    public struct Echo: Codable, Equatable, Sendable {
        public var on: Bool
        /// Seconds before the first repeat, 0…2.
        public var timeSeconds: Double
        /// 0…0.9: how much of each repeat makes the next. 0 gives one repeat.
        public var repeats: Double
        /// The repeats lose everything above this, which makes them duller
        /// than the voice. `dullness` is the same thing as a 0…1 knob.
        public var lowPassHz: Double
        /// 0…1: how loud the repeats are against the voice.
        public var amount: Double

        public init(on: Bool = false, timeSeconds: Double = 0.28, repeats: Double = 0.30,
                    lowPassHz: Double = 5_000, amount: Double = 0.18) {
            self.on = on
            self.timeSeconds = timeSeconds
            self.repeats = repeats
            self.lowPassHz = lowPassHz
            self.amount = amount
        }

        public init(from decoder: Decoder) throws {
            let c = try decoder.container(keyedBy: CodingKeys.self)
            let d = Echo()
            on = c.lenient(.on, d.on)
            timeSeconds = c.lenient(.timeSeconds, d.timeSeconds)
            repeats = c.lenient(.repeats, d.repeats)
            lowPassHz = c.lenient(.lowPassHz, d.lowPassHz)
            amount = c.lenient(.amount, d.amount)
        }

        /// 0 (bright, 15 kHz) … 1 (dull, 1 kHz), on a scale the ear finds even.
        public var dullness: Double {
            get { min(1, max(0, log(15_000 / min(15_000, max(1_000, lowPassHz))) / log(15))) }
            set { lowPassHz = 15_000 * pow(1.0 / 15, min(1, max(0, newValue))) }
        }
    }

    /// The thirteen rooms of the system's reverb.
    public enum RoomKind: String, Codable, CaseIterable, Sendable {
        case smallRoom, mediumRoom, largeRoom, mediumHall, largeHall, plate
        case mediumChamber, largeChamber, cathedral, largeRoom2, mediumHall2, mediumHall3, largeHall2

        public var title: String {
            switch self {
            case .smallRoom: return "Small room"
            case .mediumRoom: return "Medium room"
            case .largeRoom: return "Large room"
            case .mediumHall: return "Medium hall"
            case .largeHall: return "Large hall"
            case .plate: return "Plate"
            case .mediumChamber: return "Medium chamber"
            case .largeChamber: return "Large chamber"
            case .cathedral: return "Cathedral"
            case .largeRoom2: return "Large room 2"
            case .mediumHall2: return "Medium hall 2"
            case .mediumHall3: return "Medium hall 3"
            case .largeHall2: return "Large hall 2"
            }
        }

        /// The number the system knows the room by.
        public var presetNumber: Int {
            Self.allCases.firstIndex(of: self) ?? 0
        }

        /// How long the room rings after the voice stops (to 60 dB down,
        /// room only), as measured for the research report.
        public var measuredTailSeconds: Double {
            switch self {
            case .smallRoom: return 0.26
            case .mediumRoom: return 0.48
            case .largeRoom: return 2.52
            case .mediumHall: return 3.29
            case .largeHall: return 2.90
            case .plate: return 0.57
            case .mediumChamber: return 2.11
            case .largeChamber: return 2.59
            case .cathedral: return 8.60
            case .largeRoom2: return 1.09
            case .mediumHall2: return 1.70
            case .mediumHall3: return 2.04
            case .largeHall2: return 2.69
            }
        }
    }

    public struct Room: Codable, Equatable, Sendable {
        public var on: Bool
        public var kind: RoomKind
        /// 0…1. About 0.1 is a hint of a room, 0.2 an obvious one.
        public var amount: Double

        public init(on: Bool = false, kind: RoomKind = .smallRoom, amount: Double = 0.18) {
            self.on = on
            self.kind = kind
            self.amount = amount
        }

        public init(from decoder: Decoder) throws {
            let c = try decoder.container(keyedBy: CodingKeys.self)
            on = c.lenient(.on, false)
            kind = c.lenient(.kind, .smallRoom)
            amount = c.lenient(.amount, 0.18)
        }
    }

    // MARK: The sound

    /// What the sound is called on screen.
    public var name: String
    /// "As recorded": the take is passed on sample for sample. Nothing else
    /// in the value applies, not even the limiter.
    public var untouched: Bool
    public var level: Level
    public var cleanUp: CleanUp
    public var tone: Tone
    public var deEss: DeEss
    public var compressor: Compressor
    public var character: VoiceCharacter
    public var echo: Echo
    public var room: Room
    /// Where a finished take sits when `level.auto` is on, in LUFS.
    public var targetLoudness: Double
    /// No sample of the result is louder than this, in dBFS. The limiter that
    /// keeps it so is always on.
    public var ceilingDB: Double

    /// Every take is brought to this loudness before the stages that act at a
    /// fixed level (de-ess, compressor, character), so one setting behaves
    /// the same on a quiet take and a loud one.
    public static let workingLoudness: Double = -20

    public init(name: String = "Custom",
                untouched: Bool = false,
                level: Level = Level(),
                cleanUp: CleanUp = CleanUp(),
                tone: Tone = Tone(),
                deEss: DeEss = DeEss(),
                compressor: Compressor = Compressor(),
                character: VoiceCharacter = VoiceCharacter(),
                echo: Echo = Echo(),
                room: Room = Room(),
                targetLoudness: Double = -16,
                ceilingDB: Double = -1) {
        self.name = name
        self.untouched = untouched
        self.level = level
        self.cleanUp = cleanUp
        self.tone = tone
        self.deEss = deEss
        self.compressor = compressor
        self.character = character
        self.echo = echo
        self.room = room
        self.targetLoudness = targetLoudness
        self.ceilingDB = ceilingDB
    }

    /// Reads what it recognises and takes the rest from a plain sound, so a
    /// file written by a newer or an older version of the app still opens.
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let d = VoiceSound()
        name = c.lenient(.name, d.name)
        untouched = c.lenient(.untouched, d.untouched)
        level = c.lenient(.level, d.level)
        cleanUp = c.lenient(.cleanUp, d.cleanUp)
        tone = c.lenient(.tone, d.tone)
        deEss = c.lenient(.deEss, d.deEss)
        compressor = c.lenient(.compressor, d.compressor)
        character = c.lenient(.character, d.character)
        echo = c.lenient(.echo, d.echo)
        room = c.lenient(.room, d.room)
        targetLoudness = c.lenient(.targetLoudness, d.targetLoudness)
        ceilingDB = c.lenient(.ceilingDB, d.ceilingDB)
    }

    // MARK: What is in use

    public var usesRumbleCut: Bool { cleanUp.on && cleanUp.rumbleCutHz > 0 }
    public var usesVoiceIsolation: Bool { cleanUp.on && cleanUp.voiceIsolation > 0 }
    public var usesTone: Bool {
        tone.on && [tone.low, tone.lowMid, tone.presence, tone.air].contains { $0.gainDB != 0 }
    }
    public var usesPitchOrSpeed: Bool { character.pitchCents != 0 || character.speed != 1 }
    public var usesCharacter: Bool { character.kind != .off }
    public var usesEcho: Bool { echo.on && echo.amount > 0 }
    public var usesRoom: Bool { room.on && room.amount > 0 }
    /// Echo and room go on sounding after the voice stops.
    public var ringsOn: Bool { usesEcho || usesRoom }

    /// The same sound with every figure brought inside what the effects accept.
    public var normalised: VoiceSound {
        func keep(_ value: Double, _ low: Double, _ high: Double, _ fallback: Double) -> Double {
            value.isFinite ? min(high, max(low, value)) : fallback
        }
        func band(_ b: ToneBand, _ fallback: Double) -> ToneBand {
            ToneBand(frequencyHz: keep(b.frequencyHz, 20, 20_000, fallback),
                     gainDB: keep(b.gainDB, -12, 12, 0),
                     widthOctaves: keep(b.widthOctaves, 0.05, 5, 1))
        }
        var s = self
        s.level.trimDB = keep(level.trimDB, -12, 12, 0)
        s.cleanUp.rumbleCutHz = keep(cleanUp.rumbleCutHz, 0, 400, 80)
        if s.cleanUp.rumbleCutHz > 0 { s.cleanUp.rumbleCutHz = max(20, s.cleanUp.rumbleCutHz) }
        s.cleanUp.voiceIsolation = keep(cleanUp.voiceIsolation, 0, 1, 0)
        s.tone.low = band(tone.low, 160)
        s.tone.lowMid = band(tone.lowMid, 300)
        s.tone.presence = band(tone.presence, 4_000)
        s.tone.air = band(tone.air, 10_000)
        s.compressor.amount = keep(compressor.amount, 0, 1, 0.4)
        if let e = compressor.exact {
            s.compressor.exact = Compressor.Exact(thresholdDB: keep(e.thresholdDB, -100, 20, -22),
                                                  headroomDB: keep(e.headroomDB, 0.1, 40, 8),
                                                  attackSeconds: keep(e.attackSeconds, 0.001, 0.3, 0.005),
                                                  releaseSeconds: keep(e.releaseSeconds, 0.01, 3, 0.12))
        }
        s.character.pitchCents = keep(character.pitchCents, -2_400, 2_400, 0)
        s.character.speed = keep(character.speed, 0.5, 2, 1)
        s.echo.timeSeconds = keep(echo.timeSeconds, 0, 2, 0.28)
        s.echo.repeats = keep(echo.repeats, 0, 0.9, 0.3)
        s.echo.lowPassHz = keep(echo.lowPassHz, 10, 20_000, 5_000)
        s.echo.amount = keep(echo.amount, 0, 1, 0.18)
        s.room.amount = keep(room.amount, 0, 1, 0.18)
        s.targetLoudness = keep(targetLoudness, -40, -5, -16)
        s.ceilingDB = keep(ceilingDB, -12, 0, -1)
        return s
    }
}

// MARK: - One-click sounds

public extension VoiceSound {

    /// The take exactly as it is on disk.
    static let asRecorded = VoiceSound(name: "As recorded", untouched: true, level: Level(auto: false))

    /// Rumble out, a little less boxiness, a little more clarity and air,
    /// harsh "s" softened, gently evened out.
    static let cleanVoice = VoiceSound(
        name: "Clean voice",
        cleanUp: CleanUp(on: true, rumbleCutHz: 80),
        tone: Tone(on: true,
                   lowMid: ToneBand(frequencyHz: 300, gainDB: -2, widthOctaves: 1),
                   presence: ToneBand(frequencyHz: 4_000, gainDB: 2, widthOctaves: 1),
                   air: ToneBand(frequencyHz: 10_000, gainDB: 1.5)),
        deEss: DeEss(on: true),
        compressor: Compressor(on: true, amount: 0.4))

    /// Fuller low end, softer top, evened out more firmly and more slowly.
    static let warmNarrator = VoiceSound(
        name: "Warm narrator",
        cleanUp: CleanUp(on: true, rumbleCutHz: 60),
        tone: Tone(on: true,
                   low: ToneBand(frequencyHz: 160, gainDB: 3),
                   lowMid: ToneBand(frequencyHz: 350, gainDB: -1.5, widthOctaves: 1),
                   presence: ToneBand(frequencyHz: 3_000, gainDB: 1.5, widthOctaves: 1),
                   air: ToneBand(frequencyHz: 9_000, gainDB: -1)),
        deEss: DeEss(on: true),
        compressor: Compressor(on: true, amount: 0.7,
                               exact: .init(thresholdDB: -26, headroomDB: 6, attackSeconds: 0.010, releaseSeconds: 0.15)))

    /// Clean voice in a small room.
    static let smallRoom: VoiceSound = {
        var s = cleanVoice
        s.name = "Small room"
        s.room = Room(on: true, kind: .smallRoom, amount: 0.18)
        return s
    }()

    /// Clean voice in a large hall; rings for about three seconds.
    static let largeHall: VoiceSound = {
        var s = cleanVoice
        s.name = "Large hall"
        s.room = Room(on: true, kind: .largeHall, amount: 0.22)
        return s
    }()

    /// Narrow and slightly gritty, as heard down a telephone line.
    static let telephone = VoiceSound(
        name: "Telephone",
        cleanUp: CleanUp(on: true, rumbleCutHz: 300),
        tone: Tone(on: true, presence: ToneBand(frequencyHz: 1_800, gainDB: 4, widthOctaves: 1.5)),
        compressor: Compressor(on: true, amount: 0.85,
                               exact: .init(thresholdDB: -28, headroomDB: 4, attackSeconds: 0.003, releaseSeconds: 0.08)),
        character: VoiceCharacter(kind: .telephone))

    /// Squashed and overdriven, with the low and the top end cut.
    static let radio = VoiceSound(
        name: "Radio",
        cleanUp: CleanUp(on: true, rumbleCutHz: 200),
        tone: Tone(on: true, presence: ToneBand(frequencyHz: 2_500, gainDB: 3, widthOctaves: 1.5)),
        compressor: Compressor(on: true, amount: 1),
        character: VoiceCharacter(kind: .radio))

    /// Clean voice with a fading echo a little over a quarter of a second behind.
    static let echo: VoiceSound = {
        var s = cleanVoice
        s.name = "Echo"
        s.echo = Echo(on: true, timeSeconds: 0.28, repeats: 0.30, lowPassHz: 5_000, amount: 0.18)
        return s
    }()

    /// The seven one-click sounds, in the order they are offered.
    static let oneClick: [VoiceSound] = [cleanVoice, warmNarrator, smallRoom, largeHall, telephone, radio, echo]

    /// "As recorded" followed by the seven.
    static let all: [VoiceSound] = [asRecorded] + oneClick
}

// MARK: - Lenient reading

private extension KeyedDecodingContainer {
    /// The value under `key`, or `fallback` when it is missing, null, of
    /// another type, or a choice this version does not know.
    func lenient<T: Decodable>(_ key: Key, _ fallback: T) -> T {
        (try? decodeIfPresent(T.self, forKey: key)) ?? fallback
    }
}
