// DirectorsChairServices/Sound/TakeMakers.swift
//
// DC-0197: who made a line's voice take.
//
// Every time the app puts a sound at a line's path it writes a small record
// beside it ("<line id>.maker.json" next to "<line id>.wav"): the service,
// the model, the voice the model was told, whether it was made online or on
// this Mac, and when; for a file brought in, its name; for a changed take,
// what it was changed from and to. The record names its sound by size and
// checksum, and it is believed only while the file is that very sound. A
// take made before the app kept this, or put there by anything that left no
// record, reads as "not recorded". The app never works out a maker from the
// settings, which may have changed since.
//
// Why beside the sound and not on the line in the project file: the sound is
// written at once and the project is saved later, can be undone, and is
// held in more than one copy while the app runs. A record in the project
// could describe a sound that is no longer there; a record written with the
// sound, and checked against it, cannot. The project folder is synced file
// by file, so the record travels with its sound.

import CryptoKit
import DirectorsChairCore
import Foundation
import os

/// Who made a voice take.
public struct TakeMaker: Codable, Equatable, Hashable, Sendable {
    /// "google", "elevenlabs", "device" (a model on this Mac), "file" (a
    /// sound file brought in) or "changer" (the voice changer).
    public var service: String
    /// The model's name for people: "Gemini 3.8 Flash TTS", "svara-TTS",
    /// "Seed-VC". Empty when no model made it (a file) or the service did
    /// not say which.
    public var model: String
    /// The model's id as its service knows it, when that is known.
    public var modelId: String?
    /// The voice the model was told: a Google voice name, svara-TTS's
    /// "Malayalam (Male)", "chosen voice" for a copied one, "described
    /// voice" for one built from the character's description.
    public var voice: String?
    /// Made by an online service (true) or on this Mac (false).
    public var online: Bool
    /// When, as ISO 8601.
    public var made: String
    /// For a file brought in: its name.
    public var file: String?
    /// For a changed take: what it was changed from, in words ("a
    /// svara-TTS take"). nil when that take's maker was not recorded.
    public var from: String?
    /// For a changed take: the name of the reference voice.
    public var reference: String?
    /// Edited in the app since it was made.
    public var edited: Bool?
    /// A phrase was joined in from a take made by another model: its name.
    public var joined: String?
    /// For a take recorded in the app (DC-0199): the microphone's name.
    public var microphone: String?
    /// A sound was put on the take (DC-0199): its name, "Warm narrator".
    /// The take as it was before is kept among the line's takes.
    public var sound: String?
    /// The size in bytes and a checksum of the sound this describes.
    public var bytes: Int?
    public var mark: String?

    public init(service: String, model: String, modelId: String? = nil, voice: String? = nil, online: Bool,
                made: String, file: String? = nil, from: String? = nil, reference: String? = nil,
                edited: Bool? = nil, joined: String? = nil, microphone: String? = nil, sound: String? = nil,
                bytes: Int? = nil, mark: String? = nil) {
        self.service = service
        self.model = model
        self.modelId = modelId
        self.voice = voice
        self.online = online
        self.made = made
        self.file = file
        self.from = from
        self.reference = reference
        self.edited = edited
        self.joined = joined
        self.microphone = microphone
        self.sound = sound
        self.bytes = bytes
        self.mark = mark
    }

    enum CodingKeys: String, CodingKey {
        case service, model, modelId, voice, online, made, file, from, reference, edited, joined, microphone, sound, bytes, mark
    }

