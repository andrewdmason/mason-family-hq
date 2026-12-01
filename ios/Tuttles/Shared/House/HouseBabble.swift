import AVFoundation
import Foundation
import SwiftUI

// Talking in the town: what somebody says types itself out a letter at a time,
// and as it does they babble it, a blip of a made-up voice every other letter,
// the way creatures talk in a cosy village game. Nothing here is a recording:
// each blip is made in numbers as it's needed (a buzz at the speaker's pitch,
// shaped into a vowel by three resonances, with a puff of breath in front for
// a consonant), so every character can have a voice of their own, and the
// same word always comes out sounding the same.
//
// `HouseVoice` is how somebody sounds; `HouseSpeech` types a line out and
// says it; `HouseBabble` makes the blips and plays them. The walkabout's said
// card (HouseWalkViews.swift) and the Huzz House sheet (HuzzViews.swift) use
// them. Like the rest of the town's sounds it's quiet when Math's Sounds
// switch is off, and it plays over whatever else is playing.

/// How somebody sounds when they talk.
struct HouseVoice: Equatable, Sendable {
    /// Their speaking pitch, in Hz.
    var pitch: Float
    /// How far it wanders from syllable to syllable, in semitones.
    var range: Float = 4
    /// How slowly they talk: 1 is brisk, more is slower.
    var pace: Double = 1
    /// How small they are inside: above 1 is a smaller, brighter voice; below, a bigger, darker one.
    var size: Float = 1
    /// A wobble in the voice, in semitones.
    var wobble: Float = 0
    /// A rasp under it, 0 to 1.
    var growl: Float = 0
    /// Air in it, 0 to 1.
    var breath: Float = 0.12
    var volume: Float = 0.45

    /// Tuttles: low, slow, quavering, with something rattling about down in the pipe.
    static let tuttles = HouseVoice(pitch: 78, range: 7, pace: 1.35, size: 0.8, wobble: 0.9, growl: 0.45, breath: 0.22, volume: 0.55)

    /// The neighbours, each to their animal.
    static func resident(_ id: String) -> HouseVoice {
        switch id {
        case "fennel": HouseVoice(pitch: 265, range: 5, pace: 0.9, size: 1.1)                       // fox: quick and sly
        case "pim": HouseVoice(pitch: 140, range: 3, pace: 1.15, size: 0.92, wobble: 0.15)         // penguin: pompous
        case "dumpling": HouseVoice(pitch: 205, range: 3, pace: 1.2, size: 1.0, breath: 0.2)        // panda: soft, unhurried
        case "stilts": HouseVoice(pitch: 330, range: 6, pace: 1.1, size: 1.05)                      // giraffe: high and lofty
        case "chip": HouseVoice(pitch: 300, range: 5, pace: 0.8, size: 1.2)                         // beaver: fast and busy
        case "reginald": HouseVoice(pitch: 105, range: 4, pace: 1.2, size: 0.85, growl: 0.25)       // lion: deep and grand
        case "bramble": HouseVoice(pitch: 135, range: 4, pace: 1.0, size: 0.95, growl: 0.35, breath: 0.2) // hog: gruff
        case "ellie": HouseVoice(pitch: 170, range: 5, pace: 1.1, size: 0.9, wobble: 0.1)           // elephant: warm, a little professorial
        default: named(id)
        }
    }

    /// The girls of the Huzz House, and Nana Huzz.
    static func huzz(_ id: String) -> HouseVoice {
        if id == "nana" { return HouseVoice(pitch: 180, range: 5, pace: 1.2, size: 1.0, wobble: 0.45, breath: 0.2) }
        let pitches: [String: Float] = ["marina": 250, "juniper": 290, "zadie": 235, "priya": 270, "coco": 315, "wren": 300, "luna": 245, "bex": 225]
        let n = Float(HouseBabble.hash(id) % 5)
        return HouseVoice(pitch: pitches[id] ?? 260, range: 4.5 + n * 0.4, pace: 0.9 + Double(n) * 0.05, size: 1.15 + n * 0.03, breath: 0.15)
    }

