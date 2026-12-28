//
//  LaunchRequest.swift
//  DirectorsChair-Desktop
//
//  DC-0172: what the command line asked the app to do at launch.
//
//      open -a DirectorsChair-Desktop --args --open-project "/path/to/Film/project.json"
//      ./scripts/run.sh --no-build --open-project "/path/to/Film"
//
//  An agent's tools live in the app's MCP server, which runs only while a
//  saved project is open; this is how a project gets opened without a
//  person choosing it on the Projects page.
//

import Foundation

enum LaunchRequest {
    static let openProjectFlag = "--open-project"

    /// The project file named after `--open-project`: the file itself, or
    /// `project.json` inside the folder given. nil when the flag is absent
    /// or names nothing that exists.
    static func projectToOpen(arguments: [String] = ProcessInfo.processInfo.arguments,
                              files: FileManager = .default) -> URL? {
        guard let flag = arguments.firstIndex(of: openProjectFlag), flag + 1 < arguments.count else { return nil }
        let given = URL(fileURLWithPath: (arguments[flag + 1] as NSString).expandingTildeInPath)
        var isFolder: ObjCBool = false
        guard files.fileExists(atPath: given.path, isDirectory: &isFolder) else { return nil }
        let file = isFolder.boolValue ? given.appendingPathComponent("project.json") : given
        return files.fileExists(atPath: file.path) ? file : nil
    }
}