    /// Any field may be missing: a record written by a later version, or
    /// by hand, still reads, and never stops a line's takes from opening.
    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        service = (try? container.decodeIfPresent(String.self, forKey: .service)) ?? ""
        model = (try? container.decodeIfPresent(String.self, forKey: .model)) ?? ""
        modelId = (try? container.decodeIfPresent(String.self, forKey: .modelId)) ?? nil
        voice = (try? container.decodeIfPresent(String.self, forKey: .voice)) ?? nil
        online = (try? container.decodeIfPresent(Bool.self, forKey: .online)) ?? false
        made = (try? container.decodeIfPresent(String.self, forKey: .made)) ?? ""
        file = (try? container.decodeIfPresent(String.self, forKey: .file)) ?? nil
        from = (try? container.decodeIfPresent(String.self, forKey: .from)) ?? nil
        reference = (try? container.decodeIfPresent(String.self, forKey: .reference)) ?? nil
        edited = (try? container.decodeIfPresent(Bool.self, forKey: .edited)) ?? nil
        joined = (try? container.decodeIfPresent(String.self, forKey: .joined)) ?? nil
        microphone = (try? container.decodeIfPresent(String.self, forKey: .microphone)) ?? nil
        sound = (try? container.decodeIfPresent(String.self, forKey: .sound)) ?? nil
        bytes = (try? container.decodeIfPresent(Int.self, forKey: .bytes)) ?? nil
        mark = (try? container.decodeIfPresent(String.self, forKey: .mark)) ?? nil
    }
}

/// What is kept beside a line's sound.
public struct TakeRecord: Codable, Equatable, Sendable {
    public var maker: TakeMaker
    /// Who made the sound as it first was, while an edit is saved over it
    /// and the first version is kept ("<name>.original.wav"): putting the
    /// first version back puts its record back.
    public var first: TakeMaker?

    public init(maker: TakeMaker, first: TakeMaker? = nil) {
        self.maker = maker
        self.first = first
    }
}

public enum TakeMakers {

    public static let deviceService = "device"
    public static let fileService = "file"
    public static let changerService = "changer"
    /// A take recorded in the app from a microphone (DC-0199).
    public static let microphoneService = "microphone"
    /// The voice of a take copied from the character's chosen voice.
    public static let chosenVoice = "chosen voice"
    /// The voice of a take built from the character's description.
    public static let describedVoice = "described voice"

    // MARK: - The sound a record describes

    /// A sound's size and checksum.
    public struct Fingerprint: Equatable, Sendable {
        public var bytes: Int
        public var mark: String
    }

    public static func fingerprint(of sound: Data) -> Fingerprint {
        Fingerprint(bytes: sound.count, mark: SHA256.hash(data: sound).prefix(16).map { String(format: "%02x", $0) }.joined())
    }

    private struct Seen {
        var modified: Date
        var size: Int
        var mark: String
    }
    private static let seen = OSAllocatedUnfairLock<[String: Seen]>(initialState: [:])

    /// A sound file's size and checksum, or nil when it is not there. The
    /// file is looked at every time; its checksum is worked out again only
    /// when its size or date has changed.
    public static func fingerprint(of file: URL) -> Fingerprint? {
        guard let attributes = try? FileManager.default.attributesOfItem(atPath: file.path),
              let modified = attributes[.modificationDate] as? Date, let size = attributes[.size] as? Int else { return nil }
        if let known = seen.withLock({ $0[file.path] }), known.modified == modified, known.size == size {
            return Fingerprint(bytes: size, mark: known.mark)
        }
        guard let data = try? Data(contentsOf: file, options: .mappedIfSafe) else { return nil }
        let made = fingerprint(of: data)
        seen.withLock {
            if $0.count > 5_000 { $0.removeAll() }
            $0[file.path] = Seen(modified: modified, size: made.bytes, mark: made.mark)
        }
        return made
    }

    private static func describes(_ maker: TakeMaker, _ seal: Fingerprint) -> Bool {
        !maker.service.isEmpty && maker.mark == seal.mark && maker.bytes == seal.bytes
    }

    private static func sealed(_ maker: TakeMaker, to seal: Fingerprint) -> TakeMaker {
        var sealed = maker
        sealed.bytes = seal.bytes
        sealed.mark = seal.mark
        return sealed
    }

    // MARK: - What the voice services made, this session

    private struct Made {
        var order: [String] = []
        var makers: [String: TakeMaker] = [:]
    }
    private static let made = OSAllocatedUnfairLock(initialState: Made())

