//
//  ScenesListView.swift
//  DirectorsChair-Desktop
//
//  Phase 8E: Project Management
//  Scene card grid with detail page and connections
//

import SwiftUI
import DirectorsChairCore
import DirectorsChairViews

// MARK: - Scene Tab

enum SceneViewTab: String, CaseIterable {
    case scenes = "Scenes"
    case connections = "Connections"

    var icon: String {
        switch self {
        case .scenes: return "film.stack"
        case .connections: return "link"
        }
    }
}

struct ScenesListView: View {
    @EnvironmentObject var coordinator: AppCoordinator
    @EnvironmentObject var projectViewModel: ProjectViewModel
    /// N-047: what the timeline's playhead is over.
    private var playheadFollower: PlayheadFollower { coordinator.playheadFollower }
    /// The scene the playhead is in, ringed on the wall of scene cards.
    @State private var playheadSceneId: String?

    @State private var searchText = ""
    @State private var selectedSequenceFilter: String? = nil
    @State private var detailScene: DirectorsChairCore.Scene? = nil

    /// Scene tab state bridged to coordinator for navigation history
    private var selectedTab: SceneViewTab {
        get { SceneViewTab(rawValue: coordinator.selectedSceneTab) ?? .scenes }
        nonmutating set { coordinator.selectedSceneTab = newValue.rawValue }
    }