    /// Anybody else: a voice of their own from their name.
    static func named(_ who: String) -> HouseVoice {
        let h = HouseBabble.hash(who)
        return HouseVoice(pitch: 150 + Float(h % 160), range: 3 + Float(h / 7 % 4), pace: 0.9 + Double(h / 31 % 4) * 0.1, size: 0.9 + Float(h / 131 % 4) * 0.08)
    }
}

/// A line being typed out, and said as it goes. The card shows `typed(_:)` of its line, and calls `say` when the line
/// changes and `stop` when it goes. Until `say`, a line's shown whole (a picture of the card, say).
@MainActor
@Observable
final class HouseSpeech {
    /// The line being typed, and how many of its letters are showing.
    private(set) var line = ""
    private(set) var shown = 0
    @ObservationIgnored private var task: Task<Void, Never>?

    /// Still typing.
    var typing: Bool { shown < line.count }

    /// Type `text` out, babbling it in `voice` (or, with none, show it all at once).
    func say(_ text: String, voice: HouseVoice?) {
        task?.cancel()
        line = text
        guard let voice, !text.isEmpty else { shown = text.count; return }
        shown = 0
        let beats = Self.beats(text, voice: voice)
        task = Task { [weak self] in
            for (i, beat) in beats.enumerated() {
                guard let self, !Task.isCancelled else { return }
                self.shown = i + 1
                if let blip = beat.blip, MathAudio.shared.effectsOn { HouseBabble.shared.blip(blip.letter, voice: voice, lift: blip.lift) }
                try? await Task.sleep(for: .seconds(beat.pause))
            }
        }
    }

    /// For each letter of a line: whether a blip's said on it (and how sounding, and lifted), and how long to wait after.
    nonisolated static func beats(_ text: String, voice: HouseVoice) -> [(blip: (letter: Character, lift: Float)?, pause: Double)] {
        let chars = Array(text)
        var since = 99
        return chars.indices.map { i in
            let c = chars[i]
            var blip: (Character, Float)?
            if c.isLetter || c.isNumber {
                // A blip on the first letter of a word and every other one after.
                let start = i == 0 || !(chars[i - 1].isLetter || chars[i - 1].isNumber || chars[i - 1] == "'" || chars[i - 1] == "\u{2019}")
                if start || since >= 2 {
                    since = 0
                    blip = (c, lift(chars, at: i))
                }
                since += 1
            }
            return (blip, pause(c, next: i + 1 < chars.count ? chars[i + 1] : nil) * voice.pace)
        }
    }

    /// Show the rest at once.
    func finish() {
        task?.cancel()
        task = nil
        shown = line.count
    }

    /// Quiet, for when the card goes.
    func stop() { finish() }

    /// `text` with what's not been typed yet there but unseen, so the card's its full size from the start.
    func typed(_ text: String) -> AttributedString {
        guard text == line, shown < line.count else { return AttributedString(text) }
        let cut = text.index(text.startIndex, offsetBy: shown)
        var out = AttributedString(text[..<cut])
        var rest = AttributedString(text[cut...])
        rest.swiftUI.foregroundColor = .clear
        out.append(rest)
        return out
    }

    /// How long to wait after a letter: a beat at a comma, longer at the end of a sentence.
    nonisolated private static func pause(_ c: Character, next: Character?) -> Double {
        let ends = next == nil || next == " " || next == "\u{201D}" || next == "\"" || next == "\n"
        switch c {
        case ".", "!", "?": return ends ? 0.3 : 0.035
        case "\u{2026}": return 0.32
        case ",", ";", ":": return 0.15
        case "\u{2014}", "\u{2013}": return 0.16
        case "\n": return 0.3
        case " ": return 0.03
        default: return 0.034
        }
    }

    /// The voice goes up at the end of a question, and up a little for a cry.
    nonisolated private static func lift(_ chars: [Character], at i: Int) -> Float {
        for c in chars[(i + 1)...].prefix(6) {
            if c == "?" { return 4 }
            if c == "!" { return 2 }
            if c == "." || c == "," || c == "\u{2026}" { return 0 }
        }
        return 0
    }
}

/// The blips: made to order on a queue of their own, and played over whatever else is playing.
final class HouseBabble: @unchecked Sendable {
    static let shared = HouseBabble()

    static let rate: Float = 44_100
    private static let format = AVAudioFormat(standardFormatWithSampleRate: Double(rate), channels: 1)!

