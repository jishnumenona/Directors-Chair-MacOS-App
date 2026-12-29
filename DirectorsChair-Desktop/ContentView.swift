//
//  ContentView.swift
//  DirectorsChair-Desktop
//
//  Phase 8: Main App Integration
//  Main window layout with navigation
//

import SwiftUI
import AppKit
import AVFoundation
import UniformTypeIdentifiers
import DirectorsChairCore
import DirectorsChairViews
import DirectorsChairProduction
import DirectorsChairServices

extension Notification.Name {
    static let toggleShotVideoPlayback = Notification.Name("toggleShotVideoPlayback")
}

struct ContentView: View {
    /// WS6.5 — app-wide error funnel (service failures surface here).
    @ObservedObject private var errorPresenter = ErrorPresenter.shared

    private var errorPresenterBinding: Binding<PresentedError?> {
        Binding(get: { errorPresenter.currentError },
                set: { errorPresenter.currentError = $0 })
    }

    @EnvironmentObject var coordinator: AppCoordinator
    @EnvironmentObject var projectViewModel: ProjectViewModel
    @StateObject private var timelineViewModel = TimelineViewModel()
    @StateObject private var captureService = LiveCaptureService()
    @EnvironmentObject var onboardingState: OnboardingState
    @EnvironmentObject var tourManager: GuidedTourManager
    @EnvironmentObject var authManager: AuthManager

    @State private var showLoginSuccess = false
    @State private var loginSuccessUsername = ""
    @State private var spaceBarMonitor: Any?
    /// The ⌘K catalog, built once per palette open (it includes the
    /// project's content, so it is not free to rebuild per body pass).
    @State private var paletteEntries: [PaletteEntry] = []
    /// §2.18 background export queue — observed so the panel appears the
    /// moment the first job lands.
    @ObservedObject private var exportQueue = ExportQueue.shared
    /// §2.18 dailies watch folder — app-wide so watching survives tab
    /// switches; per-project folder choice re-armed on project change.
    @StateObject private var dailiesController = DailiesIngestController()

    // Timeline analysis state
    @State private var showAnalysisReview = false
    @State private var analysisResult: TimelineAnalysisResult?
    @State private var isAnalyzing = false
    @State private var analysisProgress: Int = 0

    // Cost estimation warning state
    @State private var pendingAnalysisScenes: [(scene: DirectorsChairCore.Scene, sceneName: String, sequenceIndex: Int, sceneIndex: Int)] = []
    @State private var analysisEstimateCost: Double = 0
    @State private var analysisEstimateCalls: Int = 0
    @State private var analysisEstimateSceneCount: Int = 0
    @State private var showAnalysisCostWarning = false

    /// Timeline height as percentage of available space (default 20%)
    @State private var timelineHeightRatio: CGFloat = 0.20

    /// Sidebar width
    /// The window's undo manager — handed to the project view-model so
    /// every committed project edit registers app-wide undo (P0 §2.16c).
    @Environment(\.undoManager) private var windowUndoManager

    @State private var sidebarWidth: CGFloat = 280

    /// Whether we're on the Projects view (hide panels)
    private var isProjectsView: Bool {
        coordinator.selectedView == .projects
    }

    /// Whether to show the navigator (hidden on Projects view)
    private var shouldShowNavigator: Bool {
        coordinator.showingNavigator && !isProjectsView
    }

    /// Whether to show the timeline (hidden on Projects view)
    private var shouldShowTimeline: Bool {
        coordinator.showingTimeline && !isProjectsView
    }

    /// See ProjectViewModel's undo section. The script editor keeps its
    /// own typing-grained history, so snapshots stand down while it is
    /// frontmost; every other surface gets "Undo <Surface> Edit" on the
    /// window's own manager.
    @State private var crashReport: DirectorsChairCore.CrashReport?

    /// Ambient breadcrumbs: cheap, occasional, never in a crash path —
    /// this is how a report can say what you were doing.
    private func noteTelemetryState(view: AppView) {
        guard !TestMode.isUITesting else { return }
        let shots = projectViewModel.hasProject
            ? projectViewModel.project.sequences
                .flatMap(\.scenes).reduce(0) { $0 + $1.shots.count }
            : nil
        let name = projectViewModel.hasProject
            ? projectViewModel.project.name : nil
        Task {
            await CrashTelemetry.shared.noteState(
                lastView: view.rawValue, projectName: name,
                projectShots: shots)
        }
    }

