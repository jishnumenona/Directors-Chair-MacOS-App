// DirectorsChairServices/Sound/Effects/VoiceChain.swift
//
// DC-0199: one `VoiceSound` as a row of the effects macOS ships with. The
// same row is built for the finished file (`VoiceRenderer`) and for
// listening (`VoicePreviewEngine`), so what is heard is what is written.
//
//   level → voice isolation → pitch and speed → rumble cut and tone →
//   de-ess → compressor → character (distortion, then band limits) →
//   echo → room (one channel in, two out, folded back to one) → limiter
//
// The row always runs at 48 kHz, one channel. That is the rate every figure
// in the research report was measured at (the hidden delay of voice
// isolation in particular), so takes at 24 kHz and 44.1 kHz are converted on
// the way in and back on the way out instead of trusting each effect at
// rates nobody measured.
//
// Things the system does that this file works around (all measured):
//   • A fresh effect does not hold its advertised defaults, so every
//     parameter is set here.
//   • A reverb room chosen with `loadFactoryPreset` before the engine starts
//     is silently ignored; the room is set as a property instead.
//   • A mixer's volume set before the mixer joins an engine is forgotten, so
//     volumes are set after connecting.
//   • The reverb gives the voice at full level in both channels and a mixer
//     folds two channels to one as (left + right) × 0.707, which is 3 dB too
//     loud; the fold runs at 0.707 so the voice passes at its own level.

import AudioToolbox
import AVFAudio
import Foundation

/// The two gains that depend on the take itself.
public struct VoiceGains: Equatable, Sendable {
    /// Applied first: brings the take to the working level (or is the trim,
    /// when the sound does not match loudness).
    public var levelDB: Double
    /// Applied at the limiter: brings the result to the target loudness.
    public var makeUpDB: Double

    public init(levelDB: Double = 0, makeUpDB: Double = 0) {
        self.levelDB = levelDB
        self.makeUpDB = makeUpDB
    }
}

final class VoiceChain {

    static let sampleRate: Double = 48_000

    /// Voice isolation delays the sound by this many frames at 48 kHz while
    /// telling the system it delays by none (measured for the report, and
    /// again by this package's tests).
    static let isolationHiddenDelay = 2_704

    enum Layout {
        /// Only the stages that are on. Used for the file.
        case exact
        /// Stages that can be switched without rebuilding are always there
        /// and switched with their bypass. Used for listening.
        case live
    }

    /// Which effects the row is made of. Two sounds with the same structure
    /// differ only in settings and can be exchanged while playing.
    struct Structure: Equatable {
        var untouched = false
        var isolation = false
        var pitchAndSpeed = false
        var shape = false
        var deEss = false
        var compressor = false
        var character = false
        var echo = false
        var room = false
    }

    static func structure(for sound: VoiceSound, layout: Layout) -> Structure {
        if sound.untouched { return Structure(untouched: true) }
        let live = layout == .live
        return Structure(untouched: false,
                         isolation: sound.usesVoiceIsolation,
                         pitchAndSpeed: sound.usesPitchOrSpeed,
                         shape: live || sound.usesRumbleCut || sound.usesTone,
                         deEss: live || sound.deEss.on,
                         compressor: live || sound.compressor.on,
                         character: live || sound.usesCharacter,
                         echo: live || sound.usesEcho,
                         room: sound.usesRoom)
    }

    /// The fixed gain after the limiter. The system's limiter holds peaks at
    /// full level and has no ceiling control of its own.
    static func ceilingGain(for sound: VoiceSound) -> Float {
        sound.untouched ? 1 : Float(SoundMeasure.linear(sound.normalised.ceilingDB))
    }

    let layout: Layout
    let structure: Structure

    private let level: AVAudioUnitEQ
    private let isolation: AVAudioUnitEffect?
    private let pitchAndSpeed: AVAudioUnitTimePitch?
    private let shape: AVAudioUnitEQ?
    private let deEss: AVAudioUnitEffect?
    private let compressor: AVAudioUnitEffect?
    private let distortion: AVAudioUnitDistortion?
    private let bandLimits: AVAudioUnitEQ?
    private let echo: AVAudioUnitDelay?
    private let room: AVAudioUnitReverb?
    private let fold: AVAudioMixerNode?
    private let limiter: AVAudioUnitEffect?

