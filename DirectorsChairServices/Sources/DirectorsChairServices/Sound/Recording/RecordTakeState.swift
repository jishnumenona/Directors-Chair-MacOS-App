// DirectorsChairServices/Sound/Recording/RecordTakeState.swift
//
// DC-0199: what the "Record a take" screen shows, as plain values.
//
// The screen is drawn from these and nothing else: it holds no microphone,
// no player and no project. `RecordTakeDesk` fills them in and answers the
// actions; the screen (`RecordTakeScreen`, in DirectorsChairViews) draws
// them. Two values, because they change at different speeds:
//
//   RecordTakeState   what changes when something is chosen or a take ends
//   RecordTakeLive    what moves many times a second: the meter, the
//                     growing waveform, the clock, the playhead
//
// A sentence that carries **bold** is written in Markdown.

import Foundation

// MARK: - The slow part

public struct RecordTakeState: Equatable, Sendable {

    /// Which face the screen shows. `recording` while a take is being
    /// recorded, counted in, or before there is any take; `shaping` once a
    /// take is chosen and nothing is being recorded.
    public enum Face: String, Sendable { case recording, shaping }

    /// What the play button plays.
    public enum Scope: String, Sendable { case lineAlone, inTheScene }

    /// What the level check says before recording.
    public enum Level: String, Sendable { case waiting, tooQuiet, good, tooLoud }

    public struct Microphone: Equatable, Identifiable, Sendable {
        public var id: String
        public var name: String
        /// "USB · 1 input · 48 kHz"
        public var detail: String
        public init(id: String, name: String, detail: String) {
            self.id = id
            self.name = name
            self.detail = detail
        }
    }

    public struct SceneCard: Equatable, Sendable {
        /// "4 · The darkroom"
        public var title: String
        /// "Night · Okafor house"
        public var caption: String
        public var picture: URL?
        public init(title: String = "", caption: String = "", picture: URL? = nil) {
            self.title = title
            self.caption = caption
            self.picture = picture
        }
    }

    public struct Person: Equatable, Sendable {
        public var name: String
        /// "Woman, 34 · low, steady"
        public var detail: String
        public var picture: URL?
        /// The character's colour, "#RRGGBB".
        public var tint: String
        public init(name: String = "", detail: String = "", picture: URL? = nil, tint: String = "#8a8a8a") {
            self.name = name
            self.detail = detail
            self.picture = picture
            self.tint = tint
        }
    }

    /// The line before or after this one in the scene.
    public struct Neighbour: Equatable, Sendable {
        public var speaker: String
        public var text: String
        public init(speaker: String, text: String) {
            self.speaker = speaker
            self.text = text
        }
    }

    /// The take the line plays now, drawn above the new one.
    public struct Guide: Equatable, Sendable {
        /// "The take in use · Gemini 3.8 Flash TTS"
        public var label: String
        public var seconds: Double
        public var wave: WaveformSummary
        public init(label: String, seconds: Double, wave: WaveformSummary) {
            self.label = label
            self.seconds = seconds
            self.wave = wave
        }
    }

    /// One take of the line in the list: the take the film plays now, a
    /// recording kept with the line on another day, or a recording of this
    /// sitting.
    public struct Take: Equatable, Identifiable, Sendable {
        /// What has been decided about a take (DC-0202). One take at most
        /// is approved; approving one leaves the others as they are.
        public enum Verdict: String, Sendable { case undecided, approved, rejected }