    private func crashAlertBody(
        _ report: DirectorsChairCore.CrashReport) -> String {
        var lines: [String] = []
        if let summary = report.terminationSummary {
            lines.append(summary)
        }
        if let view = report.lastView {
            lines.append("You were in \(view)"
                + (report.projectName.map { " on \u{201C}\($0)\u{201D}" }
                    ?? "") + ".")
        }
        lines.append("A report was saved on this Mac. Nothing is sent "
                     + "anywhere.")
        return lines.joined(separator: "\n")
    }

    private func wireAppWideUndo() {
        projectViewModel.windowUndoManager = windowUndoManager
        projectViewModel.shouldRecordUndo = { [weak coordinator] in
            coordinator?.selectedView != .script
        }
        projectViewModel.undoActionNameProvider = { [weak coordinator] in
            "\(coordinator?.selectedView.rawValue ?? "Project") Edit"
        }
    }

    var body: some View {
        ZStack {
            GeometryReader { geometry in
                let totalHeight = geometry.size.height
                let timelineHeight = shouldShowTimeline ? max(100, totalHeight * timelineHeightRatio) : 0
                let mainContentHeight = totalHeight - timelineHeight - (shouldShowTimeline ? 6 : 0) // 6 for divider

                VStack(spacing: 0) {
                    // Main content area - using simple HStack instead of NavigationSplitView
                    HStack(spacing: 0) {
                        // Left Sidebar - Navigator (conditionally shown, hidden on Projects view)
                        if shouldShowNavigator {
                            NavigatorSidebar()
                                .environmentObject(timelineViewModel)
                                .frame(width: sidebarWidth)
                                .frame(maxHeight: .infinity)
                                .background(Color(nsColor: .controlBackgroundColor))
                                .accessibilityIdentifier("navigator-sidebar")
                                .spotlightTarget(id: "navigator-sidebar")

                            // Sidebar resize handle
                            SidebarDivider(sidebarWidth: $sidebarWidth)
                        }

                        // Main Content Area
                        VStack(spacing: 0) {
                            // Top Toolbar (hidden on Projects view for cleaner look)
                            if !isProjectsView {
                                AppToolbar()
                            }

                            // Central View Stack - isolated to only re-render on selectedView change
                            CentralViewRouter()
                                .environmentObject(timelineViewModel)
                                // N-047: every view shows what this timeline's playhead is over.
                                .onAppear { coordinator.playheadFollower.attach(to: timelineViewModel) }
                                .frame(maxWidth: .infinity, maxHeight: .infinity)
                        }
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                    }
                    .frame(height: mainContentHeight)

                    // Timeline section - spans full width (hidden on Projects view)
                    if shouldShowTimeline {
                        // Resizable divider
                        TimelineDivider(
                            timelineHeightRatio: $timelineHeightRatio,
                            totalHeight: totalHeight
                        )
                        .hintDot(id: "hint-timeline-resize", title: "Resize Timeline", description: "Double-click to expand, drag to resize", alignment: .center)

                        // Bottom Timeline (20% of space, resizable) - full width
                        TimelineContainer()
                            .environmentObject(timelineViewModel)
                            .frame(maxWidth: .infinity)
                            .frame(height: timelineHeight)
                            .accessibilityIdentifier("timeline-panel")
                            .spotlightTarget(id: "timeline-panel")
                    }
                }
            }

            // Loading overlay
            if projectViewModel.isLoading {
                LoadingOverlay()
            }

            // AI Chat overlay — never while signed out (it needs a token, and its
            // full-screen backdrop would sit over the login gate / auth sheet).
            if coordinator.showingAIChat && authManager.isAuthenticated {
                AIChatOverlayView()
                    .transition(.opacity)
            }

            // Command palette (⌘K, §2.18) — above the content, below the
            // tour/onboarding/login layers: those gate the whole app, and
            // a palette must never float over a login gate. The catalog
            // (which now carries the project's CONTENT — global search)
            // is built once per open, not per body evaluation.
            if coordinator.showingCommandPalette {
                CommandPaletteView(
                    entries: paletteEntries,
                    dynamic: { query in
                        CommandPaletteCatalog.dynamicEntries(
                            query: query,
                            hasProject: projectViewModel.hasProject)
                    },
                    onRun: { entry, query in
                        coordinator.showingCommandPalette = false
                        CommandPaletteCatalog.run(
                            entry, query: query, coordinator: coordinator,
                            projectViewModel: projectViewModel,
                            sessionTier: authManager.tier)
                    },
                    onDismiss: { coordinator.showingCommandPalette = false })
                    .transition(.opacity)
                    .zIndex(85)
                    .onAppear {
                        paletteEntries = CommandPaletteCatalog.entries(
                            coordinator: coordinator,
                            projectViewModel: projectViewModel,
                            assistantAvailable: authManager.isAuthenticated,
                            sessionTier: authManager.tier)
                    }
            }

            // Background export queue (§2.18): the downloads-style card,
            // visible whenever exports exist, gone when cleared.
            if !exportQueue.jobs.isEmpty {
                VStack {
                    Spacer()
                    HStack {
                        Spacer()
                        ExportQueuePanel(queue: exportQueue)
                            .padding(18)
                    }
                }
                .transition(.move(edge: .bottom).combined(with: .opacity))
                .zIndex(80)
            }

            // Guided tour spotlight overlay
            if tourManager.isSpotlightTourActive {
                SpotlightOverlayView()
                    .transition(.opacity)
                    .zIndex(90)
            }

            // First-launch onboarding overlay (above tour, below login gate)
            if onboardingState.showOnboarding {
                OnboardingView {
                    withAnimation(.easeOut(duration: 0.4)) {
                        onboardingState.complete()
                    }
                }
                .zIndex(150)
            }

            // Login gate — shown when not authenticated (hidden during onboarding).
            // NEVER shown in UI-test mode: even though the session is marked
            // authenticated-offline in .task, that runs after the first render,
            // so the gate flashed briefly and a test click could land on its
            // "Sign In" button and launch the OAuth browser flow. Gating here
            // guarantees it never appears during automation.
            if !authManager.isAuthenticated && !authManager.isLoading
                && !onboardingState.showOnboarding && !TestMode.isUITesting {
                LoginView()
                    .transition(.opacity)
                    .zIndex(200)
            }

            // Login success toast
            if showLoginSuccess {
                VStack {
                    HStack(spacing: 10) {
                        Image(systemName: "checkmark.circle.fill")
                            .font(.system(size: 18))
                            .foregroundStyle(.green)
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Welcome back, \(loginSuccessUsername)!")
                                .font(.system(size: 13, weight: .semibold))
                            Text("You're signed in. AI and cloud features are active.")
                                .font(.system(size: 11))
                                .foregroundStyle(.secondary)
                        }
                        Spacer()
                        Button {
                            withAnimation(.easeOut(duration: 0.3)) {
                                showLoginSuccess = false
                            }
                        } label: {
                            Image(systemName: "xmark")
                                .font(.system(size: 10, weight: .semibold))
                                .foregroundStyle(.secondary)
                        }
                        .buttonStyle(.plain)
                    }
                    .padding(14)
                    .background(Color(nsColor: .controlBackgroundColor), in: RoundedRectangle(cornerRadius: 10))
                    .overlay(RoundedRectangle(cornerRadius: 10).stroke(Color.green.opacity(0.3)))
                    .shadow(color: .black.opacity(0.15), radius: 8, y: 4)
                    .frame(maxWidth: 380)
                    .padding(.top, 52)

                    Spacer()
                }
                .transition(.move(edge: .top).combined(with: .opacity))
                .zIndex(250)
            }
        }
        .onChange(of: authManager.currentUser?.username) { _, newUsername in
            if let username = newUsername {
                loginSuccessUsername = username
                withAnimation(.easeInOut(duration: 0.4)) {
                    showLoginSuccess = true
                }
                // Auto-dismiss after 4 seconds
                DispatchQueue.main.asyncAfter(deadline: .now() + 4) {
                    withAnimation(.easeOut(duration: 0.3)) {
                        showLoginSuccess = false
                    }
                }
            }
        }
        // WS6.5 — single app-wide host for service-failure alerts.
        .alert(item: errorPresenterBinding) { presented in
            Alert(title: Text(presented.title),
                  message: Text(presented.message),
                  dismissButton: .default(Text("OK")))
        }
        .sheet(isPresented: $coordinator.showingSnapshots) {
            SnapshotsSheet()
                .environmentObject(projectViewModel)
        }
        // Locked-feature "coming soon" sheet for surfaces that cannot
        // present it themselves (menu-bar export commands).
        .tierPromptSheet($coordinator.pendingTierPrompt)
        .onAppear {
            wireAppWideUndo()
            if let report = CrashReportPresenter.pending {
                CrashReportPresenter.pending = nil
                crashReport = report
            }
        }
        .onChange(of: coordinator.selectedView) { _, view in
            noteTelemetryState(view: view)
        }
        .onChange(of: projectViewModel.hasProject) { _, _ in
            noteTelemetryState(view: coordinator.selectedView)
        }
        .alert("The app quit unexpectedly last time",
               isPresented: Binding(get: { crashReport != nil },
                                    set: { if !$0 { crashReport = nil } }),
               presenting: crashReport) { _ in
            Button("Show Report") {
                NSWorkspace.shared.activateFileViewerSelecting(
                    [CrashTelemetry.shared.reportsDirectory])
                crashReport = nil
            }
            Button("OK", role: .cancel) { crashReport = nil }
        } message: { report in
            Text(crashAlertBody(report))
        }
        .onChange(of: windowUndoManager) { _, _ in wireAppWideUndo() }
        .onAppear {
            // UI-test mode: don't install global key monitors. The
            // double-shift monitor watches Shift-key events, so typing
            // capitals (which the editor tests do constantly) triggered the
            // AI-assistant hotkey mid-typing and interrupted the test flow.
            guard !TestMode.skipGlobalKeyMonitors else { return }
            DoubleShiftMonitor.shared.onDoubleShift = {
                coordinator.toggleAIChat()
            }
            DoubleShiftMonitor.shared.install()
            installSpaceBarMonitor()
            RemoteControlService.shared.install()
        }
        .onDisappear {
            if let monitor = spaceBarMonitor {
                NSEvent.removeMonitor(monitor)
                spaceBarMonitor = nil
            }
            RemoteControlService.shared.uninstall()
        }
        .onPreferenceChange(SpotlightTargetKey.self) { targets in
            for target in targets {
                tourManager.targetFrames[target.id] = target.frame
            }
        }
        .environmentObject(captureService)
        .environmentObject(dailiesController)
        // §2.18 dailies: re-arm the watcher for whichever project is
        // open; stopping when none is.
        .onAppear {
            dailiesController.configure(projectViewModel: projectViewModel)
            // DC-0148: sound work, on screen or by an agent, changes this project.
            AppSoundBridge.shared.configure(projectViewModel: projectViewModel, timelineViewModel: timelineViewModel,
                                            coordinator: coordinator)
            EditorWorkspaceHolder.shared.projectChanged(to: projectViewModel.projectPath?.deletingLastPathComponent(),
                                                        name: projectViewModel.project.name,
                                                        project: { [weak projectViewModel] in projectViewModel?.project })
        }
        .onChange(of: projectViewModel.projectPath) { _, _ in
            dailiesController.configure(projectViewModel: projectViewModel)
            // DC-0137: the Editor's agent connection follows the open project.
            EditorWorkspaceHolder.shared.projectChanged(to: projectViewModel.projectPath?.deletingLastPathComponent(),
                                                        name: projectViewModel.project.name,
                                                        project: { [weak projectViewModel] in projectViewModel?.project })
        }
        .focusedValue(\.projectViewModel, projectViewModel)
        .focusedValue(\.appCoordinator, coordinator)
        .errorAlert($projectViewModel.errorAlert)
        // Timeline analysis review sheet
        .sheet(isPresented: $showAnalysisReview) {
            if let result = analysisResult {
                TimelineAnalysisReviewView(
                    result: result,
                    onApply: {
                        TimelineAnalyzer.applyChanges(to: &projectViewModel.project, from: result)
                        showAnalysisReview = false
                        analysisResult = nil
                        // Refresh timeline and save
                        timelineViewModel.setProject(projectViewModel.project)
                        timelineViewModel.refresh()
                        coordinator.notifyProjectChanged()
                        Task { await projectViewModel.saveSilently() }
                    },
                    onCancel: {
                        showAnalysisReview = false
                        analysisResult = nil
                    }
                )
            }
        }
        // Timeline analysis progress overlay
        .overlay {
            if isAnalyzing {
                ZStack {
                    Color.black.opacity(0.4)
                        .ignoresSafeArea()

                    VStack(spacing: 12) {
                        ProgressView()
                            .scaleEffect(1.2)
                        Text("Analyzing Timeline...")
                            .font(.system(size: 14, weight: .semibold))
                        Text("\(analysisProgress)%")
                            .font(.system(size: 12, design: .monospaced))
                            .foregroundStyle(.secondary)
                    }
                    .padding(24)
                    .background(.ultraThinMaterial)
                    .clipShape(RoundedRectangle(cornerRadius: 12))
                }
            }
        }
        // Cost estimation warning before expensive analysis
        .alert("Timeline Analysis", isPresented: $showAnalysisCostWarning) {
            Button("Cancel", role: .cancel) {
                pendingAnalysisScenes = []
            }
            Button("Analyze") {
                launchTimelineAnalysis(scenes: pendingAnalysisScenes)
                pendingAnalysisScenes = []
            }
        } message: {
            Text("This will analyze \(analysisEstimateSceneCount) scene\(analysisEstimateSceneCount == 1 ? "" : "s") using ~\(analysisEstimateCalls) AI calls.\n\nEstimated cost: $\(String(format: "%.2f", analysisEstimateCost))")
        }
        // Listen for analysis scope changes from coordinator
        .onChange(of: coordinator.timelineAnalysisScope != nil) { _, hasScope in
            if hasScope, let scope = coordinator.timelineAnalysisScope {
                coordinator.timelineAnalysisScope = nil
                prepareTimelineAnalysis(scope: scope)
            }
        }
        .background(
            // Navigation history keyboard shortcuts (Cmd+[ / Cmd+])
            Group {
                Button("") { coordinator.navigateBack() }
                    .keyboardShortcut("[", modifiers: .command)
                    .hidden()

                Button("") { coordinator.navigateForward() }
                    .keyboardShortcut("]", modifiers: .command)
                    .hidden()
            }
            .frame(width: 0, height: 0)
        )
    }

    // MARK: - Timeline Analysis

    private func prepareTimelineAnalysis(scope: TimelineAnalysisScope) {
        let project = projectViewModel.project

        // Build the scene list based on scope
        var scenesToAnalyze: [(scene: DirectorsChairCore.Scene, sceneName: String, sequenceIndex: Int, sceneIndex: Int)] = []

        switch scope {
        case .all:
            for (seqIdx, sequence) in project.sequences.enumerated() {
                for (scnIdx, scene) in sequence.scenes.enumerated() {
                    scenesToAnalyze.append((scene, scene.name, seqIdx, scnIdx))
                }
            }
        case .sequence(let seq):
            if let seqIdx = project.sequences.firstIndex(where: { $0.id == seq.id }) {
                for (scnIdx, scene) in project.sequences[seqIdx].scenes.enumerated() {
                    scenesToAnalyze.append((scene, scene.name, seqIdx, scnIdx))
                }
            }
        case .scene(let scene, let seqIdx, let scnIdx):
            scenesToAnalyze.append((scene, scene.name, seqIdx, scnIdx))
        case .shot(_, let scene, let seqIdx, let scnIdx):
            scenesToAnalyze.append((scene, scene.name, seqIdx, scnIdx))
        }

        guard !scenesToAnalyze.isEmpty else { return }

        // Estimate cost and decide whether to show warning
        let estimate = TimelineAnalyzer.estimateCost(scenes: scenesToAnalyze)

        if PreferencesManager.shared.aiShowCostEstimates && estimate.estimatedCostUSD > AIUsageStats.costWarningThreshold {
            // Show confirmation dialog
            pendingAnalysisScenes = scenesToAnalyze
            analysisEstimateSceneCount = estimate.sceneCount
            analysisEstimateCalls = estimate.estimatedCalls
            analysisEstimateCost = estimate.estimatedCostUSD
            showAnalysisCostWarning = true
        } else {
            // Proceed directly
            launchTimelineAnalysis(scenes: scenesToAnalyze)
        }
    }

    private func launchTimelineAnalysis(scenes: [(scene: DirectorsChairCore.Scene, sceneName: String, sequenceIndex: Int, sceneIndex: Int)]) {
        isAnalyzing = true
        analysisProgress = 0

        Task {
            do {
                let analyzer = TimelineAnalyzer()
                let result = try await analyzer.analyzeScenes(
                    scenes: scenes,
                    progressCallback: { progress in
                        Task { @MainActor in
                            analysisProgress = progress
                        }
                    }
                )
                await MainActor.run {
                    isAnalyzing = false
                    analysisResult = result
                    showAnalysisReview = true
                }
            } catch {
                await MainActor.run {
                    isAnalyzing = false
                    projectViewModel.errorAlert = .init(title: "Timeline Analysis Failed", message: error.localizedDescription)
                }
            }
        }
    }

    // MARK: - Global Space Bar → Toggle Video Playback

    private func installSpaceBarMonitor() {
        spaceBarMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
            // Only handle space bar (keyCode 49), no modifiers
            guard event.keyCode == 49,
                  !event.modifierFlags.contains(.command),
                  !event.modifierFlags.contains(.option),
                  !event.modifierFlags.contains(.control) else {
                return event
            }

            // Don't intercept if a text field/editor is focused
            if let responder = event.window?.firstResponder,
               responder is NSTextView || responder is NSTextField {
                return event
            }

            // Already on playback view — let PlaybackView's own monitor handle it
            if coordinator.selectedView == .playback {
                return event
            }

            // N-047: the film is on in Playback, behind this view: the space
            // bar is its transport (Playback's own monitor answers it). In
            // Sound that holds only while the film is actually playing;
            // otherwise Sound plays its own sound, as before.
            if coordinator.filmTransportEngaged,
               coordinator.selectedView != .sound || coordinator.filmIsPlaying {
                return event
            }

            // Sound's Score is playing behind this view: the space bar pauses it.
            if coordinator.selectedView != .sound, coordinator.transportViews.contains(.sound) {
                NotificationCenter.default.post(name: .toggleSoundPlayback, object: nil)
                return nil
            }

            // The Sound section plays its own sound: the Score, a table read, or a sound open in the editor.
            if coordinator.selectedView == .sound {
                NotificationCenter.default.post(name: .toggleSoundPlayback, object: nil)
                return nil
            }

            // Toggle any video player visible in the current view
            NotificationCenter.default.post(name: .toggleShotVideoPlayback, object: nil)
            return nil  // consume the event
        }
    }
}
// MARK: - Preview

