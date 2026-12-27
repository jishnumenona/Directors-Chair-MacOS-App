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
    @State private var pinchBase: Int?

    private var tint: Color { SoundLook.tint(editor.target.tint) }
    private var sound: SoundBuffer { editor.sound }

    var body: some View {
        VStack(spacing: 0) {
            titleBar
            Rectangle().fill(SoundLook.hairline).frame(height: 1)
            strip
            Rectangle().fill(SoundLook.hairline).frame(height: 1)
            VStack(alignment: .leading, spacing: 0) {
                overview.padding(.leading, 92).padding(.trailing, 32)
                ruler.padding(.leading, 92).padding(.trailing, 32).padding(.top, 12)
                HStack(spacing: 8) {
                    trackHeader
                    waveform
                    meter
                }
                .padding(.top, 5)
                hints
            }
            .padding(.horizontal, 16)
            .padding(.top, 14)
            .frame(maxHeight: .infinity)
            Rectangle().fill(SoundLook.hairline).frame(height: 1)
            transport
        }
        .background(SoundLook.stage)
        .foregroundColor(SoundLook.text)
        .preferredColorScheme(.dark)
        .background(shortcuts)
        .accessibilityIdentifier("sound-editor")
        .onDisappear { editor.stop() }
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
            .keyboardShortcut(.escape, modifiers: [])
            .help("Back to the Sound section")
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
            Button("Export a copy…") { editor.export() }.buttonStyle(SoundButtonStyle())
            Button("Save") { save() }
                .buttonStyle(SoundButtonStyle(kind: .solid))
                .disabled(!editor.editing.isChanged)
                .keyboardShortcut("s", modifiers: .command)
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
            let path = try editor.save()
            let saved = editor.sound
            switch editor.target.kind {
            case .line(let id):
                desk.change { try SoundDesk.setTake(path, line: id, in: &$0) }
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
                stripButton("crop", "Keep only the selection", enabled: editor.selection != nil) {
                    if let chosen = editor.selection { editor.apply(.keep(chosen)); editor.selection = nil; editor.showAll() }
                }
                stripButton("speaker.slash", "Silence the selection", enabled: editor.selection != nil) {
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
                .help("Level: louder or quieter, even out, fades. They act on the selection, or on the whole sound when nothing is selected.")
                Menu("Time") {
                    Button("Speed and pitch…") { showRetime = true }
                    Button("Reverse") { editor.apply(.reverse(editor.selection)) }
                    Button("Add a half-second pause at the playhead") { editor.apply(.insertSilence(at: editor.playhead, seconds: 0.5)) }
                }
                .popover(isPresented: $showRetime, arrowEdge: .bottom) { retimePanel }
                .fixedSize()
                .help("Time: speed and pitch, reverse, add a pause")
                Menu("Clean up") {
                    Button("Trim the silent ends") { editor.apply(.trimSilentEnds); editor.showAll() }
                }
                .fixedSize()
                .help("Clean up: trim the silence off both ends")
            }
            .menuStyle(.borderlessButton)
            .fixedSize()
            .frame(minWidth: 250, alignment: .leading)
            if editor.isWorking { ProgressView().controlSize(.small).padding(.leading, 12) }
            Spacer()
            group("View", last: true) {
                stripButton("minus.magnifyingglass", "Zoom out") { editor.zoom(by: 0.5) }
                stripButton("plus.magnifyingglass", "Zoom in") { editor.zoom(by: 2) }
                stripButton("arrow.left.and.right.square", "Fit the selection", enabled: editor.selection != nil) { editor.fitSelection() }
                stripButton("arrow.up.left.and.arrow.down.right", "Show the whole sound") { editor.showAll() }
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
        .help(help)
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
            .help("The whole sound. Drag to move what is shown below.")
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
            .gesture(MagnifyGesture()
                .onChanged { pinch in
                    let base = pinchBase ?? editor.view.count
                    pinchBase = base
                    let wanted = Double(base) / max(0.05, Double(pinch.magnification))
                    editor.zoom(by: Double(editor.view.count) / max(64, wanted))
                }
                .onEnded { _ in pinchBase = nil })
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
            .help(help)
            .accessibilityLabel(help)
    }

    /// The few actions that apply to the selection, right beside it.
    @ViewBuilder
    private func selectionBar(size: CGSize, x: @escaping (Int) -> CGFloat) -> some View {
        if let chosen = editor.selection {
            let left = min(max(8, x(chosen.lowerBound) + 8), max(8, size.width - 330))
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
        .help(help)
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
            Text("Pinch to zoom · drag the strip above to move")
            Text("Space plays · ⌘X ⌘C ⌘V · Delete removes · ⌘Z undoes")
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
                .keyboardShortcut(.space, modifiers: [])
                .padding(.horizontal, 4)
                .help("Play the selection, or from the playhead (Space)")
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
                .help("Loop: play it round and round")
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
        .help(help)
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

    // MARK: - Keys

    /// The keys an editor answers to, as buttons no one sees.
    private var shortcuts: some View {
        ZStack {
            Button("") { editor.undo() }.keyboardShortcut("z", modifiers: .command)
            Button("") { editor.redo() }.keyboardShortcut("z", modifiers: [.command, .shift])
            Button("") { editor.cut() }.keyboardShortcut("x", modifiers: .command)
            Button("") { editor.copy() }.keyboardShortcut("c", modifiers: .command)
            Button("") { editor.paste() }.keyboardShortcut("v", modifiers: .command)
            Button("") { editor.selectAll() }.keyboardShortcut("a", modifiers: .command)
            Button("") { editor.deleteSelection() }.keyboardShortcut(.delete, modifiers: [])
            ForEach(SoundEditorTool.allCases) { tool in
                Button("") { editor.tool = tool }.keyboardShortcut(tool.key, modifiers: [])
            }
        }
        .opacity(0)
        .frame(width: 0, height: 0)
        .accessibilityHidden(true)
    }
}