        public var id: String
        public var number: Int
        public var seconds: Double
        public var wave: WaveformSummary
        /// The recording distorted somewhere.
        public var clipped: Bool
        /// The loudest moment, in dB below full.
        public var peakDB: Double
        /// A sentence when the take ended by itself (the microphone was unplugged).
        public var endedBecause: String?
        /// What it is called when it is not a recording: "In the film now"
        /// for the take the line already had. nil = "Take n".
        public var name: String?
        public var verdict: Verdict
        /// The take the film plays now. It is listened to and shaped, but
        /// it is neither approved nor rejected.
        public var isInFilm: Bool
        /// A word or two on what kind of take the film's is, in capitals:
        /// "VOICED", "RECORDED", "VOICE CHANGED", "YOUR FILE". "" = none.
        public var badge: String
        /// One line under its waveform: "loudest −6.1 dB", "kept 30 Dec ·
        /// loudest −7.0 dB", "Seed-VC · the take the film plays", "goes
        /// into the film" once it is approved.
        public var caption: String
        public init(id: String, number: Int, seconds: Double, wave: WaveformSummary, clipped: Bool = false,
                    peakDB: Double = -120, endedBecause: String? = nil, name: String? = nil,
                    verdict: Verdict = .undecided, isInFilm: Bool = false, badge: String = "", caption: String = "") {
            self.id = id
            self.number = number
            self.seconds = seconds
            self.wave = wave
            self.clipped = clipped
            self.peakDB = peakDB
            self.endedBecause = endedBecause
            self.name = name
            self.verdict = verdict
            self.isInFilm = isInFilm
            self.badge = badge
            self.caption = caption
        }
        public var title: String { name ?? "Take \(number)" }
    }

    /// The chosen take with the sound on it, as it will be in the film.
    public struct Shaped: Equatable, Sendable {
        /// The take's own length; the sound may ring on after it.
        public var seconds: Double
        /// How long the room or the echo rings on after the take. 0 when neither is on.
        public var tailSeconds: Double
        public var wave: WaveformSummary
        /// The loudest moment of the result, in dB below full.
        public var peakDB: Double
        public init(seconds: Double, tailSeconds: Double, wave: WaveformSummary, peakDB: Double = -1) {
            self.seconds = seconds
            self.tailSeconds = tailSeconds
            self.wave = wave
            self.peakDB = peakDB
        }
    }

    // The level the meter's dashed box marks, in dB below full, and the meter's floor.
    public static let targetLowDB: Double = -18
    public static let targetHighDB: Double = -6
    public static let meterFloorDB: Double = -60

    public var face: Face = .recording

    // Header
    /// "Dana Okafor · “There's film in it. He never finished a roll, at…”"
    public var title = ""
    /// "Record a take · Estate of Henry Okafor"
    public var subtitle = ""
    /// "Recording take 3", "Take 2 of 3 · with effects", "Take 2 approved ·
    /// listening to take 3", or "".
    public var status = ""
    /// The status is a recording under way: drawn in red with a dot.
    public var statusIsLive = false
    public var canUseTake = false

    // The microphone
    public var access: MicrophoneAccess = .allowed
    public var microphones: [Microphone] = []
    /// The chosen microphone's id; nil when there is none to choose.
    public var microphoneID: String?
    /// The chosen device's inputs by name ("Input 1", "Input 2"). With fewer
    /// than two there is no second menu.
    public var inputs: [String] = []
    public var input = 0
    /// 0...1; nil when the device does not let the Mac set its level.
    public var inputLevel: Double?
    /// "48 kHz · one channel · kept as it was recorded, effects are added after"
    public var format = ""

    // The cue
    /// A 3-2-1 count before recording starts.
    public var countsIn = true
    /// The line before this one is played, then recording starts.
    public var hearsLineBefore = false
    public var canHearLineBefore = false
    /// The take in use is drawn above the new one.
    public var showsGuide = true

    // The script
    public var scene = SceneCard()
    public var person = Person()
    public var before: Neighbour?
    public var after: Neighbour?
    public var text = ""
    /// How the line is spoken; "" when nothing was written.
    public var delivery = ""
    /// "The line has **0:06.9** in the film. A longer or shorter take moves
    /// the lines after it, as any new take does." Markdown.
    public var lengthNote = ""

    // The takes
    public var guide: Guide?
    public var takes: [Take] = []
    /// The take being listened to, drawn large; nil while there is none.
    public var takeID: String?
    /// The chosen take with the sound on it; nil until it has been made, and
    /// while the sound is "as recorded".
    public var shaped: Shaped?
    /// The sound was changed and `shaped` is being made again.
    public var isShaping = false
    /// A few words under the list of takes. Markdown.
    public var takesNote = "Every recording becomes a take here. Nothing in the film changes until you click **Use This Take**."
    /// How large the line to say is written: a step, 0 where it starts.
    public var wordsSize = 0
    /// The steps the size of the words can take.
    public static let wordsSizes = -2...4
    /// How many seconds the ruler and the waveforms span.
    public var spanSeconds: Double = 8

