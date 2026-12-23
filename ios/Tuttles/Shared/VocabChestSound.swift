import AVFoundation
import Foundation

// The sound of a chest being opened (VocabChest.swift): the thud as it lands,
// its rattle while it waits, the wind-up, the burst, a ding for every coin
// counted (climbing as the count does) and a flourish at the end. All of it
// is made here, in numbers, so there are no files to ship or to credit and the
// Mac has it too. Like Math's sound it's ambient: it plays over whatever else
// is playing and keeps quiet when the phone's switch is on silent.
//
// Reading's score reveal (ReadingReveal.swift) plays here too: a drumroll
// while it's marked, a card turned for each answer, a chime climbing the
// scale for each one right and a thud for each wrong, the slam of the score,
// a fanfare for every one right, and the gem's shimmer in the chest after.

final class VocabChestSound: @unchecked Sendable {
    static let shared = VocabChestSound()

    enum Sound: Hashable, CaseIterable {
        case land, rattle, wind, burst, counted
        /// A coin counted: one of `coinSteps` pitches, low to high.
        case coin(Int)
        /// A gem, after the coins.
        case gem
        /// Reading's reveal: the roll while it's marked, an answer turned over, a miss, the score landing, every one right.
        case drum, flip, wrong, slam, fanfare
        /// An answer right: one of `coinSteps` pitches, climbing with each.
        case right(Int)
        /// Times tables' answer right: one of `climbSteps` round a Shepard scale, so it can go up for ever.
        case climb(Int)
        /// A likely stanine raised (Sections/RaiseCelebration.swift). Long, so it's only made when it's wanted: `make(_:)`.
        case triumph

        static let coinSteps = 6
        static let climbSteps = 6
        static var allCases: [Sound] {
            [.land, .rattle, .wind, .burst, .counted, .gem, .drum, .flip, .wrong, .slam, .fanfare]
                + (0..<coinSteps).map(Sound.coin) + (0..<coinSteps).map(Sound.right) + (0..<climbSteps).map(Sound.climb)
        }
    }

    static let rate = 44_100.0
    private static let format = AVAudioFormat(standardFormatWithSampleRate: rate, channels: 1)!

    private let engine = AVAudioEngine()
    private let queue = DispatchQueue(label: "vocab.chest.sound")
    private var buffers: [Sound: AVAudioPCMBuffer] = [:]
    private var voices: [AVAudioPlayerNode] = []
    private var nextVoice = 0
    private var ready = false
    /// Goes up with every `prepare`, so a `rest` from before it does nothing.
    private var uses = 0

    private init() {}

    /// Builds the engine and makes the sounds. Safe to call again.
    func prepare() {
        queue.async { [self] in
            uses += 1
            if !ready {
                #if os(iOS)
                try? AVAudioSession.sharedInstance().setCategory(.ambient, options: [.mixWithOthers])
                try? AVAudioSession.sharedInstance().setActive(true)
                #endif
                for _ in 0..<16 {
                    let voice = AVAudioPlayerNode()
                    engine.attach(voice)
                    engine.connect(voice, to: engine.mainMixerNode, format: Self.format)
                    voices.append(voice)
                }
                // Room for the burst, the coins and the flourish on top of each other.
                engine.mainMixerNode.outputVolume = 0.7
                for sound in Sound.allCases { buffers[sound] = Self.buffer(Self.samples(sound)) }
                ready = true
            }
            if !engine.isRunning { try? engine.start() }
        }
    }

    /// Makes a sound that `prepare` doesn't.
    func make(_ sound: Sound) {
        queue.async { [self] in
            if buffers[sound] == nil { buffers[sound] = Self.buffer(Self.samples(sound)) }
        }
    }

    func play(_ sound: Sound, volume: Float = 1) {
        queue.async { [self] in
            guard ready, engine.isRunning, let buffer = buffers[sound], !voices.isEmpty else { return }
            let voice = voices[nextVoice]
            nextVoice = (nextVoice + 1) % voices.count
            voice.stop()
            voice.volume = volume
            voice.scheduleBuffer(buffer, at: nil, options: [], completionHandler: nil)
            voice.play()
        }
    }

    /// The ding for coin `coin` of `all`: higher as the count goes up.
    func coin(_ coin: Int, of all: Int) {
        play(.coin(min(Sound.coinSteps - 1, coin * Sound.coinSteps / max(1, all))), volume: 0.5)
    }

