// DirectorsChairViews/Stage/StageScreen.swift
//
// DC-0180: the Stage screen, laid out as the approved mock-up
// (reports/3D Stage design 2026-12-29/stage-mockup): the shelf on the left,
// the 3D view in the middle with its looks, its views and the selection
// strip, and the written model, the check and the weight on the right.
//
// This first build is the viewer. The mock-up's ask bar, shot strip,
// stagings and through-the-camera picture belong to later builds and are
// not drawn here at all.
//
// The screen draws plain values (StageScreenState) and is handed the 3D
// view itself, so it is drawn in tests with a picture in its place.

import AppKit
import DirectorsChairServices
import SwiftUI
import UniformTypeIdentifiers

public struct StageScreen<Viewport: View>: View {
    private let state: StageScreenState
    private let actions: StageScreenActions
    private let viewport: Viewport

    @State private var sideOpen: Bool
    @State private var renaming: StageScreenState.ShelfItem?
    @State private var newName = ""
    @State private var removing: StageScreenState.ShelfItem?
    @State private var dropIsOver = false

    public init(state: StageScreenState, actions: StageScreenActions, @ViewBuilder viewport: () -> Viewport) {
        self.init(state: state, actions: actions, sideOpen: false, viewport: viewport)
    }

    /// - Parameter sideOpen: whether the side starts open in a window too narrow to give it a column.
    init(state: StageScreenState, actions: StageScreenActions, sideOpen: Bool, @ViewBuilder viewport: () -> Viewport) {
        self.state = state
        self.actions = actions
        self.viewport = viewport()
        _sideOpen = State(initialValue: sideOpen)
    }

    public var body: some View {
        GeometryReader { room in
            let columns = StageLayout.columns(width: room.size.width)
            Group {
                if state.hasProject {
                    HStack(spacing: 0) {
                        StageShelf(state: state, actions: actions,
                                   rename: { item in
                                       newName = item.name
                                       renaming = item
                                   },
                                   remove: { removing = $0 })
                            .frame(width: columns.shelf)
                        Rectangle().fill(STLook.line(0.1)).frame(width: 1)
                        middle(columns)
                            .frame(maxWidth: .infinity, maxHeight: .infinity)
                        if columns.sideHasColumn {
                            Rectangle().fill(STLook.line(0.1)).frame(width: 1)
                            StageSide(state: state, actions: actions)
                                .frame(width: columns.side)
                        }
                    }
                } else {
                    message(symbol: "folder", title: "Save the project first",
                            text: "A model is kept in the project's folder, so Stage needs the project to have one.")
                }
            }
            .frame(width: room.size.width, height: room.size.height)
        }
        .background(STLook.board)
        .foregroundColor(STLook.text)
        .overlay {
            if dropIsOver, state.hasProject {
                RoundedRectangle(cornerRadius: 10)
                    .stroke(STLook.accent, style: StrokeStyle(lineWidth: 2, dash: [8, 5]))
                    .padding(6)
                    .allowsHitTesting(false)
            }
        }
        .onDrop(of: [.fileURL], isTargeted: $dropIsOver) { providers in
            guard state.hasProject else { return false }
            StageScreen.files(from: providers) { urls in
                if !urls.isEmpty { actions.bringIn(urls) }
            }
            return true
        }
        .alert("Rename the model", isPresented: Binding(get: { renaming != nil }, set: { if !$0 { renaming = nil } })) {
            TextField("Name", text: $newName)
            Button("Rename") {
                if let item = renaming { actions.rename(item.id, newName) }
                renaming = nil
            }
            Button("Cancel", role: .cancel) { renaming = nil }
        }
        .confirmationDialog(removing.map { "Remove \($0.name) from the project?" } ?? "",
                            isPresented: Binding(get: { removing != nil }, set: { if !$0 { removing = nil } }),
                            titleVisibility: .visible) {
            Button("Remove", role: .destructive) {
                if let item = removing { actions.remove(item.id) }
                removing = nil
            }
            Button("Cancel", role: .cancel) { removing = nil }
        } message: {
            Text("Its files in the project are deleted. The file it came from is not touched.")
        }
        .preferredColorScheme(.dark)
        .accessibilityIdentifier("stage-view")
    }

