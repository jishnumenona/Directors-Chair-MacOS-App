import AppKit
import Foundation

/// Turns a file only Blender understands (.blend, .fbx, and whatever else the installed Blender
/// imports) into a .glb, by running Blender without a window.
///
/// Blender is started with its factory settings, so the person's own add-ons and startup file
/// play no part, and with scripts inside a .blend switched off, so opening someone else's file
/// cannot run their code. Modifiers are applied; animation, cameras and lights are left behind.
public enum StageBlenderConverter {

    /// The Blender on this Mac, or nil when there is none.
    public static func blenderApp() -> URL? {
        var places = [
            URL(fileURLWithPath: "/Applications/Blender.app"),
            FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Applications/Blender.app"),
        ]
        if let found = NSWorkspace.shared.urlForApplication(withBundleIdentifier: "org.blenderfoundation.blender") {
            places.append(found)
        }
        return places.first { FileManager.default.isExecutableFile(atPath: executable(in: $0).path) }
    }

    /// Converts `file` and returns the .glb, which is written into `folder` under the file's own name.
    ///
    /// - Parameters:
    ///   - blender: The Blender app (or its executable) to use; the installed one when nil.
    ///   - timeout: How long Blender may take before it is stopped.
    public static func convert(_ file: URL, into folder: URL, blender: URL? = nil,
                               timeout: TimeInterval = 120) throws -> URL {
        let name = file.lastPathComponent
        let kind = file.pathExtension.lowercased()
        guard FileManager.default.isReadableFile(atPath: file.path) else {
            throw StageReadError.cannotOpen(name)
        }
        guard let app = blender ?? blenderApp() else { throw notInstalled(kind) }
        let program = executable(in: app)
        guard FileManager.default.isExecutableFile(atPath: program.path) else { throw notInstalled(kind) }

        let output = folder.appendingPathComponent(file.deletingPathExtension().lastPathComponent + ".glb")
        let script = folder.appendingPathComponent("stage_convert_\(UUID().uuidString).py")
        do {
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            if FileManager.default.fileExists(atPath: output.path) {
                try FileManager.default.removeItem(at: output)
            }
            try Data(python.utf8).write(to: script)
        } catch {
            throw StageReadError(message: "There was no room to work on “\(name)”: the converted copy could not be written. Check that the disk is not full.")
        }
        defer { try? FileManager.default.removeItem(at: script) }

        // Options come before the file: Blender reads its arguments in order.
        var arguments = ["-b", "--factory-startup", "--disable-autoexec"]
        if kind == "blend" {
            arguments += [file.path, "--python", script.path, "--", "open", file.path, output.path]
        } else {
            arguments += ["--python", script.path, "--", "import", file.path, output.path]
        }

        let run = try self.run(program, arguments: arguments, timeout: timeout)
        let lines = run.output.split(whereSeparator: \.isNewline).map { $0.trimmingCharacters(in: .whitespaces) }

        if run.timedOut {
            throw StageReadError(message: "Blender took longer than \(Int(timeout)) seconds to convert “\(name)”, so it was stopped. Try again, or export the model from Blender as .glb.")
        }
        let size = (try? FileManager.default.attributesOfItem(atPath: output.path)[.size] as? NSNumber)?.intValue ?? 0
        if lines.contains(where: { $0.hasPrefix(doneMark) }), size > 0 {
            return output
        }
        try? FileManager.default.removeItem(at: output)

        // What went wrong: our own script's sentence when it got to say one, and the last error
        // Blender itself printed (or, failing both, the last thing it printed at all).
        func tidy(_ line: String) -> String {
            var text = line
            if let prefix = text.range(of: #"^\d+:\d+\.\d+\s+\S+\s+\|\s*"#, options: .regularExpression) {
                text.removeSubrange(prefix)  // Blender's log stamp: "00:00.359  reports | "
            }
            for path in Set([file.path, file.standardizedFileURL.path, file.resolvingSymlinksInPath().path]) {
                text = text.replacingOccurrences(of: path, with: name)
            }
            return String(text.trimmingCharacters(in: .whitespaces).prefix(300))
        }
        let ours = lines.last(where: { $0.hasPrefix(failedMark) })
            .map { tidy(String($0.dropFirst(failedMark.count))) }
        let useful = lastUsefulLine(lines, errorsOnly: ours != nil).map(tidy)

        var message = "Blender could not convert “\(name)”."
        if let ours, !ours.isEmpty { message += " " + ours }
        if let useful, !useful.isEmpty, !(ours ?? "").contains(useful), !useful.contains(ours ?? "\u{0}") {
            message += " Blender said: " + useful
        }
        throw StageReadError(message: message)
    }