    /// Called by whatever makes a voice, with exactly the sound it hands
    /// back: the one place that knows which model spoke. Whoever then puts
    /// those bytes in a project asks for the maker by the bytes
    /// (`remembered`, `record`), so the truth does not have to be passed
    /// through every caller in between.
    public static func remember(_ maker: TakeMaker, for sound: Data) {
        let seal = fingerprint(of: sound)
        let known = sealed(maker, to: seal)
        made.withLock { state in
            if state.makers[seal.mark] == nil { state.order.append(seal.mark) }
            state.makers[seal.mark] = known
            if state.order.count > 600 {
                for mark in state.order.prefix(300) { state.makers[mark] = nil }
                state.order.removeFirst(300)
            }
        }
    }

    public static func remembered(for sound: Data) -> TakeMaker? { remembered(fingerprint(of: sound)) }

    static func remembered(_ seal: Fingerprint) -> TakeMaker? {
        made.withLock { $0.makers[seal.mark] }.flatMap { describes($0, seal) ? $0 : nil }
    }

    // MARK: - Makers

    static func stamp(_ date: Date) -> String { ISO8601DateFormatter().string(from: date) }

    /// A line spoken by a model on this Mac.
    public static func onThisMac(_ model: LocalVoiceModel, request: SpeechGenerationRequest, now: Date = Date()) -> TakeMaker {
        let voice: String
        switch model.kind {
        case .svara: voice = LocalVoicePrompt.svaraVoice(for: request)
        case .qwenVoiceCopy: voice = chosenVoice
        case .qwenVoiceDesign: voice = describedVoice
        }
        return TakeMaker(service: deviceService, model: model.displayName, modelId: model.id, voice: voice, online: false, made: stamp(now))
    }

    /// A line spoken by an online service. `serverModels` are Google's
    /// voice models as the server lists them, its own first: a request
    /// that names no model is spoken by that one. When the server has not
    /// said, the model is left empty and never assumed.
    public static func online(_ request: SpeechGenerationRequest, serverModels: [String]?, now: Date = Date()) -> TakeMaker {
        let service = request.provider.rawValue
        guard request.provider == .google else {
            return TakeMaker(service: service, model: "", online: true, made: stamp(now))
        }
        let asked = (request.model ?? "").trimmingCharacters(in: .whitespaces)
        let id = asked.isEmpty ? serverModels?.first : asked
        let voice = (request.voiceName ?? "").trimmingCharacters(in: .whitespaces)
        return TakeMaker(service: service, model: id.map(OnlineVoiceModel.displayName) ?? "", modelId: id,
                         voice: voice.isEmpty ? nil : voice, online: true, made: stamp(now))
    }

    /// A sound file of the owner's own, brought in as a line's take (DC-0198).
    public static func broughtIn(_ name: String, now: Date = Date()) -> TakeMaker {
        TakeMaker(service: fileService, model: "", online: false, made: stamp(now), file: name)
    }

    /// A take recorded in the app (DC-0199).
    public static func recorded(with microphone: String, now: Date = Date()) -> TakeMaker {
        TakeMaker(service: microphoneService, model: "", online: false, made: stamp(now), microphone: microphone)
    }

    /// The record of a take after a sound was put on it: the same maker,
    /// with the sound's name. A take with no record has none afterwards.
    public static func shaped(_ maker: TakeMaker?, sound: String, now: Date = Date()) -> TakeMaker? {
        guard var made = maker else { return nil }
        made.sound = sound
        made.bytes = nil
        made.mark = nil
        return made
    }

    /// A take changed into a reference voice by the voice changer.
    /// `source` is the maker of the take it was changed from, when recorded.
    public static func changed(from source: TakeMaker?, reference: String, now: Date = Date()) -> TakeMaker {
        TakeMaker(service: changerService, model: VoiceChanger.modelName, online: false, made: stamp(now),
                  from: source.map(asASource), reference: reference)
    }

