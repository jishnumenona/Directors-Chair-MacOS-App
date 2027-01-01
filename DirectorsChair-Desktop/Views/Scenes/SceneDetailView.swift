//
//  SceneDetailView.swift
//  DirectorsChair-Desktop
//
//  Magazine-style scene detail with hero image, stats bar, and two-column layout
//

import SwiftUI
import DirectorsChairCore
import DirectorsChairViews
import DirectorsChairServices

struct SceneDetailView: View {
    let scene: DirectorsChairCore.Scene
    let characters: [Character]
    let projectBasePath: URL?
    let onBack: () -> Void
    let onOpenBubble: (DirectorsChairCore.Scene) -> Void
    let onOpenShotList: (DirectorsChairCore.Scene) -> Void
    var onSelectShot: ((DirectorsChairCore.Scene, Shot) -> Void)? = nil
    var onJumpShotToScript: ((DirectorsChairCore.Scene, Shot) -> Void)? = nil
    var onImageGenerated: ((String) -> Void)? = nil
    var onStoryboardGenerated: ((String) -> Void)? = nil
    var onPromptUsed: ((String) -> Void)? = nil
    var onSceneAboutChanged: ((String) -> Void)? = nil
    var onSceneDescriptionChanged: ((String) -> Void)? = nil
    var onSceneNotesChanged: ((String) -> Void)? = nil
    /// DC-0100: a pasted reference changed the scene (location / props / wardrobe).
    var onSceneUpdated: ((DirectorsChairCore.Scene) -> Void)? = nil
    @State var pendingLocationReplace: StoryReference?

    /// The board is read straight from the project so the links stay
    /// right as elements are pinned and unpinned.
    @EnvironmentObject var projectViewModel: ProjectViewModel

    @State var heroImage: NSImage?
    @State var isGeneratingImage = false
    @State var isHoveringHero = false
    @State var showingFullSize = false
    @State var showingPromptEditor = false
    @State var showingStudio = false
    @State var editablePrompt = ""
    @State var lastUsedPrompt = ""
    @State var allOverviewImages: [URL] = []
    @State var currentImageIndex: Int = -1

    // On-device storyboard sketch (DC-0064)
    @State var storyboardSketch: NSImage?
    @State var isSketchingStoryboard = false
    @State var storyboardEngineReady = false
    @State var storyboardErrorText: String?

    var parsed: (prefix: String?, location: String, time: String?) {
        SceneCardHelpers.parseSceneLocation(scene.location)
    }

    var duration: Double {
        SceneCardHelpers.estimateSceneDuration(scene: scene, wpm: FilmClock.wpm(of: projectViewModel.project),
                                               folder: projectBasePath)
    }

    // Inline about/description/notes editing (used by SceneDetailView+Cards)
    @State var editAbout: String = ""
    @State var editDescription: String = ""
    @State var editNotes: String = ""
    @State var aboutFieldsInitialized = false

    var body: some View {
        ScrollView {
            VStack(spacing: 0) {
                heroSection
                statsBar
                storyboardSection
                mainContent
            }
        }
        .background(Color(nsColor: .windowBackgroundColor))
        .safeAreaInset(edge: .top, spacing: 0) { backBar }
        .onAppear {
            loadHeroImage()
            lastUsedPrompt = scene.sceneOverviewPrompt ?? ""
            discoverOverviewImages()
        }
        .onChange(of: scene.id) { _ in
            heroImage = nil
            isGeneratingImage = false
            allOverviewImages = []
            currentImageIndex = -1
            loadHeroImage()
            lastUsedPrompt = scene.sceneOverviewPrompt ?? ""
            discoverOverviewImages()
            storyboardSketch = nil
            isSketchingStoryboard = false
            storyboardErrorText = nil
            loadStoryboardSketch()
        }
        .sheet(isPresented: $showingFullSize) {
            ScenePreviewFullSizeSheet(
                image: heroImage,
                sceneName: scene.name,
                isPresented: $showingFullSize,
                onDownload: { downloadImage() }
            )
        }
        .sheet(isPresented: $showingPromptEditor) {
            ScenePromptEditorSheet(
                prompt: $editablePrompt,
                isPresented: $showingPromptEditor,
                onGenerate: { prompt in
                    generateOverviewImage(with: prompt)
                }
            )
        }
        .sheet(isPresented: $showingStudio) {
            // DC-0112: the Studio is the one picture tool on every surface.
            ShotSketchStudio(
                characters: characters,
                locations: projectViewModel.project.locations,
                props: projectViewModel.project.props,
                shots: projectViewModel.allShots,
                title: "\(scene.name) preview",
                keepLabel: "scene preview",
                targetSize: .projectPreview,
                projectDirectory: projectBasePath,
                seedPrompt: lastUsedPrompt.isEmpty ? SceneCardHelpers.buildSceneOverviewPrompt(scene: scene) : lastUsedPrompt,
                currentPreviewPath: currentOverviewRelativePath(),
                documentURL: ShotSketchStudio.documentURL(
                    projectDirectory: projectBasePath,
                    subject: "scene-\(SceneCardHelpers.sanitizeFilename(scene.name))"),
                onKeep: { data in keepStudioResult(data) },
                onSketchSaved: { _ in })
        }
    }
}