    var body: some View {
        VStack(spacing: 0) {
            // Only show tab picker when not in detail view
            if detailScene == nil {
                tabPicker
                Divider()
            }

            // Tab Content
            switch selectedTab {
            case .scenes:
                if let scene = detailScene {
                    SceneDetailView(
                        scene: scene,
                        characters: projectViewModel.characters,
                        projectBasePath: projectViewModel.projectPath?.deletingLastPathComponent(),
                        onBack: { detailScene = nil },
                        onOpenBubble: { s in
                            coordinator.selectScene(s)
                            coordinator.navigateTo(.bubble)
                        },
                        onOpenShotList: { s in
                            coordinator.selectScene(s)
                            coordinator.navigateTo(.shotList)
                        },
                        onSelectShot: { s, shot in
                            coordinator.selectScene(s)
                            coordinator.selectShot(shot)
                        },
                        onJumpShotToScript: { s, shot in
                            coordinator.selectScene(s)
                            coordinator.jumpToScriptForShot(shot, scene: s)
                        },
                        onImageGenerated: { relativePath in
                            updateSceneOverviewImage(scene, relativePath: relativePath)
                        },
                        onStoryboardGenerated: { relativePath in
                            updateSceneStoryboardImage(scene, relativePath: relativePath)
                        },
                        onPromptUsed: { prompt in
                            updateSceneOverviewPrompt(scene, prompt: prompt)
                        },
                        onSceneAboutChanged: { text in
                            updateSceneField(scene) { $0.sceneOverviewSummary = text }
                        },
                        onSceneDescriptionChanged: { text in
                            updateSceneField(scene) { $0.description = text }
                        },
                        onSceneNotesChanged: { text in
                            updateSceneField(scene) { $0.notes = text }
                        },
                        onSceneUpdated: { updated in
                            updateSceneField(scene) { $0 = updated }
                        }
                    )
                } else {
                    scenesGridContent
                }
            case .connections:
                connectionsContent
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color(nsColor: .textBackgroundColor))
        .onChange(of: coordinator.selectedScene) { _, newScene in
            // Sync detail view when scene selected from navigator
            if let newScene = newScene, selectedTab == .scenes {
                detailScene = newScene
            }
        }
        // N-047: the scene (and in Connections the line and the shot) the
        // timeline's playhead is over.
        .onPlayheadMoment { moment in followPlayhead(moment) }
        .onChange(of: coordinator.selectedView) { _, view in
            if view == .scenes { followPlayhead(playheadFollower.moment) }
        }
    }

    /// N-047: on the wall of cards the playhead's scene is ringed and
    /// brought into view (its page is not opened for you); on a scene's
    /// page the page becomes that scene's; in Connections the scene is
    /// shown with the line and the shot marked.
    private func followPlayhead(_ moment: PlayheadMoment) {
        guard coordinator.selectedView == .scenes, !PlayheadFollower.userIsTyping else { return }
        playheadSceneId = moment.sceneId
        guard let id = moment.sceneId,
              let scene = projectViewModel.allScenes.first(where: { $0.uuid == id }) else { return }
        switch selectedTab {
        case .scenes:
            if let open = detailScene, open.id != scene.id {
                detailScene = scene
                coordinator.selectScene(scene)
            }
        case .connections:
            if coordinator.selectedScene?.id != scene.id { coordinator.selectScene(scene) }
            if let item = moment.itemId, coordinator.connectionsHighlightItemId != item { coordinator.connectionsHighlightItemId = item }
            if let shot = moment.shotId, coordinator.connectionsHighlightShotId != shot { coordinator.connectionsHighlightShotId = shot }
        }
    }

    // MARK: - Tab Picker

    private var tabPicker: some View {
        HStack {
            ForEach(SceneViewTab.allCases, id: \.self) { tab in
                Button {
                    selectedTab = tab
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: tab.icon)
                        Text(tab.rawValue)
                    }
                    .font(.subheadline)
                    .fontWeight(selectedTab == tab ? .semibold : .regular)
                    .padding(.horizontal, 16)
                    .padding(.vertical, 10)
                    .background(selectedTab == tab ? Color.accentColor.opacity(0.1) : Color.clear)
                    .foregroundColor(selectedTab == tab ? .accentColor : .primary)
                }
                .buttonStyle(.plain)
                .overlay(alignment: .bottom) {
                    if selectedTab == tab {
                        Rectangle()
                            .fill(Color.accentColor)
                            .frame(height: 2)
                    }
                }
            }

            Spacer()
        }
        .padding(.horizontal)
        .background(Color(nsColor: .controlBackgroundColor))
    }

    // MARK: - Scenes Grid Content

    private var scenesGridContent: some View {
        VStack(spacing: 0) {
            // Toolbar
            ScenesToolbar(
                searchText: $searchText,
                selectedSequenceFilter: $selectedSequenceFilter,
                sequences: projectViewModel.sequences
            )

            Divider()

            // Scene Card Grid
            if filteredScenes.isEmpty {
                EmptySceneListView()
            } else {
                ScrollViewReader { wall in
                ScrollView {
                    LazyVGrid(
                        columns: [GridItem(.adaptive(minimum: 300), spacing: 16)],
                        spacing: 16
                    ) {
                        ForEach(filteredScenes) { scene in
                            SceneCardView(
                                scene: scene,
                                characters: projectViewModel.characters,
                                projectBasePath: projectViewModel.projectPath?.deletingLastPathComponent(),
                                onImageGenerated: { relativePath in
                                    updateSceneOverviewImage(scene, relativePath: relativePath)
                                },
                                onPromptUsed: { prompt in
                                    updateSceneOverviewPrompt(scene, prompt: prompt)
                                }
                            )
                            .contentShape(Rectangle())
                            // N-047: the scene the playhead is in.
                            .overlay(RoundedRectangle(cornerRadius: 12)
                                .stroke(Color.accentColor, lineWidth: scene.uuid == playheadSceneId ? 2 : 0)
                                .padding(-3)
                                .allowsHitTesting(false))
                            .id(scene.uuid)
                            .onTapGesture {
                                if NSEvent.modifierFlags.contains(.option) {
                                    coordinator.jumpToScriptElement(itemId: scene.id, itemType: "scene")
                                } else {
                                    detailScene = scene
                                    coordinator.selectScene(scene)
                                    // N-047: opening a scene moves the playhead to it.
                                    if playheadFollower.moment.sceneId != scene.uuid { playheadFollower.seek(toScene: scene.uuid) }
                                }
                            }
                        }
                    }
                    .padding(16)
                }
                .onChange(of: playheadSceneId) { _, id in
                    if let id { withAnimation(.easeInOut(duration: 0.25)) { wall.scrollTo(id, anchor: .center) } }
                }
                } // ScrollViewReader (N-047)
            }
        }
    }

    // MARK: - Connections Content

    private var connectionsContent: some View {
        VStack(spacing: 0) {
            // Connection view - uses coordinator.selectedScene from navigator panel
            if let scene = coordinator.selectedScene {
                SceneConnectionView(
                    dialogues: scene.dialogues,
                    actions: scene.actions,
                    narrations: scene.narrations,
                    shots: scene.shots,
                    characters: projectViewModel.characters,
                    projectBasePath: projectViewModel.projectPath?.deletingLastPathComponent(),
                    highlightShotId: $coordinator.connectionsHighlightShotId,
                    highlightScriptItemId: $coordinator.connectionsHighlightItemId,
                    onShotsChanged: { updatedShots in
                        updateShotsForScene(scene, updatedShots: updatedShots)
                    },
                    onShotDoubleClicked: { shot in
                        coordinator.selectShot(shot)
                    },
                    onScriptItemDoubleClicked: { scriptItem in
                        coordinator.selectScene(scene)
                        coordinator.highlightBubbleItem(
                            id: scriptItem.id,
                            type: scriptItem.itemType.rawValue.lowercased(),
                            sceneName: scene.name
                        )
                        coordinator.navigateTo(.bubble)
                    }
                )
                .id(scene.id)
            } else {
                // Prompt to select a scene from navigator
                VStack(spacing: 16) {
                    Image(systemName: "link.circle")
                        .font(.system(size: 48))
                        .foregroundColor(.secondary)

                    Text("Select a Scene")
                        .font(.title2)
                        .fontWeight(.semibold)

                    Text("Select a scene from the Navigator panel to manage shot connections")
                        .font(.body)
                        .foregroundColor(.secondary)
                        .multilineTextAlignment(.center)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .padding()
            }
        }
        .onAppear {
            // Auto-select first scene if none selected
            if coordinator.selectedScene == nil {
                coordinator.selectedScene = projectViewModel.allScenes.first
            }
            // DC-0092: reopen the scene page the user was reading.
            if detailScene == nil, let id = coordinator.surfaceMemory.sceneDetailId {
                detailScene = projectViewModel.allScenes.first { $0.id == id }
            }
        }
        .onChange(of: detailScene?.id) { _, newValue in
            coordinator.surfaceMemory.sceneDetailId = newValue
        }
    }

    // MARK: - Helpers

    private var filteredScenes: [DirectorsChairCore.Scene] {
        var scenes = projectViewModel.allScenes

        // Filter by sequence
        if let sequenceId = selectedSequenceFilter {
            scenes = scenes.filter { scene in
                projectViewModel.sequences.contains { sequence in
                    sequence.id == sequenceId && sequence.scenes.contains { $0.id == scene.id }
                }
            }
        }

        // Search filter
        if !searchText.isEmpty {
            scenes = scenes.filter { scene in
                scene.name.localizedCaseInsensitiveContains(searchText) ||
                scene.description.localizedCaseInsensitiveContains(searchText) ||
                scene.notes.localizedCaseInsensitiveContains(searchText)
            }
        }

        return scenes
    }

    private func updateSceneOverviewImage(_ scene: DirectorsChairCore.Scene, relativePath: String) {
        for seqIndex in projectViewModel.project.sequences.indices {
            if let sceneIndex = projectViewModel.project.sequences[seqIndex].scenes.firstIndex(where: { $0.id == scene.id }) {
                projectViewModel.project.sequences[seqIndex].scenes[sceneIndex].sceneOverviewImage = relativePath
                projectViewModel.isDirty = true

                // Update coordinator's scene reference so detail view also sees it
                coordinator.selectedScene = projectViewModel.project.sequences[seqIndex].scenes[sceneIndex]
                coordinator.notifyProjectChanged()

                // Force save to ensure persistence across navigation
                Task { await projectViewModel.forceSave() }
                return
            }
        }
    }

    private func updateSceneStoryboardImage(_ scene: DirectorsChairCore.Scene, relativePath: String) {
        for seqIndex in projectViewModel.project.sequences.indices {
            if let sceneIndex = projectViewModel.project.sequences[seqIndex].scenes.firstIndex(where: { $0.id == scene.id }) {
                projectViewModel.project.sequences[seqIndex].scenes[sceneIndex].sceneStoryboardImage = relativePath
                projectViewModel.isDirty = true

                // Detail view reads the scene from the coordinator — keep it seeing the sketch
                coordinator.selectedScene = projectViewModel.project.sequences[seqIndex].scenes[sceneIndex]
                coordinator.notifyProjectChanged()

                Task { await projectViewModel.forceSave() }
                return
            }
        }
    }

    private func updateSceneOverviewPrompt(_ scene: DirectorsChairCore.Scene, prompt: String) {
        for seqIndex in projectViewModel.project.sequences.indices {
            if let sceneIndex = projectViewModel.project.sequences[seqIndex].scenes.firstIndex(where: { $0.id == scene.id }) {
                projectViewModel.project.sequences[seqIndex].scenes[sceneIndex].sceneOverviewPrompt = prompt
                projectViewModel.isDirty = true
                Task { await projectViewModel.forceSave() }
                return
            }
        }
    }

    private func updateSceneField(_ scene: DirectorsChairCore.Scene, update: (inout DirectorsChairCore.Scene) -> Void) {
        for seqIndex in projectViewModel.project.sequences.indices {
            if let sceneIndex = projectViewModel.project.sequences[seqIndex].scenes.firstIndex(where: { $0.id == scene.id }) {
                update(&projectViewModel.project.sequences[seqIndex].scenes[sceneIndex])
                projectViewModel.isDirty = true
                return
            }
        }
    }

    private func updateShotsForScene(_ scene: DirectorsChairCore.Scene, updatedShots: [Shot]) {
        // Find and update the scene in the project
        for seqIndex in projectViewModel.project.sequences.indices {
            if let sceneIndex = projectViewModel.project.sequences[seqIndex].scenes.firstIndex(where: { $0.id == scene.id }) {
                projectViewModel.project.sequences[seqIndex].scenes[sceneIndex].shots = updatedShots
                projectViewModel.isDirty = true

                // Update the coordinator's selected scene reference
                coordinator.selectedScene = projectViewModel.project.sequences[seqIndex].scenes[sceneIndex]

                // Notify other views
                coordinator.notifyProjectChanged()
                return
            }
        }
    }
}

