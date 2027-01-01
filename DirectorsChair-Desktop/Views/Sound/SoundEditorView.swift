//
//  SoundEditorView.swift
//  DirectorsChair-Desktop
//
//  DC-0154 (owner 2026-12-26): a sound opened on its own, to look at, play
//  and change — "like Audacity", laid out the way professional audio
//  editors are. The tools live in four places, each with one job:
//
//    the strip across the top   what the pointer does, history, edit,
//                               process (three short menus), view
//    the sound itself           drag to select, drag the corner handles
//                               to fade
//    beside the selection       the few actions that apply to it
//    the transport, fixed below play, loop, the time, and the selection's
//                               start, end and length as numbers
//
//  Every edit is a tested operation in Services (SoundEdit); nothing
//  changes the file until Save, and the first version is kept beside it.
//

import SwiftUI
import DirectorsChairCore
import DirectorsChairServices
import DirectorsChairViews

struct SoundEditorView: View {
    @ObservedObject var desk: SoundDeskModel
    @ObservedObject var editor: SoundEditorModel
    let project: Project

    init(desk: SoundDeskModel, editor: SoundEditorModel, project: Project, directing: Bool = false) {
        self.desk = desk
        self.editor = editor
        self.project = project
        _showDirect = State(initialValue: directing)
    }

    @State private var confirmClose = false
    @State private var showHistory = false
    @State private var showGain = false
    @State private var showRetime = false
    @State private var gainDraft = 3.0
    @State private var rateDraft = 1.0
    @State private var pitchDraft = 0.0
    /// While a corner handle is dragged: how far the fade reaches, in frames.
    @State private var fadeInReach: Int?
    @State private var fadeOutReach: Int?
    @State private var dragAnchor: Int?
    @State private var lastDrag: CGFloat = 0
    @State private var showKeys = false
    @State private var showDirect: Bool
    @State private var showTakes = false
    /// Where the waveform is in the window, for trackpad scrolling and pinching over it.
    @State private var waveFrame: CGRect = .zero
    @State private var eventMonitor: Any?

    private var tint: Color { SoundLook.tint(editor.target.tint) }
    private var sound: SoundBuffer { editor.sound }
    /// For a voice take: the line it is a take of, as it is in the project now.
    private var line: SoundDesk.Line? {
        editor.target.lineID.flatMap { id in SoundDesk.lines(in: project).first { $0.uuid == id } }
    }

    var body: some View {
        VStack(spacing: 0) {
            titleBar
            Rectangle().fill(SoundLook.hairline).frame(height: 1)
            strip
            Rectangle().fill(SoundLook.hairline).frame(height: 1)
            VStack(alignment: .leading, spacing: 0) {
                overview.padding(.leading, 92).padding(.trailing, 32)
                ruler.padding(.leading, 92).padding(.trailing, 32).padding(.top, 12)
                if let line {
                    SoundPerformanceLane(editor: editor, book: SoundDirector.book(of: line, folder: editor.folder), text: line.text)
                        .padding(.leading, 92).padding(.trailing, 32).padding(.top, 6)
                }
                HStack(spacing: 8) {
                    trackHeader
                    waveform
                    meter
                }
                .padding(.top, 5)
                if line != nil {
                    SoundWordsLane(editor: editor)
                        .padding(.leading, 92).padding(.trailing, 32).padding(.top, 6)
                }
                hints
            }
            .padding(.horizontal, 16)
            .padding(.top, 14)
            .frame(maxHeight: .infinity)
            if showDirect, let line {
                SoundDirectingDock(desk: desk, editor: editor, line: line)
            }
            Rectangle().fill(SoundLook.hairline).frame(height: 1)
            transport
        }
        .background(SoundLook.stage)
        .foregroundColor(SoundLook.text)
        .preferredColorScheme(.dark)
        .accessibilityIdentifier("sound-editor")
        .onAppear { watchTrackpad() }
        .onDisappear {
            editor.stop()
            if let eventMonitor { NSEvent.removeMonitor(eventMonitor) }
            eventMonitor = nil
        }
        .alert("Save the changes to this sound?", isPresented: $confirmClose) {
            Button("Save") { if save() { desk.closeEditor() } }
            Button("Discard", role: .destructive) { desk.closeEditor() }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("\(editor.editing.done.count) change\(editor.editing.done.count == 1 ? "" : "s") have not been saved. The sound as it first was is kept beside the file either way.")
        }
    }

    // MARK: - Title

    private var titleBar: some View {
        HStack(spacing: 12) {
            Button {
                if editor.editing.isChanged { confirmClose = true } else { desk.closeEditor() }
            } label: {
                Label("Sound", systemImage: "chevron.left").font(.system(size: 12, weight: .medium))
            }
            .buttonStyle(.plain)
            .foregroundColor(SoundLook.soft)
            .soundTip("Back to the Sound section (Esc, when nothing is selected)")
            .accessibilityIdentifier("sound-editor-back")
            Text(editor.target.title).font(.system(size: 14, weight: .bold)).lineLimit(1)
            Text(editor.target.subtitle).font(.system(size: 11)).foregroundColor(SoundLook.dim).lineLimit(1)
            Spacer()
            if let problem = editor.problem {
                Label(problem, systemImage: "exclamationmark.triangle.fill")
                    .font(.system(size: 11)).foregroundColor(SoundLook.amber).lineLimit(1)
                    .accessibilityIdentifier("sound-editor-problem")
            } else if editor.editing.isChanged {
                Text("Edited · not saved").font(.system(size: 11)).foregroundColor(SoundLook.amber)
            }
            if let line {
                Button { desk.showInBubble?(line) } label: { Label("Show in Bubble", systemImage: "bubble.left.and.bubble.right") }
                    .buttonStyle(SoundButtonStyle())
                    .soundTip("Show in Bubble: open this line on its bubble")
            }
            Button("Export a copy…") { editor.export() }.buttonStyle(SoundButtonStyle())
            Button("Save") { save() }
                .buttonStyle(SoundButtonStyle(kind: .solid))
                .disabled(!editor.editing.isChanged)
                .soundTip("Save (⌘S)")
                .accessibilityIdentifier("sound-editor-save")
        }
        .padding(.horizontal, 16)
        .frame(height: 46)
        .background(SoundLook.panel)
    }