    /// The record of a take after it was edited in the app. A take with no
    /// record has none after an edit either.
    public static func edited(_ maker: TakeMaker?) -> TakeMaker? {
        guard var made = maker else { return nil }
        made.edited = true
        made.bytes = nil
        made.mark = nil
        return made
    }

    /// The record of a take after a phrase from another take was joined
    /// into it. Both have to be recorded: a take that is partly unknown is
    /// not recorded.
    public static func joined(_ base: TakeMaker?, phraseFrom other: TakeMaker?) -> TakeMaker? {
        guard let other, var made = edited(base) else { return nil }
        if name(of: other) != name(of: made) { made.joined = name(of: other) }
        return made
    }

    /// What a maker is called: its model, else its service, else the file.
    public static func name(of maker: TakeMaker) -> String {
        switch maker.service {
        case fileService: return "your file “\(maker.file ?? "")”"
        case microphoneService: return "your recording"
        case "google": return maker.model.isEmpty ? "Google" : maker.model
        case "elevenlabs": return maker.model.isEmpty ? "ElevenLabs" : maker.model
        default: return maker.model.isEmpty ? maker.service : maker.model
        }
    }

    /// What a maker is counted under when a film's takes are added up:
    /// its model, with every file brought in under one heading.
    public static func group(_ maker: TakeMaker) -> String {
        switch maker.service {
        case fileService: return "Your own files"
        case microphoneService: return "Your own recordings"
        case "google": return maker.model.isEmpty ? "A Google voice model" : maker.model
        default: return name(of: maker)
        }
    }

    /// "a svara-TTS take", "an ElevenLabs take".
    static func aTake(by name: String) -> String {
        "\("aeiouAEIOU".contains(name.first ?? "x") ? "an" : "a") \(name) take"
    }

    /// "a svara-TTS take", "your file “take.wav”".
    static func asASource(_ maker: TakeMaker) -> String {
        maker.service == fileService || maker.service == microphoneService ? name(of: maker) : aTake(by: name(of: maker))
    }

    // MARK: - The record beside the sound

    /// Where the record of the sound at `path` is kept: beside it.
    public static func recordPath(forSoundAt path: String) -> String {
        (path as NSString).deletingPathExtension + ".maker.json"
    }

    public static func recordKept(forSoundAt path: String, projectFolder: URL) -> TakeRecord? {
        guard let data = try? Data(contentsOf: projectFolder.appendingPathComponent(recordPath(forSoundAt: path))) else { return nil }
        return try? JSONDecoder().decode(TakeRecord.self, from: data)
    }

    private static func keep(_ record: TakeRecord, forSoundAt path: String, projectFolder: URL) {
        let url = projectFolder.appendingPathComponent(recordPath(forSoundAt: path))
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        guard let data = try? encoder.encode(record) else { return }
        try? FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try? data.write(to: url, options: .atomic)
    }

    /// A kept take of a line with this very sound, when its maker is recorded.
    private static func kept(_ seal: Fingerprint, line uuid: String, projectFolder: URL) -> TakeMaker? {
        SoundTakes.book(line: uuid, projectFolder: projectFolder).takes.compactMap(\.maker).first { describes($0, seal) }
    }

    /// Records who made the sound that is now at `path`, a line's take.
    /// With no maker given it is looked up: what a voice service was seen
    /// making these very bytes this session, else a kept take of the line
    /// with the same sound. When nobody knows, nothing is written: the
    /// sound then reads as not recorded, because whatever record is
    /// beside it describes another sound.
    @discardableResult
    public static func record(_ maker: TakeMaker? = nil, soundAt path: String, line uuid: String? = nil, projectFolder: URL) -> TakeMaker? {
        guard !path.isEmpty, let seal = fingerprint(of: projectFolder.appendingPathComponent(path)) else { return nil }
        guard let known = maker ?? remembered(seal) ?? uuid.flatMap({ kept(seal, line: $0, projectFolder: projectFolder) }),
              !known.service.isEmpty else { return nil }
        var record = TakeRecord(maker: sealed(known, to: seal))
        // While a first version is kept beside the sound, so is its maker.
        if let original = SoundDesk.original(of: path, projectFolder: projectFolder), let first = fingerprint(of: original) {
            let before = recordKept(forSoundAt: path, projectFolder: projectFolder)
            if let kept = before?.first, describes(kept, first) {
                record.first = kept
            } else if let was = before?.maker, describes(was, first) {
                record.first = was
            }
        }
        keep(record, forSoundAt: path, projectFolder: projectFolder)
        return record.maker
    }