    private var loadedCharacter: VoiceSound.CharacterKind?
    private var loadedRoom: VoiceSound.RoomKind?

    /// The effects in the order the sound passes through them.
    let nodes: [AVAudioNode]

    init(sound: VoiceSound, layout: Layout) throws {
        self.layout = layout
        let structure = Self.structure(for: sound, layout: layout)
        self.structure = structure

        level = AVAudioUnitEQ(numberOfBands: 1)
        isolation = structure.isolation
            ? try Self.effect(kAudioUnitSubType_AUSoundIsolation, called: "voice isolation") : nil
        pitchAndSpeed = structure.pitchAndSpeed ? AVAudioUnitTimePitch() : nil
        shape = structure.shape ? AVAudioUnitEQ(numberOfBands: 6) : nil
        deEss = structure.deEss
            ? try Self.effect(kAudioUnitSubType_MultiBandCompressor, called: "de-ess") : nil
        compressor = structure.compressor
            ? try Self.effect(kAudioUnitSubType_DynamicsProcessor, called: "compressor") : nil
        distortion = structure.character ? AVAudioUnitDistortion() : nil
        bandLimits = structure.character ? AVAudioUnitEQ(numberOfBands: 4) : nil
        echo = structure.echo ? AVAudioUnitDelay() : nil
        room = structure.room ? AVAudioUnitReverb() : nil
        fold = structure.room ? AVAudioMixerNode() : nil
        limiter = structure.untouched ? nil : try Self.effect(kAudioUnitSubType_PeakLimiter, called: "limiter")

        let row: [AVAudioNode?] = [level, isolation, pitchAndSpeed, shape, deEss, compressor,
                                   distortion, bandLimits, echo, room, fold, limiter]
        nodes = row.compactMap { $0 }
    }

    // MARK: Joining an engine

    /// Puts the row between `source` and `sink` and applies the settings.
    func connect(in engine: AVAudioEngine, from source: AVAudioNode, to sink: AVAudioNode,
                 sound: VoiceSound, gains: VoiceGains) {
        let one = VoiceAudio.format(sampleRate: Self.sampleRate, channels: 1)
        let two = VoiceAudio.format(sampleRate: Self.sampleRate, channels: 2)
        nodes.forEach { engine.attach($0) }
        var previous = source
        for node in nodes {
            engine.connect(previous, to: node, format: previous === room ? two : one)
            previous = node
        }
        engine.connect(previous, to: sink, format: one)
        fold?.outputVolume = Float(0.5.squareRoot())
        apply(sound, gains: gains)
    }

    func remove(from engine: AVAudioEngine) {
        for node in nodes where node.engine === engine {
            engine.disconnectNodeOutput(node)
            engine.detach(node)
        }
    }

    // MARK: Settings

