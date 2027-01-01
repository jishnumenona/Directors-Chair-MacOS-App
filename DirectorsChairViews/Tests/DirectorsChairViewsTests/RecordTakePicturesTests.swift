// DC-0199: the "Record a take" screen lays out and draws from plain values,
// in each of its faces. With RECORD_TAKE_PICTURES=<folder> the test also
// writes a PNG of each, 1440 x 900 at 2x, to set beside the approved
// drawings in reports/Recording interface design 2026-12-30/.

import AppKit
import SwiftUI
import XCTest
@testable import DirectorsChairServices
@testable import DirectorsChairViews

@MainActor
final class RecordTakePicturesTests: XCTestCase {

    // MARK: Speech-like waveforms, as in the drawing

    /// The generator the drawing uses: the same bursts of "words", the same
    /// pseudo-random heights, so the pictures can be compared.
    private struct Dice {
        var state: UInt64
        mutating func roll() -> Double {
            state = (state &* 1_664_525 &+ 1_013_904_223) % 4_294_967_296
            return Double(state) / 4_294_967_296
        }
    }

    private static let words: [(Double, Double)] = [
        (0.03, 0.10), (0.115, 0.165), (0.18, 0.20), (0.21, 0.24), (0.30, 0.345), (0.36, 0.42), (0.435, 0.50), (0.51, 0.53),
        (0.545, 0.60), (0.62, 0.65), (0.66, 0.70), (0.78, 0.80), (0.81, 0.86), (0.875, 0.90), (0.91, 0.955)
    ]

    /// `seconds` of speech laid out over `total` seconds, then a tail that
    /// dies away for `tail` seconds.
    static func speech(seed: UInt64, seconds: Double, of total: Double = 8, tail: Double = 0) -> WaveformSummary {
        var dice = Dice(state: seed)
        var peaks: [Float] = []
        let slice = 0.01
        var held = 0.0
        for index in 0..<Int((seconds / slice).rounded()) {
            let at = Double(index) * slice / total
            var envelope = 0.0
            for (from, to) in words where at >= from && at <= to {
                envelope = pow(sin(.pi * (at - from) / (to - from)), 0.6)
                break
            }
            if index % 3 == 0 { held = dice.roll() }
            peaks.append(envelope > 0 ? RecordTakeBars.peak(height: (0.25 + 0.75 * held) * envelope) : 0)
        }
        var fade = Dice(state: 77)
        for index in 0..<Int((tail / slice).rounded()) {
            let part = Double(index) * slice / tail
            if index % 3 == 0 { held = fade.roll() }
            peaks.append(RecordTakeBars.peak(height: pow(1 - part, 2.2) * 0.19 * (0.5 + held)))
        }
        return WaveformSummary(secondsPerSlice: slice, low: peaks.map { -$0 }, high: peaks)
    }

    // MARK: The sample states

    static func base() -> RecordTakeState {
        var state = RecordTakeState()
        state.title = "Dana Okafor · “There's film in it. He never finished a roll, at…”"
        state.subtitle = "Record a take · Estate of Henry Okafor"
        state.microphones = [
            .init(id: "studio", name: "Studio Display Microphone", detail: "USB · 1 input · 48 kHz"),
            .init(id: "built-in", name: "MacBook Pro Microphone", detail: "Built in · 1 input · 48 kHz"),
            .init(id: "scarlett", name: "Scarlett 2i2 USB", detail: "USB · 2 inputs · 48 kHz"),
            .init(id: "iphone", name: "iPhone Microphone", detail: "iPhone · 1 input")
        ]
        state.microphoneID = "studio"
        state.inputs = ["Input 1", "Input 2"]
        state.inputLevel = 0.68
        state.format = "48 kHz · one channel · kept as it was recorded, effects are added after"
        state.canHearLineBefore = true
        state.scene = .init(title: "4 · The darkroom", caption: "Night · Okafor house")
        state.person = .init(name: "Dana Okafor", detail: "Woman, 34 · low, steady", tint: "#c98b5a")
        state.before = .init(speaker: "Marcus", text: "You kept the camera all this time?")
        state.after = .init(speaker: "Marcus", text: "And if I'm not you?")
        state.text = "There's film in it. He never finished a roll, at the end. If I were you, I'd take it out in the dark and burn it."
        state.delivery = "quiet, holding something back, slower on “at the end”"
        state.lengthNote = "The line has **0:06.9** in the film. A longer or shorter take moves the lines after it, as any new take does."
        state.guide = .init(label: "The take in use · Gemini 3.8 Flash TTS", seconds: 6.9, wave: speech(seed: 11, seconds: 6.88))
        state.sounds = VoiceSound.oneClick.map(\.name)
        state.spanSeconds = 8
        return state
    }

