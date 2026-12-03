import AVFoundation
import Foundation

// Math's sound: effects, the running music, and a bed of sound for wherever
// the run is (MathAssets/audio, all public domain or made for this; see
// CREDITS.txt there). The music goes through a speed-and-pitch unit and a
// reverb, so that as the school goes wrong the same tune slows, sinks and
// echoes instead of a different one starting.
//
// Tuttle Town plays its effects through here too (doors, footsteps, the
// scooters: HouseSounds.swift), with a loop of its own for a motor's hum.
// It says it's listening (`keep`) for as long as it's on screen, so that
// Math going quiet (`rest`) doesn't take the town's sound with it.

final class MathAudio {
    static let shared = MathAudio()

    private let engine = AVAudioEngine()
    private let queue = DispatchQueue(label: "math.audio")
    private var buffers: [String: AVAudioPCMBuffer] = [:]
    private var voices: [AVAudioPlayerNode] = []
    private var nextVoice = 0
    private let effects = AVAudioMixerNode()

    private let music = AVAudioPlayerNode()
    private let warp = AVAudioUnitTimePitch()
    private let echo = AVAudioUnitReverb()
    private let bed = AVAudioPlayerNode()
    private var musicName: String?
    private var bedName: String?
    private var ready = false
    /// A loop for something that goes on and changes pitch as it goes: a scooter's motor.
    private let hum = AVAudioPlayerNode()
    private let humSpeed = AVAudioUnitVarispeed()
    private var humName: String?
    /// Who else wants the effects kept going while Math's quiet: the town.
    private var keepers: Set<String> = []
    /// Math's asked for quiet, and nothing of its own is playing.
    private var resting = true

    var musicOn = true { didSet { queue.async { self.music.volume = self.musicOn ? 0.55 : 0 } } }
    var effectsOn = true { didSet { queue.async { self.effects.outputVolume = self.effectsOn ? 1 : 0; self.bed.volume = self.effectsOn ? 0.5 : 0 } } }

    private static let format = AVAudioFormat(standardFormatWithSampleRate: 44100, channels: 2)!

    private init() {}

    /// Build the engine and read the effects in. Safe to call again.
    func prepare() {
        queue.async { [self] in
            resting = false
            wake()
        }
    }

    /// Effects are wanted by somebody else as well (the town), until they `letGo`: the engine's kept going for them
    /// whatever Math does.
    func keep(_ who: String) {
        queue.async { [self] in
            keepers.insert(who)
            wake()
        }
    }

    func letGo(_ who: String) {
        queue.async { [self] in
            guard keepers.remove(who) != nil else { return }
            hum.stop()
            humName = nil
            if keepers.isEmpty, resting, ready { engine.pause() }
        }
    }