    // MARK: Finding Blender

    private static func executable(in app: URL) -> URL {
        app.pathExtension.lowercased() == "app" ? app.appendingPathComponent("Contents/MacOS/Blender") : app
    }

    private static func notInstalled(_ kind: String) -> StageReadError {
        let what = kind.isEmpty ? "this file" : ".\(kind) files"
        return StageReadError(message: "Blender is not installed on this Mac, and it is needed to open \(what). Install Blender, or export the model from Blender as .glb: that opens without it.")
    }

    // MARK: Running Blender

    private final class Collected: @unchecked Sendable {
        private let lock = NSLock()
        private var data = Data()

        func add(_ more: Data) {
            lock.lock()
            data.append(more)
            lock.unlock()
        }

        var text: String {
            lock.lock()
            defer { lock.unlock() }
            return String(decoding: data, as: UTF8.self)
        }
    }

    /// Runs Blender to its end or to the timeout, whichever comes first, keeping what it printed.
    private static func run(_ program: URL, arguments: [String], timeout: TimeInterval) throws -> (output: String, timedOut: Bool) {
        let process = Process()
        process.executableURL = program
        process.arguments = arguments
        let pipe = Pipe()
        process.standardOutput = pipe
        process.standardError = pipe
        process.standardInput = FileHandle.nullDevice

        let ended = DispatchSemaphore(value: 0)
        process.terminationHandler = { _ in ended.signal() }
        do {
            try process.run()
        } catch {
            throw StageReadError(message: "Blender could not be started. Open Blender once by hand to check that it works, then try again.")
        }

        // Read as it prints, so a full pipe never holds Blender up.
        let collected = Collected()
        let drained = DispatchSemaphore(value: 0)
        let reading = pipe.fileHandleForReading
        DispatchQueue.global(qos: .userInitiated).async {
            while true {
                let more = reading.availableData
                if more.isEmpty { break }
                collected.add(more)
            }
            drained.signal()
        }

        var timedOut = false
        if ended.wait(timeout: .now() + max(timeout, 1)) == .timedOut {
            timedOut = true
            process.terminate()
            if ended.wait(timeout: .now() + 3) == .timedOut {
                kill(process.processIdentifier, SIGKILL)
                _ = ended.wait(timeout: .now() + 3)
            }
        }
        if drained.wait(timeout: .now() + 2) == .timedOut {
            try? reading.close()
        }
        return (collected.text, timedOut)
    }

    /// The last line that says something: an error when there is one, else the last line that is not chatter.
    private static func lastUsefulLine(_ lines: [String], errorsOnly: Bool) -> String? {
        let chatter = ["Blender quit", "Blender ", "Read prefs", "Saved session", "Traceback", "File \"", "Fra:", "Read blend:"]
        let telling = lines.filter { line in
            !line.isEmpty && !line.hasPrefix(doneMark) && !line.hasPrefix(failedMark)
                && !chatter.contains(where: { line.hasPrefix($0) })
        }
        let error = telling.last { $0.localizedCaseInsensitiveContains("error") }
        return errorsOnly ? error : (error ?? telling.last)
    }