    // The level check
    public var level: Level = .waiting
    public var levelSentence = ""

    // The sound
    /// The one-click sounds by name, in the order they are offered.
    public var sounds: [String] = []
    /// Sounds the owner saved, by name.
    public var savedSounds: [String] = []
    /// The chosen one's name; "" when the settings are the owner's own.
    public var soundName = ""
    /// "Use for all of Dana's lines…"; "" hides the button.
    public var allLinesTitle = ""
    public var canOpenInEditor = false
    public var side: VoicePreviewSide = .withEffects
    public var scope: Scope = .lineAlone
    public var canPlayInScene = false
    /// "matches the other lines": said beside the amplifier when its level is automatic.
    public var levelNote = ""

    // The transport
    public var isRecording = false
    public var isPlaying = false
    /// 3, 2, 1 while counting in; nil otherwise.
    public var countdown: Int?
    /// The number of the take being recorded, or of the chosen one.
    public var takeNumber = 1
    /// Two short lines at the bottom right. Markdown.
    public var hints: [String] = []
    /// Something went wrong, said plainly. nil when nothing did.
    public var problem: String?
    /// Something was done, said plainly. nil when there is nothing to say.
    public var notice: String?

    public init() {}

    public var take: Take? { takes.first { $0.id == takeID } }
    /// The approved take; nil when none is.
    public var approved: Take? { takes.first { $0.verdict == .approved } }
    /// The take "Use This Take" puts in the film: the approved one, or,
    /// when none is approved, the one being listened to.
    public var toUse: Take? { approved ?? take }
}

// MARK: - The fast part

public struct RecordTakeLive: Equatable, Sendable {
    /// The take being recorded, growing. Empty when nothing is being recorded.
    public var wave = WaveformSummary(secondsPerSlice: 0.01, low: [], high: [])
    /// The clock: how long the recording is, or where playback is.
    public var seconds: Double = 0
    /// Where the line is drawn across the waveform; nil hides it.
    public var playheadSeconds: Double?
    /// The loudest moment just now (the bright bar), in dB below full.
    public var levelDB: Double = -120
    /// The average just now (the dim bar).
    public var averageDB: Double = -120
    /// The loudest lately, held for a moment (the white line).
    public var heldDB: Double = -120
    /// The loudest of the whole take so far; nil before any sound.
    public var loudestDB: Double?
    /// The recording distorted (the lamp).
    public var clipped = false
    /// How much the compressor is holding the sound down right now, in dB. 0 when it is not.
    public var holdingDownDB: Double = 0

    public init() {}
}

// MARK: - What the screen can ask for

/// Every button, menu, slider and key of the screen. The screen calls these
/// and changes nothing itself.
@MainActor
public struct RecordTakeActions {
    public var close: () -> Void = {}
    /// Puts the chosen take, with its sound, on the line.
    public var useThisTake: () -> Void = {}

    public var allowMicrophone: () -> Void = {}
    public var openMicrophoneSettings: () -> Void = {}
    public var chooseMicrophone: (String) -> Void = { _ in }
    public var chooseInput: (Int) -> Void = { _ in }
    public var setInputLevel: (Double) -> Void = { _ in }

    public var setCountsIn: (Bool) -> Void = { _ in }
    public var setHearsLineBefore: (Bool) -> Void = { _ in }
    public var setShowsGuide: (Bool) -> Void = { _ in }