    /// On the queue: the engine built, if it isn't yet, and running.
    private func wake() {
        guard !ready else {
            if !engine.isRunning { try? engine.start() }
            return
        }
        #if os(iOS)
        try? AVAudioSession.sharedInstance().setCategory(.ambient, options: [.mixWithOthers])
        try? AVAudioSession.sharedInstance().setActive(true)
        #endif
        engine.attach(effects)
        engine.connect(effects, to: engine.mainMixerNode, format: Self.format)
        for _ in 0..<10 {
            let v = AVAudioPlayerNode()
            engine.attach(v)
            engine.connect(v, to: effects, format: Self.format)
            voices.append(v)
        }
        for node in [music, bed] { engine.attach(node) }
        engine.attach(warp)
        engine.attach(echo)
        echo.loadFactoryPreset(.cathedral)
        echo.wetDryMix = 0
        engine.connect(music, to: warp, format: Self.format)
        engine.connect(warp, to: echo, format: Self.format)
        engine.connect(echo, to: engine.mainMixerNode, format: Self.format)
        engine.connect(bed, to: engine.mainMixerNode, format: Self.format)
        engine.attach(hum)
        engine.attach(humSpeed)
        engine.connect(hum, to: humSpeed, format: Self.format)
        engine.connect(humSpeed, to: effects, format: Self.format)
        music.volume = musicOn ? 0.55 : 0
        bed.volume = effectsOn ? 0.5 : 0
        effects.outputVolume = effectsOn ? 1 : 0

        let folder = MathAssets.folder.appending(path: "audio")
        let files = (try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)) ?? []
        for url in files where ["wav", "m4a"].contains(url.pathExtension) {
            if let buffer = Self.read(url) { buffers[url.deletingPathExtension().lastPathComponent] = buffer }
        }
        try? engine.start()
        ready = true
    }

    private static func read(_ url: URL) -> AVAudioPCMBuffer? {
        guard let file = try? AVAudioFile(forReading: url),
              let raw = AVAudioPCMBuffer(pcmFormat: file.processingFormat, frameCapacity: AVAudioFrameCount(file.length)),
              (try? file.read(into: raw)) != nil else { return nil }
        if file.processingFormat == format { return raw }
        guard let converter = AVAudioConverter(from: file.processingFormat, to: format) else { return nil }
        let ratio = format.sampleRate / file.processingFormat.sampleRate
        guard let out = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: AVAudioFrameCount(Double(raw.frameLength) * ratio) + 64) else { return nil }
        var fed = false
        var failure: NSError?
        converter.convert(to: out, error: &failure) { _, status in
            if fed {
                status.pointee = .endOfStream
                return nil
            }
            fed = true
            status.pointee = .haveData
            return raw
        }
        return failure == nil ? out : nil
    }

    func play(_ name: String, volume: Float = 1, delay: TimeInterval = 0) {
        queue.asyncAfter(deadline: .now() + delay) { [self] in
            guard ready, effectsOn, engine.isRunning, let buffer = buffers[name], !voices.isEmpty else { return }
            let voice = voices[nextVoice]
            nextVoice = (nextVoice + 1) % voices.count
            voice.stop()
            voice.volume = volume
            voice.scheduleBuffer(buffer, at: nil, options: [], completionHandler: nil)
            voice.play()
        }
    }

    /// A loop that goes on until it's told to stop (nil), at this many times its own speed and pitch: a motor
    /// that whines higher the faster it's going.
    func setHum(_ name: String?, rate: Float = 1, volume: Float = 1) {
        queue.async { [self] in
            guard ready else { return }
            if name != humName {
                humName = name
                hum.stop()
                if let name, let buffer = buffers[name], engine.isRunning {
                    hum.scheduleBuffer(buffer, at: nil, options: [.loops], completionHandler: nil)
                    hum.play()
                }
            }
            humSpeed.rate = min(max(rate, 0.25), 4)
            hum.volume = volume
        }
    }

    /// The loop under everything: "music-run" in a run, "music-menu" otherwise.
    func setMusic(_ name: String?) {
        queue.async { [self] in
            guard ready, name != musicName else { return }
            musicName = name
            music.stop()
            guard let name, let buffer = buffers[name], engine.isRunning else { return }
            music.scheduleBuffer(buffer, at: nil, options: [.loops], completionHandler: nil)
            music.play()
        }
    }

    /// Where the run is now: its bed of sound, and how wrong it is (0 to 1).
    func setZone(sound: String?, mood: Float) {
        queue.async { [self] in
            guard ready else { return }
            warp.rate = 1 - 0.28 * mood
            warp.pitch = -420 * mood
            echo.wetDryMix = 55 * mood
            guard sound != bedName else { return }
            bedName = sound
            bed.stop()
            guard let sound, let buffer = buffers[sound], engine.isRunning else { return }
            bed.scheduleBuffer(buffer, at: nil, options: [.loops], completionHandler: nil)
            bed.play()
        }
    }

    /// Quiet, for when the game isn't on screen.
    func rest() {
        queue.async { [self] in
            guard ready else { return }
            resting = true
            music.stop()
            bed.stop()
            musicName = nil
            bedName = nil
            // (Not with the town listening: its own sounds go on.)
            guard keepers.isEmpty else { return }
            voices.forEach { $0.stop() }
            engine.pause()
        }
    }
}
