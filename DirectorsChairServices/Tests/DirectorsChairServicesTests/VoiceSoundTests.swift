// DC-0199: the sound of a take as data: the one-click sounds carry the
// report's settings, and a saved sound opens whatever version wrote it.

import XCTest
@testable import DirectorsChairServices

final class VoiceSoundTests: XCTestCase {

    func testOneClickSoundsAreTheSevenInOrderPlusAsRecorded() {
        XCTAssertEqual(VoiceSound.oneClick.map(\.name),
                       ["Clean voice", "Warm narrator", "Small room", "Large hall", "Telephone", "Radio", "Echo"])
        XCTAssertEqual(VoiceSound.all.first, .asRecorded)
        XCTAssertEqual(VoiceSound.all.count, 8)
        XCTAssertTrue(VoiceSound.asRecorded.untouched)
        XCTAssertFalse(VoiceSound.oneClick.contains { $0.untouched })
        for sound in VoiceSound.oneClick {
            XCTAssertEqual(sound, sound.normalised, "\(sound.name) is already inside every range")
            XCTAssertTrue(sound.level.auto)
            XCTAssertEqual(sound.targetLoudness, -16)
            XCTAssertEqual(sound.ceilingDB, -1)
            XCTAssertFalse(sound.usesVoiceIsolation, "the report's sounds do not isolate the voice")
            XCTAssertFalse(sound.usesPitchOrSpeed)
        }
    }

    func testCleanVoiceCarriesTheReportsSettings() {
        let s = VoiceSound.cleanVoice
        XCTAssertEqual(s.cleanUp.rumbleCutHz, 80)
        XCTAssertEqual(s.tone.low.gainDB, 0)
        XCTAssertEqual(s.tone.lowMid, .init(frequencyHz: 300, gainDB: -2, widthOctaves: 1))
        XCTAssertEqual(s.tone.presence, .init(frequencyHz: 4_000, gainDB: 2, widthOctaves: 1))
        XCTAssertEqual(s.tone.air.frequencyHz, 10_000)
        XCTAssertEqual(s.tone.air.gainDB, 1.5)
        XCTAssertTrue(s.deEss.on)
        let c = s.compressor.settings
        XCTAssertEqual(c.thresholdDB, -22, accuracy: 1e-9)
        XCTAssertEqual(c.headroomDB, 8, accuracy: 1e-9)
        XCTAssertEqual(c.attackSeconds, 0.005, accuracy: 1e-9)
        XCTAssertEqual(c.releaseSeconds, 0.12, accuracy: 1e-9)
        XCTAssertFalse(s.usesCharacter || s.usesEcho || s.usesRoom)
    }

