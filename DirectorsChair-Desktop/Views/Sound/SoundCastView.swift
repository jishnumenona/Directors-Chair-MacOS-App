//
//  SoundCastView.swift
//  DirectorsChair-Desktop
//
//  DC-0148: the Cast — the characters as a wall of portraits, each with
//  the voice that speaks for them. Choosing one opens their casting: voices
//  to audition on the character's own line, and how they should sound.
//

import SwiftUI
import DirectorsChairCore
import DirectorsChairServices
import DirectorsChairViews

struct SoundCastView: View {
    @ObservedObject var desk: SoundDeskModel
    let project: Project
    @EnvironmentObject var coordinator: AppCoordinator
    @State private var showAllVoices = false
    /// DC-0191: a recording chosen to be the selected character's voice, waiting for its words.
    @StateObject private var recordingDraft = VoiceRecordingDraft()
    /// DC-0196: where the voice changer stands, and where the selected character's takes stand with it.
    @State private var changerStatus: VoiceChangerStatus?
    @State private var changerStanding: (character: String, takes: VoiceChangerTakes.Standing)?

    // The same lists as the character's Voice page, where a voice is defined.
    static let tones = VoiceAttributes.tones
    static let personalities = VoiceAttributes.personalities
    static let paces = VoiceAttributes.paces
    static let ages = VoiceAttributes.ages

    private var folder: URL? { desk.bridge.projectFolder }

    /// One line saying where the character's voice stands (DC-0165).
    @ViewBuilder
    private func chosenVoiceLine(_ person: Character) -> some View {
        let state = VoiceChoice.state(of: person, projectFolder: folder, copies: LocalVoiceEngine.shared.copiesVoices)
        let (symbol, words, colour): (String, String, Color) = {
            switch state {
            case .described:
                return ("waveform.badge.plus", "No voice chosen: made from the description on every line. Choose one in Character design, or use a recording above.", SoundLook.soft)
            case .chosen:
                return ("checkmark.seal.fill", VoiceChoice.isRecording(person) ? "Every line copies the recording above." : "A voice is chosen: every line copies it.", SoundLook.soft)
            case .chosenWithoutModel:
                return ("exclamationmark.triangle.fill", "A voice is chosen, but \(LocalVoiceCatalog.qwenCopy.displayName) is not downloaded, so lines are still made from the description.", SoundLook.amber)
            case .fileMissing:
                return ("exclamationmark.triangle.fill", "The chosen voice is missing from the project's files. Choose again in Character design.", SoundLook.amber)
            case .recordingWithoutWords:
                return ("waveform.badge.mic", "The recording above has no words typed, so every line is still made from the description. The voice changer can change the takes into it.", SoundLook.soft)
            }
        }()
        Label(words, systemImage: symbol)
            .font(.system(size: 11)).foregroundColor(colour)
            .fixedSize(horizontal: false, vertical: true)
            .accessibilityIdentifier("sound-cast-chosen-voice")
    }
    private var selected: Character? {
        project.characters.first { $0.characterId == desk.castID } ?? project.characters.first
    }

    var body: some View {
        let counts = SoundDesk.lineCounts(in: project)
        let suggested = VoiceCasting.assignments(for: project.characters)
        let uncast = project.characters.filter { !VoiceCasting.isCast($0) }
        if project.characters.isEmpty {
            ContentUnavailableView("No characters yet", systemImage: "person.2",
                                   description: Text("Add them in Story Design, or import a screenplay."))
        } else {
            HStack(spacing: 0) {
                ScrollView {
                    VStack(alignment: .leading, spacing: 18) {
                        HStack(spacing: 8) {
                            ForEach(SoundCastFilter.allCases) { filter in
                                SoundChip(title: filter == .uncast ? "\(filter.title) (\(uncast.count))" : filter.title,
                                          isOn: desk.castFilter == filter) { desk.castFilter = filter }
                            }
                            Spacer()
                            Text("\(project.characters.count - uncast.count) of \(project.characters.count) have a voice")
                                .font(.system(size: 11).monospacedDigit()).foregroundColor(SoundLook.soft)
                                .accessibilityIdentifier("sound-cast-summary")
                            if !uncast.isEmpty {
                                Button(uncast.count == project.characters.count ? "Cast all \(uncast.count)" : "Cast the other \(uncast.count)") { desk.change { VoiceCasting.fill(&$0.characters) } }
                                    .buttonStyle(SoundButtonStyle(kind: .tinted))
                                    .help("Gives every character without a voice one of their own, by gender and age.")
                                    .accessibilityIdentifier("sound-cast-all")
                            }
                        }
                        LazyVGrid(columns: [GridItem(.adaptive(minimum: 210, maximum: 300), spacing: 16)], spacing: 16) {
                            ForEach(shown(counts)) { person in
                                card(person, lines: counts[person.name.lowercased()] ?? 0,
                                     suggested: suggested[person.characterId])
                            }
                        }
                    }
                    .padding(24)
                }
                if let person = selected {
                    Rectangle().fill(SoundLook.hairline).frame(width: 1)
                    ScrollView {
                        casting(person, lines: counts[person.name.lowercased()] ?? 0,
                                suggested: suggested[person.characterId])
                            .padding(22)
                    }
                    .frame(width: 380)
                    .background(SoundLook.panel)
                }
            }
        }
    }