    /// Sets every figure of the row. `sound` must have this row's structure.
    func apply(_ sound: VoiceSound, gains: VoiceGains) {
        let s = sound.normalised

        level.globalGain = Float(min(24, max(-96, gains.levelDB)))

        if let isolation {
            Self.set(isolation, kAUSoundIsolationParam_SoundToIsolate, Float(kAUSoundIsolationSoundType_Voice))
            Self.set(isolation, kAUSoundIsolationParam_WetDryMixPercent, Float(s.cleanUp.voiceIsolation * 100))
        }

        if let pitchAndSpeed {
            pitchAndSpeed.pitch = Float(s.character.pitchCents)
            pitchAndSpeed.rate = Float(s.character.speed)
            pitchAndSpeed.overlap = 8
        }

        if let shape {
            let cut = s.usesRumbleCut
            Self.band(shape.bands[0], .highPass, s.cleanUp.rumbleCutHz, on: cut)
            Self.band(shape.bands[1], .highPass, s.cleanUp.rumbleCutHz, on: cut)
            Self.band(shape.bands[2], .lowShelf, s.tone.low.frequencyHz, gain: s.tone.low.gainDB,
                      on: s.tone.on && s.tone.low.gainDB != 0)
            Self.band(shape.bands[3], .parametric, s.tone.lowMid.frequencyHz, gain: s.tone.lowMid.gainDB,
                      width: s.tone.lowMid.widthOctaves, on: s.tone.on && s.tone.lowMid.gainDB != 0)
            Self.band(shape.bands[4], .parametric, s.tone.presence.frequencyHz, gain: s.tone.presence.gainDB,
                      width: s.tone.presence.widthOctaves, on: s.tone.on && s.tone.presence.gainDB != 0)
            Self.band(shape.bands[5], .highShelf, s.tone.air.frequencyHz, gain: s.tone.air.gainDB,
                      on: s.tone.on && s.tone.air.gainDB != 0)
            shape.globalGain = 0
        }

        if let deEss {
            // A four-band compressor with its first three bands squeezed
            // below 21 Hz and left idle, so only what lies above 6 kHz is
            // turned down, and only when it is loud.
            Self.set(deEss, kMultibandCompressorParam_Pregain, 0)
            Self.set(deEss, kMultibandCompressorParam_Postgain, 0)
            Self.set(deEss, kMultibandCompressorParam_Crossover1, 20)
            Self.set(deEss, kMultibandCompressorParam_Crossover2, 21)
            Self.set(deEss, kMultibandCompressorParam_Crossover3, 6_000)
            for id in [kMultibandCompressorParam_Threshold1, kMultibandCompressorParam_Threshold2, kMultibandCompressorParam_Threshold3] {
                Self.set(deEss, id, 0)
            }
            for id in [kMultibandCompressorParam_Headroom1, kMultibandCompressorParam_Headroom2, kMultibandCompressorParam_Headroom3] {
                Self.set(deEss, id, 40)
            }
            Self.set(deEss, kMultibandCompressorParam_Threshold4, -35)
            Self.set(deEss, kMultibandCompressorParam_Headroom4, 6)
            Self.set(deEss, kMultibandCompressorParam_AttackTime, 0.001)
            Self.set(deEss, kMultibandCompressorParam_ReleaseTime, 0.05)
            for id in [kMultibandCompressorParam_EQ1, kMultibandCompressorParam_EQ2, kMultibandCompressorParam_EQ3, kMultibandCompressorParam_EQ4] {
                Self.set(deEss, id, 0)
            }
            deEss.bypass = !s.deEss.on
        }

        if let compressor {
            let c = s.compressor.settings
            Self.set(compressor, kDynamicsProcessorParam_Threshold, Float(c.thresholdDB))
            Self.set(compressor, kDynamicsProcessorParam_HeadRoom, Float(c.headroomDB))
            Self.set(compressor, kDynamicsProcessorParam_ExpansionRatio, 1)
            Self.set(compressor, kDynamicsProcessorParam_ExpansionThreshold, -100)
            Self.set(compressor, kDynamicsProcessorParam_AttackTime, Float(c.attackSeconds))
            Self.set(compressor, kDynamicsProcessorParam_ReleaseTime, Float(c.releaseSeconds))
            Self.set(compressor, kDynamicsProcessorParam_OverallGain, 0)
            compressor.bypass = !s.compressor.on
        }

        if let distortion, let bandLimits {
            switch s.character.kind {
            case .off:
                distortion.bypass = true
                bandLimits.bypass = true
            case .telephone:
                // The system's "decimated 2" grit at a low mix, then the
                // band a telephone line passes.
                if loadedCharacter != .telephone { distortion.loadFactoryPreset(.multiDecimated2) }
                distortion.preGain = 6.5        // the preset's own figure, restated so it cannot drift
                distortion.wetDryMix = 15
                Self.band(bandLimits.bands[0], .highPass, 300, on: true)
                Self.band(bandLimits.bands[1], .highPass, 300, on: true)
                Self.band(bandLimits.bands[2], .lowPass, 3_400, on: true)
                Self.band(bandLimits.bands[3], .lowPass, 3_400, on: true)
                distortion.bypass = false
                bandLimits.bypass = false
            case .radio:
                // A plain soft overdrive (every other stage of the distortion
                // unit switched off), then the band of a small radio.
                Self.set(distortion, kDistortionParam_DelayMix, 0)
                Self.set(distortion, kDistortionParam_DecimationMix, 0)
                Self.set(distortion, kDistortionParam_PolynomialMix, 0)
                Self.set(distortion, kDistortionParam_RingModMix, 0)
                distortion.preGain = 10
                distortion.wetDryMix = 100
                Self.band(bandLimits.bands[0], .highPass, 200, on: true)
                Self.band(bandLimits.bands[1], .highPass, 200, on: false)
                Self.band(bandLimits.bands[2], .lowPass, 5_000, on: true)
                Self.band(bandLimits.bands[3], .lowPass, 5_000, on: true)
                distortion.bypass = false
                bandLimits.bypass = false
            }
            bandLimits.globalGain = 0
            loadedCharacter = s.character.kind
        }

        if let echo {
            echo.delayTime = s.echo.timeSeconds
            echo.feedback = Float(s.echo.repeats * 100)
            echo.lowPassCutoff = Float(s.echo.lowPassHz)
            echo.wetDryMix = Float(s.echo.amount * 100)
            echo.bypass = !s.usesEcho
        }

        if let room {
            if loadedRoom != s.room.kind {
                var preset = AUPreset(presetNumber: Int32(s.room.kind.presetNumber), presetName: nil)
                AudioUnitSetProperty(room.audioUnit, kAudioUnitProperty_PresentPreset, kAudioUnitScope_Global, 0,
                                     &preset, UInt32(MemoryLayout<AUPreset>.size))
                loadedRoom = s.room.kind
            }
            room.wetDryMix = Float(s.room.amount * 100)
        }

        if let limiter {
            Self.set(limiter, kLimiterParam_AttackTime, 0.002)
            Self.set(limiter, kLimiterParam_DecayTime, 0.02)
            // The limiter holds peaks at 0 dBFS and the fixed gain after it
            // lowers everything by the ceiling, so the ceiling is added back
            // here: with no make-up the take passes at its own level.
            Self.set(limiter, kLimiterParam_PreGain, Float(min(40, max(-40, gains.makeUpDB - s.ceilingDB))))
        }
    }