    func testTheOtherSixCarryTheReportsSettings() {
        let warm = VoiceSound.warmNarrator
        XCTAssertEqual(warm.cleanUp.rumbleCutHz, 60)
        XCTAssertEqual(warm.tone.low, .init(frequencyHz: 160, gainDB: 3))
        XCTAssertEqual(warm.tone.lowMid, .init(frequencyHz: 350, gainDB: -1.5, widthOctaves: 1))
        XCTAssertEqual(warm.tone.presence, .init(frequencyHz: 3_000, gainDB: 1.5, widthOctaves: 1))
        XCTAssertEqual(warm.tone.air, .init(frequencyHz: 9_000, gainDB: -1))
        XCTAssertEqual(warm.compressor.settings, .init(thresholdDB: -26, headroomDB: 6, attackSeconds: 0.010, releaseSeconds: 0.15))
        XCTAssertTrue(warm.deEss.on)

        XCTAssertEqual(VoiceSound.smallRoom.room, .init(on: true, kind: .smallRoom, amount: 0.18))
        XCTAssertEqual(VoiceSound.largeHall.room, .init(on: true, kind: .largeHall, amount: 0.22))
        XCTAssertEqual(VoiceSound.smallRoom.tone, VoiceSound.cleanVoice.tone)
        XCTAssertEqual(VoiceSound.largeHall.compressor, VoiceSound.cleanVoice.compressor)

        let phone = VoiceSound.telephone
        XCTAssertEqual(phone.cleanUp.rumbleCutHz, 300)
        XCTAssertEqual(phone.tone.presence, .init(frequencyHz: 1_800, gainDB: 4, widthOctaves: 1.5))
        XCTAssertFalse(phone.deEss.on)
        XCTAssertEqual(phone.compressor.settings, .init(thresholdDB: -28, headroomDB: 4, attackSeconds: 0.003, releaseSeconds: 0.08))
        XCTAssertEqual(phone.character.kind, .telephone)

        let radio = VoiceSound.radio
        XCTAssertEqual(radio.cleanUp.rumbleCutHz, 200)
        XCTAssertEqual(radio.tone.presence, .init(frequencyHz: 2_500, gainDB: 3, widthOctaves: 1.5))
        XCTAssertFalse(radio.deEss.on)
        XCTAssertNil(radio.compressor.exact, "Radio is the slider's own heaviest setting")
        XCTAssertEqual(radio.compressor.settings.thresholdDB, -30, accuracy: 1e-9)
        XCTAssertEqual(radio.compressor.settings.headroomDB, 4, accuracy: 1e-9)
        XCTAssertEqual(radio.compressor.settings.attackSeconds, 0.003, accuracy: 1e-9)
        XCTAssertEqual(radio.compressor.settings.releaseSeconds, 0.08, accuracy: 1e-9)
        XCTAssertEqual(radio.character.kind, .radio)

        XCTAssertEqual(VoiceSound.echo.echo, .init(on: true, timeSeconds: 0.28, repeats: 0.30, lowPassHz: 5_000, amount: 0.18))
        XCTAssertTrue(VoiceSound.echo.ringsOn && VoiceSound.largeHall.ringsOn)
        XCTAssertFalse(VoiceSound.cleanVoice.ringsOn)
    }

    func testCompressorAmountRunsThroughTheMeasuredPoints() {
        let middle = VoiceSound.Compressor.settings(forAmount: 0.7)
        XCTAssertEqual(middle.thresholdDB, -26, accuracy: 1e-9)
        XCTAssertEqual(middle.headroomDB, 6, accuracy: 1e-9)
        let light = VoiceSound.Compressor.settings(forAmount: 0)
        let heavy = VoiceSound.Compressor.settings(forAmount: 1)
        XCTAssertGreaterThan(light.thresholdDB, heavy.thresholdDB)
        XCTAssertGreaterThan(light.headroomDB, heavy.headroomDB)
        XCTAssertEqual(VoiceSound.Compressor.settings(forAmount: 7), heavy, "an amount outside 0…1 is held at the end")
        var c = VoiceSound.Compressor(on: true, amount: 0.2)
        c.exact = .init(thresholdDB: -40, headroomDB: 2, attackSeconds: 0.02, releaseSeconds: 0.5)
        XCTAssertEqual(c.settings.thresholdDB, -40, "exact figures win over the amount")
    }

    func testThirteenRoomsByName() {
        XCTAssertEqual(VoiceSound.RoomKind.allCases.count, 13)
        XCTAssertEqual(VoiceSound.RoomKind.smallRoom.presetNumber, 0)
        XCTAssertEqual(VoiceSound.RoomKind.largeHall.presetNumber, 4)
        XCTAssertEqual(VoiceSound.RoomKind.cathedral.presetNumber, 8)
        XCTAssertEqual(VoiceSound.RoomKind.largeHall2.presetNumber, 12)
        XCTAssertEqual(Set(VoiceSound.RoomKind.allCases.map(\.title)).count, 13)
        XCTAssertEqual(VoiceSound.RoomKind.cathedral.measuredTailSeconds, 8.6)
    }

    func testEchoDullnessIsTheLowPassAsAKnob() {
        var echo = VoiceSound.Echo()
        echo.dullness = 0
        XCTAssertEqual(echo.lowPassHz, 15_000, accuracy: 0.01)
        echo.dullness = 1
        XCTAssertEqual(echo.lowPassHz, 1_000, accuracy: 0.01)
        echo.lowPassHz = 5_000
        let knob = echo.dullness
        echo.dullness = knob
        XCTAssertEqual(echo.lowPassHz, 5_000, accuracy: 0.01)
    }