    private func shown(_ counts: [String: Int]) -> [Character] {
        switch desk.castFilter {
        case .everyone: return project.characters
        case .speaking: return project.characters.filter { (counts[$0.name.lowercased()] ?? 0) > 0 }
        case .uncast: return project.characters.filter { !VoiceCasting.isCast($0) }
        }
    }

    /// A take of theirs to play on the card: free, already made.
    private func sample(of person: Character) -> String {
        SoundDesk.lines(in: project, character: person.name, filter: .voiced).first?.take ?? ""
    }

    // MARK: - The wall

    private func card(_ person: Character, lines: Int, suggested: String?) -> some View {
        let cast = VoiceCasting.isCast(person)
        let isSelected = person.characterId == selected?.characterId
        let tint = SoundLook.tint(person.color)
        let take = sample(of: person)
        return VStack(alignment: .leading, spacing: 0) {
            SoundPortrait(character: person, folder: folder, dimmed: !cast)
                .frame(height: 170)
                .frame(maxWidth: .infinity)
                .clipped()
            VStack(alignment: .leading, spacing: 8) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(person.name).font(.system(size: 15, weight: .bold)).lineLimit(1)
                    Text(person.soundCaption(lines: lines)).font(.system(size: 11)).foregroundColor(SoundLook.dim).lineLimit(1)
                }
                if cast {
                    HStack(spacing: 8) {
                        SoundPlayButton(desk: desk, path: take)
                            .help(take.isEmpty ? "None of \(person.name)'s lines is voiced yet. Audition the voice in the panel."
                                               : "Hear one of \(person.name)'s lines")
                        SoundWave(samples: desk.wave(take), color: tint).frame(height: 22)
                        Text(VoiceCasting.catalogName(person.voice ?? "")).font(.system(size: 12, weight: .semibold))
                            .lineLimit(1).fixedSize()
                    }
                } else {
                    HStack(spacing: 8) {
                        Text(suggested.map { "No voice yet · suggested: \($0)" } ?? "No voice yet")
                            .font(.system(size: 11)).foregroundColor(SoundLook.amber).lineLimit(2)
                            .frame(maxWidth: .infinity, alignment: .leading)
                        if let suggested {
                            SoundChip(title: "Cast") {
                                desk.change { try SoundDesk.setVoice(.init(voice: suggested), of: person.characterId, in: &$0) }
                            }
                        }
                    }
                    .frame(minHeight: 26)
                }
            }
            .padding(.horizontal, 14).padding(.top, 12).padding(.bottom, 14)
        }
        .background(Color(white: 0.11))
        .clipShape(RoundedRectangle(cornerRadius: 14))
        .overlay(RoundedRectangle(cornerRadius: 14)
            .stroke(cast ? Color.white.opacity(0.07) : Color.white.opacity(0.28),
                    style: StrokeStyle(lineWidth: 1, dash: cast ? [] : [5, 4])))
        .overlay(RoundedRectangle(cornerRadius: 16).stroke(SoundLook.text, lineWidth: isSelected ? 2 : 0).padding(-3))
        .contentShape(RoundedRectangle(cornerRadius: 14))
        .onTapGesture {
            desk.castID = person.characterId
            showAllVoices = false
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("sound-cast-\(person.characterId)")
    }

    // MARK: - Casting one character

    private func casting(_ person: Character, lines: Int, suggested: String?) -> some View {
        let cast = VoiceCasting.isCast(person)
        let current = cast ? VoiceCasting.catalogName(person.voice ?? "") : ""
        let best = VoiceCasting.candidates(for: person)
        var voices = showAllVoices ? best + VoiceCasting.otherVoices : Array(best.prefix(5))
        if !current.isEmpty, !voices.contains(current) { voices.insert(current, at: 0) }
        return VStack(alignment: .leading, spacing: 16) {
            HStack(spacing: 12) {
                SoundPortrait(character: person, folder: folder).frame(width: 56, height: 56).clipShape(Circle())
                VStack(alignment: .leading, spacing: 2) {
                    Text(person.name).font(.system(size: 18, weight: .bold))
                    Text(person.soundCaption(lines: lines)).font(.system(size: 11)).foregroundColor(SoundLook.soft)
                }
                Spacer(minLength: 8)
                Button {
                    coordinator.surfaceMemory.designTab = "voice"
                    coordinator.selectCharacter(person)
                } label: {
                    Label("Character design", systemImage: "arrow.up.forward.square").lineLimit(1).fixedSize()
                }
                .buttonStyle(SoundButtonStyle())
                .help("Open \(person.name) in Story Design, on the Voice page, where the voice is defined")
                .accessibilityIdentifier("sound-cast-open-character")
            }

            SoundLook.label("Speaker")
            HStack(spacing: 6) {
                ForEach([("Man", "male"), ("Woman", "female"), ("Not stated", "neutral")], id: \.1) { title, value in
                    let stated = ["male", "female"].contains(person.gender.lowercased()) ? person.gender.lowercased() : "neutral"
                    SoundChip(title: title, isOn: stated == value) { set(person, .init(gender: value)) }
                }
                Spacer(minLength: 8)
                SoundCommitField(prompt: "Age", value: person.age > 0 ? String(person.age) : "") { text in
                    if let years = Int(text.trimmingCharacters(in: .whitespaces)), (0...150).contains(years) {
                        set(person, .init(years: years))
                    }
                }
                .font(.system(size: 12)).multilineTextAlignment(.trailing)
                .frame(width: 34)
                .padding(.horizontal, 10).padding(.vertical, 6)
                .overlay(Capsule().stroke(Color.white.opacity(0.16), lineWidth: 1))
                .id("years-\(person.characterId)-\(person.age)")
                .accessibilityIdentifier("sound-cast-years")
                Text("years").font(.system(size: 11)).foregroundColor(SoundLook.soft)
            }
            if SoundDesk.voicedOnThisMac, !["male", "female"].contains(person.gender.lowercased()) {
                Label("Choose Man or Woman: the voice on this Mac is otherwise guessed from the online voice below.", systemImage: "exclamationmark.triangle.fill")
                    .font(.system(size: 11)).foregroundColor(SoundLook.amber)
                    .fixedSize(horizontal: false, vertical: true)
            }

            actorsVoice(person)

            if SoundDesk.voicedOnThisMac {
                VStack(alignment: .leading, spacing: 8) {
                    SoundLook.label("On this Mac")
                    // DC-0165: whether every line copies a chosen voice. Chosen on the character's Voice page.
                    chosenVoiceLine(person)
                    Text(SoundDesk.voiceDescription(of: person, in: project))
                        .font(.system(size: 12).italic())
                        .lineSpacing(3)
                        .fixedSize(horizontal: false, vertical: true)
                        .textSelection(.enabled)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(12)
                        .background(RoundedRectangle(cornerRadius: 10).fill(SoundLook.tint(person.color).opacity(0.12)))
                        .accessibilityIdentifier("sound-cast-description")
                    Text("Dialogue is voiced on this Mac. Qwen3-TTS builds \(person.name)'s voice from this description, made from the choices below and their age and gender; a line in an Indian script is spoken by svara-TTS in a man's or a woman's voice. The named voice adds only its character word.")
                        .font(.system(size: 11)).foregroundColor(SoundLook.dim)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }

            SoundLook.label("Voice")
            VStack(spacing: 2) {
                ForEach(voices, id: \.self) { voice in
                    voiceRow(voice, person: person, chosen: voice == current, suggested: voice == suggested && !cast)
                }
                HStack {
                    Button(showAllVoices ? "Show fewer" : "\(max(0, best.count + VoiceCasting.otherVoices.count - voices.count)) more voices") {
                        showAllVoices.toggle()
                    }
                    .buttonStyle(.plain).font(.system(size: 11)).foregroundColor(SoundLook.soft)
                    Spacer()
                }
                .padding(.horizontal, 10).padding(.top, 4)
                Text(lines > 0 ? "The play buttons speak one of \(person.name)'s own lines in that voice. \(SoundDesk.voicedOnThisMac ? "They are spoken on this Mac, free" : "Each is one paid voice call"); nothing is kept."
                               : "The play buttons speak a short greeting in that voice. \(SoundDesk.voicedOnThisMac ? "They are spoken on this Mac, free" : "Each is one paid voice call"); nothing is kept.")
                    .font(.system(size: 11)).foregroundColor(SoundLook.dim)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.horizontal, 10).padding(.top, 2)
            }

            SoundLook.label("Sounds")
            flow(Self.tones) { tone in
                SoundChip(title: tone, isOn: has(tone, in: person.voiceTone)) {
                    set(person, .init(tone: toggled(tone, in: person.voiceTone)))
                }
            }
            SoundLook.label("Personality")
            flow(Self.personalities) { personality in
                let isOn = (person.voicePersonality ?? "").caseInsensitiveCompare(personality) == .orderedSame
                SoundChip(title: personality, isOn: isOn) { set(person, .init(personality: isOn ? "" : personality)) }
            }
            SoundLook.label("Pace")
            flow(Self.paces) { pace in
                let isOn = (person.voicePace ?? "Normal").caseInsensitiveCompare(pace) == .orderedSame
                SoundChip(title: pace, isOn: isOn) { set(person, .init(pace: pace == "Normal" ? "" : pace)) }
            }
            HStack(spacing: 6) {
                Text("Voice age").font(.system(size: 11)).foregroundColor(SoundLook.soft).frame(width: 60, alignment: .leading)
                ForEach(Self.ages, id: \.self) { age in
                    let isOn = (person.voiceAge ?? "").caseInsensitiveCompare(age) == .orderedSame
                    SoundChip(title: age, isOn: isOn) { set(person, .init(age: isOn ? "" : age)) }
                }
            }
            HStack(spacing: 6) {
                Text("Accent").font(.system(size: 11)).foregroundColor(SoundLook.soft).frame(width: 44, alignment: .leading)
                SoundCommitField(prompt: "None. Type one, such as Kerala Malayalam", value: (person.voiceAccent ?? "").lowercased() == "none" ? "" : (person.voiceAccent ?? "")) {
                    set(person, .init(accent: $0))
                }
                .font(.system(size: 12))
                .padding(.horizontal, 12).padding(.vertical, 6)
                .overlay(Capsule().stroke(Color.white.opacity(0.16), lineWidth: 1))
                .id("accent-\(person.characterId)")
            }
            SoundCommitField(prompt: "In your own words: how do they speak? “Goes quiet instead of loud when angry.”",
                             value: person.voiceStyle ?? "", axis: .vertical) { set(person, .init(style: $0)) }
                .font(.system(size: 13).italic())
                .lineLimit(2...5)
                .padding(.horizontal, 14).padding(.vertical, 12)
                .background(RoundedRectangle(cornerRadius: 10).fill(SoundLook.stage))
                .id("style-\(person.characterId)")

            HStack(spacing: 8) {
                Button("Hear their lines") {
                    if let line = SoundDesk.lines(in: project, character: person.name).first {
                        desk.open(scene: line.sceneUUID, in: .read)
                    }
                }
                .disabled(lines == 0)
                Button("Character design") {
                    coordinator.surfaceMemory.designTab = "voice"
                    coordinator.selectCharacter(person)
                }
            }
            .buttonStyle(SoundButtonStyle())
            Text("These are \(person.name)'s settings from the character's Voice page; a change in either place is the same change. It is heard the next time one of \(person.name)'s lines is voiced.")
                .font(.system(size: 11)).foregroundColor(SoundLook.dim)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private func voiceRow(_ voice: String, person: Character, chosen: Bool, suggested: Bool) -> some View {
        let name = "audition:\(person.characterId):\(voice)"
        let making = desk.auditioning == name
        let isPlaying = desk.playing == name
        return HStack(spacing: 10) {
            Button {
                if isPlaying { desk.stop() } else { Task { await desk.audition(person, voice: voice, project: project) } }
            } label: {
                ZStack {
                    Circle().fill(chosen ? SoundLook.text : Color.clear)
                    Circle().stroke(Color.white.opacity(chosen ? 0 : 0.2), lineWidth: 1)
                    if making {
                        ProgressView().controlSize(.mini)
                    } else {
                        Image(systemName: isPlaying ? "stop.fill" : "play.fill").font(.system(size: 9))
                            .foregroundColor(chosen ? SoundLook.stage : SoundLook.text)
                    }
                }
                .frame(width: 26, height: 26)
            }
            .buttonStyle(.plain)
            .disabled(desk.isBusy && !making)
            .accessibilityLabel("Audition \(voice)")
            VStack(alignment: .leading, spacing: 1) {
                Text(voice).font(.system(size: 13, weight: chosen ? .semibold : .regular))
                Text(VoiceCasting.character[voice] ?? "").font(.system(size: 11)).foregroundColor(SoundLook.dim)
            }
            Spacer()
            if chosen {
                Text("Chosen").font(.system(size: 11, weight: .semibold)).foregroundColor(SoundLook.accent)
            } else if suggested {
                Text("Suggested").font(.system(size: 11)).foregroundColor(SoundLook.amber)
            }
        }
        .padding(.horizontal, 10).padding(.vertical, 8)
        .background(RoundedRectangle(cornerRadius: 10).fill(Color.white.opacity(chosen ? 0.08 : 0)))
        .contentShape(RoundedRectangle(cornerRadius: 10))
        .onTapGesture { set(person, .init(voice: voice)) }
        .help(chosen ? "\(voice) is \(person.name)'s voice" : "Click to give \(person.name) this voice")
        .accessibilityIdentifier("sound-voice-\(voice)")
    }

    // MARK: - An actor's recording as the voice (DC-0191)

    /// A recording of an actor speaking as this character's voice: every
    /// line voiced on this Mac copies it.
    @ViewBuilder
    private func actorsVoice(_ person: Character) -> some View {
        let recorded = VoiceChoice.isRecording(person)
        // A recording with its words is copied on every line; one without serves the voice changer alone (DC-0196).
        let copied = recorded && !(person.voiceReferenceText ?? "").isEmpty
        VStack(alignment: .leading, spacing: 8) {
            SoundLook.label("Actor's voice")
            if recordingDraft.isOpen {
                HStack(spacing: 10) {
                    Button { recordingDraft.togglePlay() } label: {
                        ZStack {
                            Circle().stroke(Color.white.opacity(0.2), lineWidth: 1)
                            Image(systemName: recordingDraft.isPlaying ? "stop.fill" : "play.fill").font(.system(size: 9))
                                .foregroundColor(SoundLook.text)
                        }
                        .frame(width: 26, height: 26)
                    }
                    .buttonStyle(.plain)
                    .help(recordingDraft.isPlaying ? "Stop" : "Play the part that is used")
                    VStack(alignment: .leading, spacing: 1) {
                        Text(recordingDraft.fileName).font(.system(size: 13, weight: .semibold)).lineLimit(1).truncationMode(.middle)
                        Text(recordingDraft.length).font(.system(size: 11).monospacedDigit()).foregroundColor(SoundLook.dim)
                    }
                    Spacer(minLength: 8)
                }
                TextField("The words spoken in the recording", text: $recordingDraft.words, axis: .vertical)
                    .textFieldStyle(.plain)
                    .font(.system(size: 13).italic())
                    .lineLimit(2...5)
                    .padding(.horizontal, 14).padding(.vertical, 12)
                    .background(RoundedRectangle(cornerRadius: 10).fill(SoundLook.stage))
                    .accessibilityIdentifier("sound-cast-recording-words")
                castNote(recordingDraft.guidance)
                if let caution = recordingDraft.caution { castWarning(caution) }
                HStack(spacing: 8) {
                    Button(recordingDraft.hasWords ? "Use this voice" : "Use without words") { useRecording(for: person) }
                        .buttonStyle(SoundButtonStyle(kind: .tinted))
                        .disabled(!recordingDraft.canUse)
                        .accessibilityIdentifier("sound-cast-recording-use")
                    Button("Cancel") { recordingDraft.cancel() }
                        .buttonStyle(SoundButtonStyle())
                }
            } else {
                if recorded {
                    HStack(spacing: 10) {
                        SoundPlayButton(desk: desk, path: person.voiceReference ?? "")
                            .help("Hear the recording \(person.name)'s voice is copied from")
                        VStack(alignment: .leading, spacing: 1) {
                            Text(person.voiceReferenceRecording ?? "").font(.system(size: 13, weight: .semibold))
                                .lineLimit(1).truncationMode(.middle)
                            if let words = person.voiceReferenceText, !words.isEmpty {
                                Text("“\(words)”").font(.system(size: 11).italic()).foregroundColor(SoundLook.dim).lineLimit(2)
                            } else {
                                Text("No words typed: for the voice changer only").font(.system(size: 11)).foregroundColor(SoundLook.dim)
                            }
                        }
                        Spacer(minLength: 8)
                    }
                    .accessibilityIdentifier("sound-cast-recording")
                } else {
                    castNote("Choose a recording of an actor speaking, 3 to 15 seconds. With its words typed, every line of \(person.name)'s voiced on this Mac copies that voice. With or without them, the voice changer can change takes already made into it.")
                }
                HStack(spacing: 8) {
                    Button {
                        desk.stop()
                        recordingDraft.choose(for: person.name)
                    } label: {
                        Label(recorded ? "Use another recording…" : "Use a recording…", systemImage: "waveform.badge.mic").lineLimit(1).fixedSize()
                    }
                    .buttonStyle(SoundButtonStyle())
                    .accessibilityIdentifier("sound-cast-recording-choose")
                    if recorded {
                        Button(copied ? "Stop copying" : "Stop using it") {
                            desk.stop()
                            desk.change { try VoiceChoice.letGo(of: person.characterId, in: &$0) }
                        }
                        .buttonStyle(SoundButtonStyle())
                        .help("\(person.name)'s voice is made from the description again. The recording stays in the project's files, and takes already changed stay as they are.")
                    }
                }
            }
            if let problem = recordingDraft.problem { castWarning(problem) }
            if recorded, !copied, !recordingDraft.isOpen {
                // DC-0196: which model can use a recording kept without its words.
                castNote(VoiceChoice.recordingUse(words: ""))
            }
            if copied || (recordingDraft.isOpen && recordingDraft.hasWords) {
                // What stands between the recording and a line spoken in it.
                if !SoundDesk.voicedOnThisMac {
                    castWarning("Dialogue is voiced by an online service, which cannot copy a voice. Set Dialogue Voices to On this Mac in Settings › AI Services to use the recording.")
                } else if !LocalVoiceEngine.shared.copiesVoices {
                    castWarning("\(LocalVoiceCatalog.qwenCopy.displayName) is not downloaded, so lines are still made from the description. Download it in Settings › AI Services, under On this Mac.")
                }
                if let note = VoiceChoice.scriptNote(for: person, in: project) { castWarning(note) }
                if recorded { castNote("Lines already voiced keep the voice they have. Voice them again to hear them in this one, or change the takes below.") }
            }
            if !recordingDraft.isOpen { changeTakes(person) }
        }
        .onChange(of: person.characterId) { _, _ in recordingDraft.cancel() }
    }

    // MARK: - The takes in the reference voice (DC-0196)

    /// What the counts below were made from: they are made again when any of it changes.
    private func changerKey(_ person: Character) -> String {
        let voiced = SoundDesk.lines(in: project, character: person.name, filter: .voiced).count
        return [person.characterId, person.voiceReference ?? "", person.voiceReferenceRecording ?? "",
                String(voiced), String(desk.soundRevision), desk.voiceChange == nil ? "idle" : "changing"].joined(separator: "|")
    }

    /// Changes this character's takes into their reference voice, and puts
    /// the takes from before back. Shown once the character has a voice to
    /// change to: a recording, or a voice chosen in Character design.
    @ViewBuilder
    private func changeTakes(_ person: Character) -> some View {
        if VoiceChoice.changerReference(for: person, projectFolder: folder) != nil {
            let running = desk.voiceChange.flatMap { $0.character == person.characterId ? $0 : nil }
            let takes = changerStanding.flatMap { $0.character == person.characterId ? $0.takes : nil }
            VStack(alignment: .leading, spacing: 8) {
                Rectangle().fill(SoundLook.hairline).frame(height: 1).padding(.vertical, 2)
                HStack(spacing: 6) {
                    Image(systemName: "person.wave.2").font(.system(size: 11)).foregroundColor(SoundLook.soft)
                    Text("Takes in this voice").font(.system(size: 12, weight: .semibold))
                    Spacer(minLength: 8)
                    if let takes, takes.voiced > 0 {
                        Text("\(takes.changed) of \(takes.voiced)").font(.system(size: 11).monospacedDigit()).foregroundColor(SoundLook.soft)
                            .accessibilityIdentifier("sound-cast-changed-count")
                    }
                }
                if let running {
                    ProgressView(value: Double(running.done), total: Double(max(1, running.all)))
                        .progressViewStyle(.linear).tint(SoundLook.accent)
                    HStack(spacing: 8) {
                        Text(running.stopping ? "Stopping after this take…"
                             : "Changing take \(min(running.done + 1, running.all)) of \(running.all)…")
                            .font(.system(size: 11).monospacedDigit()).foregroundColor(SoundLook.soft)
                        Spacer(minLength: 8)
                        Button("Stop") { desk.stopChangingVoice() }
                            .buttonStyle(SoundButtonStyle())
                            .disabled(running.stopping)
                            .help("The take in hand is finished; no other is started. Takes already changed stay changed.")
                    }
                    .accessibilityIdentifier("sound-cast-changing")
                } else if let status = changerStatus, !status.isSetUp {
                    castNote("The voice changer gives takes that are already made this voice: the same words and timing, in any language. It is not set up on this Mac. Download Seed-VC, or choose its folder, in Settings › AI Services, under On this Mac.")
                } else if let takes {
                    if takes.voiced == 0 {
                        castNote("None of \(person.name)'s lines has a take yet. Voice them first; the voice changer then gives the takes this voice.")
                    } else {
                        castNote(changerSummary(takes, name: person.name))
                        HStack(spacing: 8) {
                            if takes.toChange > 0 {
                                Button {
                                    Task { await desk.changeVoice(of: person, in: project) }
                                } label: {
                                    Label("Change \(takes.toChange) take\(takes.toChange == 1 ? "" : "s")", systemImage: "person.wave.2").lineLimit(1).fixedSize()
                                }
                                .buttonStyle(SoundButtonStyle(kind: .tinted))
                                .disabled(desk.isBusy)
                                .help("Changes \(person.name)'s \(takes.toChange == 1 ? "take" : "takes") into this voice, one after another: \(VoiceChanger.roughly(VoiceChanger.estimate(seconds: takes.secondsToChange, takes: takes.toChange, loaded: changerStatus?.loaded ?? false))). Each take as it is now is kept and can be put back.")
                                .accessibilityIdentifier("sound-cast-change-voice")
                            }
                            if takes.restorable > 0 {
                                Button("Put the originals back") { desk.restoreVoice(of: person, in: project) }
                                    .buttonStyle(SoundButtonStyle())
                                    .disabled(desk.isBusy)
                                    .help("Each changed line plays the take it had before again. The changed takes stay in the line's takes.")
                                    .accessibilityIdentifier("sound-cast-restore-voice")
                            }
                        }
                        if case .failed(let why)? = changerStatus?.state { castWarning("The last change failed: \(why)") }
                    }
                }
            }
            .task(id: changerKey(person)) {
                changerStatus = await VoiceChanger.shared.status()
                guard let folder else { return }
                let film = project
                let counted = await Task.detached(priority: .userInitiated) {
                    VoiceChangerTakes.standing(of: person, in: film, projectFolder: folder)
                }.value
                changerStanding = (person.characterId, counted)
            }
        }
    }

    /// One or two sentences: how many takes are in the voice, and what changing the rest costs.
    private func changerSummary(_ takes: VoiceChangerTakes.Standing, name: String) -> String {
        var words: [String] = []
        if takes.toChange == 0 {
            words.append(takes.voiced == 1 ? "\(name)'s one take is in this voice." : "All \(takes.voiced) of \(name)'s takes are in this voice.")
        } else {
            let time = VoiceChanger.roughly(VoiceChanger.estimate(seconds: takes.secondsToChange, takes: takes.toChange, loaded: changerStatus?.loaded ?? false))
            words.append("The voice changer gives \(name)'s \(takes.toChange == 1 ? "take" : "\(takes.toChange) takes") this voice: the same words and timing, in any language. It takes \(time), and each take as it is now is kept.")
        }
        if takes.changedEarlier > 0 {
            words.append("\(takes.changedEarlier) \(takes.changedEarlier == 1 ? "is" : "are") in the voice of an earlier recording.")
        }
        return words.joined(separator: " ")
    }

    private func castNote(_ words: String) -> some View {
        Text(words).font(.system(size: 11)).foregroundColor(SoundLook.dim)
            .fixedSize(horizontal: false, vertical: true)
    }

    private func castWarning(_ words: String) -> some View {
        Label(words, systemImage: "exclamationmark.triangle.fill")
            .font(.system(size: 11)).foregroundColor(SoundLook.amber)
            .fixedSize(horizontal: false, vertical: true)
    }

    private func useRecording(for person: Character) {
        guard let folder else {
            recordingDraft.problem = "Save the project first: the recording is kept in the project's folder."
            return
        }
        var changed = person
        guard recordingDraft.use(for: &changed, projectFolder: folder) else { return }
        desk.change { project in
            guard let index = project.characters.firstIndex(where: { $0.characterId == person.characterId }) else { return }
            project.characters[index].voiceReference = changed.voiceReference
            project.characters[index].voiceReferenceText = changed.voiceReferenceText
            project.characters[index].voiceReferenceDescription = changed.voiceReferenceDescription
            project.characters[index].voiceReferenceRecording = changed.voiceReferenceRecording
        }
    }

    // MARK: - Small rules

    private func set(_ person: Character, _ change: SoundDesk.VoiceChange) {
        desk.change { try SoundDesk.setVoice(change, of: person.characterId, in: &$0) }
    }

    private func parts(_ value: String?) -> [String] {
        (value ?? "").split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
    }

    private func has(_ word: String, in value: String?) -> Bool {
        parts(value).contains { $0.caseInsensitiveCompare(word) == .orderedSame }
    }

    private func toggled(_ word: String, in value: String?) -> String {
        var words = parts(value)
        if let index = words.firstIndex(where: { $0.caseInsensitiveCompare(word) == .orderedSame }) {
            words.remove(at: index)
        } else {
            words.append(word)
        }
        return words.joined(separator: ", ")
    }

    /// Chips that wrap onto as many rows as they need.
    private func flow<Item: Hashable, Cell: View>(_ items: [Item], @ViewBuilder cell: @escaping (Item) -> Cell) -> some View {
        SoundFlow(spacing: 6) { ForEach(items, id: \.self) { cell($0) } }
    }
}

/// Lays its children out left to right, wrapping to a new row when one is full.
struct SoundFlow: Layout {
    var spacing: CGFloat = 6

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let rows = arrange(subviews, width: proposal.width ?? .infinity)
        return CGSize(width: proposal.width ?? rows.width, height: rows.height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let rows = arrange(subviews, width: bounds.width)
        for (index, point) in rows.points.enumerated() {
            subviews[index].place(at: CGPoint(x: bounds.minX + point.x, y: bounds.minY + point.y), proposal: .unspecified)
        }
    }

    private func arrange(_ subviews: Subviews, width: CGFloat) -> (points: [CGPoint], width: CGFloat, height: CGFloat) {
        var points: [CGPoint] = []
        var x: CGFloat = 0, y: CGFloat = 0, rowHeight: CGFloat = 0, widest: CGFloat = 0
        for view in subviews {
            let size = view.sizeThatFits(.unspecified)
            if x > 0, x + size.width > width {
                x = 0
                y += rowHeight + spacing
                rowHeight = 0
            }
            points.append(CGPoint(x: x, y: y))
            x += size.width + spacing
            rowHeight = max(rowHeight, size.height)
            widest = max(widest, x - spacing)
        }
        return (points, widest, y + rowHeight)
    }
}