    /// Who made the first version kept beside an edited sound
    /// ("<name>.original.wav"), when that is on record. Asked before the
    /// first version is put back, and given to `record` after.
    public static func firstMaker(ofSoundAt path: String, projectFolder: URL) -> TakeMaker? {
        guard let original = SoundDesk.original(of: path, projectFolder: projectFolder), let first = fingerprint(of: original),
              let record = recordKept(forSoundAt: path, projectFolder: projectFolder) else { return nil }
        if let kept = record.first, describes(kept, first) { return kept }
        return nil
    }

    // MARK: - Reading

    public enum Reason: String, Sendable {
        /// No record beside the sound: made before the app kept one.
        case before
        /// A record is there, for another sound: this one was put here without one.
        case replaced
        /// A record is there for another sound, and this sound is one of the
        /// line's own kept takes whose maker nobody recorded: a take from
        /// before the app kept this, put back in use.
        case kept
        /// The sound file is not in the project.
        case missing
    }

    /// What the app knows about who made a sound.
    public enum Standing: Equatable, Sendable {
        case noTake
        case recorded(TakeMaker)
        case notRecorded(Reason)

        public var maker: TakeMaker? {
            if case .recorded(let maker) = self { return maker }
            return nil
        }
    }

    public static func standing(ofSoundAt path: String, line uuid: String? = nil, projectFolder: URL?) -> Standing {
        guard !path.isEmpty else { return .noTake }
        guard let projectFolder, let seal = fingerprint(of: projectFolder.appendingPathComponent(path)) else { return .notRecorded(.missing) }
        let record = recordKept(forSoundAt: path, projectFolder: projectFolder)
        if let maker = record?.maker, describes(maker, seal) { return .recorded(maker) }
        // The line's kept takes are written with their sound too: a take
        // chosen from them is known by its sound.
        if let uuid, let maker = kept(seal, line: uuid, projectFolder: projectFolder) { return .recorded(maker) }
        guard record != nil else { return .notRecorded(.before) }
        // One of the line's own takes, put back: nothing went wrong, its maker was simply never written down.
        if let uuid, isAKeptTake(seal, line: uuid, projectFolder: projectFolder) { return .notRecorded(.kept) }
        return .notRecorded(.replaced)
    }

    /// The sound is one of the line's kept takes (whose maker is not recorded, or it would have been found).
    private static func isAKeptTake(_ seal: Fingerprint, line uuid: String, projectFolder: URL) -> Bool {
        SoundTakes.book(line: uuid, projectFolder: projectFolder).takes.contains { take in
            take.maker == nil && fingerprint(of: projectFolder.appendingPathComponent(take.file)) == seal
        }
    }

    /// Who made the take a line plays now.
    public static func standing(of line: SoundDesk.Line, projectFolder: URL?) -> Standing {
        standing(ofSoundAt: line.take, line: line.uuid, projectFolder: projectFolder)
    }

    /// The maker of the take a line plays now, when it is on record.
    public static func maker(of line: SoundDesk.Line, projectFolder: URL?) -> TakeMaker? {
        standing(of: line, projectFolder: projectFolder).maker
    }

    // MARK: - In words

