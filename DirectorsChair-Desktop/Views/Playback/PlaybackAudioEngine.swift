//
//  PlaybackAudioEngine.swift
//  DirectorsChair-Desktop
//
//  Manages AVAudioPlayer instances for TTS dialogue audio playback, and
//  for the music tracks and sound notes laid under it (DC-0190).
//  Players are started once at the correct offset and left to play freely —
//  no per-frame drift correction (which causes audible stutter).
//  Seeking only happens on explicit user scrub.
//

import Foundation
import AVFoundation
import DirectorsChairCore
import DirectorsChairServices

@MainActor
class PlaybackAudioEngine {
    // MARK: - Private
    private var players: [String: AVAudioPlayer] = [:]  // keyed by dialogueId
    private var cues: [AudioCue] = []
    private var cueCharacterMap: [String: String] = [:]  // dialogueId → character name
    private var currentlyPlayingIds: Set<String> = []
    private var volume: Double = 1.0
    private var speed: Double = 1.0

    // MARK: - Music and sound notes
    private var soundPlayers: [String: AVAudioPlayer] = [:]  // keyed by the track's or the note's id
    private var laidSounds: [FilmSound.Sound] = []
    private var playingSoundIds: Set<String> = []
    /// Sounds handed to the system ahead of their moment, with the device
    /// time at which each begins.
    private var pendingStarts: [String: TimeInterval] = [:]

    // MARK: - Preloading

    func preloadAudio(cues: [AudioCue], basePath: URL?) {
        stopAll()
        self.cues = cues
        players.removeAll()
        cueCharacterMap.removeAll()

        guard let base = basePath else { return }

        for cue in cues {
            cueCharacterMap[cue.dialogueId] = cue.character
            let url = base.appendingPathComponent(cue.audioFilePath)
            guard FileManager.default.fileExists(atPath: url.path) else { continue }

            do {
                let player = try AVAudioPlayer(contentsOf: url)
                player.enableRate = true
                player.prepareToPlay()
                players[cue.dialogueId] = player
            } catch {
                debugLog("PlaybackAudioEngine: Failed to load \(cue.audioFilePath): \(error)")
            }
        }

        debugLog("PlaybackAudioEngine: Preloaded \(players.count)/\(cues.count) audio cues")
    }

    // MARK: - Sync (called throttled ~15fps during playback)

    func syncAudio(to currentTime: CGFloat, speed: Double, volume: Double, mutedCharacters: Set<String> = []) {
        self.volume = volume
        self.speed = speed

        // Determine which cues should be active
        var activeDialogueIds = Set<String>()
        var activeCueMap: [String: AudioCue] = [:]
        for cue in cues {
            if currentTime >= cue.startTime && currentTime < cue.startTime + cue.duration {
                // Skip muted characters
                if mutedCharacters.contains(cue.character) { continue }
                activeDialogueIds.insert(cue.dialogueId)
                activeCueMap[cue.dialogueId] = cue
            }
        }

        // Stop cues that fell out of range or belong to now-muted characters
        let toStop = currentlyPlayingIds.subtracting(activeDialogueIds)
        for dialogueId in toStop {
            players[dialogueId]?.stop()
        }
        currentlyPlayingIds.subtract(toStop)

        // Start new cues (fire-and-forget — no drift correction during playback)
        let toStart = activeDialogueIds.subtracting(currentlyPlayingIds)
        for dialogueId in toStart {
            guard let player = players[dialogueId],
                  let cue = activeCueMap[dialogueId] else { continue }

            let offset = max(0, TimeInterval(currentTime - cue.startTime))
            player.currentTime = offset
            player.volume = Float(volume)
            player.rate = Float(speed)
            player.play()
            currentlyPlayingIds.insert(dialogueId)
        }
    }

    // MARK: - Seek (called only on explicit user scrub)

    func seek(to currentTime: CGFloat, speed: Double, volume: Double) {
        self.volume = volume
        self.speed = speed

        // Stop everything first
        for dialogueId in currentlyPlayingIds {
            players[dialogueId]?.stop()
        }
        currentlyPlayingIds.removeAll()

        // Start any cues that overlap the new time
        for cue in cues {
            if currentTime >= cue.startTime && currentTime < cue.startTime + cue.duration {
                guard let player = players[cue.dialogueId] else { continue }
                let offset = max(0, TimeInterval(currentTime - cue.startTime))
                player.currentTime = offset
                player.volume = Float(volume)
                player.rate = Float(speed)
                player.play()
                currentlyPlayingIds.insert(cue.dialogueId)
            }
        }
    }

