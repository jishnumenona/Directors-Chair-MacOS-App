//
//  EditorContainer.swift
//  DirectorsChair-Desktop
//
//  DC-0137: hosts the Editor for the open project. The workspace (edit
//  session, preview, MCP server, Claude session) lives as long as the
//  project is open, not as long as the Editor is on screen — so an agent can
//  keep working, and a Claude Code session in Terminal can reach the Editor,
//  while the user is looking at another part of the app.
//

import SwiftUI
import DirectorsChairCore
import DirectorsChairServices
import DirectorsChairViews

/// Keeps one Editor workspace per open project folder.
@MainActor
final class EditorWorkspaceHolder: ObservableObject {
    static let shared = EditorWorkspaceHolder()

    @Published private(set) var workspace: EditorWorkspace?
    private var folder: URL?

    /// The workspace for a project folder, created on first use and replaced when the project changes.
    func workspace(for projectFolder: URL, projectName: String) -> EditorWorkspace {
        if let workspace, folder?.standardizedFileURL == projectFolder.standardizedFileURL { return workspace }
        workspace?.shutdown()
        let created = EditorWorkspace(projectFolder: projectFolder, projectName: projectName)
        workspace = created
        folder = projectFolder
        return created
    }

    /// Called when a project opens or closes, so the Editor's agent connection
    /// is up for the open project even before the Editor has been shown —
    /// a Claude Code session in Terminal can reach it straight away.
    func projectChanged(to projectFolder: URL?, name: String, project: (@MainActor () -> Project?)? = nil) {
        guard !TestMode.isTestHost else { return }
        guard let projectFolder else { shutdown(); return }
        // DC-0141: the agent can ask for the project's media to be read again (sources_rescan).
        let host = workspace(for: projectFolder, projectName: name).host
        host.currentProject = project
        // DC-0148: the agent's sound tools change the project through the app's bridge.
        host.sound = AppSoundBridge.shared
    }

    func shutdown() {
        workspace?.shutdown()
        workspace = nil
        folder = nil
    }
}

struct EditorContainer: View {
    @EnvironmentObject var projectViewModel: ProjectViewModel
    @EnvironmentObject var coordinator: AppCoordinator
    @Environment(\.openSettings) private var openSettings
    @ObservedObject private var holder = EditorWorkspaceHolder.shared

    var body: some View {
        if let folder = projectViewModel.projectPath?.deletingLastPathComponent() {
            let workspace = holder.workspace(for: folder, projectName: projectViewModel.project.name)
            EditorView(
                workspace: workspace,
                initialTab: EditorSection(rawValue: coordinator.surfaceMemory.editorTab ?? "") ?? .live,
                onOpenClaudeSettings: {
                    SoftwarePreferencesView.requestedSection = .claude
                    openSettings()
                    NotificationCenter.default.post(name: SoftwarePreferencesView.sectionRequested, object: nil)
                },
                onRescanProject: { Task { await workspace.rescan(project: projectViewModel.project) } },
                onTabChanged: { coordinator.surfaceMemory.editorTab = $0.rawValue }
            )
            .task(id: folder) {
                // First visit: bring in what the project already holds.
                if workspace.session.document.sources.isEmpty {
                    await workspace.rescan(project: projectViewModel.project)
                }
            }
        } else {
            ContentUnavailableView("Save the project first", systemImage: "scissors",
                                   description: Text("The Editor keeps its timeline inside the project folder."))
        }
    }
}