    // MARK: Delay

    /// How many frames (at 48 kHz) the row delays the sound: what each
    /// effect declares, plus what voice isolation does without declaring it.
    /// A bypassed effect adds nothing (measured).
    var latencyFrames: Int {
        var frames = 0
        for node in nodes {
            guard let unit = node as? AVAudioUnit else { continue }
            if let effect = unit as? AVAudioUnitEffect, effect.bypass { continue }
            frames += Int((unit.auAudioUnit.latency * Self.sampleRate).rounded())
        }
        if isolation != nil { frames += Self.isolationHiddenDelay }
        return frames
    }

    /// How hard the compressor is working right now, in dB (0…20). For a meter.
    var compressionDB: Float {
        guard let compressor, !compressor.bypass else { return 0 }
        var value: AudioUnitParameterValue = 0
        AudioUnitGetParameter(compressor.audioUnit, kDynamicsProcessorParam_CompressionAmount, kAudioUnitScope_Global, 0, &value)
        return value
    }

    // MARK: Pieces

    private static func effect(_ subType: OSType, called name: String) throws -> AVAudioUnitEffect {
        var description = AudioComponentDescription(componentType: kAudioUnitType_Effect,
                                                    componentSubType: subType,
                                                    componentManufacturer: kAudioUnitManufacturer_Apple,
                                                    componentFlags: 0, componentFlagsMask: 0)
        // Asking for an effect the Mac does not have stops the app, so look first.
        guard AudioComponentFindNext(nil, &description) != nil else {
            throw VoiceRenderError.unitMissing("This Mac does not have the system's \(name) effect, so that part of the sound cannot be made. Switch it off and try again.")
        }
        return AVAudioUnitEffect(audioComponentDescription: description)
    }

    private static func set(_ unit: AVAudioUnit, _ parameter: AudioUnitParameterID, _ value: Float) {
        AudioUnitSetParameter(unit.audioUnit, parameter, kAudioUnitScope_Global, 0, value, 0)
    }

    private static func band(_ band: AVAudioUnitEQFilterParameters, _ type: AVAudioUnitEQFilterType,
                             _ frequency: Double, gain: Double = 0, width: Double = 1, on: Bool) {
        band.filterType = type
        band.frequency = Float(min(frequency, sampleRate / 2 - 1))
        band.gain = Float(gain)
        band.bandwidth = Float(width)
        band.bypass = !on
    }
}
