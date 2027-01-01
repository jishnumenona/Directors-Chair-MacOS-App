// DirectorsChairServices/ComfyUI/ComfySettings.swift
//
// DC-0138: where the user's own ComfyUI is and which of its workflows the
// app uses. The app installs nothing: it points at a ComfyUI folder and a
// folder of workflows saved with "Export (API)", both set up by the user.

import Foundation

/// How large ComfyUI draws a new picture.
public enum ComfyPictureSize: String, CaseIterable, Sendable {
    case draft, standard

    public var displayName: String { self == .draft ? "Draft" : "Full" }
    /// The area drawn, in pixels.
    public var area: Double { self == .draft ? 768 * 768 : 1024 * 1024 }
}

public struct ComfySettings: Equatable, Sendable {
    public var serverURL: String
    /// The ComfyUI folder (holds main.py and models). Empty = the app
    /// cannot start ComfyUI and cannot check model files.
    public var installFolder: String
    /// The folder of API-format workflow files.
    public var workflowsFolder: String
    /// Extra words for the start command, such as "--reserve-vram 8".
    public var launchArguments: String
    /// File names in the workflows folder. Empty = the first that fits.
    public var generateWorkflow: String
    public var editWorkflow: String
    public var startWhenNeeded: Bool
    /// Ask ComfyUI to unload its models after each picture.
    public var unloadAfterEachPicture: Bool
    /// Send reference pictures (characters, places) through the editing
    /// workflow. Off = new pictures are drawn from the text alone.
    public var useReferencePictures: Bool
    public var pictureSize: ComfyPictureSize

    public static let defaultServerURL = "http://127.0.0.1:8188"

    public enum Key {
        public static let serverURL = "pref.comfy.serverURL"
        public static let installFolder = "pref.comfy.installFolder"
        public static let workflowsFolder = "pref.comfy.workflowsFolder"
        public static let launchArguments = "pref.comfy.launchArguments"
        public static let generateWorkflow = "pref.comfy.generateWorkflow"
        public static let editWorkflow = "pref.comfy.editWorkflow"
        public static let startWhenNeeded = "pref.comfy.startWhenNeeded"
        public static let unloadAfterEachPicture = "pref.comfy.unloadAfterEachPicture"
        public static let useReferencePictures = "pref.comfy.useReferencePictures"
        public static let pictureSize = "pref.comfy.pictureSize"
    }

    /// On a Mac with less than 64 GB, ComfyUI is asked to leave 8 GB for
    /// the system so loading a second model does not exhaust memory.
    public static var suggestedLaunchArguments: String {
        ProcessInfo.processInfo.physicalMemory < 64 * 1_073_741_824 ? "--reserve-vram 8" : ""
    }

    public init(defaults: UserDefaults = .standard) {
        func bool(_ key: String, _ fallback: Bool) -> Bool {
            defaults.object(forKey: key) == nil ? fallback : defaults.bool(forKey: key)
        }
        let url = defaults.string(forKey: Key.serverURL)?.trimmingCharacters(in: .whitespaces) ?? ""
        serverURL = url.isEmpty ? Self.defaultServerURL : url
        installFolder = defaults.string(forKey: Key.installFolder) ?? ""
        workflowsFolder = defaults.string(forKey: Key.workflowsFolder) ?? ""
        launchArguments = defaults.string(forKey: Key.launchArguments) ?? Self.suggestedLaunchArguments
        generateWorkflow = defaults.string(forKey: Key.generateWorkflow) ?? ""
        editWorkflow = defaults.string(forKey: Key.editWorkflow) ?? ""
        startWhenNeeded = bool(Key.startWhenNeeded, true)
        unloadAfterEachPicture = bool(Key.unloadAfterEachPicture, true)
        useReferencePictures = bool(Key.useReferencePictures, true)
        pictureSize = ComfyPictureSize(rawValue: defaults.string(forKey: Key.pictureSize) ?? "") ?? .standard
    }

    public func save(to defaults: UserDefaults = .standard) {
        defaults.set(serverURL, forKey: Key.serverURL)
        defaults.set(installFolder, forKey: Key.installFolder)
        defaults.set(workflowsFolder, forKey: Key.workflowsFolder)
        defaults.set(launchArguments, forKey: Key.launchArguments)
        defaults.set(generateWorkflow, forKey: Key.generateWorkflow)
        defaults.set(editWorkflow, forKey: Key.editWorkflow)
        defaults.set(startWhenNeeded, forKey: Key.startWhenNeeded)
        defaults.set(unloadAfterEachPicture, forKey: Key.unloadAfterEachPicture)
        defaults.set(useReferencePictures, forKey: Key.useReferencePictures)
        defaults.set(pictureSize.rawValue, forKey: Key.pictureSize)
    }

    public var baseURL: URL? {
        guard let url = URL(string: serverURL), url.scheme != nil, url.host != nil else { return nil }
        return url
    }

    /// True when at least one usable workflow is set up — what the
    /// "ComfyUI" choice in Settings is gated on.
    public var isConfigured: Bool {
        ComfyLibrary.workflows(in: self).contains(where: \.isUsable)
    }

    // MARK: Finding an installation

    /// Whether a folder is a ComfyUI installation.
    public static func isInstall(_ folder: URL) -> Bool {
        let files = FileManager.default
        return files.fileExists(atPath: folder.appendingPathComponent("main.py").path)
            && files.fileExists(atPath: folder.appendingPathComponent("models").path)
            && files.fileExists(atPath: folder.appendingPathComponent("comfy").path)
    }

