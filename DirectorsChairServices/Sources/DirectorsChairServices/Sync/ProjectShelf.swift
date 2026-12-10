// DirectorsChairServices/Sync/ProjectShelf.swift
//
// DC-0144: the rules behind the Your Projects page showing the projects
// on this Mac and the ones only in the cloud in one grid. Pure, so the
// page's rules are pinned by tests.

import Foundation

/// A cloud project that is not on this Mac yet.
public struct CloudShelfEntry: Identifiable, Equatable, Sendable {
    public let project: SyncProject
    /// "Personal", the organization's name, or "Shared with you — …".
    public let orgTitle: String

    public var id: String { project.id }
    public var isArchived: Bool { project.archivedAt != nil }

    /// Why the project cannot be downloaded, or nil when it can.
    public var blockedReason: String? {
        if project.myRole == nil { return "No access — listed only" }
        if (project.headRevision ?? 0) == 0 { return "Empty — never pushed" }
        return nil
    }

    /// "Editor · 48 MB", from what the server lists.
    public var detail: String {
        var parts: [String] = []
        if let role = project.myRole { parts.append(role.capitalized) }
        if let bytes = project.bytesTotal, bytes > 0 {
            parts.append(ByteCountFormatter.string(fromByteCount: Int64(bytes), countStyle: .file))
        }
        return parts.joined(separator: " · ")
    }
}

/// Which projects the page shows.
public enum ProjectShelfFilter: String, CaseIterable, Sendable {
    case all, thisMac, cloud

    public var title: String {
        switch self {
        case .all: return "All"
        case .thisMac: return "On this Mac"
        case .cloud: return "In the cloud"
        }
    }

    /// Whether a project on this Mac is shown; `synced` = it has a cloud copy.
    public func showsLocal(synced: Bool) -> Bool {
        switch self {
        case .all, .thisMac: return true
        case .cloud: return synced
        }
    }

    /// Whether projects that are only in the cloud are shown.
    public var showsCloudOnly: Bool { self != .thisMac }
}

/// What is known about the cloud side of the page.
public enum CloudShelfState: Equatable, Sendable {
    case signedOut, loading, ready
    case failed(String)
}

public enum ProjectShelf {
    public static func orgTitle(_ org: SyncOrg) -> String {
        org.kind == "personal" ? "Personal" : org.name
    }

    /// The cloud projects that are not on this Mac, each once, newest
    /// first, archived ones last.
    public static func cloudOnly(_ listings: [SyncEngine.CloudOrgListing],
                                 onThisMac: Set<String>) -> [CloudShelfEntry] {
        var seen = onThisMac
        var entries: [CloudShelfEntry] = []
        for listing in listings {
            for project in listing.projects where seen.insert(project.id).inserted {
                entries.append(CloudShelfEntry(project: project, orgTitle: orgTitle(listing.org)))
            }
        }
        return entries.sorted { first, second in
            if first.isArchived != second.isArchived { return !first.isArchived }
            let (a, b) = (first.project.updatedAt ?? "", second.project.updatedAt ?? "")
            if a != b { return a > b }
            return first.project.name.localizedStandardCompare(second.project.name) == .orderedAscending
        }
    }

    /// The line under the page title.
    public static func summary(local: Int, cloudOnly: Int, state: CloudShelfState) -> String {
        let mac = "\(local) project\(local == 1 ? "" : "s") on this Mac"
        switch state {
        case .signedOut: return mac + " · sign in to see your cloud projects"
        case .loading: return mac + " · looking in the cloud…"
        case .failed: return mac + " · the cloud could not be reached"
        case .ready:
            return cloudOnly == 0 ? mac + " · none only in the cloud" : mac + " · \(cloudOnly) more in the cloud"
        }
    }
}
