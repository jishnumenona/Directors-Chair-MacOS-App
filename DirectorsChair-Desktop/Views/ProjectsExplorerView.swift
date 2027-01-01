//
//  ProjectsExplorerView.swift
//  DirectorsChair-Desktop
//
//  Projects explorer view - displays all projects in ~/Directors Chair/
//  Allows browsing, opening, and creating projects
//

import SwiftUI
import UniformTypeIdentifiers
import DirectorsChairCore
import DirectorsChairServices

// MARK: - Project Info Model

/// Lightweight model for displaying project information in the explorer
struct ProjectInfo: Identifiable {
    let id: UUID
    let name: String
    let path: URL
    let lastModified: Date?
    let iconPath: URL?
    let sceneCount: Int
    let characterCount: Int
    let genre: String
    let status: String
    let tagline: String
    let projectType: String
    let posterPath: URL?
    let shotCount: Int
    let isExample: Bool
    /// The cloud project this folder is synced with, from its sync
    /// checkpoint; nil = only on this Mac.
    var cloudProjectID: String? = nil
    /// Made on this Mac while signed out, shown to the signed-in user too.
    var isSignedOutProject = false

    /// Display-friendly last modified string
    var lastModifiedString: String {
        guard let date = lastModified else { return "Unknown" }
        let formatter = RelativeDateTimeFormatter()
        formatter.unitsStyle = .abbreviated
        return formatter.localizedString(for: date, relativeTo: Date())
    }

    /// Color for the status badge
    var statusColor: Color {
        switch status.lowercased() {
        case "completed", "complete":
            return .green
        case "production":
            return .blue
        case "pre-production":
            return .orange
        case "post-production":
            return .purple
        case "analysis":
            return .cyan
        default:
            return .gray
        }
    }

    /// Initials from the project name for fallback display
    var initials: String {
        let words = name.split(separator: " ")
        if words.count >= 2 {
            return String(words[0].prefix(1) + words[1].prefix(1)).uppercased()
        }
        return String(name.prefix(2)).uppercased()
    }
}

// MARK: - Download State

enum ExampleDownloadState: Equatable {
    case notDownloaded
    case downloading
    case downloaded
    case failed(String)
}

// MARK: - Projects Explorer View

struct ProjectsExplorerView: View {
    @EnvironmentObject var projectViewModel: ProjectViewModel
    @EnvironmentObject var coordinator: AppCoordinator
    @EnvironmentObject var authManager: AuthManager
    @EnvironmentObject var cloudSyncManager: CloudSyncManager
    @EnvironmentObject var syncEngine: SyncEngine

    @State var projects: [ProjectInfo] = []
    @State var isLoading = true
    @State var showingNewProjectSheet = false
    @State var showingCloudPicker = false
    // DC-0144: cloud projects shown in the same grid.
    @State var cloudListings: [SyncEngine.CloudOrgListing] = []
    @State var cloudState: CloudShelfState = .signedOut
    @State var shelfFilter: ProjectShelfFilter = .all
    @State var busyCloudProjectID: String?
    @State var hoveredCloudProjectID: String?
    @State var newProjectName = ""
    @State var hoveredProjectId: UUID?
    @State var showingImportPicker = false
    @State var isImporting = false
    @State var importError: String?
    @State var showingImportError = false
    @State var importStats: ScreenplayImporter.ImportStats?
    @State var showingImportSuccess = false
    @StateObject var importProgress = ImportProgressTracker()

    // Example project state
    @State var exampleDownloadStates: [String: ExampleDownloadState] = [:]
    @State var showingExampleError = false
    @State var exampleErrorMessage = ""
    @State var hoveredExampleId: String?

    /// Project pending delete confirmation (right-click → Delete Project…)
    @State var projectPendingDelete: ProjectInfo?

    // Grid layout — wider for poster cards
    let columns = [
        GridItem(.adaptive(minimum: 260, maximum: 320), spacing: 20)
    ]