    /// Starts recording, or stops it. The R key.
    public var record: () -> Void = {}
    /// Stops and starts a new take at once. Shift-R.
    public var recordAgain: () -> Void = {}
    /// Plays the line before this one, then records. Option-R.
    public var hearLineThenRecord: () -> Void = {}
    /// Plays the chosen take, or pauses it. The space bar (the app hands it on).
    public var play: () -> Void = {}
    public var toStart: () -> Void = {}
    public var seek: (Double) -> Void = { _ in }
    /// Listens to a take of the list: it is drawn large and played from its start.
    public var chooseTake: (String) -> Void = { _ in }
    /// Approves a take, or takes the mark off the approved one. Another
    /// take that was approved is undecided again.
    public var approveTake: (String) -> Void = { _ in }
    /// Rejects a take: it is struck out, passed over, and let go on close.
    public var rejectTake: (String) -> Void = { _ in }
    /// Puts a rejected take back among the undecided ones.
    public var putBackTake: (String) -> Void = { _ in }
    /// The A key: approves the take being listened to.
    public var approveChosen: () -> Void = {}
    /// The Delete key: rejects the take being listened to.
    public var rejectChosen: () -> Void = {}
    /// The up arrow (-1) and the down arrow (+1): the take above or below
    /// becomes the one listened to, passing over rejected ones. It is not played.
    public var chooseNeighbour: (Int) -> Void = { _ in }
    /// Larger (+1) or smaller (-1) words for the line to say: the two A
    /// buttons, Command-plus and Command-minus.
    public var resizeWords: (Int) -> Void = { _ in }

    /// A one-click sound or a saved one, by name.
    public var chooseSound: (String) -> Void = { _ in }
    /// Keeps the sound as it is set now under a name of the owner's.
    public var saveSound: (String) -> Void = { _ in }
    public var useForAllLines: () -> Void = {}
    public var openInEditor: () -> Void = {}
    public var setSide: (VoicePreviewSide) -> Void = { _ in }
    public var setScope: (RecordTakeState.Scope) -> Void = { _ in }
    public var dismissProblem: () -> Void = {}

    public init() {}
}

// MARK: - Words both sides use

public enum RecordTakeWords {

    /// "0:04.310": the running clock.
    public static func clock(_ seconds: Double) -> String {
        let total = max(0, seconds)
        let thousandths = Int((total * 1000).rounded())
        return String(format: "%d:%02d.%03d", thousandths / 60_000, (thousandths / 1000) % 60, thousandths % 1000)
    }

    /// "0:06.4": a take's length.
    public static func length(_ seconds: Double) -> String {
        let tenths = Int((max(0, seconds) * 10).rounded())
        return String(format: "%d:%02d.%d", tenths / 600, (tenths / 10) % 60, tenths % 10)
    }

    /// "−7.4": a level in dB with a true minus sign; "−∞" for silence.
    public static func decibels(_ value: Double) -> String {
        guard value > -119 else { return "−∞" }
        let rounded = (value * 10).rounded() / 10
        if rounded == 0 { return "0.0" }
        return (rounded < 0 ? "−" : "+") + String(format: "%.1f", abs(rounded))
    }

    /// "USB · 1 input · 48 kHz"
    public static func detail(of device: InputDevice) -> String {
        var parts = [kind(device.kind), "\(device.inputChannels) input\(device.inputChannels == 1 ? "" : "s")"]
        if device.currentSampleRate > 0 { parts.append(rate(device.currentSampleRate)) }
        return parts.joined(separator: " · ")
    }

    /// How a device is connected, in a word or two for a menu row.
    public static func kind(_ kind: InputDevice.Kind) -> String {
        switch kind {
        case .builtIn: return "Built in"
        case .usb: return "USB"
        case .bluetooth: return "Bluetooth"
        case .thunderbolt: return "Thunderbolt"
        case .display: return "Display"
        case .airPlay: return "AirPlay"
        case .fireWire: return "FireWire"
        case .card: return "Card"
        case .network: return "Network"
        case .software: return "Software"
        case .combined: return "Combined"
        case .iPhone: return "iPhone"
        case .other: return "Other"
        }
    }

    /// "48 kHz", "44.1 kHz"
    public static func rate(_ hertz: Double) -> String {
        let k = hertz / 1000
        return k == k.rounded() ? "\(Int(k)) kHz" : String(format: "%.1f kHz", k)
    }
}