    static func takes() -> [RecordTakeState.Take] {
        [.init(id: "take-1", number: 1, seconds: 6.4, wave: speech(seed: 3, seconds: 6.4), peakDB: -8.1),
         .init(id: "take-2", number: 2, seconds: 7.1, wave: speech(seed: 41, seconds: 7.08), peakDB: -6.3),
         .init(id: "take-3", number: 3, seconds: 6.8, wave: speech(seed: 9, seconds: 6.8), peakDB: -7.0)]
    }

    /// Picture 1 of the design: take 3 is being recorded.
    static func recording() -> (RecordTakeState, RecordTakeLive, VoiceSound) {
        var state = base()
        state.face = .recording
        state.status = "Recording take 3"
        state.statusIsLive = true
        state.takes = Array(takes().prefix(2))
        state.level = .good
        state.levelSentence = "The level is good"
        state.isRecording = true
        state.takeNumber = 3
        state.hints = ["Press **R** or the red button to stop", "The take in use stays in the film until you choose another"]
        var live = RecordTakeLive()
        live.wave = speech(seed: 29, seconds: 4.31)
        live.seconds = 4.31
        live.levelDB = -11
        live.averageDB = -24
        live.heldDB = -7.4
        live.loudestDB = -5.9
        return (state, live, .cleanVoice)
    }

    /// Picture 2 of the design: take 2 of 3, shaped with Warm narrator.
    static func shaping() -> (RecordTakeState, RecordTakeLive, VoiceSound) {
        var state = base()
        state.face = .shaping
        state.status = "Take 2 of 3 · with effects"
        state.canUseTake = true
        state.takes = takes()
        state.takeID = "take-2"
        state.takeNumber = 2
        state.shaped = .init(seconds: 7.08, tailSeconds: 0.8, wave: speech(seed: 41, seconds: 7.08, tail: 0.8), peakDB: -1)
        state.soundName = "Warm narrator"
        state.savedSounds = []
        state.allLinesTitle = "Use for all of Dana's lines…"
        state.canOpenInEditor = true
        state.canPlayInScene = true
        state.levelNote = "matches the other lines"
        state.lengthNote = "This take is **0:07.1**, 0.2 s longer than the take in use. The lines after it move by that much."
        state.hints = ["Turn a control while it plays to hear the change",
                       "**Use This Take** puts it in the film; the earlier take is kept"]
        var live = RecordTakeLive()
        live.seconds = 2.74
        live.playheadSeconds = 2.74
        live.levelDB = -6
        live.averageDB = -22
        live.heldDB = -1
        live.holdingDownDB = 4
        var sound = VoiceSound.warmNarrator
        sound.level.trimDB = 4
        sound.cleanUp.rumbleCutHz = 80
        sound.cleanUp.voiceIsolation = 0.6
        sound.compressor.amount = 0.4
        sound.room = .init(on: true, kind: .mediumHall, amount: 0.18)
        sound.echo = .init(on: false, timeSeconds: 0.28, repeats: 0.30, amount: 0.12)
        sound.name = "Warm narrator"
        return (state, live, sound)
    }

    /// The screen as it opens on a line that has a take and no recording yet.
    static func firstOpen() -> (RecordTakeState, RecordTakeLive, VoiceSound) {
        var state = base()
        state.face = .recording
        state.takeNumber = 1
        state.level = .waiting
        state.inputs = ["Input 1"]
        state.hints = ["Press **R** or the red button to record", "The take in use stays in the film until you choose another"]
        var live = RecordTakeLive()
        live.levelDB = -31
        live.averageDB = -44
        live.heldDB = -27
        return (state, live, .cleanVoice)
    }