    // MARK: - Controls

    func pauseAll() {
        for dialogueId in currentlyPlayingIds {
            players[dialogueId]?.pause()
        }
    }

    func resumeAll(speed: Double) {
        self.speed = speed
        for dialogueId in currentlyPlayingIds {
            guard let player = players[dialogueId] else { continue }
            player.rate = Float(speed)
            player.play()
        }
    }

    func stopAll() {
        for (_, player) in players {
            player.stop()
            player.currentTime = 0
        }
        currentlyPlayingIds.removeAll()
    }

    func setVolume(_ vol: Double) {
        volume = vol
        for dialogueId in currentlyPlayingIds {
            players[dialogueId]?.volume = Float(vol)
        }
    }

    func setSpeed(_ spd: Double) {
        speed = spd
        for dialogueId in currentlyPlayingIds {
            players[dialogueId]?.rate = Float(spd)
        }
    }

    func stopCharacter(_ character: String) {
        for dialogueId in currentlyPlayingIds {
            if cueCharacterMap[dialogueId] == character {
                players[dialogueId]?.stop()
            }
        }
        currentlyPlayingIds = currentlyPlayingIds.filter { cueCharacterMap[$0] != character }
    }

    // MARK: - Music and sound notes (DC-0190)
    //
    // Everything laid under the voices: music tracks, and the ambience,
    // effects and music cues that have a sound file. When each is heard,
    // how loud, and where in its file it is at a moment of the film are
    // FilmSound's answers; this only moves players to match. The method
    // names keep "soundtrack" from when music tracks were all there was.

    /// Seconds between two calls of `syncSoundtracks`: a fade rides the
    /// level across them.
    private static let fadeStep: TimeInterval = 0.07

    /// How far ahead of its moment a sound is handed to the system, in
    /// real seconds. Longer than the gap between two syncs, so while the
    /// film runs every sound starts exactly on its moment instead of at
    /// the first sync after it: an effect placed on a word lands on the word.
    static let leadTime: TimeInterval = 0.15

    /// The sounds of the film this engine plays: everything but the voice
    /// takes (the dialogue players have those) that has a file with sound in it.
    static func played(_ sounds: [FilmSound.Sound]) -> [FilmSound.Sound] {
        sounds.filter { $0.kind != .voice && !$0.file.isEmpty && $0.heard > 0 }
    }

    func preloadSounds(_ sounds: [FilmSound.Sound], basePath: URL?) {
        stopAllSoundtracks()
        laidSounds = Self.played(sounds)
        soundPlayers.removeAll()

        guard let base = basePath else { return }

        for sound in laidSounds {
            let url = base.appendingPathComponent(sound.file)
            guard FileManager.default.fileExists(atPath: url.path) else { continue }

            do {
                let player = try AVAudioPlayer(contentsOf: url)
                player.enableRate = true
                player.numberOfLoops = sound.loop ? -1 : 0
                player.prepareToPlay()
                soundPlayers[sound.id] = player
            } catch {
                debugLog("PlaybackAudioEngine: Failed to load \(sound.file): \(error)")
            }
        }

        debugLog("PlaybackAudioEngine: Preloaded \(soundPlayers.count)/\(laidSounds.count) music tracks and sounds")
    }

    /// The sounds this engine plays, and the ones playing or handed over
    /// to start: for tests, and for saying what is on.
    var soundsLaid: [FilmSound.Sound] { laidSounds }
    var soundsPlaying: Set<String> { playingSoundIds }
    var soundsWaiting: Set<String> { Set(pendingStarts.keys) }

    /// What to do with one sound at a moment of the film. Kept apart from
    /// the players so the choice can be tested without making a sound.
    enum Step: Equatable {
        /// It is sounding: hold it at this level.
        case hold(level: Double)
        /// It should be sounding and is not: start it this far into its file.
        case start(at: Double, level: Double)
        /// Its moment is this many real seconds away: hand it over to start then.
        case schedule(in: Double, level: Double)
        /// It is waiting for its moment, or is not due: leave it.
        case leave
        /// It is past its end, or muted: stop it.
        case stop
    }

