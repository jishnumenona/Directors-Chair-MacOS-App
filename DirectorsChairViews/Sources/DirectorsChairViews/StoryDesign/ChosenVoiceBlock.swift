//
//  ChosenVoiceBlock.swift
//  DirectorsChairViews
//
//  DC-0165: "<Name>'s voice" on Character › Voice. The model on this Mac
//  makes a voice from the description afresh on every line, so a character
//  can sound like several people. Here a few voices are made once, the
//  owner picks one, and every later line copies it.
//
//  DC-0191: the voice can also be a recording the owner brings in (an
//  actor speaking), with the words spoken in it.
//

import AVFoundation
import SwiftUI
import DirectorsChairCore
import DirectorsChairServices

struct ChosenVoiceBlock: View {
    @Binding var character: Character
    let project: Project
    let projectFolder: URL

    /// The takes to choose from, as paths in the project.
    @State private var takes: [String] = []
    /// The words they speak.
    @State private var line = ""
    @State private var choosing = false
    @State private var making: Int?
    @State private var round = 0
    @State private var problem: String?
    @State private var player: AVAudioPlayer?
    @State private var playing: String?
    /// A recording chosen to be the voice, waiting for its words (DC-0191).
    @StateObject private var draft = VoiceRecordingDraft()

    private var engine: LocalVoiceEngine { .shared }
    private var isChosen: Bool { !(character.voiceReference ?? "").isEmpty }
    private var isRecording: Bool { VoiceChoice.isRecording(character) }
    /// A recording kept without its words (DC-0196): for the voice changer alone.
    private var withoutWords: Bool { isRecording && (character.voiceReferenceText ?? "").isEmpty }
    private var canDescribe: Bool { engine.isDownloaded(LocalVoiceCatalog.qwen) && LocalVoiceEngine.canRun(LocalVoiceCatalog.qwen) }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .firstTextBaseline, spacing: 10) {
                VStack(alignment: .leading, spacing: 3) {
                    Text("\(character.name)'s voice")
                        .font(.system(size: 10, weight: .medium))
                        .foregroundStyle(Color(nsColor: .tertiaryLabelColor))
                    Text(status)
                        .font(.system(size: 12, weight: .semibold))
                        .accessibilityIdentifier("chosen-voice-status")
                }
                Spacer(minLength: 8)
                actions
            }

            if draft.isOpen {
                recordingRows
            } else if let making {
                HStack(spacing: 8) {
                    ProgressView().controlSize(.small)
                    Text("Making voice \(making) of \(Self.count)…")
                        .font(.system(size: 11))
                        .foregroundStyle(Color(nsColor: .secondaryLabelColor))
                }
            } else if isChosen && !choosing {
                takeRow(character.voiceReference ?? "", name: isRecording ? (character.voiceReferenceRecording ?? character.name) : character.name, use: false)
                if let words = character.voiceReferenceText, !words.isEmpty { quoted(words) }
                if withoutWords {
                    small(VoiceChoice.recordingUse(words: ""))
                } else if isRecording, let note = VoiceChoice.scriptNote(for: character, in: project) {
                    small(note)
                }
            } else if !takes.isEmpty {
                ForEach(Array(takes.enumerated()), id: \.element) { index, take in
                    takeRow(take, name: "Voice \(Self.letters[index % Self.letters.count])", use: true)
                }
                if !line.isEmpty { quoted(line) }
            } else {
                Text(canDescribe
                     ? "Free, a few seconds a voice. Each is made from the description below and speaks one of \(character.name)'s own lines."
                     : "\(LocalVoiceCatalog.qwen.displayName) makes the voices to choose from. Download it in Settings › AI Services, under On this Mac.")
                    .font(.system(size: 10))
                    .foregroundStyle(Color(nsColor: .tertiaryLabelColor))
                    .fixedSize(horizontal: false, vertical: true)
            }

            if let problem = draft.problem ?? problem {
                Label(problem, systemImage: "exclamationmark.triangle.fill")
                    .font(.system(size: 11))
                    .foregroundStyle(.orange)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .onAppear(perform: lookForTakes)
        .onDisappear {
            player?.stop()
            draft.stop()
        }
        .onChange(of: character.characterId) { _, _ in draft.cancel() }
    }

    /// A recording that has been chosen: hear the part that is kept, type its words, use it.
    private var recordingRows: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 10) {
                Button { draft.togglePlay() } label: {
                    Image(systemName: draft.isPlaying ? "stop.fill" : "play.fill")
                        .font(.system(size: 11))
                        .frame(width: 26, height: 26)
                        .background(Circle().fill(Color.accentColor.opacity(0.18)))
                        .foregroundStyle(Color.accentColor)
                }
                .buttonStyle(.plain)
                .help(draft.isPlaying ? "Stop" : "Play the part that is used")
                VStack(alignment: .leading, spacing: 1) {
                    Text(draft.fileName).font(.system(size: 12, weight: .medium)).lineLimit(1).truncationMode(.middle)
                    Text(draft.length).font(.system(size: 10).monospacedDigit())
                        .foregroundStyle(Color(nsColor: .secondaryLabelColor))
                }
                Spacer(minLength: 8)
            }
            .padding(.horizontal, 10).padding(.vertical, 6)
            .background(RoundedRectangle(cornerRadius: 8).fill(Color(nsColor: .quaternarySystemFill)))

            TextField("The words spoken in the recording", text: $draft.words, axis: .vertical)
                .textFieldStyle(.plain)
                .font(.system(size: 12))
                .lineLimit(2...5)
                .padding(.horizontal, 10).padding(.vertical, 8)
                .background(RoundedRectangle(cornerRadius: 8).stroke(Color(nsColor: .separatorColor), lineWidth: 1))
                .accessibilityIdentifier("chosen-voice-recording-words")
            small(draft.guidance)
            if let caution = draft.caution {
                Label(caution, systemImage: "exclamationmark.triangle.fill")
                    .font(.system(size: 10))
                    .foregroundStyle(.orange)
                    .fixedSize(horizontal: false, vertical: true)
            }
            if let note = VoiceChoice.scriptNote(for: character, in: project) { small(note) }
            HStack(spacing: 6) {
                Button(draft.hasWords ? "Use this voice" : "Use without words") { useRecording() }
                    .disabled(!draft.canUse)
                    .keyboardShortcut(.defaultAction)
                    .accessibilityIdentifier("chosen-voice-recording-use")
                Button("Cancel") { draft.cancel() }
            }
            .controlSize(.small)
        }
    }

    private func small(_ words: String) -> some View {
        Text(words)
            .font(.system(size: 10))
            .foregroundStyle(Color(nsColor: .tertiaryLabelColor))
            .fixedSize(horizontal: false, vertical: true)
    }

    private var recordingButton: some View {
        Button(isRecording ? "Use another recording…" : "Use a recording…") {
            player?.stop()
            playing = nil
            problem = nil
            draft.choose(for: character.name)
        }
        .help("Make a recording of an actor \(character.name)'s voice: every line voiced on this Mac then copies it.")
        .accessibilityIdentifier("chosen-voice-recording")
    }

    private func useRecording() {
        guard draft.use(for: &character, projectFolder: projectFolder) else { return }
        choosing = false
        problem = engine.copiesVoices ? nil
            : "\(LocalVoiceCatalog.qwenCopy.displayName) is not downloaded yet, so lines are still made from the description. Download it in Settings › AI Services, under On this Mac."
    }

    private static let count = 3
    private static let letters = ["A", "B", "C", "D", "E", "F"]

    private var status: String {
        if draft.isOpen { return "A recording to copy \(character.name)'s voice from" }
        if making != nil { return "Making voices to choose from" }
        if isChosen && !choosing {
            if withoutWords { return "A recording for the voice changer: lines are still made from the description" }
            return isRecording ? "Fixed: every line copies this recording" : "Fixed: every line copies this take"
        }
        if !takes.isEmpty { return "Choose one" }
        return "Not fixed: re-made from the description on every line"
    }

    @ViewBuilder
    private var actions: some View {
        if making != nil || draft.isOpen {
            EmptyView()
        } else if isChosen && !choosing {
            HStack(spacing: 6) {
                recordingButton
                Button(isRecording ? "Make voices instead" : "Choose again") { chooseAgain() }
                    .accessibilityIdentifier("chosen-voice-again")
                Button("Unfix") {
                    player?.stop()
                    VoiceChoice.letGo(of: &character)
                    lookForTakes()
                }
                .accessibilityIdentifier("chosen-voice-unfix")
            }
            .controlSize(.small)
        } else if !takes.isEmpty {
            HStack(spacing: 6) {
                Button("Make three more") { make(next: true) }.disabled(!canDescribe)
                recordingButton
                if isChosen { Button("Keep the voice I have") { choosing = false } }
            }
            .controlSize(.small)
        } else {
            HStack(spacing: 6) {
                Button("Make three voices to choose from") { make(next: false) }
                    .disabled(!canDescribe)
                    .accessibilityIdentifier("chosen-voice-make")
                recordingButton
                if isChosen { Button("Keep the voice I have") { choosing = false } }
            }
            .controlSize(.small)
        }
    }

    private func takeRow(_ take: String, name: String, use: Bool) -> some View {
        HStack(spacing: 10) {
            Button { toggle(take) } label: {
                Image(systemName: playing == take ? "stop.fill" : "play.fill")
                    .font(.system(size: 11))
                    .frame(width: 26, height: 26)
                    .background(Circle().fill(Color.accentColor.opacity(0.18)))
                    .foregroundStyle(Color.accentColor)
            }
            .buttonStyle(.plain)
            .help(playing == take ? "Stop" : "Play")
            Text(name).font(.system(size: 12, weight: .medium))
            Spacer(minLength: 8)
            if use {
                Button("Use this voice") { choose(take) }
                    .controlSize(.small)
            }
        }
        .padding(.horizontal, 10).padding(.vertical, 6)
        .background(RoundedRectangle(cornerRadius: 8).fill(Color(nsColor: .quaternarySystemFill)))
    }

    private func quoted(_ words: String) -> some View {
        Text("“\(words)”")
            .font(.system(size: 11).italic())
            .foregroundStyle(Color(nsColor: .secondaryLabelColor))
            .fixedSize(horizontal: false, vertical: true)
    }

    // MARK: - What the buttons do

    private func lookForTakes() {
        takes = VoiceChoice.candidates(for: character, projectFolder: projectFolder)
        line = takes.first.flatMap { VoiceChoice.spoken(in: $0, projectFolder: projectFolder) } ?? ""
    }

    private func chooseAgain() {
        player?.stop()
        playing = nil
        choosing = true
        lookForTakes()
    }

    private func make(next: Bool) {
        player?.stop()
        playing = nil
        problem = nil
        if next { round += 1 }
        let person = character
        let words = VoiceChoice.line(for: person, in: project)
        let folder = projectFolder
        let turn = round
        making = 1
        Task {
            do {
                let made = try await VoiceChoice.makeCandidates(
                    for: person, line: words, count: Self.count, projectFolder: folder, round: turn,
                    progress: { number in await MainActor.run { making = number } })
                takes = made
                line = words
            } catch {
                problem = (error as? LocalizedError)?.errorDescription ?? error.localizedDescription
                lookForTakes()
            }
            making = nil
        }
    }

    private func choose(_ take: String) {
        player?.stop()
        playing = nil
        do {
            let words = VoiceChoice.spoken(in: take, projectFolder: projectFolder) ?? line
            try VoiceChoice.choose(take, line: words, for: &character, projectFolder: projectFolder)
            choosing = false
            problem = engine.copiesVoices ? nil
                : "\(LocalVoiceCatalog.qwenCopy.displayName) is not downloaded yet, so lines are still made from the description. Download it in Settings › AI Services, under On this Mac."
        } catch {
            problem = (error as? LocalizedError)?.errorDescription ?? error.localizedDescription
        }
    }

    private func toggle(_ take: String) {
        if playing == take {
            player?.stop()
            playing = nil
            return
        }
        player?.stop()
        do {
            let sound = try AVAudioPlayer(contentsOf: projectFolder.appendingPathComponent(take))
            sound.play()
            player = sound
            playing = take
            let length = sound.duration
            Task {
                try? await Task.sleep(nanoseconds: UInt64((length + 0.1) * 1_000_000_000))
                if playing == take, player === sound { playing = nil }
            }
        } catch {
            problem = "That take could not be played."
        }
    }
}