    /// Who made a take, as the app says it: the same words on the screen
    /// and to an agent.
    public struct Words: Equatable, Sendable {
        /// "Gemini 3.8 Flash TTS", "Your file: take.wav", "Voice changed
        /// with Seed-VC to actor.wav", "Not recorded". Empty for no take.
        public var title: String
        /// "Google, online · voice Kore · 30 Dec 2026, 14:05".
        public var detail: String
        /// A few letters for a line on the Score: "Gemini 3.8", "svara",
        /// "File". Empty when not recorded or there is no take.
        public var mark: String
        /// One sentence: "Made by svara-TTS on this Mac, voice Malayalam
        /// (Male), on 30 Dec 2026 at 14.05."
        public var sentence: String
    }

    static func date(_ stamp: String, timeZone: TimeZone) -> (day: String, time: String)? {
        guard let date = ISO8601DateFormatter().date(from: stamp) else { return nil }
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_GB")
        formatter.timeZone = timeZone
        formatter.dateFormat = "d MMM yyyy"
        let day = formatter.string(from: date)
        formatter.dateFormat = "HH:mm"
        return (day, formatter.string(from: date))
    }

    private static func voiceWords(_ voice: String?) -> String? {
        guard let voice, !voice.isEmpty else { return nil }
        switch voice {
        case chosenVoice: return "the character's chosen voice"
        case describedVoice: return "a voice made from the character's description"
        default: return "voice \(voice)"
        }
    }

    /// The few letters that stand for a maker on the Score.
    public static func mark(of maker: TakeMaker) -> String {
        switch maker.service {
        case fileService: return "File"
        case microphoneService: return "Recorded"
        case changerService: return maker.model.isEmpty ? "Changed" : maker.model
        case "elevenlabs": return "ElevenLabs"
        case "google":
            switch maker.modelId {
            case OnlineVoiceModel.flash: return "Gemini 3.8"
            case OnlineVoiceModel.flashLite: return "Gemini 3.8 Lite"
            case OnlineVoiceModel.preview: return "Gemini 2.5"
            default: return "Google"
            }
        case deviceService:
            switch maker.modelId {
            case LocalVoiceCatalog.svara.id: return "svara"
            case LocalVoiceCatalog.qwen.id: return "Qwen"
            case LocalVoiceCatalog.qwenCopy.id: return "Copy"
            default: return maker.model.isEmpty ? "This Mac" : maker.model
            }
        default: return maker.model.isEmpty ? maker.service : maker.model
        }
    }

    /// The same in two to five letters, for a line too short on the Score
    /// to carry its mark whole: "G3.8", "sv", "VC".
    public static func shortMark(of maker: TakeMaker) -> String {
        switch maker.service {
        case fileService: return "File"
        case microphoneService: return "Rec"
        case changerService: return "VC"
        case "elevenlabs": return "EL"
        case "google":
            switch maker.modelId {
            case OnlineVoiceModel.flash: return "G3.8"
            case OnlineVoiceModel.flashLite: return "G3.8L"
            case OnlineVoiceModel.preview: return "G2.5"
            default: return "G"
            }
        case deviceService:
            switch maker.modelId {
            case LocalVoiceCatalog.svara.id: return "sv"
            case LocalVoiceCatalog.qwen.id: return "Qw"
            case LocalVoiceCatalog.qwenCopy.id: return "Cp"
            default: return "Mac"
            }
        default: return String(mark(of: maker).prefix(2))
        }
    }

    /// What kind of take a line plays, in a word or two in capitals, for
    /// the list of takes on the recording screen (DC-0202). "" when nobody
    /// recorded who made it.
    public static func badge(for standing: Standing) -> String {
        guard case .recorded(let maker) = standing else { return "" }
        switch maker.service {
        case fileService: return "YOUR FILE"
        case microphoneService: return "RECORDED"
        case changerService: return "VOICE CHANGED"
        default: return "VOICED"
        }
    }