    /// Writes the edit and points the project at it. False when it could not be written.
    @discardableResult
    private func save() -> Bool {
        do {
            // The take as it was before this edit is kept first, if it never was.
            if let line { try? SoundTakes.keepFirst(of: line, projectFolder: editor.folder) }
            // DC-0197: the take keeps its maker through an edit, marked as edited.
            var before: TakeMaker?
            if case .line(let id) = editor.target.kind {
                before = TakeMakers.standing(ofSoundAt: editor.target.path, line: id, projectFolder: editor.folder).maker
            }
            let path = try editor.save()
            let saved = editor.sound
            switch editor.target.kind {
            case .line(let id):
                let maker = TakeMakers.record(TakeMakers.edited(before), soundAt: path, line: id, projectFolder: editor.folder)
                desk.change { try SoundDesk.setTake(path, line: id, in: &$0) }
                // A take edited by hand is a take of its own: kept, and the one in use.
                if let line {
                    _ = try? SoundTakes.keep(editor.folder.appendingPathComponent(path), line: id, kind: "edited",
                                             direction: line.delivery, note: editor.editing.done.suffix(3).joined(separator: "; "),
                                             inUse: true, projectFolder: editor.folder, maker: maker)
                }
            case .track(let id):
                let samples = saved.outline(buckets: 2_048).map { max(abs($0.low), abs($0.high)) }
                desk.change { try SoundDesk.setMusicFile(path, seconds: saved.seconds, samples: samples, track: id, in: &$0) }
            case .note(let id):
                desk.change { try SoundDesk.updateNote(.init(file: path), note: id, in: &$0) }
            }
            desk.soundChanged(path)
            return true
        } catch {
            editor.problem = "The sound could not be saved: \(error.localizedDescription)"
            return false
        }
    }

    // MARK: - The tool strip

    private var strip: some View {
        HStack(spacing: 0) {
            group("Tool") {
                ForEach(SoundEditorTool.allCases) { tool in
                    stripButton(tool.symbol, tool.title, isOn: editor.tool == tool) { editor.tool = tool }
                }
            }
            group("History") {
                stripButton("arrow.uturn.backward", "Undo (⌘Z)", enabled: editor.editing.canUndo) { editor.undo() }
                stripButton("arrow.uturn.forward", "Redo (⇧⌘Z)", enabled: editor.editing.canRedo) { editor.redo() }
                stripButton("clock.arrow.circlepath", "What you have done", enabled: !editor.editing.done.isEmpty) { showHistory.toggle() }
                    .popover(isPresented: $showHistory, arrowEdge: .bottom) { history }
            }
            group("Edit") {
                stripButton("scissors", "Cut (⌘X)", enabled: editor.selection != nil) { editor.cut() }
                stripButton("doc.on.doc", "Copy (⌘C)", enabled: editor.selection != nil) { editor.copy() }
                stripButton("doc.on.clipboard", "Paste at the playhead, or over the selection (⌘V)", enabled: editor.clipboard != nil) { editor.paste() }
                stripButton("trash", "Delete the selection (Delete)", enabled: editor.selection != nil) { editor.deleteSelection() }
                Color.clear.frame(width: 8)
                stripButton("crop", "Keep only the selection (⌘T)", enabled: editor.selection != nil) {
                    if let chosen = editor.selection { editor.apply(.keep(chosen)); editor.selection = nil; editor.showAll() }
                }
                stripButton("speaker.slash", "Silence the selection (⌘L)", enabled: editor.selection != nil) {
                    if let chosen = editor.selection { editor.apply(.silence(chosen)) }
                }
            }
            group("Process") {
                Menu("Level") {
                    Button("Louder or quieter…") { showGain = true }
                    Button("Even out the level") { editor.apply(.normalize(peak: -1, editor.selection)) }
                    Divider()
                    Button("Fade in") { if let range = fadeRange(start: true) { editor.apply(.fadeIn(range)) } }
                    Button("Fade out") { if let range = fadeRange(start: false) { editor.apply(.fadeOut(range)) } }
                }
                .popover(isPresented: $showGain, arrowEdge: .bottom) { gainPanel }
                .fixedSize()
                .soundTip("Level: louder or quieter, even out, fades. They act on the selection, or on the whole sound when nothing is selected.")
                Menu("Time") {
                    Button("Speed and pitch…") { showRetime = true }
                    Button("Reverse") { editor.apply(.reverse(editor.selection)) }
                    Button("Add a half-second pause at the playhead") { editor.apply(.insertSilence(at: editor.playhead, seconds: 0.5)) }
                }
                .popover(isPresented: $showRetime, arrowEdge: .bottom) { retimePanel }
                .fixedSize()
                .soundTip("Time: speed and pitch, reverse, add a pause")
                Menu("Clean up") {
                    Button("Trim the silent ends") { editor.apply(.trimSilentEnds); editor.showAll() }
                    Button("Trim a voice take to its words") { editor.apply(.trimToSpeech); editor.showAll() }
                }
                .fixedSize()
                .soundTip("Clean up: trim the silence off both ends, or a voice take down to its words")
            }
            .menuStyle(.borderlessButton)
            .fixedSize()
            .frame(minWidth: 250, alignment: .leading)
            if let line {
                group("Direct") {
                    Button { showDirect.toggle() } label: {
                        Label("Direct with AI", systemImage: "wand.and.stars")
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundColor(showDirect ? SoundLook.onAccent : SoundLook.accent)
                            .padding(.horizontal, 10).frame(height: 30)
                            .background(RoundedRectangle(cornerRadius: 7).fill(showDirect ? SoundLook.accent : SoundLook.accent.opacity(0.14)))
                    }
                    .buttonStyle(.plain)
                    .soundTip("Direct with AI (D): select words, say how they should be spoken, hear three answers")
                    .accessibilityIdentifier("sound-direct-toggle")
                    stripButton("square.stack.3d.down.right", "Takes of this line (T)") { showTakes.toggle() }
                        .popover(isPresented: $showTakes, arrowEdge: .bottom) { SoundTakesList(desk: desk, editor: editor, line: line) }
                }
            }
            if editor.isWorking { ProgressView().controlSize(.small).padding(.leading, 12) }
            Spacer()
            group("View", last: true) {
                stripButton("minus.magnifyingglass", "Zoom out (⌘−)") { editor.zoom(by: 0.5) }
                stripButton("plus.magnifyingglass", "Zoom in (⌘+)") { editor.zoom(by: 2) }
                stripButton("arrow.left.and.right.square", "Fit the selection (⌘E)", enabled: editor.selection != nil) { editor.fitSelection() }
                stripButton("arrow.up.left.and.arrow.down.right", "Show the whole sound (⌘0)") { editor.showAll() }
                Color.clear.frame(width: 8)
                stripButton("keyboard", "Every shortcut (⌘/)") { showKeys.toggle() }
                    .popover(isPresented: $showKeys, arrowEdge: .bottom) { keysPanel }
            }
        }
        .padding(.horizontal, 12)
        .frame(height: 66)
        .background(Color(white: 0.09))
    }