    func testRoundTripThroughJSON() throws {
        for sound in VoiceSound.all {
            let data = try JSONEncoder().encode(sound)
            XCTAssertEqual(try JSONDecoder().decode(VoiceSound.self, from: data), sound, sound.name)
        }
    }

    func testOpensWhateverVersionWroteIt() throws {
        // Nothing at all: a plain sound.
        XCTAssertEqual(try JSONDecoder().decode(VoiceSound.self, from: Data("{}".utf8)), VoiceSound())

        // Fields this version has never heard of, a stage that is missing,
        // a room and a character it does not know, a figure of the wrong kind.
        let future = """
        {"name":"From the future","shimmer":{"on":true,"depth":3},
         "level":{"auto":false,"trimDB":2.5,"curve":"s"},
         "room":{"on":true,"kind":"moonCrater","amount":0.3},
         "character":{"kind":"megaphone","pitchCents":"high","speed":1.1},
         "echo":{"on":true},"targetLoudness":-18}
        """
        let sound = try JSONDecoder().decode(VoiceSound.self, from: Data(future.utf8))
        XCTAssertEqual(sound.name, "From the future")
        XCTAssertEqual(sound.level, .init(auto: false, trimDB: 2.5))
        XCTAssertEqual(sound.room, .init(on: true, kind: .smallRoom, amount: 0.3), "an unknown room falls back to the first")
        XCTAssertEqual(sound.character.kind, .off)
        XCTAssertEqual(sound.character.pitchCents, 0)
        XCTAssertEqual(sound.character.speed, 1.1)
        XCTAssertEqual(sound.echo, .init(on: true), "missing figures take their usual values")
        XCTAssertEqual(sound.targetLoudness, -18)
        XCTAssertEqual(sound.compressor, VoiceSound.Compressor())
        XCTAssertEqual(sound.ceilingDB, -1)
    }

    func testNormalisedKeepsEveryFigureInsideWhatTheEffectsAccept() {
        var wild = VoiceSound.cleanVoice
        wild.level.trimDB = 90
        wild.cleanUp.rumbleCutHz = 5
        wild.cleanUp.voiceIsolation = 3
        wild.tone.presence = .init(frequencyHz: 90_000, gainDB: 60, widthOctaves: 0)
        wild.compressor.amount = -2
        wild.character.pitchCents = .nan
        wild.character.speed = 9
        wild.echo.repeats = 1.5
        wild.echo.timeSeconds = 30
        wild.room.amount = -1
        wild.targetLoudness = 0
        wild.ceilingDB = 6
        let s = wild.normalised
        XCTAssertEqual(s.level.trimDB, 12)
        XCTAssertEqual(s.cleanUp.rumbleCutHz, 20)
        XCTAssertEqual(s.cleanUp.voiceIsolation, 1)
        XCTAssertEqual(s.tone.presence, .init(frequencyHz: 20_000, gainDB: 12, widthOctaves: 0.05))
        XCTAssertEqual(s.compressor.amount, 0)
        XCTAssertEqual(s.character.pitchCents, 0)
        XCTAssertEqual(s.character.speed, 2)
        XCTAssertEqual(s.echo.repeats, 0.9)
        XCTAssertEqual(s.echo.timeSeconds, 2)
        XCTAssertEqual(s.room.amount, 0)
        XCTAssertEqual(s.targetLoudness, -5)
        XCTAssertEqual(s.ceilingDB, 0)
    }

    func testEveryStageCanBeOff() {
        let plain = VoiceSound()
        XCTAssertFalse(plain.usesRumbleCut || plain.usesVoiceIsolation || plain.usesTone || plain.deEss.on
                       || plain.compressor.on || plain.usesCharacter || plain.usesPitchOrSpeed
                       || plain.usesEcho || plain.usesRoom)
        var toneOnButFlat = plain
        toneOnButFlat.tone.on = true
        XCTAssertFalse(toneOnButFlat.usesTone, "a tone stage with every band at 0 dB does nothing")
        var roomAtNothing = plain
        roomAtNothing.room = .init(on: true, kind: .cathedral, amount: 0)
        XCTAssertFalse(roomAtNothing.usesRoom)
    }
}