    /// The chest's gone: once what's playing has rung out, the engine stops.
    func rest() {
        queue.async { [self] in
            let was = uses
            queue.asyncAfter(deadline: .now() + 2.5) { [self] in
                guard was == uses, ready else { return }
                for voice in voices { voice.stop() }
                engine.pause()
            }
        }
    }

    private static func buffer(_ samples: [Float]) -> AVAudioPCMBuffer? {
        guard let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: AVAudioFrameCount(samples.count)),
              let channel = buffer.floatChannelData?[0] else { return nil }
        buffer.frameLength = AVAudioFrameCount(samples.count)
        for (index, sample) in samples.enumerated() { channel[index] = sample }
        return buffer
    }

    // MARK: - The sounds, made

    /// A sound as samples, -1 to 1, at `rate`.
    static func samples(_ sound: Sound) -> [Float] {
        switch sound {
        case .land: land()
        case .rattle: rattle()
        case .wind: wind()
        case .burst: burst()
        case .counted: counted()
        case .coin(let step): coin(step: step)
        case .gem: gem()
        case .drum: drum()
        case .flip: flip()
        case .wrong: wrong()
        case .slam: slam()
        case .fanfare: fanfare()
        case .right(let step): right(step: step)
        case .climb(let step): climb(step: step)
        case .triumph: triumph()
        }
    }

    /// Noise that's the same every time.
    private struct Noise {
        var state: UInt32 = 0x9E37_79B9
        mutating func next() -> Double {
            state = state &* 1_664_525 &+ 1_013_904_223
            return Double(state >> 8) / Double(1 << 23) - 1
        }
    }

    private static func make(_ seconds: Double, _ fill: (inout [Double]) -> Void, peak: Double = 0.9) -> [Float] {
        var out = [Double](repeating: 0, count: Int(seconds * rate))
        fill(&out)
        // A few milliseconds in and out, so nothing clicks; then as loud as it's meant to be.
        let edge = min(out.count / 2, Int(0.004 * rate))
        for i in 0..<edge {
            let k = Double(i) / Double(edge)
            out[i] *= k
            out[out.count - 1 - i] *= k
        }
        let top = out.reduce(0) { max($0, abs($1)) }
        let gain = top > 0 ? peak / top : 0
        return out.map { Float($0 * gain) }
    }

    /// Adds a struck, ringing note: a sine with a little of its overtones, dying away.
    private static func ring(_ out: inout [Double], at start: Double, hz: Double, decay: Double, gain: Double = 1) {
        let from = Int(start * rate)
        guard from < out.count else { return }
        for i in from..<out.count {
            let t = Double(i - from) / rate
            let fade = exp(-t / decay) * min(1, t / 0.003)
            let tone = sin(2 * .pi * hz * t) + 0.35 * sin(2 * .pi * hz * 2 * t) + 0.12 * sin(2 * .pi * hz * 3.01 * t)
            out[i] += gain * fade * tone
        }
    }

    /// Adds a knock: a burst of muffled noise over a low thump.
    private static func knock(_ out: inout [Double], at start: Double, hz: Double, length: Double, gain: Double, noise: inout Noise) {
        let from = Int(start * rate)
        var low = 0.0
        for i in from..<min(out.count, from + Int(length * 6 * rate)) {
            let t = Double(i - from) / rate
            low += 0.18 * (noise.next() - low)
            out[i] += gain * exp(-t / length) * (low * 2.2 + 0.8 * sin(2 * .pi * hz * t))
        }
    }

    /// The chest landing: a soft, low thud.
    private static func land() -> [Float] {
        make(0.4, { out in
            var noise = Noise()
            var phase = 0.0, low = 0.0
            for i in out.indices {
                let t = Double(i) / rate
                // (Low, but not so low a phone can't make it.)
                phase += 2 * .pi * (95 + 170 * exp(-t / 0.05)) / rate
                low += 0.08 * (noise.next() - low)
                out[i] = sin(phase) * exp(-t / 0.11) + low * 1.5 * exp(-t / 0.03)
            }
        }, peak: 0.8)
    }

    /// Something inside, knocking to get out.
    private static func rattle() -> [Float] {
        make(0.42, { out in
            var noise = Noise()
            knock(&out, at: 0, hz: 310, length: 0.02, gain: 1, noise: &noise)
            knock(&out, at: 0.085, hz: 270, length: 0.018, gain: 0.8, noise: &noise)
            knock(&out, at: 0.19, hz: 330, length: 0.022, gain: 0.95, noise: &noise)
            knock(&out, at: 0.27, hz: 290, length: 0.016, gain: 0.6, noise: &noise)
        }, peak: 0.6)
    }

    /// The wind-up: a tone climbing two octaves, trembling faster and louder, with a rush of air behind it.
    private static func wind() -> [Float] {
        let length = 1.12
        return make(length, { out in
            var noise = Noise()
            var phase = 0.0, tremble = 0.0, low = 0.0
            for i in out.indices {
                let t = Double(i) / rate, k = t / length
                let hz = 196 * pow(2, 2.1 * k * k)
                phase += 2 * .pi * hz / rate
                tremble += 2 * .pi * (9 + 22 * k) / rate
                let white = noise.next()
                low += 0.25 * (white - low)
                let tone = sin(phase) + 0.5 * sin(phase * 1.5) + 0.3 * sin(phase * 2)
                let shake = 0.6 + 0.4 * sin(tremble)
                out[i] = (0.15 + 0.85 * k * k) * (tone * shake * 0.6 + (white - low) * 0.5 * k)
            }
        }, peak: 0.75)
    }

    /// It bursts: a boom underneath, a crash of noise, and bells scattering upward out of it.
    private static func burst() -> [Float] {
        make(2.0, { out in
            var noise = Noise()
            var phase = 0.0, low = 0.0
            for i in out.indices {
                let t = Double(i) / rate
                phase += 2 * .pi * (70 + 240 * exp(-t / 0.07)) / rate
                // The crash starts bright and dulls as it dies.
                low += (0.06 + 0.7 * exp(-t / 0.12)) * (noise.next() - low)
                out[i] = 1.3 * sin(phase) * exp(-t / 0.32) + 0.9 * low * exp(-t / 0.22)
            }
            // C major, up two octaves and a bit.
            let bells: [Double] = [1046.5, 1318.5, 1568, 2093, 2637, 3136, 4186]
            for (index, hz) in bells.enumerated() {
                ring(&out, at: 0.02 + 0.045 * Double(index), hz: hz, decay: 0.55, gain: 0.34 - 0.03 * Double(index))
            }
        })
    }

    /// A coin: two quick notes, a fourth apart, the second left to ring. Each step is a note higher up the scale.
    private static func coin(step: Int) -> [Float] {
        let scale: [Double] = [0, 2, 4, 7, 9, 12]
        let hz = 987.77 * pow(2, scale[max(0, min(scale.count - 1, step))] / 12)
        return make(0.34, { out in
            ring(&out, at: 0, hz: hz, decay: 0.03, gain: 0.8)
            ring(&out, at: 0.045, hz: hz * 4 / 3, decay: 0.09)
        }, peak: 0.7)
    }

    /// All counted: a rising arpeggio that lands on a held chord.
    private static func counted() -> [Float] {
        make(1.7, { out in
            let run: [Double] = [523.25, 659.25, 783.99, 1046.5]
            for (index, hz) in run.enumerated() { ring(&out, at: 0.075 * Double(index), hz: hz, decay: 0.22, gain: 0.7) }
            for hz in [523.25, 783.99, 1046.5, 1318.5, 1568] { ring(&out, at: 0.32, hz: hz, decay: 0.5, gain: 0.5) }
        }, peak: 0.8)
    }

    // MARK: - Reading's reveal

    /// A gem: crystal ringing high and fast, then a shimmer hanging over it.
    private static func gem() -> [Float] {
        make(1.6, { out in
            let run: [Double] = [2093, 2637, 3136, 4186, 5274, 6272]
            for (index, hz) in run.enumerated() { ring(&out, at: 0.04 * Double(index), hz: hz, decay: 0.35, gain: 0.55) }
            for hz in [1568.0, 2093, 3136] { ring(&out, at: 0.26, hz: hz, decay: 0.7, gain: 0.35) }
            var noise = Noise()
            var phase = 0.0
            for i in out.indices {
                let t = Double(i) / rate
                phase += 2 * .pi * 7 / rate
                // A fizz of sparkle, rising and falling.
                out[i] += 0.05 * noise.next() * exp(-t / 0.5) * (0.5 + 0.5 * sin(phase))
            }
        }, peak: 0.75)
    }

    /// The drumroll while it's marked: a snare, quicker and louder, over a low rumble.
    private static func drum() -> [Float] {
        let length = 1.5
        return make(length, { out in
            var noise = Noise()
            var at = 0.0, n = 0
            while at < length - 0.05 {
                let k = at / length
                knock(&out, at: at, hz: 190 + 40 * Double(n % 2), length: 0.012, gain: 0.35 + 0.65 * k, noise: &noise)
                at += 0.07 - 0.035 * k
                n += 1
            }
            var phase = 0.0
            for i in out.indices {
                let t = Double(i) / rate, k = t / length
                phase += 2 * .pi * (70 + 30 * k) / rate
                out[i] += 0.35 * k * sin(phase)
            }
        }, peak: 0.7)
    }

    /// A card turned over: a quick swish of air and a snap.
    private static func flip() -> [Float] {
        make(0.24, { out in
            var noise = Noise()
            var low = 0.0
            for i in out.indices {
                let t = Double(i) / rate
                let white = noise.next()
                low += (0.05 + 0.5 * t / 0.18) * (white - low)
                out[i] = low * sin(.pi * min(1, t / 0.12)) * 0.9
            }
            knock(&out, at: 0.115, hz: 900, length: 0.006, gain: 0.7, noise: &noise)
        }, peak: 0.55)
    }

    /// An answer right: a bright chord struck, the root and the fifth an octave up, higher with each.
    private static func right(step: Int) -> [Float] {
        let scale: [Double] = [0, 2, 4, 5, 7, 9]
        let hz = 659.25 * pow(2, scale[max(0, min(scale.count - 1, step))] / 12)
        return make(0.7, { out in
            ring(&out, at: 0, hz: hz, decay: 0.25, gain: 0.8)
            ring(&out, at: 0.012, hz: hz * 1.5, decay: 0.22, gain: 0.55)
            ring(&out, at: 0.03, hz: hz * 2, decay: 0.3, gain: 0.45)
            ring(&out, at: 0.06, hz: hz * 4, decay: 0.12, gain: 0.25)
        }, peak: 0.7)
    }

    /// A Shepard tone's parts (Andrew, 2026-12-23: "so it always sounds like it's able to get higher and
    /// higher"): the same note in every octave, loud in the middle and fading out at both ends. A step up
    /// moves them all up a whole tone; after six they're an octave on, the top one has gone silent and a new
    /// one has crept in underneath, and it's the first step again without anyone hearing it come round.
    static func climbParts(step: Int) -> [(hz: Double, gain: Double)] {
        let up = Double(((step % Sound.climbSteps) + Sound.climbSteps) % Sound.climbSteps) / Double(Sound.climbSteps)
        // Eight octaves, centred on 1,047 Hz, which a phone's speaker does well.
        return (0..<8).map { octave in
            let from = Double(octave) + up - 4
            return (1046.5 * pow(2, from), exp(-from * from / (2 * 1.15 * 1.15)))
        }
    }

    private static func climb(step: Int) -> [Float] {
        let parts = climbParts(step: step)
        return make(0.8, { out in
            for i in out.indices {
                let t = Double(i) / rate
                // Every part dies away together: were the high ones quicker, they'd give the step away.
                let loud = min(1, t / 0.004) * exp(-t / 0.2)
                out[i] = loud * parts.reduce(0) { $0 + $1.gain * sin(2 * .pi * $1.hz * t) }
            }
        }, peak: 0.7)
    }

    /// An answer wrong: a dull, buzzing bonk that sags.
    private static func wrong() -> [Float] {
        make(0.45, { out in
            var noise = Noise()
            var phase = 0.0
            for i in out.indices {
                let t = Double(i) / rate
                phase += 2 * .pi * (150 - 60 * min(1, t / 0.3)) / rate
                // Odd harmonics only: hollow, like a buzzer heard through a wall.
                let tone = sin(phase) + 0.33 * sin(3 * phase) + 0.2 * sin(5 * phase)
                out[i] = tone * exp(-t / 0.16)
            }
            knock(&out, at: 0, hz: 120, length: 0.03, gain: 0.8, noise: &noise)
        }, peak: 0.6)
    }

    /// The score landing: a boom that drops away, a long crash over it, and a low chord.
    private static func slam() -> [Float] {
        make(2.2, { out in
            var noise = Noise()
            var phase = 0.0, low = 0.0
            for i in out.indices {
                let t = Double(i) / rate
                phase += 2 * .pi * (48 + 190 * exp(-t / 0.05)) / rate
                low += (0.04 + 0.85 * exp(-t / 0.08)) * (noise.next() - low)
                out[i] = 1.5 * sin(phase) * exp(-t / 0.45) + 0.8 * low * exp(-t / 0.6)
            }
            for hz in [130.81, 196.0, 261.63] { ring(&out, at: 0.01, hz: hz, decay: 0.8, gain: 0.35) }
        }, peak: 0.9)
    }

    /// Adds a brass note.
    private static func horn(_ out: inout [Double], at start: Double, hz: Double, length: Double, gain: Double) {
        let from = Int(start * rate)
        guard from < out.count else { return }
        var phase = 0.0, vibrato = 0.0
        for i in from..<min(out.count, from + Int((length + 0.5) * rate)) {
            let t = Double(i - from) / rate
            vibrato += 2 * .pi * 5.5 / rate
            phase += 2 * .pi * hz * (1 + 0.004 * sin(vibrato) * min(1, t / 0.3)) / rate
            let attack = min(1, t / 0.025)
            let body = t < length ? 1 : exp(-(t - length) / 0.12)
            // Brassy: a stack of harmonics, the upper ones coming in as it swells.
            var tone = 0.0
            for h in 1...7 { tone += sin(Double(h) * phase) / Double(h) * (h > 3 ? min(1, t / 0.08) : 1) }
            out[i] += gain * attack * body * tone
        }
    }

    /// Every one right: a brass-ish call, three short and one long, then the chord held.
    private static func fanfare() -> [Float] {
        make(2.6, { out in
            let g: Double = 392, c: Double = 523.25, e: Double = 659.25, hiG: Double = 783.99
            horn(&out, at: 0.00, hz: g, length: 0.11, gain: 0.5)
            horn(&out, at: 0.15, hz: g, length: 0.11, gain: 0.5)
            horn(&out, at: 0.30, hz: g, length: 0.11, gain: 0.5)
            horn(&out, at: 0.45, hz: c, length: 0.55, gain: 0.6)
            horn(&out, at: 1.05, hz: e, length: 0.14, gain: 0.5)
            for hz in [c, e, hiG, c * 2] { horn(&out, at: 1.25, hz: hz, length: 0.9, gain: 0.32) }
            ring(&out, at: 1.25, hz: c * 4, decay: 0.6, gain: 0.3)
        }, peak: 0.85)
    }

    /// A score raised: the call, answered higher, and a last chord held with bells running up over it.
    private static func triumph() -> [Float] {
        make(5.4, { out in
            let g = 392.0, a = 440.0, b = 493.88, c = 523.25, d = 587.33, e = 659.25, f = 698.46, hiG = 783.99, hiC = 1046.5
            let tune: [(at: Double, hz: Double, length: Double)] = [
                (0.00, g, 0.10), (0.14, g, 0.10), (0.28, g, 0.10), (0.42, c, 0.46), (0.94, d, 0.12), (1.10, e, 0.46),
                (1.62, e, 0.10), (1.76, f, 0.10), (1.90, hiG, 0.60), (2.56, e, 0.12), (2.72, hiG, 0.12), (2.88, hiC, 1.5),
            ]
            for note in tune { horn(&out, at: note.at, hz: note.hz, length: note.length, gain: 0.5) }
            // The rest of the band under it: C, G, then F, G and home.
            for (at, chord, length) in [(0.42, [c / 2, e / 2, g], 0.6), (1.10, [c / 2, g, c], 0.5), (1.90, [f / 2, a, c], 0.55), (2.50, [g / 2, b, d], 0.32), (2.88, [c / 2, g, c, e, hiG], 1.5)] {
                for hz in chord { horn(&out, at: at, hz: hz, length: length, gain: 0.2) }
            }
            var noise = Noise()
            for at in [0.42, 1.10, 1.90, 2.50, 2.88] { knock(&out, at: at, hz: 90, length: 0.09, gain: 1.1, noise: &noise) }
            for (index, hz) in [1046.5, 1318.5, 1568, 2093, 2637, 3136, 4186].enumerated() {
                ring(&out, at: 2.95 + 0.08 * Double(index), hz: hz, decay: 0.7, gain: 0.3)
            }
        }, peak: 0.88)
    }
}