    /// The files of a drop, in the order they were dropped, handed over once all are read.
    static func files(from providers: [NSItemProvider], then done: @escaping ([URL]) -> Void) {
        let group = DispatchGroup()
        var found = [URL?](repeating: nil, count: providers.count)
        let lock = NSLock()
        for (index, provider) in providers.enumerated() {
            group.enter()
            _ = provider.loadObject(ofClass: URL.self) { url, _ in
                lock.lock()
                found[index] = url
                lock.unlock()
                group.leave()
            }
        }
        group.notify(queue: .main) { done(found.compactMap { $0 }) }
    }

    // MARK: The middle

    @ViewBuilder
    private func middle(_ columns: StageLayout.Columns) -> some View {
        ZStack {
            STLook.view
            if !state.canDraw {
                message(symbol: "cube.transparent", title: "This Mac cannot draw the 3D view",
                        text: "Your models stay in the project, as you made them.")
            } else if state.isEmpty {
                invitation
            } else {
                viewport
                GeometryReader { room in
                    if StageLayout.showsPlan(view: state.view, hasModel: state.selected != nil, canDraw: state.canDraw,
                                             width: room.size.width) {
                        planFrame(in: room.size)
                    }
                }
                .allowsHitTesting(false)
                if state.selected == nil, state.busy == nil {
                    Text("Choose a model on the shelf")
                        .font(.system(size: 13))
                        .foregroundColor(STLook.dim)
                        .allowsHitTesting(false)
                }
            }
            top(columns, withChips: state.canDraw && !state.isEmpty)
            GeometryReader { room in
                // The busy capsule and the notice stand clear of the small plan in the corner.
                let plan = state.canDraw && !state.isEmpty
                    && StageLayout.showsPlan(view: state.view, hasModel: state.selected != nil, canDraw: true, width: room.size.width)
                VStack(spacing: 8) {
                    Spacer(minLength: 0)
                    if let busy = state.busy { busyCapsule(busy) }
                    if let notice = state.notice, state.busy == nil {
                        Text(notice)
                            .font(.system(size: 11.5))
                            .foregroundColor(STLook.soft)
                            .lineLimit(2)
                            .multilineTextAlignment(.center)
                            .padding(.horizontal, 10)
                            .padding(.vertical, 5)
                            .background(RoundedRectangle(cornerRadius: 12).fill(STLook.float))
                            .accessibilityIdentifier("stage-notice")
                    }
                }
                .padding(.bottom, 14)
                .padding(.trailing, 12 + coveredBySide(columns))
                .padding(.leading, plan ? StageRenderer.planInset(in: room.size).maxX + 12 : 12)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
            .allowsHitTesting(false)
        }
        .clipped()
        .overlay(alignment: .trailing) {
            if !columns.sideHasColumn, sideOpen {
                HStack(spacing: 0) {
                    Rectangle().fill(STLook.line(0.14)).frame(width: 1)
                    StageSide(state: state, actions: actions)
                        .frame(width: columns.side)
                }
                .overlay(alignment: .top) { Rectangle().fill(STLook.line(0.14)).frame(height: 1) }
                .padding(.top, 50)
                .transition(.move(edge: .trailing))
            }
        }
    }

    /// How much of the 3D view's right edge the side covers, when it is open over the view.
    private func coveredBySide(_ columns: StageLayout.Columns) -> CGFloat {
        !columns.sideHasColumn && sideOpen ? columns.side + 1 : 0
    }

    /// The hairline and the word around the small plan the renderer draws in the corner.
    private func planFrame(in size: CGSize) -> some View {
        let rect = StageRenderer.planInset(in: size)
        return RoundedRectangle(cornerRadius: 8)
            .stroke(STLook.line(0.22), lineWidth: 1)
            .overlay(alignment: .topLeading) {
                Text("Plan")
                    .font(.system(size: 11.5))
                    .foregroundColor(STLook.text)
                    .shadow(color: .black, radius: 1, y: 1)
                    .padding(.leading, 8)
                    .padding(.top, 6)
            }
            .frame(width: rect.width, height: rect.height)
            .position(x: rect.midX, y: rect.midY)
            .accessibilityHidden(true)
    }

    // MARK: Look, the selection strip, View

    private var lookChips: some View {
        STChips(label: "Look", choices: StageLook.allCases.map { .init(id: $0.rawValue, title: $0.title) },
                chosen: state.look.rawValue, identifier: "stage-look") { id in
            if let look = StageLook(rawValue: id) { actions.setLook(look) }
        }
    }

    private func viewChips(_ columns: StageLayout.Columns) -> some View {
        STChips(label: "View", choices: StageCamera.View.allCases.map { .init(id: $0.rawValue, title: $0.title) },
                chosen: state.view.rawValue, identifier: "stage-view") { id in
            if let view = StageCamera.View(rawValue: id) { actions.setView(view) }
        } trailing: {
            Rectangle().fill(STLook.line(0.14)).frame(width: 1, height: 16).padding(.horizontal, 3)
            iconButton("scope", help: "Show the whole model", identifier: "stage-reframe", isOn: false) { actions.reframe() }
            if !columns.sideHasColumn {
                iconButton("sidebar.right", help: sideOpen ? "Hide the model's details" : "Show the model's details",
                           identifier: "stage-side-toggle", isOn: sideOpen) {
                    withAnimation(.easeOut(duration: 0.16)) { sideOpen.toggle() }
                }
            }
        }
    }

    private func iconButton(_ symbol: String, help: String, identifier: String, isOn: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 12, weight: .medium))
                .foregroundColor(isOn ? STLook.accent : STLook.mid)
                .frame(width: 26, height: 22)
                .background(RoundedRectangle(cornerRadius: 6).fill(isOn ? STLook.accentSoft : Color.clear))
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help(help)
        .accessibilityLabel(help)
        .accessibilityIdentifier(identifier)
    }

    /// The name and real size of what is selected, with its few choices.
    @ViewBuilder
    private func strip(fixed: Bool) -> some View {
        if let selected = state.selected {
            HStack(spacing: 6) {
                if let part = state.selectedPart {
                    Text(part.name)
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundColor(STLook.text)
                        .lineLimit(1)
                        .truncationMode(.tail)
                        .padding(.horizontal, 4)
                    if !part.detail.isEmpty {
                        Text(part.detail)
                            .font(.system(size: 12))
                            .monospacedDigit()
                            .foregroundColor(STLook.soft)
                            .lineLimit(1)
                            .padding(.trailing, 4)
                    }
                    STPill(title: "Whole model", identifier: "stage-whole-model") { actions.selectPart(nil) }
                } else {
                    Text(selected.name)
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundColor(STLook.text)
                        .lineLimit(1)
                        .truncationMode(.tail)
                        .padding(.horizontal, 4)
                    if !selected.says.isEmpty {
                        Text(selected.says)
                            .font(.system(size: 12))
                            .monospacedDigit()
                            .foregroundColor(STLook.soft)
                            .lineLimit(1)
                            .padding(.trailing, 4)
                    }
                    ForEach(StageKind.allCases, id: \.self) { kind in
                        STPill(title: kind.title, isOn: kind == selected.kind, identifier: "stage-kind-\(kind.rawValue)") {
                            if kind != selected.kind { actions.setKind(selected.id, kind) }
                        }
                    }
                }
            }
            .fixedSize(horizontal: fixed, vertical: true)
            .padding(.horizontal, 8)
            .padding(.vertical, 6)
            .background(RoundedRectangle(cornerRadius: 10).fill(STLook.float))
            .overlay(RoundedRectangle(cornerRadius: 10).stroke(STLook.line(0.14), lineWidth: 1))
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("stage-strip")
        }
    }

    /// The chips and the strip over the top of the 3D view. On one line when they fit;
    /// otherwise the strip drops under the chips, and in a very narrow view each has its own line.
    private func top(_ columns: StageLayout.Columns, withChips: Bool) -> some View {
        let covered = coveredBySide(columns)
        return VStack(spacing: 8) {
            if withChips {
              ViewThatFits(in: .horizontal) {
                HStack(alignment: .top, spacing: 0) {
                    lookChips
                    Spacer(minLength: 10)
                    strip(fixed: true)
                    Spacer(minLength: 10)
                    viewChips(columns)
                }
                VStack(spacing: 8) {
                    HStack(alignment: .top, spacing: 0) {
                        lookChips
                        Spacer(minLength: 10)
                        viewChips(columns)
                    }
                    strip(fixed: true)
                        .padding(.trailing, covered)
                }
                VStack(alignment: .leading, spacing: 8) {
                    lookChips
                    viewChips(columns)
                    strip(fixed: false)
                        .padding(.trailing, covered)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
              }
            }
            if let problem = state.problem {
                problemBanner(problem)
                    .padding(.trailing, covered)
            }
            Spacer(minLength: 0)
        }
        .padding(12)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
    }

    private func problemBanner(_ problem: String) -> some View {
        HStack(alignment: .top, spacing: 10) {
            Text(problem)
                .font(.system(size: 12))
                .foregroundColor(STLook.bright)
                .fixedSize(horizontal: false, vertical: true)
                .textSelection(.enabled)
                .frame(maxWidth: .infinity, alignment: .leading)
            Button { actions.dismissProblem() } label: {
                Image(systemName: "xmark")
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundColor(STLook.mid)
                    .frame(width: 20, height: 20)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .help("Close this message")
            .accessibilityLabel("Close this message")
            .accessibilityIdentifier("stage-problem-close")
        }
        .padding(.leading, 12)
        .padding(.trailing, 6)
        .padding(.vertical, 8)
        .frame(maxWidth: 560)
        .background(RoundedRectangle(cornerRadius: 9).fill(Color(hex: "#241514").opacity(0.96)))
        .overlay(RoundedRectangle(cornerRadius: 9).stroke(STLook.red.opacity(0.55), lineWidth: 1))
        .accessibilityIdentifier("stage-problem")
    }

    private func busyCapsule(_ text: String) -> some View {
        HStack(spacing: 8) {
            ProgressView()
                .controlSize(.small)
                .scaleEffect(0.8)
                .frame(width: 14, height: 14)
            Text(text)
                .font(.system(size: 12, weight: .medium))
                .foregroundColor(STLook.bright)
                .lineLimit(1)
                .truncationMode(.middle)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 7)
        .background(Capsule().fill(Color(hex: "#232323").opacity(0.96)))
        .overlay(Capsule().stroke(STLook.line(0.14), lineWidth: 1))
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("stage-busy")
    }

    // MARK: When there is nothing to draw

    private var invitation: some View {
        VStack(spacing: 14) {
            Image(systemName: "cube")
                .font(.system(size: 34, weight: .ultraLight))
                .foregroundColor(STLook.dim)
            Text("The film's places, objects and people, in 3D at real size")
                .font(.system(size: 17, weight: .medium))
                .foregroundColor(STLook.text)
                .multilineTextAlignment(.center)
            Text("Bring in a model made in Blender or another 3D tool. It is kept with the project as you made it.")
                .font(.system(size: 12.5))
                .foregroundColor(STLook.soft)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
            Button { actions.chooseFiles() } label: {
                Text("Bring in a Model…")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundColor(STLook.board)
                    .padding(.horizontal, 16)
                    .padding(.vertical, 8)
                    .background(RoundedRectangle(cornerRadius: 8).fill(STLook.text))
                    .contentShape(RoundedRectangle(cornerRadius: 8))
            }
            .buttonStyle(.plain)
            .padding(.top, 4)
            .accessibilityIdentifier("stage-bring-in-first")
            Text("or drop a file here")
                .font(.system(size: 12))
                .foregroundColor(STLook.dim)
            Text(StageLayout.opensLine(readable: state.readable, hasBlender: state.hasBlender))
                .font(.system(size: 11))
                .foregroundColor(STLook.dim)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: 440)
        .padding(24)
    }

    private func message(symbol: String, title: String, text: String) -> some View {
        VStack(spacing: 10) {
            Image(systemName: symbol)
                .font(.system(size: 30, weight: .ultraLight))
                .foregroundColor(STLook.dim)
            Text(title)
                .font(.system(size: 16, weight: .medium))
                .foregroundColor(STLook.text)
            Text(text)
                .font(.system(size: 12.5))
                .foregroundColor(STLook.soft)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: 400)
        .padding(24)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}