// MARK: - Scenes Toolbar

struct ScenesToolbar: View {
    @Binding var searchText: String
    @Binding var selectedSequenceFilter: String?
    let sequences: [DirectorsChairCore.Sequence]

    var body: some View {
        HStack(spacing: 12) {
            // Search field
            HStack {
                Image(systemName: "magnifyingglass")
                    .foregroundColor(.secondary)
                TextField("Search scenes...", text: $searchText)
                    .textFieldStyle(.plain)

                if !searchText.isEmpty {
                    Button(action: {
                        searchText = ""
                    }) {
                        Image(systemName: "xmark.circle.fill")
                            .foregroundColor(.secondary)
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(8)
            .background(Color(nsColor: .controlBackgroundColor))
            .cornerRadius(8)

            // Sequence filter
            Menu {
                Button("All Sequences") {
                    selectedSequenceFilter = nil
                }

                Divider()

                ForEach(sequences) { sequence in
                    Button(sequence.name) {
                        selectedSequenceFilter = sequence.id
                    }
                }
            } label: {
                HStack {
                    Text(selectedSequenceName)
                    Image(systemName: "chevron.down")
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 8)
                .background(Color(nsColor: .controlBackgroundColor))
                .cornerRadius(8)
            }
            .frame(width: 200)
        }
        .padding()
    }

    private var selectedSequenceName: String {
        if let id = selectedSequenceFilter,
           let sequence = sequences.first(where: { $0.id == id }) {
            return sequence.name
        }
        return "All Sequences"
    }
}

// MARK: - Empty State

struct EmptySceneListView: View {
    var body: some View {
        VStack(spacing: 16) {
            Image(systemName: "film.stack")
                .font(.system(size: 48))
                .foregroundColor(.secondary)

            Text("No Scenes")
                .font(.title2)
                .fontWeight(.semibold)

            Text("Scenes will appear here as you create them")
                .font(.body)
                .foregroundColor(.secondary)
                .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .padding()
    }
}

// MARK: - Preview

#Preview {
    ScenesListView()
        .environmentObject(AppCoordinator())
        .environmentObject(ProjectViewModel())
}