    public static func words(for standing: Standing, timeZone: TimeZone = .current) -> Words {
        switch standing {
        case .noTake:
            return Words(title: "", detail: "", mark: "", sentence: "No take.")
        case .notRecorded(let reason):
            let why: String
            switch reason {
            case .before: why = "Made before the app kept this."
            case .replaced: why = "The sound file was put here without a record."
            case .kept: why = "One of this line's kept takes. Who made it was not written down."
            case .missing: why = "The take's sound file is not in the project."
            }
            return Words(title: "Not recorded", detail: why, mark: "",
                         sentence: "Not recorded. " + why)
        case .recorded(let maker):
            return words(for: maker, timeZone: timeZone)
        }
    }

    public static func words(for maker: TakeMaker, timeZone: TimeZone = .current) -> Words {
        let when = date(maker.made, timeZone: timeZone)
        let onScreen = when.map { "\($0.day), \($0.time)" }
        // A sentence is shown whole in a tip, which cuts at a colon: the time is written with a point.
        let spoken = when.map { "on \($0.day) at \($0.time.replacingOccurrences(of: ":", with: "."))" }
        var after: [String] = []
        if let joined = maker.joined, !joined.isEmpty { after.append("with a phrase from \(aTake(by: joined))") }
        if let sound = maker.sound, !sound.isEmpty { after.append("with the sound “\(sound)” on it") }
        if maker.edited == true { after.append("edited in the app since") }

        let title: String
        var detail: [String] = []
        var sentence: String
        switch maker.service {
        case fileService:
            let name = maker.file ?? ""
            title = "Your file: \(name)"
            detail = [onScreen.map { "Brought in \($0)" } ?? "Brought in"]
            sentence = "Your file “\(name)”" + (spoken.map { ", brought in \($0)" } ?? "")
        case microphoneService:
            let microphone = (maker.microphone ?? "").isEmpty ? nil : maker.microphone
            title = "Recorded in the app"
            detail = (microphone.map { [$0] } ?? []) + (onScreen.map { [$0] } ?? [])
            sentence = "Recorded in the app" + (microphone.map { " with \($0)" } ?? "") + (spoken.map { ", \($0)" } ?? "")
        case changerService:
            let reference = (maker.reference ?? "").isEmpty ? "a reference voice" : (maker.reference ?? "")
            let source = maker.from ?? "a take whose maker was not recorded"
            title = "Voice changed with \(maker.model.isEmpty ? "the voice changer" : maker.model) to \(reference)"
            detail = ["from \(source)", "on this Mac"] + (onScreen.map { [$0] } ?? [])
            sentence = "\(title), from \(source), on this Mac" + (spoken.map { ", \($0)" } ?? "")
        default:
            let place: String
            switch maker.service {
            case "google": place = "Google, online"
            case "elevenlabs": place = "online"
            case deviceService: place = "On this Mac"
            default: place = maker.online ? "\(maker.service), online" : maker.service
            }
            switch maker.service {
            case "google": title = maker.model.isEmpty ? "A Google voice model" : maker.model
            case "elevenlabs": title = maker.model.isEmpty ? "ElevenLabs" : maker.model
            default: title = maker.model.isEmpty ? maker.service : maker.model
            }
            detail = [place]
            if maker.service == "google", maker.model.isEmpty { detail.append("the server chose the model and did not say which") }
            if let voice = voiceWords(maker.voice) { detail.append(voice) }
            if let onScreen { detail.append(onScreen) }
            let where_ = maker.service == deviceService ? "on this Mac" : maker.service == "google" ? "(Google, online)" : "(online)"
            sentence = "Made by \(title) \(where_)"
                + (maker.service == "google" && maker.model.isEmpty ? ", the server chose the model and did not say which" : "")
                + (voiceWords(maker.voice).map { ", \($0)" } ?? "")
                + (spoken.map { ", \($0)" } ?? "")
        }
        detail += after
        if !after.isEmpty { sentence += ", " + after.joined(separator: ", ") }
        return Words(title: title, detail: detail.joined(separator: " · "), mark: mark(of: maker), sentence: sentence + ".")
    }
}