    private let engine = AVAudioEngine()
    private let queue = DispatchQueue(label: "house.babble")
    private var voices: [AVAudioPlayerNode] = []
    private var nextVoice = 0
    private var ready = false
    private var rng = SystemRandomNumberGenerator()

    private init() {}

    /// A stable number for a name, the same every launch (unlike `hashValue`).
    static func hash(_ s: String) -> Int {
        var h: UInt64 = 1469598103934665603
        for b in s.utf8 { h = (h ^ UInt64(b)) &* 1099511628211 }
        return Int(h % 1_000_003)
    }

    /// One blip of `voice`, sounding like `letter`; `lift` raises it, in semitones.
    func blip(_ letter: Character, voice: HouseVoice, lift: Float = 0) {
        queue.async { [self] in
            prepare()
            guard ready, engine.isRunning, !voices.isEmpty else { return }
            let samples = Self.syllable(letter, voice: voice, lift: lift, rng: &rng)
            guard let buffer = AVAudioPCMBuffer(pcmFormat: Self.format, frameCapacity: AVAudioFrameCount(samples.count)) else { return }
            buffer.frameLength = AVAudioFrameCount(samples.count)
            samples.withUnsafeBufferPointer { buffer.floatChannelData![0].update(from: $0.baseAddress!, count: samples.count) }
            let player = voices[nextVoice]
            nextVoice = (nextVoice + 1) % voices.count
            player.stop()
            player.volume = voice.volume
            player.scheduleBuffer(buffer, at: nil, options: [], completionHandler: nil)
            player.play()
        }
    }

    /// A line said in `voice`, the way the card says it, as samples at `rate` (for `--render-babble`, DebugRender.swift).
    static func render(_ text: String, voice: HouseVoice) -> [Float] {
        var rng = SystemRandomNumberGenerator()
        let beats = HouseSpeech.beats(text, voice: voice)
        var out = [Float](repeating: 0, count: Int((beats.reduce(0) { $0 + $1.pause } + 0.5) * Double(rate)))
        var at = 0.0
        for beat in beats {
            if let blip = beat.blip {
                let start = Int(at * Double(rate))
                for (i, x) in syllable(blip.letter, voice: voice, lift: blip.lift, rng: &rng).enumerated() where start + i < out.count {
                    out[start + i] += x * voice.volume
                }
            }
            at += beat.pause
        }
        return out
    }

    private func prepare() {
        if !ready {
            #if os(iOS)
            try? AVAudioSession.sharedInstance().setCategory(.ambient, options: [.mixWithOthers])
            try? AVAudioSession.sharedInstance().setActive(true)
            #endif
            for _ in 0..<6 {
                let player = AVAudioPlayerNode()
                engine.attach(player)
                engine.connect(player, to: engine.mainMixerNode, format: Self.format)
                voices.append(player)
            }
            ready = true
        }
        if !engine.isRunning { try? engine.start() }
    }

    // MARK: Making a blip

    /// The vowels' first three resonances, in Hz, for a grown-up's voice: a, e, i, o, u.
    private static let vowels: [(Float, Float, Float)] = [(800, 1250, 2600), (500, 1850, 2550), (320, 2300, 3000), (520, 920, 2500), (360, 820, 2400)]

    private enum Onset { case none, pop, hiss, hum }

    private static func shape(_ letter: Character) -> (vowel: Int, onset: Onset) {
        let c = Character(letter.lowercased())
        switch c {
        case "a": return (0, .none)
        case "e": return (1, .none)
        case "i", "y": return (2, .none)
        case "o": return (3, .none)
        case "u": return (4, .none)
        default:
            // A consonant has a vowel of its own, always the same one, so a word sounds the same each time it's said.
            let vowel = Int(c.unicodeScalars.first?.value ?? 0) * 7 % 5
            switch c {
            case "b", "d", "g", "k", "p", "t", "q", "c": return (vowel, .pop)
            case "f", "s", "z", "v", "h", "x", "j": return (vowel, .hiss)
            case "m", "n", "l", "r", "w": return (vowel, .hum)
            default: return (vowel, .none)
            }
        }
    }