    // MARK: The script Blender runs

    private static let doneMark = "STAGE-CONVERTED"
    private static let failedMark = "STAGE-FAILED"

    /// Arguments after "--": "open" or "import", the source file, the .glb to write.
    private static let python = #"""
    import os
    import sys

    import bpy


    def fail(message):
        print("STAGE-FAILED " + str(message).strip().replace("\n", " "), flush=True)
        sys.exit(3)


    def operator(name):
        """The operator with this dotted name, or None when this Blender has none."""
        group, _, call = name.partition(".")
        module = getattr(bpy.ops, group, None)
        if module is None or call not in dir(module):
            return None
        return getattr(module, call)


    IMPORTERS = {
        ".fbx": ["wm.fbx_import", "import_scene.fbx"],
        ".dae": ["wm.collada_import"],
        ".3ds": ["import_scene.max3ds", "import_scene.autodesk_3ds"],
        ".obj": ["wm.obj_import", "import_scene.obj"],
        ".stl": ["wm.stl_import", "import_mesh.stl"],
        ".ply": ["wm.ply_import", "import_mesh.ply"],
        ".abc": ["wm.alembic_import"],
        ".usd": ["wm.usd_import"],
        ".usda": ["wm.usd_import"],
        ".usdc": ["wm.usd_import"],
        ".usdz": ["wm.usd_import"],
        ".glb": ["import_scene.gltf"],
        ".gltf": ["import_scene.gltf"],
        ".x3d": ["import_scene.x3d"],
        ".wrl": ["import_scene.x3d"],
    }


    def bring_in(source):
        kind = os.path.splitext(source)[1].lower()
        found = [op for op in (operator(name) for name in IMPORTERS.get(kind, [])) if op is not None]
        if not found:
            fail("This Blender cannot open %s files." % (kind or "such"))
        problem = None
        for op in found:
            try:
                if "FINISHED" in op(filepath=source):
                    return
                problem = "Blender could not read the file."
            except Exception as error:  # try the older importer, when there is one
                problem = str(error).strip().splitlines()[-1] if str(error).strip() else "Blender could not read the file."
        fail(problem)


    def send_out(target):
        wanted = dict(export_format="GLB", export_apply=True, use_selection=False, export_yup=True,
                      export_animations=False, export_skins=False, export_cameras=False, export_lights=False)
        plain = {key: wanted[key] for key in ("export_format", "export_apply", "use_selection", "export_yup")}
        for options in (wanted, plain, {"export_format": "GLB"}):
            try:
                return bpy.ops.export_scene.gltf(filepath=target, **options)
            except TypeError:
                continue  # an option this Blender does not have: try with fewer
        return set()


    def main():
        arguments = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
        if len(arguments) != 3:
            fail("The converter was started the wrong way.")
        mode, source, target = arguments
        if mode == "open":
            # Blender carries on with an empty scene when it cannot open a file. Do not export that.
            opened = bpy.data.filepath
            if not opened or not os.path.exists(opened) or not os.path.samefile(opened, source):
                fail("Blender could not open the file. It may be damaged, or saved by a newer Blender.")
        else:
            bpy.ops.wm.read_factory_settings(use_empty=True)
            bring_in(source)

        if not any(thing.type in {"MESH", "CURVE", "SURFACE", "FONT", "META"} for thing in bpy.data.objects):
            fail("The file holds no models to show.")
        if operator("export_scene.gltf") is None:
            fail("This Blender cannot write .glb files.")
        result = send_out(target)
        if "FINISHED" in result and os.path.exists(target):
            print("STAGE-CONVERTED " + target, flush=True)
        else:
            fail("Blender could not write the converted model.")


    try:
        main()
    except SystemExit:
        raise
    except Exception as error:
        text = str(error).strip()
        fail(text.splitlines()[-1] if text else "Blender ran into a problem.")
    """#
}