    private func group<Content: View>(_ title: String, last: Bool = false, @ViewBuilder _ content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            HStack(spacing: 2) { content() }.frame(height: 30)
            Text(title.uppercased()).font(.system(size: 9, weight: .semibold)).tracking(1.3)
                .foregroundColor(Color(white: 0.56)).padding(.leading, 6)
        }
        .padding(.horizontal, 14)
        .overlay(alignment: last ? .leading : .trailing) { Rectangle().fill(Color.white.opacity(0.07)).frame(width: 1) }
    }

    private func stripButton(_ symbol: String, _ help: String, isOn: Bool = false, enabled: Bool = true,
                             action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 14))
                .foregroundColor(isOn ? SoundLook.onAccent : Color(white: 0.84))
                .frame(width: 34, height: 30)
                .background(RoundedRectangle(cornerRadius: 7).fill(isOn ? SoundLook.accent : Color.clear))
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(!enabled)
        .opacity(enabled ? 1 : 0.35)
        .soundTip(help)
        .accessibilityLabel(help)
    }

    /// A fade acts on the selection, or on the first or last half second.
    private func fadeRange(start: Bool) -> Range<Int>? {
        if let chosen = editor.selection { return chosen }
        let half = min(sound.frames, Int(sound.sampleRate * 0.5))
        guard half > 1 else { return nil }
        return start ? 0..<half : (sound.frames - half)..<sound.frames
    }

    private var history: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("What you have done").font(.system(size: 12, weight: .semibold))
            ForEach(Array(editor.editing.done.enumerated().reversed()), id: \.offset) { _, step in
                HStack(spacing: 8) {
                    Circle().fill(SoundLook.accent).frame(width: 6, height: 6)
                    Text(step).font(.system(size: 12))
                }
            }
            HStack(spacing: 8) {
                Circle().fill(Color.secondary.opacity(0.5)).frame(width: 6, height: 6)
                Text("Opened").font(.system(size: 12)).foregroundColor(.secondary)
            }
        }
        .padding(16)
        .frame(minWidth: 240, alignment: .leading)
    }

    private var gainPanel: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text(editor.selection == nil ? "The whole sound" : "The selection").font(.system(size: 12, weight: .semibold))
                Spacer()
                Text(String(format: "%+.1f dB", gainDraft)).font(.system(size: 12).monospacedDigit())
            }
            Slider(value: $gainDraft, in: -24...24, step: 0.5).accessibilityLabel("Louder or quieter")
            HStack {
                Text("Quieter").font(.system(size: 10)).foregroundColor(.secondary)
                Spacer()
                Text("Louder").font(.system(size: 10)).foregroundColor(.secondary)
            }
            Button("Apply") {
                editor.apply(.gain(decibels: gainDraft, editor.selection))
                showGain = false
            }
            .keyboardShortcut(.defaultAction)
            .disabled(gainDraft == 0)
        }
        .padding(16)
        .frame(width: 280)
    }

    private var retimePanel: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("Speed").font(.system(size: 12, weight: .semibold))
                Spacer()
                Text(String(format: "%.2f×", rateDraft)).font(.system(size: 12).monospacedDigit())
            }
            Slider(value: $rateDraft, in: 0.5...2, step: 0.05).accessibilityLabel("Speed")
            HStack {
                Text("Pitch").font(.system(size: 12, weight: .semibold))
                Spacer()
                Text(String(format: "%+.1f semitones", pitchDraft)).font(.system(size: 12).monospacedDigit())
            }
            Slider(value: $pitchDraft, in: -12...12, step: 0.5).accessibilityLabel("Pitch")
            Text("Changes the whole sound. Speed keeps the pitch; pitch keeps the speed.")
                .font(.system(size: 10)).foregroundColor(.secondary)
            Button("Apply") {
                editor.apply(.retime(rate: rateDraft, semitones: pitchDraft))
                editor.showAll()
                showRetime = false
                rateDraft = 1
                pitchDraft = 0
            }
            .keyboardShortcut(.defaultAction)
            .disabled(rateDraft == 1 && pitchDraft == 0)
        }
        .padding(16)
        .frame(width: 300)
    }

    // MARK: - Overview and ruler

    private var overview: some View {
        GeometryReader { space in
            let width = space.size.width
            let frames = max(1, sound.frames)
            ZStack(alignment: .topLeading) {
                Canvas { context, size in
                    let outline = sound.outline(buckets: max(1, Int(size.width / 3)))
                    for (index, bar) in outline.enumerated() {
                        let height = max(1.5, CGFloat(bar.high - bar.low) / 2 * size.height * 0.9)
                        let rect = CGRect(x: CGFloat(index) * 3, y: (size.height - height) / 2, width: 2, height: height)
                        context.fill(Path(roundedRect: rect, cornerRadius: 1), with: .color(tint.opacity(0.8)))
                    }
                }
                RoundedRectangle(cornerRadius: 7)
                    .fill(Color.white.opacity(0.06))
                    .overlay(RoundedRectangle(cornerRadius: 7).stroke(SoundLook.text, lineWidth: 1.5))
                    .frame(width: max(8, width * CGFloat(editor.view.count) / CGFloat(frames)))
                    .offset(x: width * CGFloat(editor.view.lowerBound) / CGFloat(frames))
            }
            .background(RoundedRectangle(cornerRadius: 7).fill(Color(white: 0.095)))
            .contentShape(Rectangle())
            .gesture(DragGesture(minimumDistance: 0).onChanged { drag in
                let centre = Int(Double(drag.location.x / max(1, width)) * Double(frames))
                editor.scroll(by: centre - editor.view.count / 2 - editor.view.lowerBound)
            })
            .soundTip("The whole sound. Drag to move what is shown below.")
        }
        .frame(height: 30)
    }

    private var ruler: some View {
        Canvas { context, size in
            let from = sound.time(of: editor.view.lowerBound), to = sound.time(of: editor.view.upperBound)
            let span = max(0.001, to - from)
            let step = [0.005, 0.01, 0.05, 0.1, 0.25, 0.5, 1, 2, 5, 10, 30, 60, 300].first { span / $0 <= 10 } ?? 600
            var mark = (from / step).rounded(.up) * step
            while mark <= to {
                let x = CGFloat((mark - from) / span) * size.width
                context.fill(Path(CGRect(x: x, y: size.height - 5, width: 1, height: 5)), with: .color(Color.white.opacity(0.25)))
                let text = Text(SoundEditorModel.clock(mark)).font(.system(size: 10).monospacedDigit()).foregroundColor(SoundLook.dim)
                context.draw(text, at: CGPoint(x: x + 4, y: 6), anchor: .leading)
                mark += step
            }
        }
        .frame(height: 18)
        .contentShape(Rectangle())
        .overlay {
            GeometryReader { space in
                Color.clear.contentShape(Rectangle())
                    .gesture(DragGesture(minimumDistance: 0).onChanged { drag in
                        let along = Double(max(0, min(space.size.width, drag.location.x))) / Double(max(1, space.size.width))
                        editor.seek(to: editor.view.lowerBound + Int(along * Double(editor.view.count)))
                    })
            }
        }
        .soundTip("Click or drag to move the playhead. A sound that is playing carries on from there.")
        .accessibilityHidden(true)
    }

    // MARK: - The sound

    private var trackHeader: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(kindName).font(.system(size: 11, weight: .semibold))
            Text("\(sound.channels.count == 1 ? "Mono" : sound.channels.count == 2 ? "Stereo" : "\(sound.channels.count) channels")\n\(Int(sound.sampleRate / 1000)) kHz")
                .font(.system(size: 9)).foregroundColor(SoundLook.dim).lineSpacing(2)
            Spacer()
            Text("PEAK").font(.system(size: 9, weight: .semibold)).tracking(1.2).foregroundColor(Color(white: 0.56))
            Text(String(format: "%.1f dB", SoundBuffer.decibels(sound.peak())))
                .font(.system(size: 12, weight: .semibold, design: .monospaced))
        }
        .padding(10)
        .frame(width: 84, alignment: .leading)
        .frame(maxHeight: .infinity, alignment: .topLeading)
        .background(RoundedRectangle(cornerRadius: 10).fill(Color(white: 0.095)))
    }

    private var kindName: String {
        switch editor.target.kind {
        case .line: return "Voice"
        case .track: return "Music"
        case .note: return "Sound"
        }
    }

    private var waveform: some View {
        GeometryReader { space in
            let size = space.size
            let perPoint = Double(max(1, editor.view.count)) / Double(max(1, size.width))
            let x: (Int) -> CGFloat = { CGFloat(Double($0 - editor.view.lowerBound) / perPoint) }
            let frame: (CGFloat) -> Int = { editor.view.lowerBound + Int(Double(max(0, min(size.width, $0))) * perPoint) }
            ZStack(alignment: .topLeading) {
                RoundedRectangle(cornerRadius: 12).fill(Color(white: 0.086))
                Rectangle().fill(Color.white.opacity(0.08)).frame(height: 1).offset(y: size.height / 2)
                if let chosen = editor.selection {
                    Rectangle().fill(SoundLook.accent.opacity(0.16))
                        .overlay(alignment: .leading) { Rectangle().fill(SoundLook.accent).frame(width: 2) }
                        .overlay(alignment: .trailing) { Rectangle().fill(SoundLook.accent).frame(width: 2) }
                        .frame(width: max(2, x(chosen.upperBound) - x(chosen.lowerBound)), height: size.height)
                        .offset(x: x(chosen.lowerBound))
                }
                Canvas { context, canvas in
                    let buckets = max(1, Int(canvas.width / 3))
                    let outline = sound.outline(editor.view, buckets: buckets)
                    let chosen = editor.selection
                    for (index, bar) in outline.enumerated() {
                        let at = editor.view.lowerBound + Int(Double(index) * 3 * perPoint)
                        let height = max(2, CGFloat(bar.high - bar.low) / 2 * canvas.height * 0.92)
                        let rect = CGRect(x: CGFloat(index) * 3, y: (canvas.height - height) / 2, width: 2, height: height)
                        let isChosen = chosen.map { $0.contains(at) } ?? false
                        context.fill(Path(roundedRect: rect, cornerRadius: 1), with: .color(isChosen ? SoundLook.text : tint))
                    }
                }
                .allowsHitTesting(false)
                fadeLines(size: size, x: x)
                // The playhead.
                if editor.view.contains(editor.playhead) || editor.playhead == editor.view.upperBound {
                    Rectangle().fill(SoundLook.text).frame(width: 2, height: size.height).offset(x: x(editor.playhead) - 1)
                        .allowsHitTesting(false)
                }
                Text("0 dB").font(.system(size: 9)).foregroundColor(SoundLook.dim).offset(x: 28, y: 12).allowsHitTesting(false)
                Text("−6").font(.system(size: 9)).foregroundColor(SoundLook.dim).offset(x: 8, y: size.height / 4).allowsHitTesting(false)
            }
            .contentShape(Rectangle())
            .gesture(pointer(frame: frame, perPoint: perPoint))
            .onAppear { waveFrame = space.frame(in: .global) }
            .onChange(of: space.frame(in: .global)) { _, frame in waveFrame = frame }
            .overlay(alignment: .topLeading) { fadeHandles(size: size, x: x, frame: frame) }
            .overlay(alignment: .bottomLeading) { selectionBar(size: size, x: x) }
            .clipShape(RoundedRectangle(cornerRadius: 12))
            .overlay(RoundedRectangle(cornerRadius: 12).stroke(Color.white.opacity(0.06), lineWidth: 1))
            .accessibilityLabel("Waveform")
            .accessibilityIdentifier("sound-editor-waveform")
        }
        .frame(maxHeight: .infinity)
    }

    /// What a drag on the sound does, by tool.
    private func pointer(frame: @escaping (CGFloat) -> Int, perPoint: Double) -> some Gesture {
        DragGesture(minimumDistance: 0)
            .onChanged { drag in
                switch editor.tool {
                case .select:
                    let anchor = dragAnchor ?? frame(drag.startLocation.x)
                    dragAnchor = anchor
                    if abs(drag.translation.width) > 3 {
                        let now = frame(drag.location.x)
                        editor.selection = min(anchor, now)..<max(anchor, now)
                    }
                case .move:
                    let moved = drag.translation.width - lastDrag
                    lastDrag = drag.translation.width
                    editor.scroll(by: -Int(Double(moved) * perPoint))
                case .zoom:
                    break
                }
            }
            .onEnded { drag in
                defer { dragAnchor = nil; lastDrag = 0 }
                switch editor.tool {
                case .select:
                    if abs(drag.translation.width) <= 3 {
                        editor.stop()
                        editor.selection = nil
                        editor.playhead = frame(drag.location.x)
                    }
                case .move:
                    break
                case .zoom:
                    editor.zoom(by: NSEvent.modifierFlags.contains(.option) ? 0.5 : 2, around: frame(drag.location.x))
                }
            }
    }

    /// The fade being dragged out from a corner, as an amber line.
    @ViewBuilder
    private func fadeLines(size: CGSize, x: @escaping (Int) -> CGFloat) -> some View {
        if let reach = fadeInReach {
            Path { path in
                path.move(to: CGPoint(x: x(0), y: size.height / 2))
                path.addLine(to: CGPoint(x: x(reach), y: 18))
            }
            .stroke(SoundLook.amber, style: StrokeStyle(lineWidth: 1.5, dash: [5, 4]))
            .allowsHitTesting(false)
        }
        if let reach = fadeOutReach {
            Path { path in
                path.move(to: CGPoint(x: x(reach), y: 18))
                path.addLine(to: CGPoint(x: x(sound.frames), y: size.height / 2))
            }
            .stroke(SoundLook.amber, style: StrokeStyle(lineWidth: 1.5, dash: [5, 4]))
            .allowsHitTesting(false)
        }
    }

    /// Two handles at the sound's own start and end: drag inward to fade.
    @ViewBuilder
    private func fadeHandles(size: CGSize, x: @escaping (Int) -> CGFloat, frame: @escaping (CGFloat) -> Int) -> some View {
        ZStack(alignment: .topLeading) {
            if editor.view.lowerBound == 0, sound.frames > 0 {
                handle("Drag right to fade in")
                    .offset(x: (fadeInReach.map(x) ?? 0) + 6, y: 12)
                    .gesture(DragGesture(minimumDistance: 1)
                        .onChanged { drag in fadeInReach = max(0, frame(drag.location.x)) }
                        .onEnded { _ in
                            if let reach = fadeInReach, reach > 1 { editor.apply(.fadeIn(0..<reach)) }
                            fadeInReach = nil
                        })
            }
            if editor.view.upperBound >= sound.frames, sound.frames > 0 {
                handle("Drag left to fade out")
                    .offset(x: (fadeOutReach.map(x) ?? size.width) - 18, y: 12)
                    .gesture(DragGesture(minimumDistance: 1)
                        .onChanged { drag in fadeOutReach = min(sound.frames, frame(drag.location.x)) }
                        .onEnded { _ in
                            if let reach = fadeOutReach, sound.frames - reach > 1 { editor.apply(.fadeOut(reach..<sound.frames)) }
                            fadeOutReach = nil
                        })
            }
        }
        .frame(width: size.width, height: 40, alignment: .topLeading)
    }

    private func handle(_ help: String) -> some View {
        RoundedRectangle(cornerRadius: 3).fill(SoundLook.amber)
            .frame(width: 12, height: 12)
            .contentShape(Rectangle().inset(by: -6))
            .soundTip(help)
            .accessibilityLabel(help)
    }

    /// The few actions that apply to the selection, right beside it.
    @ViewBuilder
    private func selectionBar(size: CGSize, x: @escaping (Int) -> CGFloat) -> some View {
        if let chosen = editor.selection {
            let left = min(max(8, x(chosen.lowerBound) + 8), max(8, size.width - (line == nil ? 330 : 470)))
            HStack(spacing: 4) {
                Text(String(format: "%.2f s", sound.time(of: chosen.count)))
                    .font(.system(size: 10).monospacedDigit()).foregroundColor(SoundLook.soft).padding(.horizontal, 4)
                Rectangle().fill(Color.white.opacity(0.14)).frame(width: 1, height: 18)
                barButton("minus", "Quieter by 1 dB") { editor.apply(.gain(decibels: -1, chosen)) }
                Text("Level").font(.system(size: 11, weight: .semibold))
                barButton("plus", "Louder by 1 dB") { editor.apply(.gain(decibels: 1, chosen)) }
                Rectangle().fill(Color.white.opacity(0.14)).frame(width: 1, height: 18)
                barButton("play.fill", "Play the selection (Space)") { editor.togglePlay() }
                barButton("speaker.slash", "Silence") { editor.apply(.silence(chosen)) }
                barButton("crop", "Keep only this") { editor.apply(.keep(chosen)); editor.selection = nil; editor.showAll() }
                barButton("trash", "Delete") { editor.deleteSelection() }
                if line != nil {
                    // On a voice take the selection can be directed: this is where the eye already is.
                    Rectangle().fill(Color.white.opacity(0.14)).frame(width: 1, height: 18)
                    Button { showDirect = true } label: {
                        Label("Direct with AI", systemImage: "wand.and.stars")
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundColor(SoundLook.onAccent)
                            .padding(.horizontal, 9).frame(height: 24)
                            .background(RoundedRectangle(cornerRadius: 7).fill(SoundLook.accent))
                    }
                    .buttonStyle(.plain)
                    .soundTip("Say how these words should be spoken and hear three answers (D)")
                    .accessibilityIdentifier("sound-direct-selection")
                }
            }
            .padding(.horizontal, 8).padding(.vertical, 5)
            .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 12))
            .overlay(RoundedRectangle(cornerRadius: 12).stroke(Color.white.opacity(0.14), lineWidth: 1))
            .offset(x: left, y: -14)
            .accessibilityIdentifier("sound-editor-selection-bar")
        }
    }

    private func barButton(_ symbol: String, _ help: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol).font(.system(size: 12)).frame(width: 28, height: 26).contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .soundTip(help)
        .accessibilityLabel(help)
    }

    private var meter: some View {
        GeometryReader { space in
            let level = CGFloat(min(1, max(0, (SoundBuffer.decibels(editor.meter) + 60) / 60)))
            ZStack(alignment: .bottom) {
                RoundedRectangle(cornerRadius: 3).fill(Color(white: 0.055))
                RoundedRectangle(cornerRadius: 3).fill(level > 0.97 ? SoundLook.amber : SoundLook.accent)
                    .frame(height: max(0, space.size.height * level))
            }
        }
        .padding(.horizontal, 5).padding(.vertical, 6)
        .frame(width: 24)
        .background(RoundedRectangle(cornerRadius: 8).fill(Color(white: 0.095)))
        .accessibilityLabel("Level meter")
    }

    private var hints: some View {
        HStack(spacing: 22) {
            Text(editor.tool == .select ? "Drag to select · click to place the playhead"
                 : editor.tool == .move ? "Drag to move along the sound" : "Click to zoom in · Option-click to zoom out")
            Text("Two fingers to move · pinch or ⌘-scroll to zoom · click the ruler to seek")
            Text("Space plays · every action has a key: ⌘/ lists them")
            Spacer()
        }
        .font(.system(size: 11))
        .foregroundColor(SoundLook.dim)
        .padding(.leading, 92)
        .padding(.vertical, 10)
    }

    // MARK: - Transport

    private var transport: some View {
        HStack(spacing: 18) {
            HStack(spacing: 2) {
                transportButton("backward.end.fill", "Go to the start") { editor.goToStart() }
                Button { editor.togglePlay() } label: {
                    Image(systemName: editor.isPlaying ? "pause.fill" : "play.fill")
                        .font(.system(size: 16)).foregroundColor(SoundLook.stage)
                        .frame(width: 44, height: 44).background(Circle().fill(SoundLook.text))
                }
                .buttonStyle(.plain)
                .padding(.horizontal, 4)
                .soundTip("Play the selection, or from the playhead (Space)")
                .accessibilityLabel(editor.isPlaying ? "Pause" : "Play")
                .accessibilityIdentifier("sound-editor-play")
                transportButton("stop.fill", "Stop") { editor.stop() }
                transportButton("forward.end.fill", "Go to the end") { editor.goToEnd() }
                Button { editor.loops.toggle() } label: {
                    Image(systemName: "repeat").font(.system(size: 14))
                        .foregroundColor(editor.loops ? SoundLook.onAccent : SoundLook.text)
                        .frame(width: 34, height: 34)
                        .background(RoundedRectangle(cornerRadius: 8).fill(editor.loops ? SoundLook.accent : Color.clear))
                }
                .buttonStyle(.plain)
                .padding(.leading, 6)
                .soundTip("Loop: play it round and round")
                .accessibilityLabel("Loop")
                .accessibilityAddTraits(editor.loops ? [.isSelected] : [])
            }
            Text(SoundEditorModel.clock(sound.time(of: editor.playhead)))
                .font(.system(size: 28, weight: .semibold, design: .monospaced))
                .padding(.horizontal, 16).padding(.vertical, 6)
                .background(RoundedRectangle(cornerRadius: 10).fill(Color(white: 0.055)))
                .overlay(RoundedRectangle(cornerRadius: 10).stroke(Color.white.opacity(0.1), lineWidth: 1))
                .accessibilityLabel("Time")
            HStack(spacing: 10) {
                timeField("Selection start", editor.selection.map { sound.time(of: $0.lowerBound) }) { seconds in
                    let end = editor.selection?.upperBound ?? sound.frames
                    editor.selection = sound.frame(at: seconds)..<max(sound.frame(at: seconds) + 1, end)
                }
                timeField("End", editor.selection.map { sound.time(of: $0.upperBound) }) { seconds in
                    let start = editor.selection?.lowerBound ?? 0
                    editor.selection = start..<max(start + 1, sound.frame(at: seconds))
                }
                timeField("Length", editor.selection.map { sound.time(of: $0.count) }) { seconds in
                    let start = editor.selection?.lowerBound ?? editor.playhead
                    editor.selection = start..<(start + max(1, Int(seconds * sound.sampleRate)))
                }
            }
            Spacer()
            Text("\(SoundEditorModel.clock(sound.seconds)) long\n\(SoundDesk.original(of: editor.target.path, projectFolder: editor.folder) == nil ? "Not edited before" : "The first version is kept")")
                .font(.system(size: 11).monospacedDigit()).foregroundColor(SoundLook.dim)
                .multilineTextAlignment(.trailing).lineSpacing(3)
        }
        .padding(.horizontal, 20)
        .frame(height: 78)
        .background(Color(white: 0.09))
    }

    private func transportButton(_ symbol: String, _ help: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol).font(.system(size: 14)).frame(width: 34, height: 34).contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .soundTip(help)
        .accessibilityLabel(help)
    }

    private func timeField(_ title: String, _ seconds: Double?, set: @escaping (Double) -> Void) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title.uppercased()).font(.system(size: 9, weight: .semibold)).tracking(1.2).foregroundColor(Color(white: 0.56))
            SoundCommitField(prompt: "–:––.–––", value: seconds.map(SoundEditorModel.clock) ?? "") { text in
                if let value = SoundEditorModel.seconds(text) { set(value) }
            }
            .font(.system(size: 13, weight: .semibold, design: .monospaced))
            .frame(width: 84)
            .padding(.horizontal, 8).padding(.vertical, 4)
            .background(RoundedRectangle(cornerRadius: 6).fill(Color(white: 0.055)))
            .overlay(RoundedRectangle(cornerRadius: 6).stroke(Color.white.opacity(0.1), lineWidth: 1))
            .accessibilityLabel(title)
            .id("\(title)-\(seconds ?? -1)")
        }
    }

    // MARK: - Keys and the trackpad

    /// One thing the editor can do from the keyboard.
    private struct Command: Identifiable {
        let group: String
        let title: String
        let shown: String
        let key: KeyEquivalent
        var modifiers: EventModifiers = []
        let run: () -> Void
        var id: String { group + title }
    }

    /// Every action, with its key. The keys the editor answers and the list
    /// shown by ⌘/ are both made from this, so they cannot differ.
    private var commands: [Command] {
        let step = 0.1
        return [
            Command(group: "Play", title: "Play or pause", shown: "Space", key: .space) { editor.togglePlay() },
            Command(group: "Play", title: "Loop on or off", shown: "L", key: "l") { editor.loops.toggle() },
            Command(group: "Play", title: "Go to the start", shown: "Home", key: .home) { editor.goToStart() },
            Command(group: "Play", title: "Go to the end", shown: "End", key: .end) { editor.goToEnd() },
            Command(group: "Play", title: "Step back a tenth of a second", shown: "←", key: .leftArrow) { editor.nudge(-step, extending: false) },
            Command(group: "Play", title: "Step forward a tenth of a second", shown: "→", key: .rightArrow) { editor.nudge(step, extending: false) },
            Command(group: "Play", title: "Step back a second", shown: "⌥←", key: .leftArrow, modifiers: .option) { editor.nudge(-1, extending: false) },
            Command(group: "Play", title: "Step forward a second", shown: "⌥→", key: .rightArrow, modifiers: .option) { editor.nudge(1, extending: false) },

            Command(group: "Select", title: "Select everything", shown: "⌘A", key: "a", modifiers: .command) { editor.selectAll() },
            Command(group: "Select", title: "Grow or shrink the selection to the left", shown: "⇧←", key: .leftArrow, modifiers: .shift) { editor.nudge(-step, extending: true) },
            Command(group: "Select", title: "Grow or shrink the selection to the right", shown: "⇧→", key: .rightArrow, modifiers: .shift) { editor.nudge(step, extending: true) },
            Command(group: "Select", title: "Select from the start to the playhead", shown: "⇧Home", key: .home, modifiers: .shift) { editor.selectToStart() },
            Command(group: "Select", title: "Select from the playhead to the end", shown: "⇧End", key: .end, modifiers: .shift) { editor.selectToEnd() },
            Command(group: "Select", title: "Select nothing, then go back to Sound", shown: "Esc", key: .escape) {
                if editor.selection != nil { editor.selection = nil } else if editor.editing.isChanged { confirmClose = true } else { desk.closeEditor() }
            },

            Command(group: "Edit", title: "Undo", shown: "⌘Z", key: "z", modifiers: .command) { editor.undo() },
            Command(group: "Edit", title: "Redo", shown: "⇧⌘Z", key: "z", modifiers: [.command, .shift]) { editor.redo() },
            Command(group: "Edit", title: "Cut", shown: "⌘X", key: "x", modifiers: .command) { editor.cut() },
            Command(group: "Edit", title: "Copy", shown: "⌘C", key: "c", modifiers: .command) { editor.copy() },
            Command(group: "Edit", title: "Paste", shown: "⌘V", key: "v", modifiers: .command) { editor.paste() },
            Command(group: "Edit", title: "Delete the selection", shown: "Delete", key: .delete) { editor.deleteSelection() },
            Command(group: "Edit", title: "Keep only the selection", shown: "⌘T", key: "t", modifiers: .command) {
                if let chosen = editor.selection { editor.apply(.keep(chosen)); editor.selection = nil; editor.showAll() }
            },
            Command(group: "Edit", title: "Silence the selection", shown: "⌘L", key: "l", modifiers: .command) {
                if let chosen = editor.selection { editor.apply(.silence(chosen)) }
            },
            Command(group: "Edit", title: "What you have done", shown: "⌥⌘Z", key: "z", modifiers: [.command, .option]) { showHistory.toggle() },

            Command(group: "Process", title: "Louder or quieter…", shown: "⌘G", key: "g", modifiers: .command) { showGain = true },
            Command(group: "Process", title: "Louder by 1 dB", shown: "⌘↑", key: .upArrow, modifiers: .command) { editor.apply(.gain(decibels: 1, editor.selection)) },
            Command(group: "Process", title: "Quieter by 1 dB", shown: "⌘↓", key: .downArrow, modifiers: .command) { editor.apply(.gain(decibels: -1, editor.selection)) },
            Command(group: "Process", title: "Even out the level", shown: "⇧⌘N", key: "n", modifiers: [.command, .shift]) { editor.apply(.normalize(peak: -1, editor.selection)) },
            Command(group: "Process", title: "Fade in", shown: "⌘[", key: "[", modifiers: .command) { if let range = fadeRange(start: true) { editor.apply(.fadeIn(range)) } },
            Command(group: "Process", title: "Fade out", shown: "⌘]", key: "]", modifiers: .command) { if let range = fadeRange(start: false) { editor.apply(.fadeOut(range)) } },
            Command(group: "Process", title: "Speed and pitch…", shown: "⌘R", key: "r", modifiers: .command) { showRetime = true },
            Command(group: "Process", title: "Reverse", shown: "⇧⌘R", key: "r", modifiers: [.command, .shift]) { editor.apply(.reverse(editor.selection)) },
            Command(group: "Process", title: "Add a half-second pause at the playhead", shown: "⌘I", key: "i", modifiers: .command) { editor.apply(.insertSilence(at: editor.playhead, seconds: 0.5)) },
            Command(group: "Process", title: "Trim the silent ends", shown: "⇧⌘T", key: "t", modifiers: [.command, .shift]) { editor.apply(.trimSilentEnds); editor.showAll() },
            Command(group: "Process", title: "Trim a voice take to its words", shown: "⌥⌘T", key: "t", modifiers: [.command, .option]) { editor.apply(.trimToSpeech); editor.showAll() },

            Command(group: "View", title: "Zoom in", shown: "⌘+", key: "=", modifiers: .command) { editor.zoom(by: 2, around: editor.playhead) },
            Command(group: "View", title: "Zoom out", shown: "⌘−", key: "-", modifiers: .command) { editor.zoom(by: 0.5, around: editor.playhead) },
            Command(group: "View", title: "Fit the selection", shown: "⌘E", key: "e", modifiers: .command) { editor.fitSelection() },
            Command(group: "View", title: "Show the whole sound", shown: "⌘0", key: "0", modifiers: .command) { editor.showAll() },
            Command(group: "View", title: "Move the view left", shown: "⌘←", key: .leftArrow, modifiers: .command) { editor.scroll(by: -editor.view.count / 2) },
            Command(group: "View", title: "Move the view right", shown: "⌘→", key: .rightArrow, modifiers: .command) { editor.scroll(by: editor.view.count / 2) },
            Command(group: "View", title: "Every shortcut", shown: "⌘/", key: "/", modifiers: .command) { showKeys.toggle() },

            Command(group: "Tool", title: "Select", shown: "S", key: "s") { editor.tool = .select },
            Command(group: "Tool", title: "Move the view", shown: "H", key: "h") { editor.tool = .move },
            Command(group: "Tool", title: "Zoom", shown: "Z", key: "z") { editor.tool = .zoom },

            Command(group: "Tool", title: "Direct this part (a voice take)", shown: "D", key: "d") { if line != nil { showDirect.toggle() } },
            Command(group: "Tool", title: "Takes of this line", shown: "T", key: "t") { if line != nil { showTakes.toggle() } },

            Command(group: "File", title: "Save", shown: "⌘S", key: "s", modifiers: .command) { if editor.editing.isChanged { save() } },
            Command(group: "File", title: "Export a copy…", shown: "⌥⌘E", key: "e", modifiers: [.command, .option]) { editor.export() },
        ]
    }

    /// Whether a key press is a command's key. Compared on the character
    /// typed and on the four modifier keys, nothing else: the arrow keys
    /// carry extra flags of their own.
    static func isPress(of key: KeyEquivalent, _ modifiers: EventModifiers, characters: String,
                        flags: NSEvent.ModifierFlags) -> Bool {
        var typed = characters.lowercased()
        if typed == "\u{7F}" { typed = "\u{8}" }   // the Delete key, as SwiftUI names it
        guard typed == String(key.character).lowercased() else { return false }
        return flags.contains(.command) == modifiers.contains(.command)
            && flags.contains(.shift) == modifiers.contains(.shift)
            && flags.contains(.option) == modifiers.contains(.option)
            && flags.contains(.control) == modifiers.contains(.control)
    }

    private var keysPanel: some View {
        let groups = ["Play", "Select", "Edit", "Process", "View", "Tool", "File"]
        return HStack(alignment: .top, spacing: 28) {
            ForEach([Array(groups.prefix(3)), Array(groups.suffix(4))], id: \.self) { column in
                VStack(alignment: .leading, spacing: 14) {
                    ForEach(column, id: \.self) { group in
                        VStack(alignment: .leading, spacing: 5) {
                            Text(group.uppercased()).font(.system(size: 9, weight: .semibold)).tracking(1.3).foregroundColor(.secondary)
                            ForEach(commands.filter { $0.group == group }) { command in
                                HStack(spacing: 12) {
                                    Text(command.title).font(.system(size: 12))
                                    Spacer(minLength: 12)
                                    Text(command.shown).font(.system(size: 11, weight: .semibold, design: .monospaced))
                                        .padding(.horizontal, 6).padding(.vertical, 2)
                                        .background(RoundedRectangle(cornerRadius: 5).fill(Color.secondary.opacity(0.18)))
                                }
                            }
                        }
                    }
                    if column.first == "Play" {
                        VStack(alignment: .leading, spacing: 5) {
                            Text("TRACKPAD AND MOUSE").font(.system(size: 9, weight: .semibold)).tracking(1.3).foregroundColor(.secondary)
                            ForEach(["Two fingers sideways (or the wheel): move along the sound",
                                     "Pinch, or ⌘ with scroll: zoom around the pointer",
                                     "Click the ruler: seek; drag it: scrub the playhead",
                                     "Drag on the sound: select; click: place the playhead",
                                     "Drag a corner handle: fade in or out"], id: \.self) {
                                Text($0).font(.system(size: 12))
                            }
                        }
                    }
                }
                .frame(width: 330, alignment: .leading)
            }
        }
        .padding(20)
    }

    /// Scrolling and pinching over the sound, the way a trackpad moves and
    /// zooms a waveform in any audio editor. SwiftUI hands a view no scroll
    /// events, so they are read from the window while the editor is open.
    private func watchTrackpad() {
        guard eventMonitor == nil else { return }
        eventMonitor = NSEvent.addLocalMonitorForEvents(matching: [.scrollWheel, .magnify, .keyDown]) { event in
            if event.type == .keyDown {
                // Keys are read here, before the app's menus and its own space-bar
                // handler, so every key in the list does what the list says while a
                // sound is open. Typing in a field, and keys pressed in a panel, are left alone.
                guard desk.editor === editor, event.window === NSApp.mainWindow,
                      !(event.window?.firstResponder is NSTextView),
                      let characters = event.charactersIgnoringModifiers,
                      let command = commands.first(where: {
                          Self.isPress(of: $0.key, $0.modifiers, characters: characters, flags: event.modifierFlags)
                      }) else { return event }
                command.run()
                return nil
            }
            guard let content = event.window?.contentView, waveFrame.width > 1 else { return event }
            let point = CGPoint(x: event.locationInWindow.x, y: content.bounds.height - event.locationInWindow.y)
            // The ruler and the whole-sound strip above the waveform answer too.
            guard waveFrame.insetBy(dx: 0, dy: -70).contains(point) else { return event }
            let perPoint = Double(max(1, editor.view.count)) / Double(waveFrame.width)
            let under = editor.view.lowerBound + Int(Double(max(0, min(waveFrame.width, point.x - waveFrame.minX))) * perPoint)
            if event.type == .magnify {
                editor.zoom(by: max(0.2, 1 + Double(event.magnification)), around: under)
                return nil
            }
            // A mouse wheel turns in lines, a trackpad in points.
            let scale: CGFloat = event.hasPreciseScrollingDeltas ? 1 : 12
            if event.modifierFlags.contains(.command) || event.modifierFlags.contains(.option) {
                editor.zoom(by: pow(1.01, Double(event.scrollingDeltaY * scale)), around: under)
            } else {
                let delta = abs(event.scrollingDeltaX) >= abs(event.scrollingDeltaY) ? event.scrollingDeltaX : event.scrollingDeltaY
                editor.scroll(by: -Int(Double(delta * scale) * perPoint))
            }
            return nil
        }
    }
}