#Preview {
    ContentView()
        .environmentObject(AppCoordinator())
        .environmentObject(ProjectViewModel())
        .environmentObject(OnboardingState())
        .environmentObject(GuidedTourManager())
}

// MARK: - Session hooks (DC-0092 navigation memory, DC-0093 prompt review)

/// Restores the per-project "where was I" memory whenever a project opens,
/// installs the one prompt reviewer on the image client, and presents its
/// review sheet. Kept out of ContentView.body so that chain stays
/// type-checkable.
/// Applied from the App scene (DirectorsChair_DesktopApp), NOT inside
/// ContentView.body — that chain is already at the type-checker's limit.
struct SessionHooks: ViewModifier {
    @EnvironmentObject var coordinator: AppCoordinator
    @EnvironmentObject var projectViewModel: ProjectViewModel
    @ObservedObject var reviewCenter: ImagePromptReviewCenter
    @State private var trailMonitor: Any?

    func body(content: Content) -> some View {
        content
            .onAppear {
                let center = reviewCenter
                Task { await AIServiceClient.shared.setPromptReviewer(center) }
                // DC-0110: ⌘[ / ⌘] walk the element-jump trail from anywhere
                // (a text field with its own ⌘[ behaviour keeps the event
                // only when the trail has nowhere to go).
                if trailMonitor == nil {
                    trailMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
                        guard event.modifierFlags.contains(.command),
                              !event.modifierFlags.contains(.shift),
                              let key = event.charactersIgnoringModifiers else { return event }
                        if key == "[", coordinator.canGoBack { coordinator.goBack(); return nil }
                        if key == "]", coordinator.canGoForward { coordinator.goForward(); return nil }
                        return event
                    }
                }
            }
            .sheet(item: $reviewCenter.pending) { review in
                ImagePromptReviewSheet(review: review, center: reviewCenter)
            }
            .onChange(of: projectViewModel.project.uuid, initial: true) { _, _ in
                if projectViewModel.hasProject {
                    coordinator.restoreSurfaceMemory(for: projectViewModel.project)
                }
            }
    }
}
