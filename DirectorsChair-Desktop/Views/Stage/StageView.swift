//
//  StageView.swift
//  DirectorsChair-Desktop
//
//  DC-0180: Stage, the 3D view. This file only joins the parts: the screen
//  is DirectorsChairViews' StageScreen, its model is DirectorsChairServices'
//  StageDesk, and the drawing is StageRenderer. The open project's folder
//  comes from the project view model; models are kept under assets/stage.
//

import AppKit
import DirectorsChairServices
import DirectorsChairViews
import SwiftUI
import UniformTypeIdentifiers

/// The one Stage model of the app. It outlives the view, so the open model and the
/// way it is turned are still there when the person comes back from another section.
@MainActor
enum StageHolder {
    static let desk = StageDesk(reader: StageLibrary.fileReader,
                                renderer: TestMode.isTestHost ? nil : StageRenderer(),
                                hasBlender: StageBlenderConverter.blenderApp() != nil,
                                readable: StageFileReader.readable)
}

struct StageView: View {
    @EnvironmentObject var projectViewModel: ProjectViewModel
    @ObservedObject private var desk = StageHolder.desk

    private var projectFolder: URL? { projectViewModel.projectPath?.deletingLastPathComponent() }

    var body: some View {
        StageScreen(state: desk.state, actions: actions) {
            if let renderer = desk.renderer {
                StageViewport(renderer: renderer) { place, aspect in
                    desk.pick(at: place, aspect: aspect)
                }
            }
        }
        .onAppear { desk.open(projectFolder: projectFolder) }
        .onChange(of: projectViewModel.projectPath) { _, _ in desk.open(projectFolder: projectFolder) }
    }

    private var actions: StageScreenActions {
        var actions = StageScreenActions()
        actions.showKind = { desk.showKind($0) }
        actions.select = { desk.select($0) }
        actions.selectPart = { desk.selectPart($0) }
        actions.setLook = { desk.setLook($0) }
        actions.setView = { desk.setView($0) }
        actions.reframe = { desk.reframe() }
        actions.chooseFiles = { chooseFiles() }
        actions.bringIn = { desk.bringIn($0) }
        actions.fix = { desk.fix($0) }
        actions.rename = { desk.rename($0, to: $1) }
        actions.setKind = { desk.setKind($0, $1) }
        actions.updateFromFile = { desk.updateFromFile($0) }
        actions.chooseUpdateFile = { chooseUpdateFile($0) }
        actions.showInFinder = { id in
            if let file = desk.keptFile(id) { NSWorkspace.shared.activateFileViewerSelecting([file]) }
        }
        actions.remove = { desk.remove($0) }
        actions.dismissProblem = { desk.dismissProblem() }
        return actions
    }

    /// A panel that offers the files Stage opens. A file ending macOS has no type for (.blend on a
    /// Mac without Blender) cannot be named to the panel, so then every file is offered and the
    /// model says which it cannot open.
    private func panel(message: String, prompt: String, many: Bool) -> NSOpenPanel {
        let panel = NSOpenPanel()
        let types = desk.state.readable.compactMap { UTType(filenameExtension: $0) }
        if types.count == desk.state.readable.count { panel.allowedContentTypes = types }
        panel.allowsMultipleSelection = many
        panel.canChooseDirectories = false
        panel.message = message
        panel.prompt = prompt
        return panel
    }

    private func chooseFiles() {
        let kind = desk.state.kind.title.lowercased()
        let panel = panel(message: "Choose a 3D model to bring into the project as a \(kind). It is copied into the project and kept as you made it.",
                          prompt: "Bring In", many: true)
        if panel.runModal() == .OK { desk.bringIn(panel.urls) }
    }

    private func chooseUpdateFile(_ id: String) {
        let panel = panel(message: "Choose the file to read this model from again. Its name, its kind and its place in the project stay.",
                          prompt: "Update", many: false)
        if let from = desk.sourceFile(id) { panel.directoryURL = from.deletingLastPathComponent() }
        if panel.runModal() == .OK, let url = panel.url { desk.updateFromFile(id, from: url) }
    }
}