    /// From any folder the user points at — the ComfyUI folder, the folder
    /// above it, or a workflows folder — the installation and the workflows
    /// folder beside it, where they can be found.
    public static func locate(from folder: URL) -> (install: URL?, workflows: URL?) {
        let parent = folder.deletingLastPathComponent()
        let install = [folder, folder.appendingPathComponent("ComfyUI"), parent.appendingPathComponent("ComfyUI"), parent]
            .first(where: isInstall)
        var candidates = [folder, folder.appendingPathComponent("workflows")]
        if let install {
            candidates += [install.deletingLastPathComponent().appendingPathComponent("workflows"),
                           install.appendingPathComponent("workflows")]
        }
        let workflows = candidates.first { !ComfyLibrary.files(in: $0).isEmpty }
        return (install, workflows)
    }
}

/// One workflow file from the workflows folder.
public struct ComfyWorkflowEntry: Identifiable, Sendable, Equatable {
    public var fileName: String
    public var workflow: ComfyWorkflow
    /// Model files the workflow names that are not in the ComfyUI folder.
    public var missingFiles: [String]

    public var id: String { fileName }

    /// "flux2_klein_edit_api.json" → "flux2 klein edit".
    public var title: String {
        var name = (fileName as NSString).deletingPathExtension
        if name.lowercased().hasSuffix("_api") { name.removeLast(4) }
        return name.replacingOccurrences(of: "_", with: " ")
    }

    public var isUsable: Bool {
        (workflow.kind == .generate || workflow.kind == .edit) && missingFiles.isEmpty
    }

    /// One line for the list in Settings.
    public var summary: String {
        if let problem = workflow.problem { return problem }
        if !missingFiles.isEmpty {
            return "Missing from ComfyUI's models folder: " + missingFiles.joined(separator: ", ")
        }
        switch workflow.kind {
        case .generate: return "New pictures from text · \(workflow.modelName)"
        case .edit:
            let pictures = workflow.pictureSlots == 1 ? "1 picture" : "up to \(workflow.pictureSlots) reference pictures"
            return "Edits, and new pictures from \(pictures)\(workflow.makesNewPictures ? " or from text alone" : "") · \(workflow.modelName)"
        default: return ""
        }
    }
}

public enum ComfyLibrary {
    /// The workflow files in a folder, by name. Files over 5 MB are skipped.
    static func files(in folder: URL) -> [URL] {
        let found = (try? FileManager.default.contentsOfDirectory(
            at: folder, includingPropertiesForKeys: [.fileSizeKey], options: [.skipsHiddenFiles])) ?? []
        return found
            .filter { $0.pathExtension.lowercased() == "json" }
            .filter { ((try? $0.resourceValues(forKeys: [.fileSizeKey]))?.fileSize ?? 0) < 5_000_000 }
            .sorted { $0.lastPathComponent.localizedStandardCompare($1.lastPathComponent) == .orderedAscending }
    }

    /// Every model file name under the installation's models folder.
    static func installedModelFiles(in install: URL) -> Set<String> {
        var names: Set<String> = []
        let models = install.appendingPathComponent("models")
        guard let walker = FileManager.default.enumerator(at: models, includingPropertiesForKeys: nil) else { return names }
        for case let file as URL in walker { names.insert(file.lastPathComponent) }
        return names
    }

    public static func workflows(in settings: ComfySettings) -> [ComfyWorkflowEntry] {
        guard !settings.workflowsFolder.isEmpty else { return [] }
        let install = settings.installFolder.isEmpty ? nil : URL(fileURLWithPath: settings.installFolder)
        return workflows(in: URL(fileURLWithPath: settings.workflowsFolder), install: install)
    }

    public static func workflows(in folder: URL, install: URL?) -> [ComfyWorkflowEntry] {
        // Model files are only checked when the installation is known.
        let installed = install.map(installedModelFiles)
        return files(in: folder).compactMap { file in
            guard let data = try? Data(contentsOf: file) else { return nil }
            let workflow = ComfyWorkflow(json: data)
            let missing = installed.map { have in
                workflow.modelFiles.filter { !have.contains(($0 as NSString).lastPathComponent) }
            } ?? []
            return ComfyWorkflowEntry(fileName: file.lastPathComponent, workflow: workflow, missingFiles: missing)
        }
    }

    /// The workflows that can serve a kind of request, best first: FLUX 2
    /// models, then FLUX 3, then the rest; for the same model, the workflow
    /// made for the job and then the plainer one. New pictures (.generate)
    /// can come from any workflow that works from text alone, editing
    /// workflows included.
    public static func choices(_ kind: ComfyWorkflowKind, from entries: [ComfyWorkflowEntry]) -> [ComfyWorkflowEntry] {
        let fitting = entries.filter { entry in
            guard entry.isUsable else { return false }
            return kind == .generate ? entry.workflow.makesNewPictures : entry.workflow.kind == kind
        }
        func rank(_ entry: ComfyWorkflowEntry) -> (Int, Int, Int, String) {
            (entry.workflow.modelPriority, entry.workflow.kind == kind ? 0 : 1, entry.workflow.nodeCount, entry.fileName)
        }
        return fitting.sorted { rank($0) < rank($1) }
    }

    /// The workflow used for a kind: the user's choice when it still fits,
    /// otherwise the best by the order above.
    public static func chosen(_ kind: ComfyWorkflowKind, in settings: ComfySettings,
                              from entries: [ComfyWorkflowEntry]? = nil) -> ComfyWorkflowEntry? {
        let usable = choices(kind, from: entries ?? workflows(in: settings))
        let wanted = kind == .generate ? settings.generateWorkflow : settings.editWorkflow
        return usable.first { $0.fileName == wanted } ?? usable.first
    }
}
