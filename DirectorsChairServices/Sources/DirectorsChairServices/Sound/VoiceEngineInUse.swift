// DirectorsChairServices/Sound/VoiceEngineInUse.swift
//
// DC-0197: which voice engine speaks a film's lines now, in one sentence
// for the top of the Sound section and for agents. For voices on this Mac
// it is counted from the film's own lines, because which model speaks a
// line there depends on the line's script: "42 lines: svara-TTS".

import Foundation

public struct VoiceEngineInUse: Equatable, Sendable {

    public struct Part: Equatable, Sendable {
        /// The model's name: "svara-TTS".
        public var model: String
        /// How many of the film's lines it would speak.
        public var lines: Int
        /// Why these lines cannot be voiced as things stand, or nil.
        public var problem: String?
    }

    /// "google", "elevenlabs" or "device".
    public var service: String
    /// "On this Mac", "Google, online", "ElevenLabs, online".
    public var place: String
    /// The models and how many lines each would speak. One entry online.
    public var parts: [Part]
    /// "42 lines: svara-TTS", "Gemini 3.8 Flash TTS", "Server default (Gemini 2.5 Flash TTS)".
    public var detail: String
    /// Something that would stop lines being voiced, or nil.
    public var warning: String?

    /// "Dialogue voices: On this Mac · 42 lines: svara-TTS".
    public var sentence: String { "Dialogue voices: \(place)" + (detail.isEmpty ? "" : " · \(detail)") }

    /// What is told when Google is asked for a model the server does not have (DC-0195).
    public static func notOnTheServer(_ model: String) -> String {
        "The server cannot speak with \(OnlineVoiceModel.displayName(model)) yet. Choose Server default under Change, or try again once the server has been updated."
    }

    /// `sources`: for each line of the film, what would speak it now
    /// (`LocalVoiceSource.of`). `online`: Google's model asked for by
    /// name, nil for the server's own. `onTheServer`: Google's voice
    /// models as the server lists them, its own first; nil when it has
    /// not been asked or could not be reached.
    public static func of(sources: [LocalVoiceSource], service: String, downloaded: [LocalVoiceModel],
                          online: String?, onTheServer: [String]?) -> VoiceEngineInUse {
        switch service {
        case "device":
            var order: [String] = []
            var counted: [String: Part] = [:]
            for source in sources {
                if counted[source.model] == nil {
                    order.append(source.model)
                    counted[source.model] = Part(model: source.model, lines: 0, problem: source.problem)
                }
                counted[source.model]?.lines += 1
            }
            // Most lines first; the order they were met in settles a tie.
            let parts = order.compactMap { counted[$0] }.enumerated()
                .sorted { ($0.element.lines, -$0.offset) > ($1.element.lines, -$1.offset) }.map(\.element)
            let detail: String
            if parts.isEmpty {
                let names = downloaded.map(\.displayName)
                let svara = LocalVoiceCatalog.svara.displayName, qwen = LocalVoiceCatalog.qwen.displayName
                if names.contains(svara), names.contains(qwen) {
                    detail = "\(svara) for lines in an Indian script, \(qwen) for the rest"
                } else {
                    detail = names.first ?? "no voice model downloaded"
                }
            } else {
                detail = parts.map { "\($0.lines) line\($0.lines == 1 ? "" : "s"): \($0.model)\($0.problem == nil ? "" : ", not downloaded")" }
                    .joined(separator: " · ")
            }
            // Said for the film, not for one line: how many lines wait for a model.
            var warning: String?
            if let lacking = parts.first(where: { $0.problem != nil }) {
                let known = LocalVoiceCatalog.options.contains { $0.displayName == lacking.model }
                warning = known
                    ? "\(lacking.lines) line\(lacking.lines == 1 ? " needs" : "s need") \(lacking.model), which is not downloaded. Download it in Settings › AI Services, under On this Mac."
                    : lacking.problem
            } else if sources.isEmpty, downloaded.isEmpty {
                warning = LocalVoiceError.noModel.errorDescription
            }
            return VoiceEngineInUse(service: service, place: "On this Mac", parts: parts, detail: detail, warning: warning)
        case "elevenlabs":
            return VoiceEngineInUse(service: service, place: "ElevenLabs, online",
                                    parts: [Part(model: "ElevenLabs", lines: sources.count, problem: nil)], detail: "", warning: nil)
        default:
            let known = (onTheServer ?? []).first
            let name: String
            if let online {
                name = OnlineVoiceModel.displayName(online)
            } else {
                name = known.map { "Server default (\(OnlineVoiceModel.displayName($0)))" } ?? "Server default"
            }
            var warning: String?
            if let online, OnlineVoiceModel.readsInlineSounds(online), let onTheServer, !onTheServer.contains(online) {
                warning = notOnTheServer(online)
            }
            return VoiceEngineInUse(service: service, place: "Google, online",
                                    parts: [Part(model: online.map(OnlineVoiceModel.displayName) ?? known.map(OnlineVoiceModel.displayName) ?? "Server default",
                                                 lines: sources.count, problem: nil)],
                                    detail: name, warning: warning)
        }
    }
}