    static func step(for sound: FilmSound.Sound, at time: Double, speed: Double, volume: Double,
                     playing: Bool, waiting: Bool) -> Step {
        if sound.muted { return playing ? .stop : .leave }
        if let position = FilmSound.filePosition(of: sound, at: time) {
            let level = volume * FilmSound.gain(of: sound, at: time)
            if playing { return .hold(level: level) }
            // Noticed just after its moment (Play pressed a breath before
            // it): begin at its first sample, so an effect keeps its attack.
            return .start(at: position < leadTime ? 0 : position, level: level)
        }
        if playing { return waiting && time < sound.span.start ? .leave : .stop }
        let wait = (sound.span.start - time) / max(0.1, speed)
        if wait > 0, wait <= leadTime {
            return .schedule(in: wait, level: volume * FilmSound.gain(of: sound, at: sound.span.start))
        }
        return .leave
    }

    func syncSoundtracks(to currentTime: CGFloat, speed: Double, volume: Double) {
        let time = Double(currentTime)
        for sound in laidSounds {
            guard let player = soundPlayers[sound.id] else { continue }
            // A sound handed over ahead of its moment has begun once the
            // device's clock passes that moment.
            if let due = pendingStarts[sound.id], player.deviceCurrentTime >= due { pendingStarts[sound.id] = nil }
            switch Self.step(for: sound, at: time, speed: speed, volume: volume,
                             playing: playingSoundIds.contains(sound.id), waiting: pendingStarts[sound.id] != nil) {
            case .hold(let level):
                guard pendingStarts[sound.id] == nil else { break }
                if abs(player.rate - Float(speed)) > 0.001 { player.rate = Float(speed) }
                if sound.fadeIn > 0 || sound.fadeOut > 0 {
                    player.setVolume(Float(level), fadeDuration: Self.fadeStep)
                } else if abs(player.volume - Float(level)) > 0.001 {
                    player.volume = Float(level)
                }
            case .start(let position, let level):
                start(player, id: sound.id, at: position, level: Float(level), speed: speed)
            case .schedule(let wait, let level):
                player.currentTime = 0
                player.volume = Float(level)
                player.rate = Float(speed)
                let due = player.deviceCurrentTime + wait
                player.play(atTime: due)
                pendingStarts[sound.id] = due
                playingSoundIds.insert(sound.id)
            case .stop:
                player.stop()
                playingSoundIds.remove(sound.id)
                pendingStarts[sound.id] = nil
            case .leave:
                break
            }
        }
    }

    private func start(_ player: AVAudioPlayer, id: String, at position: Double, level: Float, speed: Double) {
        player.currentTime = min(position, max(0, player.duration - 0.01))
        player.volume = level
        player.rate = Float(speed)
        player.play()
        playingSoundIds.insert(id)
    }

    func pauseAllSoundtracks() {
        for id in playingSoundIds {
            guard let player = soundPlayers[id] else { continue }
            if let due = pendingStarts[id], player.deviceCurrentTime < due {
                // Handed over and not begun: take it back, or it would
                // start in the middle of the pause. The next sync hands
                // it over again.
                player.stop()
                playingSoundIds.remove(id)
            } else {
                player.pause()
            }
        }
        pendingStarts.removeAll()
    }

    func resumeAllSoundtracks(speed: Double) {
        for id in playingSoundIds {
            guard let player = soundPlayers[id] else { continue }
            player.rate = Float(speed)
            player.play()
        }
    }

    func stopAllSoundtracks() {
        for (_, player) in soundPlayers {
            player.stop()
            player.currentTime = 0
        }
        playingSoundIds.removeAll()
        pendingStarts.removeAll()
    }

    func seekSoundtracks(to currentTime: CGFloat, speed: Double, volume: Double) {
        stopAllSoundtracks()
        let time = Double(currentTime)
        for sound in laidSounds {
            guard let player = soundPlayers[sound.id], !sound.muted,
                  let position = FilmSound.filePosition(of: sound, at: time) else { continue }
            start(player, id: sound.id, at: position, level: Float(volume * FilmSound.gain(of: sound, at: time)), speed: speed)
        }
    }
}
