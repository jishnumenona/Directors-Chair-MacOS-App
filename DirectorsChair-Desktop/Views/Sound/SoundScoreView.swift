//
//  SoundScoreView.swift
//  DirectorsChair-Desktop
//
//  DC-0148: the Score — the film in time. Scene stills run left to right
//  over four lanes: voice, music, ambience, effects. A line with a take is
//  a waveform in its character's colour; anything written but not yet heard
//  is a dashed outline. The clock is Playback's, and so is the sound.
//

import SwiftUI
import UniformTypeIdentifiers
import DirectorsChairCore
import DirectorsChairServices
import DirectorsChairViews

struct SoundScoreView: View {
    @ObservedObject var desk: SoundDeskModel
    @ObservedObject var playback: PlaybackViewModel
    let project: Project
    let score: SoundScore

    private let headerWidth: CGFloat = 104
    private let rulerHeight: CGFloat = 24
    /// Room at the left of the film, so the playhead's label is whole at 0:00.
    private let inset: CGFloat = 30
    /// The lanes grow with the window: 1 at the smallest, up to 1.6.
    @State private var stretch: CGFloat = 1
    private var scenesHeight: CGFloat { 48 + 80 * stretch }
    private var clipHeight: CGFloat { 44 * stretch }
    private var voiceHeight: CGFloat { 116 * stretch }
    private var musicHeight: CGFloat { 104 * stretch }
    private var bedHeight: CGFloat { 70 * stretch }
    private var effectHeight: CGFloat { 70 * stretch }
    private static let baseHeight: CGFloat = 24 + 128 + 116 + 104 + 70 + 70 + 14

    private var folder: URL? { desk.bridge.projectFolder }
    private var lanesHeight: CGFloat { voiceHeight + musicHeight + bedHeight + effectHeight }

    var body: some View {
        if score.scenes.isEmpty {
            ContentUnavailableView("No scenes yet", systemImage: "film",
                                   description: Text("Write the script, and the film's sound appears here scene by scene."))
        } else {
            GeometryReader { whole in
            VStack(alignment: .leading, spacing: 0) {
                GeometryReader { space in
                    let width = max(CGFloat(score.span) * desk.zoom + inset + 40, space.size.width - headerWidth)
                    HStack(alignment: .top, spacing: 0) {
                        headers
                        ScrollViewReader { reader in
                            ScrollView(.horizontal, showsIndicators: true) {
                                film.frame(width: width, alignment: .topLeading)
                            }
                            .onAppear { reader.scrollTo(desk.sceneID, anchor: .leading) }
                            .onChange(of: desk.sceneID) { _, id in
                                withAnimation(.easeInOut(duration: 0.25)) { reader.scrollTo(id, anchor: .center) }
                            }
                        }
                    }
                }
                .frame(height: rulerHeight + scenesHeight + lanesHeight + 14)
                legend
                Spacer(minLength: 0)
            }
            .onAppear { fit(whole.size.height) }
            .onChange(of: whole.size.height) { _, height in fit(height) }
            }
        }
    }

    /// Lets the lanes use the height there is, leaving room for the legend and the transport.
    private func fit(_ height: CGFloat) {
        let room = height - 40 - 96
        stretch = min(1.3, max(1, (room - 86) / (Self.baseHeight - 86)))
    }

    // MARK: - Lane names

    private var headers: some View {
        VStack(alignment: .leading, spacing: 0) {
            Color.clear.frame(height: rulerHeight)
            header("Scenes", "\(score.scenes.count)", height: scenesHeight)
            header("Voice", "\(score.clips.filter { $0.line.hasTake }.count) of \(score.clips.count)", height: voiceHeight)
            header("Music", "\(project.soundtracks.count) track\(project.soundtracks.count == 1 ? "" : "s")", height: musicHeight) {
                Button {
                    desk.chooseSound { desk.addMusic($0) }
                } label: {
                    Label("Add", systemImage: "plus").font(.system(size: 10, weight: .medium))
                }
                .buttonStyle(.plain)
                .foregroundColor(SoundLook.soft)
                .help("Add a music file. It plays under the film from where it is placed.")
                .accessibilityIdentifier("sound-add-music")
            }
            header("Ambience", "\(score.beds.filter { $0.note.hasFile }.count) of \(score.beds.count)", height: bedHeight)
            header("Effects", "\(score.effects.filter { $0.note.hasFile }.count) of \(score.effects.count)", height: effectHeight)
        }
        .frame(width: headerWidth, alignment: .leading)
    }

