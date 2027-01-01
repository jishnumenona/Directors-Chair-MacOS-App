import Foundation
import simd
import XCTest
@testable import DirectorsChairServices

final class StageBlenderConverterTests: XCTestCase {

    private func requireBlender() throws {
        if StageBlenderConverter.blenderApp() == nil {
            throw XCTSkip("Blender is not installed on this Mac")
        }
    }

    /// A stand-in for Blender: a shell script, so the timeout and the failure wording can be
    /// tested without Blender and without waiting for it.
    private func pretendBlender(_ body: String) throws -> URL {
        let folder = try StageFixture.scratch(self)
        let file = folder.appendingPathComponent("pretend-blender")
        try Data(("#!/bin/sh\n" + body + "\n").utf8).write(to: file)
        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: file.path)
        return file
    }

    // MARK: With the real Blender

    func testBlendFileComesOutAsTheSameDesk() throws {
        try requireBlender()
        let scratch = try StageFixture.scratch(self)
        let start = Date()
        let result = try StageFileReader.read(url: StageFixture.url("desk.blend"), scratch: scratch)
        print(String(format: "STAGE-TIMING desk.blend through Blender in %.2f s", Date().timeIntervalSince(start)))
        let converted = try XCTUnwrap(result.converted)
        XCTAssertEqual(converted.lastPathComponent, "desk.glb")
        XCTAssertEqual(converted.deletingLastPathComponent().standardizedFileURL.path, scratch.standardizedFileURL.path)
        XCTAssertTrue(FileManager.default.fileExists(atPath: converted.path))
        try assertDesk(result.geometry)
        XCTAssertEqual(try FileManager.default.contentsOfDirectory(atPath: scratch.path), ["desk.glb"], "the script is cleared away")
    }

    func testFBXFileComesOutAsTheSameDesk() throws {
        try requireBlender()
        let scratch = try StageFixture.scratch(self)
        let start = Date()
        let result = try StageFileReader.read(url: StageFixture.url("desk.fbx"), scratch: scratch)
        print(String(format: "STAGE-TIMING desk.fbx through Blender in %.2f s", Date().timeIntervalSince(start)))
        XCTAssertEqual(result.converted?.lastPathComponent, "desk.glb")
        // Blender 5.2's FBX writer and reader carry colour, roughness and metal through unchanged.
        try assertDesk(result.geometry)
    }

    func testConvertingTwiceReplacesTheOldCopy() throws {
        try requireBlender()
        let scratch = try StageFixture.scratch(self)
        let stale = scratch.appendingPathComponent("desk.glb")
        try Data("stale".utf8).write(to: stale)
        let converted = try StageBlenderConverter.convert(StageFixture.url("desk.fbx"), into: scratch)
        XCTAssertEqual(converted.path, stale.path)
        XCTAssertGreaterThan(try Data(contentsOf: converted).count, 1000)
        XCTAssertNoThrow(try StageGLBReader.read(url: converted))
    }

    func testFilesBlenderCannotReadSayso() throws {
        try requireBlender()
        let scratch = try StageFixture.scratch(self)
        for name in ["broken.blend", "broken.fbx"] {
            let file = scratch.appendingPathComponent(name)
            try Data(repeating: 0x41, count: 4096).write(to: file)
            XCTAssertThrowsError(try StageFileReader.read(url: file, scratch: scratch.appendingPathComponent("out"))) { error in
                let message = (error as? StageReadError)?.message ?? "not a StageReadError: \(error)"
                print("STAGE-MESSAGE \(name): \(message)")
                XCTAssertTrue(message.hasPrefix("Blender could not convert “\(name)”. "), message)
                XCTAssertTrue(message.localizedCaseInsensitiveContains("not supported") || message.contains("could not open"), "it says why: \(message)")
                XCTAssertFalse(message.contains(scratch.path), "the long path is cut down to the file's name: \(message)")
                XCTAssertNil(message.range(of: #"\d\d:\d\d\.\d\d\d"#, options: .regularExpression), "no log stamp: \(message)")
            }
            XCTAssertFalse(FileManager.default.fileExists(atPath: scratch.appendingPathComponent("out/broken.glb").path),
                           "no default cube is passed off as the model")
        }
    }

    func testAFileWithNoModelsSaysSo() throws {
        try requireBlender()
        // An FBX that holds only an empty has nothing to show. Blender writes it; Blender reads it back.
        let scratch = try StageFixture.scratch(self)
        let fbx = scratch.appendingPathComponent("hollow.fbx")
        let make = Process()
        make.executableURL = try XCTUnwrap(StageBlenderConverter.blenderApp()).appendingPathComponent("Contents/MacOS/Blender")
        make.arguments = ["-b", "--factory-startup", "--python-expr", """
            import bpy
            bpy.ops.wm.read_factory_settings(use_empty=True)
            thing = bpy.data.objects.new("Only", None)
            bpy.context.scene.collection.objects.link(thing)
            bpy.ops.export_scene.fbx(filepath=r"\(fbx.path)")
            """]
        make.standardOutput = FileHandle.nullDevice
        make.standardError = FileHandle.nullDevice
        try make.run()
        make.waitUntilExit()
        try XCTSkipUnless(FileManager.default.fileExists(atPath: fbx.path), "Blender did not write the test FBX")
        XCTAssertThrowsError(try StageBlenderConverter.convert(fbx, into: scratch)) { error in
            let message = (error as? StageReadError)?.message ?? "\(error)"
            XCTAssertTrue(message.contains("holds no models"), message)
        }
    }

    // MARK: Without Blender

    func testNoBlenderSaysWhatToDo() throws {
        let scratch = try StageFixture.scratch(self)
        let nowhere = URL(fileURLWithPath: "/nonexistent/Blender.app")
        XCTAssertThrowsError(try StageBlenderConverter.convert(StageFixture.url("desk.fbx"), into: scratch, blender: nowhere)) { error in
            let message = (error as? StageReadError)?.message ?? "\(error)"
            XCTAssertTrue(message.contains("Blender is not installed"), message)
            XCTAssertTrue(message.contains(".fbx"), message)
            XCTAssertTrue(message.contains("export the model from Blender as .glb"), message)
        }
        XCTAssertEqual(try FileManager.default.contentsOfDirectory(atPath: scratch.path), [])
    }

    func testMissingSourceFile() throws {
        let scratch = try StageFixture.scratch(self)
        XCTAssertThrowsError(try StageBlenderConverter.convert(scratch.appendingPathComponent("gone.blend"), into: scratch)) { error in
            XCTAssertEqual((error as? StageReadError)?.message.contains("could not be opened"), true, "\(error)")
        }
    }

    func testBlenderIsStoppedAtTheTimeout() throws {
        let sleeper = try pretendBlender("echo starting\nexec sleep 60")
        let scratch = try StageFixture.scratch(self)
        let start = Date()
        XCTAssertThrowsError(try StageBlenderConverter.convert(StageFixture.url("desk.fbx"), into: scratch, blender: sleeper, timeout: 1)) { error in
            let message = (error as? StageReadError)?.message ?? "\(error)"
            XCTAssertTrue(message.contains("took longer than 1 seconds"), message)
        }
        let took = Date().timeIntervalSince(start)
        XCTAssertGreaterThanOrEqual(took, 0.9)
        XCTAssertLessThan(took, 8, "the wait ends soon after the timeout")
        XCTAssertEqual(try FileManager.default.contentsOfDirectory(atPath: scratch.path), [], "nothing is left behind")

        // The stand-in is gone, not left sleeping.
        let check = Process()
        check.executableURL = URL(fileURLWithPath: "/usr/bin/pgrep")
        check.arguments = ["-f", sleeper.path]
        check.standardOutput = FileHandle.nullDevice
        try check.run()
        check.waitUntilExit()
        XCTAssertEqual(check.terminationStatus, 1, "pgrep finds no such process")
    }

    func testAFailureCarriesTheLastUsefulLine() throws {
        let scratch = try StageFixture.scratch(self)
        let source = try StageFixture.url("desk.fbx")

        let loud = try pretendBlender("echo 'Blender 9.9 (hash none)'\necho 'Error: the widget is out of sprockets'\necho 'a later line'\necho 'Blender quit'\nexit 1")
        XCTAssertThrowsError(try StageBlenderConverter.convert(source, into: scratch, blender: loud)) { error in
            XCTAssertEqual((error as? StageReadError)?.message, "Blender could not convert “desk.fbx”. Blender said: Error: the widget is out of sprockets")
        }

        let marked = try pretendBlender("echo 'STAGE-FAILED This Blender cannot open .fbx files.'\necho 'Blender quit'\nexit 3")
        XCTAssertThrowsError(try StageBlenderConverter.convert(source, into: scratch, blender: marked)) { error in
            XCTAssertEqual((error as? StageReadError)?.message, "Blender could not convert “desk.fbx”. This Blender cannot open .fbx files.")
        }

        let both = try pretendBlender("echo '00:00.359  reports          | ERROR Cannot read \(source.path)'\necho 'STAGE-FAILED The file holds no models to show.'\necho 'Info: bye'\nexit 3")
        XCTAssertThrowsError(try StageBlenderConverter.convert(source, into: scratch, blender: both)) { error in
            XCTAssertEqual((error as? StageReadError)?.message, "Blender could not convert “desk.fbx”. The file holds no models to show. Blender said: ERROR Cannot read desk.fbx")
        }

        let quiet = try pretendBlender("echo 'Blender 9.9'\necho 'all is well'\nexit 1")
        XCTAssertThrowsError(try StageBlenderConverter.convert(source, into: scratch, blender: quiet)) { error in
            XCTAssertEqual((error as? StageReadError)?.message, "Blender could not convert “desk.fbx”. Blender said: all is well")
        }

        let silent = try pretendBlender("exit 0")
        XCTAssertThrowsError(try StageBlenderConverter.convert(source, into: scratch, blender: silent)) { error in
            XCTAssertEqual((error as? StageReadError)?.message, "Blender could not convert “desk.fbx”.")
        }

        // Saying it worked without writing the file is not believed.
        let liar = try pretendBlender("echo 'STAGE-CONVERTED /nowhere.glb'")
        XCTAssertThrowsError(try StageBlenderConverter.convert(source, into: scratch, blender: liar)) { XCTAssertTrue($0 is StageReadError) }

        // A great deal of output does not jam the pipe.
        let chatty = try pretendBlender("i=0; while [ $i -lt 20000 ]; do echo \"line $i of a great deal of chatter from a busy program\"; i=$((i+1)); done\necho 'Error: after the flood'\nexit 1")
        XCTAssertThrowsError(try StageBlenderConverter.convert(source, into: scratch, blender: chatty, timeout: 30)) { error in
            XCTAssertEqual((error as? StageReadError)?.message, "Blender could not convert “desk.fbx”. Blender said: Error: after the flood")
        }
    }

    func testTheArgumentsBlenderIsGiven() throws {
        // The stand-in writes its arguments down and makes the output file, so the call itself can be read.
        let scratch = try StageFixture.scratch(self)
        let log = scratch.appendingPathComponent("arguments.txt")
        let recorder = try pretendBlender("""
            for a in "$@"; do echo "$a" >> '\(log.path)'; last="$a"; done
            echo made > "$last"
            echo "STAGE-CONVERTED $last"
            """)
        let out = scratch.appendingPathComponent("out")

        let fbx = try StageFixture.url("desk.fbx")
        let fromFBX = try StageBlenderConverter.convert(fbx, into: out, blender: recorder)
        XCTAssertEqual(fromFBX.path, out.appendingPathComponent("desk.glb").path)
        var arguments = try String(contentsOf: log, encoding: .utf8).split(separator: "\n").map(String.init)
        XCTAssertEqual(arguments.prefix(4), ["-b", "--factory-startup", "--disable-autoexec", "--python"])
        XCTAssertTrue(arguments[4].hasSuffix(".py"))
        XCTAssertEqual(Array(arguments.suffix(4)), ["--", "import", fbx.path, fromFBX.path])
        XCTAssertFalse(FileManager.default.fileExists(atPath: arguments[4]), "the script is cleared away")

        try FileManager.default.removeItem(at: log)
        let blend = try StageFixture.url("desk.blend")
        _ = try StageBlenderConverter.convert(blend, into: out, blender: recorder)
        arguments = try String(contentsOf: log, encoding: .utf8).split(separator: "\n").map(String.init)
        XCTAssertEqual(arguments.prefix(5), ["-b", "--factory-startup", "--disable-autoexec", blend.path, "--python"])
        XCTAssertEqual(Array(arguments.suffix(4)), ["--", "open", blend.path, out.appendingPathComponent("desk.glb").path])
    }

    func testNoBlenderIsLeftRunningByTheseTests() throws {
        // Every Blender these tests start is run to its end (or stopped) before convert returns,
        // and each is started with the converter's own script. None may still be there.
        let check = Process()
        check.executableURL = URL(fileURLWithPath: "/usr/bin/pgrep")
        check.arguments = ["-f", "stage_convert_"]
        check.standardOutput = FileHandle.nullDevice
        try check.run()
        check.waitUntilExit()
        XCTAssertEqual(check.terminationStatus, 1, "a converter Blender is still running")
    }
}