    /// Cloud projects that are not on this Mac yet.
    var cloudOnlyProjects: [CloudShelfEntry] {
        ProjectShelf.cloudOnly(cloudListings, onThisMac: Set(projects.compactMap(\.cloudProjectID)))
    }

    /// Examples that haven't been downloaded yet
    var uninstalledExamples: [ExampleProjectDefinition] {
        ExampleProjectManager.shared.examples.filter { example in
            !ExampleProjectManager.shared.isInstalled(example)
        }
    }

    var body: some View {
        ZStack {
            // Background
            Color(nsColor: .textBackgroundColor)
                .ignoresSafeArea()

            VStack(spacing: 0) {
                // Account status bar
                HStack(spacing: 12) {
                    Spacer()

                    // The pre-rewrite Gitea mirror sync: a second "Sync" with
                    // different rules (per-file last-writer-wins, full media
                    // re-upload per click) next to the real one. Hidden unless a
                    // hidden default asks for it (audit 2026-08-28).
                    if UserDefaults.standard.bool(forKey: "legacyGiteaSyncEnabled") {
                        SyncStatusView(syncManager: cloudSyncManager)
                    }
                    AccountMenuView()
                }
                .padding(.horizontal, 20)
                .padding(.vertical, 8)
                .background(Color(nsColor: .windowBackgroundColor).opacity(0.6))

                // Main content
                if isLoading {
                    Spacer()
                    ProgressView("Discovering projects...")
                    Spacer()
                } else if projects.isEmpty && cloudOnlyProjects.isEmpty {
                    emptyStateView
                } else {
                    projectsGridView
                }
            }

            if isImporting {
                Color.black.opacity(0.4)
                    .ignoresSafeArea()

                ImportProgressOverlay(progress: importProgress)
            }
        }
        .onAppear {
            syncUsernameAndDiscover()
        }
        .onChange(of: authManager.currentUser?.username) { _, newVal in
            NSLog("[ProjectsExplorer] .onChange fired -> %@", newVal ?? "nil")
            syncUsernameAndDiscover()
        }
        .task(id: authManager.isAuthenticated) { await loadCloudProjects() }
        .sheet(isPresented: $showingNewProjectSheet) {
            newProjectSheet
        }
        .sheet(isPresented: $showingCloudPicker) {
            CloudProjectPickerView(onProjectAdded: { discoverProjects() })
        }
        .fileImporter(
            isPresented: $showingImportPicker,
            allowedContentTypes: [.pdf],
            allowsMultipleSelection: false
        ) { result in
            handleImportResult(result)
        }
        .alert("Import Error", isPresented: $showingImportError) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(importError ?? "Unknown error")
        }
        .alert("Screenplay Imported", isPresented: $showingImportSuccess) {
            Button("OK", role: .cancel) {}
        } message: {
            if let stats = importStats {
                Text("Successfully imported \(stats.sceneCount) scenes, \(stats.shotCount) shots, \(stats.dialogueCount) dialogues, \(stats.actionCount) actions, \(stats.characterCount) characters, \(stats.propCount) props, and \(stats.locationCount) locations.")
            }
        }
        .alert("Download Error", isPresented: $showingExampleError) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(exampleErrorMessage)
        }
        .alert("Delete \u{201C}\(projectPendingDelete?.name ?? "")\u{201D}?",
               isPresented: Binding(get: { projectPendingDelete != nil },
                                    set: { if !$0 { projectPendingDelete = nil } })) {
            Button("Cancel", role: .cancel) { projectPendingDelete = nil }
            Button("Move to Trash", role: .destructive) {
                if let project = projectPendingDelete {
                    deleteProject(project)
                }
                projectPendingDelete = nil
            }
        } message: {
            Text("The project folder and all its scenes, shots, and media will be moved to the Trash. You can restore it from the Trash if needed.")
        }
    }
}