    private func header(_ title: String, _ detail: String, height: CGFloat) -> some View {
        header(title, detail, height: height) { EmptyView() }
    }

    private func header<Extra: View>(_ title: String, _ detail: String, height: CGFloat,
                                     @ViewBuilder extra: () -> Extra) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            SoundLook.label(title)
            Text(detail).font(.system(size: 10).monospacedDigit()).foregroundColor(SoundLook.dim)
            extra()
        }
        .padding(.leading, 20)
        .padding(.top, 14)
        .frame(width: headerWidth, height: height, alignment: .topLeading)
        .overlay(alignment: .top) { Rectangle().fill(SoundLook.hairline).frame(height: 1) }
    }

    // MARK: - The film

    /// Scenes are laid out lazily, one column each, so a long film draws
    /// only what is on screen. Music tracks, the ruler and the playhead run
    /// across the columns on top.
    private var film: some View {
        ZStack(alignment: .topLeading) {
            LazyHStack(alignment: .top, spacing: 0) {
                ForEach(Array(score.scenes.enumerated()), id: \.element.id) { index, scene in
                    column(scene, index: index).id(scene.id)
                }
            }
            .padding(.top, rulerHeight)
            ruler
            tracks.offset(y: rulerHeight + scenesHeight + voiceHeight)
            playhead
        }
        .padding(.leading, inset)
    }

    private func column(_ scene: SoundScore.SceneSpan, index: Int) -> some View {
        let width = CGFloat(scene.duration) * desk.zoom
        let held = score.content[scene.id] ?? SoundScore.SceneContent()
        let selected = scene.id == desk.sceneID
        return VStack(alignment: .leading, spacing: 0) {
            tile(scene, index: index, width: width, selected: selected)
            VStack(alignment: .leading, spacing: 0) {
                lane(voiceHeight) { voice(held.clips, from: scene.start, length: scene.duration) }
                lane(musicHeight) { cues(held.musicCues, from: scene.start) }
                    .dropDestination(for: URL.self) { urls, _ in
                        guard let url = urls.first else { return false }
                        desk.addMusic(url)
                        return true
                    }
                lane(bedHeight) { beds(held.beds, from: scene.start) }
                lane(effectHeight) { effects(held.effects, from: scene.start) }
            }
            // The selected scene, as a soft column through every lane.
            .background(selected ? SoundLook.accent.opacity(0.05) : Color.clear)
        }
        .frame(width: width, alignment: .topLeading)
        // The scene's left edge, faint, so the eye can follow it down the lanes.
        .overlay(alignment: .bottomLeading) {
            Rectangle().fill(Color.white.opacity(0.06)).frame(width: 1, height: lanesHeight)
        }
    }

    private func lane<Content: View>(_ height: CGFloat, @ViewBuilder _ content: () -> Content) -> some View {
        ZStack(alignment: .topLeading) { content() }
            .frame(maxWidth: .infinity, minHeight: height, maxHeight: height, alignment: .topLeading)
            .overlay(alignment: .top) { Rectangle().fill(SoundLook.hairline).frame(height: 1) }
            .contentShape(Rectangle())
    }

    private var ruler: some View {
        let z = desk.zoom
        let step: Double = z >= 20 ? 10 : z >= 8 ? 30 : 60
        return Canvas { context, size in
            var mark = 0.0
            while CGFloat(mark) * z < size.width {
                let text = Text(SoundDesk.clock(mark)).font(.system(size: 9).monospacedDigit()).foregroundColor(SoundLook.dim)
                context.draw(text, at: CGPoint(x: CGFloat(mark) * z + 4, y: 12), anchor: .leading)
                mark += step
            }
        }
        .frame(width: CGFloat(score.span) * z + 40, height: rulerHeight)
        .contentShape(Rectangle())
        .gesture(DragGesture(minimumDistance: 0).onChanged { drag in
            desk.stop()
            playback.seekTo(time: max(0, drag.location.x / z))
        })
        .help("Click or drag to move the playhead")
        .accessibilityHidden(true)
    }

    private func tile(_ scene: SoundScore.SceneSpan, index: Int, width: CGFloat, selected: Bool) -> some View {
        let inner = max(26, width - 8)
        return Button {
            desk.sceneID = scene.id
            desk.selection = .scene(scene.id)
        } label: {
            VStack(alignment: .leading, spacing: 5) {
                SoundPicture(path: scene.still, folder: folder, maxPixel: 640) {
                    Color(hue: Double((index * 47) % 360) / 360, saturation: 0.28, brightness: 0.2)
                }
                .frame(width: inner, height: 80 * stretch)
                .clipShape(RoundedRectangle(cornerRadius: 8))
                .overlay(RoundedRectangle(cornerRadius: 8)
                    .stroke(selected ? SoundLook.accent : Color.white.opacity(0.08), lineWidth: selected ? 2 : 1))
                Text(scene.name)
                    .font(.system(size: 11, weight: selected ? .semibold : .regular))
                    .lineLimit(1)
                Text(scene.caption.isEmpty ? scene.sequence : scene.caption)
                    .font(.system(size: 10)).foregroundColor(SoundLook.dim).lineLimit(1)
            }
            .frame(width: inner, alignment: .leading)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .simultaneousGesture(TapGesture(count: 2).onEnded { desk.open(scene: scene.id, in: .read) })
        .help("\(scene.name). Double-click for its table read.")
        .padding(.leading, 4)
        .padding(.top, 6)
        .frame(width: width, height: scenesHeight, alignment: .topLeading)
    }

    // MARK: - Voice

    private func voice(_ clips: [SoundScore.Clip], from sceneStart: Double, length: Double) -> some View {
        let room = SoundScoreView.emotionRoom(of: clips, sceneEnd: sceneStart + length)
        return ForEach(clips) { clip in
            let line = clip.line
            let emotionWidth = CGFloat(room[line.uuid] ?? 0) * desk.zoom - 8
            let tint = SoundLook.tint(project.soundCharacter(named: line.character)?.color)
            let width = max(8, CGFloat(clip.duration) * desk.zoom - 3)
            let selected = desk.selection == .line(line.uuid)
            let reading = desk.readingLine == line.uuid
            ZStack {
                if desk.busyLines.contains(line.uuid) {
                    RoundedRectangle(cornerRadius: 9).fill(tint.opacity(0.12))
                    ProgressView().controlSize(.mini)
                } else if line.hasTake {
                    RoundedRectangle(cornerRadius: 9).fill(tint.opacity(selected || reading ? 0.34 : 0.2))
                    SoundWave(samples: desk.wave(line.take), color: tint, progress: reading ? desk.readProgress : nil)
                        .padding(.horizontal, 5).padding(.vertical, 7)
                } else {
                    RoundedRectangle(cornerRadius: 9)
                        .stroke(tint.opacity(0.8), style: StrokeStyle(lineWidth: 1, dash: [4, 3]))
                }
            }
            .frame(width: width, height: clipHeight)
            .overlay(RoundedRectangle(cornerRadius: 10).stroke(SoundLook.text, lineWidth: selected ? 2 : 0).padding(-2))
            .contentShape(Rectangle())
            .onTapGesture(count: 2) { desk.select(line: line); if line.hasTake { desk.edit(line: line, in: project) } }
            .onTapGesture { desk.select(line: line) }
            .contextMenu { SoundLineMenu(desk: desk, line: line, project: project) }
            .dropDestination(for: URL.self) { urls, _ in
                guard let url = urls.first else { return false }
                desk.useRecording(url, forLine: line.uuid)
                return true
            }
            // The line's emotion, over its clip, as far as the next line allows.
            .overlay(alignment: .topLeading) {
                if !line.emotion.isEmpty, emotionWidth >= 46 {
                    Text("(\(line.emotion))")
                        .font(.system(size: 10).italic())
                        .foregroundColor(tint.opacity(line.hasDirection ? 0.95 : 0.6))
                        .lineLimit(2).truncationMode(.tail)
                        .lineSpacing(-1)
                        .frame(width: emotionWidth, height: 28, alignment: .bottomLeading)
                        .fixedSize()
                        .offset(x: 2, y: -32)
                        .allowsHitTesting(false)
                        .accessibilityHidden(true)
                }
            }
            // DC-0197: who made the take, in a few letters under its clip, as far as the next line allows.
            .overlay(alignment: .bottomLeading) {
                if line.hasTake, !desk.busyLines.contains(line.uuid) {
                    SoundEngineMark(standing: desk.standing(of: line), width: emotionWidth + 2)
                        .offset(x: 2, y: 15)
                }
            }
            .help(line.emotion.isEmpty ? "\(line.character): \(line.text)" : "\(line.character) (\(line.emotion)): \(line.text)")
            .accessibilityLabel("\(line.character), \(line.hasTake ? "voiced" : "not voiced")\(line.emotion.isEmpty ? "" : ", \(line.emotion)"): \(line.text)")
            .offset(x: CGFloat(clip.start - sceneStart) * desk.zoom + 1, y: (voiceHeight - clipHeight) / 2)
        }
    }

    /// How many seconds each line's emotion may run: to the start of the
    /// next line, or the end of the scene for the last.
    static func emotionRoom(of clips: [SoundScore.Clip], sceneEnd: Double) -> [String: Double] {
        var room: [String: Double] = [:]
        for (index, clip) in clips.enumerated() {
            let next = index + 1 < clips.count ? clips[index + 1].start : max(sceneEnd, clip.start + clip.duration)
            room[clip.line.uuid] = max(0, next - clip.start)
        }
        return room
    }

    // MARK: - Music

    /// The music tracks, across the whole film.
    @ViewBuilder
    private var tracks: some View {
        if project.soundtracks.isEmpty && score.musicCues.isEmpty {
            Text("Drop a music file here, or use Add")
                .font(.system(size: 11)).foregroundColor(SoundLook.dim)
                .offset(x: 12, y: musicHeight / 2 - 8)
                .allowsHitTesting(false)
        }
        ForEach(Array(project.soundtracks.sorted { $0.sortOrder < $1.sortOrder }.enumerated()), id: \.element.id) { index, track in
            let tint = Color(hex: track.color)
            let selected = desk.selection == .track(track.id)
            VStack(alignment: .leading, spacing: 2) {
                Text("\(track.name) · \(SoundDesk.clock(track.duration))")
                    .font(.system(size: 10, weight: .medium)).lineLimit(1)
                    .foregroundColor(track.isMuted ? SoundLook.dim : SoundLook.text)
                SoundWave(samples: track.waveformSamples, color: tint)
                    .frame(height: 20)
                    .opacity(track.isMuted ? 0.35 : 1)
            }
            .padding(.horizontal, 8).padding(.vertical, 5)
            .frame(width: max(40, CGFloat(track.duration) * desk.zoom), height: 44, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: 9).fill(tint.opacity(0.16)))
            .overlay(RoundedRectangle(cornerRadius: 10).stroke(SoundLook.text, lineWidth: selected ? 2 : 0).padding(-2))
            .contentShape(Rectangle())
            .onTapGesture(count: 2) { desk.edit(track: track) }
            .onTapGesture { desk.selection = .track(track.id) }
            .help("\(track.name), from \(SoundDesk.clock(track.startTimeOffset))")
            .offset(x: CGFloat(track.startTimeOffset) * desk.zoom, y: index % 2 == 0 ? 6 : 54 * stretch)
        }
    }

    /// Where the script asks for music: a cue, waiting for a track.
    private func cues(_ cues: [SoundScore.Cue], from sceneStart: Double) -> some View {
        ForEach(cues) { cue in
            let selected = desk.selection == .note(cue.id)
            HStack(spacing: 5) {
                Image(systemName: "diamond.fill").font(.system(size: 7)).foregroundColor(SoundLook.amber)
                Text(cue.note.description).font(.system(size: 10)).lineLimit(1)
                    .foregroundColor(SoundLook.soft)
            }
            .padding(.horizontal, 8)
            .frame(maxWidth: 230, minHeight: 22, maxHeight: 22, alignment: .leading)
            .fixedSize(horizontal: true, vertical: false)
            .background(Capsule().fill(cue.note.hasFile ? SoundLook.amber.opacity(0.16) : SoundLook.stage))
            .overlay(Capsule().stroke(selected ? SoundLook.text : Color.white.opacity(cue.note.hasFile ? 0 : 0.3),
                                      style: StrokeStyle(lineWidth: selected ? 2 : 1, dash: cue.note.hasFile || selected ? [] : [4, 3])))
            .contentShape(Capsule())
            .onTapGesture(count: 2) { if cue.note.hasFile { desk.edit(note: cue.note) } }
            .onTapGesture { desk.selection = .note(cue.id); desk.sceneID = cue.note.sceneUUID }
            .noteDrop(desk, cue.note)
            .help("Music cue: \(cue.note.description)")
            .offset(x: CGFloat(cue.start - sceneStart) * desk.zoom + 2, y: musicHeight - 28)
        }
    }

    // MARK: - Ambience and effects

    private func beds(_ beds: [SoundScore.Cue], from sceneStart: Double) -> some View {
        // Two ambiences in one scene share its width, one under the other.
        ForEach(Array(beds.prefix(2).enumerated()), id: \.element.id) { row, cue in
            let selected = desk.selection == .note(cue.id)
            Text(cue.note.description)
                .font(.system(size: 10)).lineLimit(1)
                .foregroundColor(cue.note.hasFile ? Color(red: 0.81, green: 0.9, blue: 0.84) : SoundLook.dim)
                .padding(.horizontal, 10)
                .frame(width: max(30, CGFloat(cue.duration) * desk.zoom - 8), height: 24, alignment: .leading)
                .background(Capsule().fill(cue.note.hasFile ? SoundLook.bed : Color.clear))
                .overlay(Capsule().stroke(selected ? SoundLook.text : Color.white.opacity(cue.note.hasFile ? 0 : 0.3),
                                          style: StrokeStyle(lineWidth: selected ? 2 : 1, dash: cue.note.hasFile || selected ? [] : [4, 3])))
                .contentShape(Capsule())
                .onTapGesture(count: 2) { if cue.note.hasFile { desk.edit(note: cue.note) } }
                .onTapGesture { desk.selection = .note(cue.id); desk.sceneID = cue.note.sceneUUID }
                .noteDrop(desk, cue.note)
                .help("Ambience: \(cue.note.description)")
                .offset(x: CGFloat(cue.start - sceneStart) * desk.zoom + 4, y: (bedHeight - 54) / 2 + CGFloat(row) * 30)
        }
    }

    private func effects(_ effects: [SoundScore.Cue], from sceneStart: Double) -> some View {
        ForEach(Array(effects.enumerated()), id: \.element.id) { index, cue in
            let selected = desk.selection == .note(cue.id)
            HStack(spacing: 5) {
                ZStack {
                    if cue.note.hasFile {
                        Circle().fill(SoundLook.amber)
                    } else {
                        Circle().stroke(Color.white.opacity(0.45), style: StrokeStyle(lineWidth: 1, dash: [2, 2]))
                    }
                }
                .frame(width: 11, height: 11)
                Text(cue.note.description).font(.system(size: 10)).lineLimit(1)
                    .foregroundColor(selected ? SoundLook.text : SoundLook.dim)
            }
            .padding(.horizontal, 6)
            .frame(maxWidth: 170, minHeight: 22, maxHeight: 22, alignment: .leading)
            .fixedSize(horizontal: true, vertical: false)
            .background(Capsule().fill(selected ? Color.white.opacity(0.12) : Color.clear))
            .contentShape(Capsule())
            .onTapGesture(count: 2) { if cue.note.hasFile { desk.edit(note: cue.note) } }
            .onTapGesture { desk.selection = .note(cue.id); desk.sceneID = cue.note.sceneUUID }
            .noteDrop(desk, cue.note)
            .help("\(SoundDesk.kindName(cue.note.kind)): \(cue.note.description)")
            .offset(x: CGFloat(cue.start - sceneStart) * desk.zoom, y: index % 2 == 0 ? effectHeight / 2 - 25 : effectHeight / 2 + 3)
        }
    }

    // MARK: - Playhead and legend

    private var playhead: some View {
        let x = CGFloat(playback.currentTime) * desk.zoom
        return ZStack(alignment: .top) {
            Rectangle().fill(SoundLook.accent).frame(width: 2, height: scenesHeight + lanesHeight + 4)
                .offset(y: rulerHeight - 4)
            Text(SoundDesk.clock(Double(playback.currentTime)))
                .font(.system(size: 10, weight: .bold).monospacedDigit())
                .foregroundColor(SoundLook.onAccent)
                .padding(.horizontal, 7).frame(height: 18)
                .background(Capsule().fill(SoundLook.accent))
                .offset(y: 3)
        }
        .frame(width: 60)
        .offset(x: x - 30)
        .allowsHitTesting(false)
    }

    private var legend: some View {
        HStack(spacing: 20) {
            HStack(spacing: 7) {
                RoundedRectangle(cornerRadius: 4).fill(Color.white.opacity(0.3)).frame(width: 22, height: 12)
                Text("Heard")
            }
            HStack(spacing: 7) {
                RoundedRectangle(cornerRadius: 4).stroke(Color.white.opacity(0.45), style: StrokeStyle(lineWidth: 1, dash: [4, 3]))
                    .frame(width: 22, height: 12)
                Text("Written, not yet heard")
            }
            HStack(spacing: 7) {
                Image(systemName: "diamond.fill").font(.system(size: 8)).foregroundColor(SoundLook.amber)
                Text("Music cue from the script")
            }
            Text("Each colour is a character. Double-click a sound to open it. Drop a file on a dashed shape to fill it.")
            Spacer()
            Image(systemName: "minus.magnifyingglass")
            Slider(value: $desk.zoom, in: 4...48).frame(width: 110).controlSize(.mini)
                .accessibilityLabel("Zoom")
            Image(systemName: "plus.magnifyingglass")
        }
        .font(.system(size: 11))
        .foregroundColor(SoundLook.dim)
        .padding(.horizontal, 20)
        .padding(.top, 10)
    }
}