    /// The app may not use the microphone.
    static func noAccess() -> (RecordTakeState, RecordTakeLive, VoiceSound) {
        var (state, _, sound) = firstOpen()
        state.access = .denied
        state.microphones = []
        state.microphoneID = nil
        state.inputLevel = nil
        state.problem = nil
        state.hints = ["Directors Chair needs the microphone to record a take", ""]
        return (state, RecordTakeLive(), sound)
    }

    /// Counting in, with something to say above.
    static func countingIn() -> (RecordTakeState, RecordTakeLive, VoiceSound) {
        var (state, live, sound) = firstOpen()
        state.takes = Array(takes().prefix(1))
        state.takeNumber = 2
        state.countdown = 2
        state.status = "Take 2 in 2"
        state.statusIsLive = true
        state.level = .tooQuiet
        state.problem = "“Scarlett 2i2 USB” was unplugged, so take 1 ended there. What was recorded is kept."
        live.levelDB = -40
        return (state, live, sound)
    }

    // MARK: Drawing

    private func host(_ sample: (RecordTakeState, RecordTakeLive, VoiceSound), width: CGFloat = 1440, height: CGFloat = 900)
        -> (NSHostingView<some View>, NSWindow) {
        var sound = sample.2
        let screen = RecordTakeScreen(state: sample.0, live: sample.1,
                                      sound: Binding(get: { sound }, set: { sound = $0 }), actions: RecordTakeActions())
        let hosting = NSHostingView(rootView: screen.frame(width: width, height: height))
        hosting.frame = NSRect(x: 0, y: 0, width: width, height: height)
        let window = NSWindow(contentRect: hosting.frame, styleMask: [.borderless], backing: .buffered, defer: false)
        window.contentView = hosting
        hosting.layoutSubtreeIfNeeded()
        return (hosting, window)
    }