    private static func syllable(_ letter: Character, voice: HouseVoice, lift: Float, rng: inout SystemRandomNumberGenerator) -> [Float] {
        let sr = rate
        let length = Float(0.075 * voice.pace)
        let n = Int(length * sr)
        let (vowel, onset) = shape(letter)
        let code = Float((letter.lowercased().unicodeScalars.first?.value ?? 0) % 9)

        // Where this syllable sits: by the letter, so words keep their tune, and a little by chance.
        let step = (code / 8 - 0.5) * voice.range + Float.random(in: -0.25...0.25, using: &rng) * voice.range + lift
        let glide: Float = lift > 0 ? 2.5 : -1.2
        let (f1, f2, f3) = vowels[vowel]
        var bands = [Band(f1 * voice.size, q: 7), Band(f2 * voice.size, q: 11), Band(f3 * voice.size, q: 16)]
        let gains: [Float] = [1, 0.55, 0.22]
        var hiss = Band(onset == .hiss ? 5200 : 2400, q: 1.6)

        var out = [Float](repeating: 0, count: n)
        var phase: Float = 0, under: Float = 0, low: Float = 0
        let attack = sr * 0.006, release = sr * 0.028
        let onsetLength = onset == .hiss ? sr * 0.024 : onset == .pop ? sr * 0.008 : 0
        let wobbleRate = 5.5 + code * 0.2
        for i in 0..<n {
            let t = Float(i) / sr
            let semis = step + glide * t / length + voice.wobble * sin(2 * .pi * wobbleRate * t)
            let f0 = voice.pitch * pow(2, semis / 12)
            let dt = f0 / sr
            phase += dt
            if phase >= 1 { phase -= 1 }
            // A buzz (a sawtooth with its corner softened), a rasp an octave down, and some air.
            var source = 2 * phase - 1 - polyBLEP(phase, dt)
            under += dt / 2
            if under >= 1 { under -= 1 }
            if voice.growl > 0 { source += voice.growl * (under < 0.5 ? 0.7 : -0.7) * (1 + 0.5 * Float.random(in: -1...1, using: &rng)) }
            let noise = Float.random(in: -1...1, using: &rng)
            source += voice.breath * noise
            // A hummed start is muffled: the mouth not open yet.
            if onset == .hum, Float(i) < sr * 0.02 {
                low += 0.08 * (source - low)
                source = low * 1.6
            }
            var s: Float = 0
            for b in 0..<3 { s += gains[b] * bands[b].run(source) }
            if Float(i) < onsetLength {
                let k = 1 - Float(i) / onsetLength
                s = s * (1 - k * 0.8) + hiss.run(noise) * k * (onset == .pop ? 3 : 1.6)
            }
            let fade = min(1, Float(i) / attack, Float(n - i) / release)
            out[i] = s * fade * fade
        }
        // All of them the same loudness, whatever their pitch and vowel.
        let peak = out.reduce(0) { max($0, abs($1)) }
        if peak > 0 { for i in out.indices { out[i] *= 0.8 / peak } }
        return out
    }

    /// The softening for a sawtooth's jump, so a high voice doesn't fizz.
    private static func polyBLEP(_ t: Float, _ dt: Float) -> Float {
        if t < dt { let x = t / dt; return x + x - x * x - 1 }
        if t > 1 - dt { let x = (t - 1) / dt; return x * x + x + x + 1 }
        return 0
    }

    /// One resonance: a band-pass that peaks at the same loudness whatever its width.
    private struct Band {
        var b0: Float, b2: Float, a1: Float, a2: Float
        var x1: Float = 0, x2: Float = 0, y1: Float = 0, y2: Float = 0

        init(_ frequency: Float, q: Float) {
            let w = 2 * Float.pi * min(frequency, HouseBabble.rate * 0.45) / HouseBabble.rate
            let alpha = sin(w) / (2 * q)
            let a0 = 1 + alpha
            b0 = alpha / a0
            b2 = -alpha / a0
            a1 = -2 * cos(w) / a0
            a2 = (1 - alpha) / a0
        }

        mutating func run(_ x: Float) -> Float {
            let y = b0 * x + b2 * x2 - a1 * y1 - a2 * y2
            x2 = x1; x1 = x
            y2 = y1; y1 = y
            return y
        }
    }
}