/// What can be done to a line: in the Score's right-click menu and the Table Read's.
struct SoundLineMenu: View {
    @ObservedObject var desk: SoundDeskModel
    let line: SoundDesk.Line
    let project: Project

    var body: some View {
        if line.hasTake {
            Button("Play") { desk.toggle(line.take) }
            Button("Open in the editor") { desk.edit(line: line, in: project) }
        }
        Button(line.hasTake ? "New take" : "Voice this line") { Task { await desk.voice([line]) } }
            .disabled(desk.isBusy)
        Button("Direct from the scene") { Task { await desk.direct([line], replacing: true) } }
            .disabled(desk.isBusy)
        Button("Use a File…") { desk.chooseFile(forLine: line.uuid) }
            .disabled(desk.isBusy)
        Button("Record a Take…") { desk.record(line: line, in: project) }
            .disabled(desk.isBusy)
        if line.hasTake {
            Button("Shape the Sound…") { desk.record(line: line, in: project, shaping: true) }
                .disabled(desk.isBusy)
        }
        Button("Show in Bubble") { desk.showInBubble?(line) }
        if line.hasTake {
            Divider()
            Button("Discard the take") { desk.change { try SoundDesk.clearTake(line: line.uuid, in: &$0) } }
        }
    }
}

extension View {
    /// A sound file dropped on a written sound becomes its sound.
    func noteDrop(_ desk: SoundDeskModel, _ note: SoundDesk.Note) -> some View {
        dropDestination(for: URL.self) { urls, _ in
            guard let url = urls.first else { return false }
            desk.attach(url, toNote: note.id)
            return true
        }
    }
}