    /// Lays the screen out; with a folder to write to, also draws it at 2x.
    @discardableResult
    private func draw(_ sample: (RecordTakeState, RecordTakeLive, VoiceSound), named name: String,
                      width: CGFloat = 1440, height: CGFloat = 900) throws -> NSSize {
        // Offered a window of this size, the screen must not ask for more: nothing
        // in it (a long name, many takes, many sounds) may push it wider or taller.
        // What is measured is everything on the screen before it is held to its
        // room (the screen itself is cut to what it is given, so it always "fits").
        var loose = sample.2
        let free = RecordTakeScreen(state: sample.0, live: sample.1,
                                    sound: Binding(get: { loose }, set: { loose = $0 }), actions: RecordTakeActions())
            .board(RecordTakeFaces.groups(for: sample.0), scriptWidth: RecordTakeColumns.scriptWidth(in: width))
        let taken = NSHostingController(rootView: free).sizeThatFits(in: CGSize(width: width, height: height))
        XCTAssertLessThanOrEqual(taken.width, width + 0.5, "\(name): the screen fits the width it is given")
        XCTAssertLessThanOrEqual(taken.height, height + 0.5, "\(name): and the height")

        let (hosting, window) = host(sample, width: width, height: height)
        defer { window.contentView = nil }
        guard let folder = ProcessInfo.processInfo.environment["RECORD_TAKE_PICTURES"], !folder.isEmpty else {
            return taken
        }
        RunLoop.main.run(until: Date().addingTimeInterval(0.5))
        hosting.layoutSubtreeIfNeeded()
        let rep = try XCTUnwrap(NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: Int(width * 2), pixelsHigh: Int(height * 2),
                                                 bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                                                 colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0))
        rep.size = NSSize(width: width, height: height)
        hosting.cacheDisplay(in: hosting.bounds, to: rep)
        try FileManager.default.createDirectory(atPath: folder, withIntermediateDirectories: true)
        let file = URL(fileURLWithPath: folder).appendingPathComponent("\(name).png")
        try XCTUnwrap(rep.representation(using: .png, properties: [:])).write(to: file)
        XCTAssertEqual(rep.pixelsWide, Int(width * 2))
        return taken
    }

    func testTheRecordingFaceDraws() throws {
        try draw(Self.recording(), named: "1 Recording (built)")
    }

    func testTheShapingFaceDraws() throws {
        try draw(Self.shaping(), named: "2 Shape the sound (built)")
    }

    func testTheFirstOpenDrawsWithNoTakes() throws {
        try draw(Self.firstOpen(), named: "3 First open, no takes (built)")
    }

    func testWithoutTheMicrophoneItSaysSo() throws {
        try draw(Self.noAccess(), named: "4 No microphone access (built)")
    }

    func testCountingInWithSomethingToSay() throws {
        try draw(Self.countingIn(), named: "5 Counting in, with a problem (built)")
    }

    func testItHoldsTogetherInASmallerWindow() throws {
        try draw(Self.shaping(), named: "6 Shape the sound at 1180 x 720 (built)", width: 1180, height: 720)
        try draw(Self.recording(), named: "7 Recording at 1180 x 720 (built)", width: 1180, height: 720)
    }

    // MARK: The owner's first run (31 Dec 2026)

    /// A picture of a given shape: amber, with a dark shape in the middle so
    /// a picture that has been cut is seen to be cut.
    static func picture(width: Int, height: Int) throws -> CGImage {
        let context = try XCTUnwrap(CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
                                              space: CGColorSpaceCreateDeviceRGB(),
                                              bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
        context.setFillColor(CGColor(red: 0.86, green: 0.55, blue: 0.16, alpha: 1))
        context.fill(CGRect(x: 0, y: 0, width: width, height: height))
        context.setFillColor(CGColor(gray: 0.04, alpha: 1))
        context.fillEllipse(in: CGRect(x: width / 4, y: height / 5, width: width / 2, height: height * 3 / 5))
        return try XCTUnwrap(context.makeImage())
    }

    /// A scene picture wider than the column it sits in made the column as
    /// wide as the picture: it lay over the app's scene list on one side and
    /// the waveform on the other.
    func testAWidePictureKeepsToTheRoomItIsGiven() throws {
        let wide = try Self.picture(width: 972, height: 400)          // 2.43 to 1, the owner's scene picture
        let column = VStack(alignment: .leading, spacing: 10) {
            RTPicture(url: nil, maxPixel: 720, ready: wide) { Color.black }
                .frame(height: 150)
                .frame(maxWidth: .infinity)
            Text("The line to say")
        }
        let taken = NSHostingController(rootView: column).sizeThatFits(in: CGSize(width: 268, height: 600))
        XCTAssertLessThanOrEqual(taken.width, 268.5, "the picture is cut to the column, it does not widen it")
        let tall = try Self.picture(width: 300, height: 900)
        let portrait = RTPicture(url: nil, maxPixel: 136, ready: tall) { Color.black }.frame(width: 34, height: 34)
        let small = NSHostingController(rootView: portrait).sizeThatFits(in: CGSize(width: 200, height: 200))
        XCTAssertEqual(small.width, 34, accuracy: 0.5)
        XCTAssertEqual(small.height, 34, accuracy: 0.5)
    }

    /// The window the owner had open, with a wide scene picture and a line
    /// in Malayalam: everything stays inside the screen.
    func testTheOwnersWindowWithAWideScenePicture() throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("rt-wide-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let file = folder.appendingPathComponent("scene.png")
        let rep = NSBitmapImageRep(cgImage: try Self.picture(width: 972, height: 400))
        try XCTUnwrap(rep.representation(using: .png, properties: [:])).write(to: file)

        var (state, live, sound) = Self.firstOpen()
        state.title = "Narrator · “ആ വനത്തിന്റെ ഹൃദയത്തിൽ, കാലത്തേക്കാൾ പഴക്കമുള്ളൊരു വൃക്ഷം നിന്നിരുന്നു…”"
        state.subtitle = "Record a take · shadow_play_part1"
        state.scene = .init(title: "2 · കാലത്തേക്കാൾ പഴക്കമുള്ള വൃക്ഷം – The Tree Older Than Time", caption: "The Shadow Screen", picture: file)
        state.person = .init(name: "Narrator", detail: "Man, 55", tint: "#c98a3a")
        state.text = "ആ വനത്തിന്റെ ഹൃദയത്തിൽ, കാലത്തേക്കാൾ പഴക്കമുള്ളൊരു വൃക്ഷം നിന്നിരുന്നു…"
        state.after = .init(speaker: "Narrator", text: "അതിന്റെ വേരുകൾ ഭൂമിയുടെ ഹൃദയത്തിൽ തൊട്ടിരുന്നു.")
        state.before = nil
        state.problem = "The microphone's settings changed. It stopped several times in a row, so it was left closed. Choose the microphone again to try once more."
        try draw((state, live, sound), named: "9 The owner's window, wide scene picture (built)", width: 1399, height: 705)
    }

    /// A take minutes long, many takes, long names and a long line: nothing
    /// may push the screen wider than its window.
    func testALongSittingStillFits() throws {
        var (state, live, sound) = Self.shaping()
        state.spanSeconds = 185
        var many: [RecordTakeState.Take] = []
        for number in 1...14 {
            let wave = Self.speech(seed: UInt64(number), seconds: 180, of: 180)
            let ended: String? = number == 5 ? "The microphone was unplugged, so the take ended there." : nil
            many.append(RecordTakeState.Take(id: "take-\(number)", number: number, seconds: 180, wave: wave,
                                             clipped: number == 3, peakDB: -4, endedBecause: ended))
        }
        state.takes = many
        state.takeID = "take-9"
        state.shaped = .init(seconds: 180, tailSeconds: 3, wave: Self.speech(seed: 5, seconds: 180, of: 180, tail: 3))
        state.savedSounds = ["Grandmother's kitchen", "Night bus announcement", "Dream voice, far away", "Radio play 1947"]
        state.soundName = "Dream voice, far away"
        state.text = String(repeating: "The river had been there before the town, and it would be there after. ", count: 12)
        state.title = "The Narrator of the Whole Long Story · “\(state.text.prefix(90))…”"
        state.microphones[0].name = "A Very Long Name For A USB Audio Interface (Revision 2) Front Left"
        live.playheadSeconds = 120
        try draw((state, live, sound), named: "8 A long sitting (built)")
    }

    /// The stages are drawn in a column of a fixed width. Whatever the sound
    /// is set to (every stage on, the longest room name) they must fit it,
    /// or their right-hand edge is cut off by the window.
    func testTheRackFitsItsColumnWhateverTheSoundIs() {
        var everything = VoiceSound.warmNarrator
        everything.echo.on = true
        everything.room.on = true
        everything.room.kind = .mediumChamber
        everything.character.kind = .telephone
        for sound in VoiceSound.oneClick + [everything, .asRecorded] {
            let rack = RTRack(sound: sound, levelNote: "", holdingDownDB: 4) { _ in }
            // Offered the column, the stages take no more: sentences wrap, but
            // dials, names and figures do not shrink, so too many side by side would show here.
            let size = NSHostingController(rootView: rack.stages)
                .sizeThatFits(in: CGSize(width: RTRack.width, height: 4000))
            XCTAssertLessThanOrEqual(size.width, RTRack.width + 0.5, "\(sound.name): the stages fit the column")
            XCTAssertGreaterThan(size.width, 200, "\(sound.name): and were measured")
        }
    }

    func testTheSamplesAreTheDrawingsOwnMoments() {
        let recording = Self.recording()
        XCTAssertEqual(RTBigLane.showing(recording.0, live: recording.1).label, "TAKE 3 · RECORDING")
        XCTAssertEqual(RecordTakeWords.clock(recording.1.seconds), "0:04.310")
        XCTAssertEqual(RecordTakeWords.length(recording.0.guide?.seconds ?? 0), "0:06.9")
        let shaping = Self.shaping()
        XCTAssertEqual(RTBigLane.showing(shaping.0, live: shaping.1).label, "TAKE 2 · WITH EFFECTS · Warm narrator")
        XCTAssertEqual(RecordTakeWords.clock(shaping.1.seconds), "0:02.740")
        XCTAssertEqual(shaping.0.take?.title, "Take 2")
        XCTAssertEqual(Self.speech(seed: 41, seconds: 7.08, tail: 0.8).seconds, 7.88, accuracy: 0.011)
    }
}
