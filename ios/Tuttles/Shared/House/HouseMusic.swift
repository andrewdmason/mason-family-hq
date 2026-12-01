import AVFoundation
import Foundation
import Observation

// The house's music: something quiet and cosy under the street while it's on
// screen. None of it is recorded. Each piece is a score written out here
// (a key, a tempo, a few sections of chords and a tune over them, a groove
// for the hands that aren't playing the tune) and a small synthesiser plays
// it into a buffer: a music box, a marimba, an electric piano, a nylon
// guitar, a soft flute, a pad, a bass and the lightest of percussion, all
// made from sine waves, a plucked string and filtered noise.
//
// There are three parts to the file, and each only knows about the one
// before it:
//
//   HouseMusicScore   the pieces as data, and how a score becomes a list of
//                     notes with times (Foundation only)
//   HouseSynth        notes into stereo samples (Foundation only)
//   HouseMusic        what the app talks to, and the player behind it: its
//                     own AVAudioEngine, beside Math's (MathAudio.swift),
//                     with a reverb for the room the music's in
//
// A piece is rendered whole, off the main thread, before it's heard, and the
// one after it while it plays. Whatever is still ringing at the end of a
// piece is folded round to its beginning, so a buffer joins itself without a
// seam; when one piece is nearly over another is picked (by the time of day,
// never the same one twice running) and the two cross over a couple of
// seconds.
//
// If the app has a folder of real recordings at MathAssets/music (.m4a, .mp3
// or .wav), those are played instead, shuffled, and none of the scores are
// used: tracks can be dropped in there with nothing here to change.

// MARK: - The scores

enum HouseMusicScore {
    /// When a piece suits: the day, the evening as the sun goes, and the night. And `party` and `dread`, which are
    /// no time of day: what's on at the Huzz House whenever anybody comes near it, and what comes over everything
    /// close to Tuttles (HouseTuttles.swift).
    enum Band: CaseIterable {
        case day, evening, night, party, dread

        /// By the hour of the day (0 to 24): day from six, evening from five, night from nine.
        static func at(hour: Double) -> Band {
            let hour = (hour.truncatingRemainder(dividingBy: 24) + 24).truncatingRemainder(dividingBy: 24)
            if hour >= 6 && hour < 17 { return .day }
            if hour >= 17 && hour < 21 { return .evening }
            return .night
        }
    }

    /// What the synthesiser can play.
    enum Voice {
        case box, mallet, keys, pluck, flute, pad, bass, shaker, block, brush
        /// For a party: a bright lead, a kick drum, a clap and a closed hi-hat.
        case synth, kick, clap, hat
    }

    /// What a note is doing in the piece (for mixing, and for listening to one part alone).
    enum Role {
        case lead, answer, comp, bass, pad, drums
    }

    /// The scale a piece's numbers count along.
    enum Mode {
        case major, mixolydian, minor

        var steps: [Int] {
            switch self {
            case .major: [0, 2, 4, 5, 7, 9, 11]
            case .mixolydian: [0, 2, 4, 5, 7, 9, 10]
            // (Natural minor: "#7" for the leading note, and "5" for the major chord on the fifth.)
            case .minor: [0, 2, 3, 5, 7, 8, 10]
            }
        }
    }

    /// One thing a groove does in its bar: at this beat, for this long, this hard.
    /// What it is depends on who's playing: for the bass a letter ("r" the
    /// chord's root, "f" its fifth, "t" its third, "o" the root an octave up,
    /// "n" the next chord's root, "a" a step into the next chord's root, "w"
    /// whatever a walking bass would play here, "h" the root if the chord has
    /// just changed and the fifth if not); for a chord part, which notes of
    /// the chord from the bottom ("a" to "d", so "bcd" is the top three
    /// together); for the percussion "s" a shaker, "w" a woodblock, "b" a brush,
    /// "k" a kick drum, "c" a clap, "h" a hi-hat.
    struct Hit {
        let at: Double
        let what: String
        let length: Double
        let velocity: Double

        init(_ at: Double, _ what: String, _ length: Double, _ velocity: Double) {
            self.at = at
            self.what = what
            self.length = length
            self.velocity = velocity
        }

        /// The same thing over and over: every `by` beats up to `to`, the velocities taken in turn.
        static func run(_ what: String, from: Double = 0, to: Double, by: Double, length: Double, _ velocities: [Double]) -> [Hit] {
            var hits: [Hit] = []
            var at = from
            while at < to - 0.001 {
                hits.append(Hit(at, what, length, velocities[hits.count % velocities.count]))
                at += by
            }
            return hits
        }
    }

    /// Someone playing the chords: which instrument, where its lowest note can be, and what it does.
    struct Layer {
        let voice: Voice
        var low = 55
        var gain = 0.5
        var pan = 0.0
        let hits: [Hit]
    }

    /// Everything under the tune for a bar or a few: the bass, the chord parts, the pad and the percussion.
    struct Groove {
        var bars = 1
        var bass: [Hit] = []
        var layers: [Layer] = []
        /// How loud the pad holds each chord (0 for no pad).
        var pad = 0.0
        var drums: [Hit] = []
    }

    /// A stretch of the piece: its chords, the tune over them, and a second
    /// line that answers the tune in its gaps.
    ///
    /// Chords are a bar each between the lines ("1 | 6m7 | 2m7 57 | 1"), two
    /// in a bar sharing it; a chord is the number of its root in the scale
    /// and what kind it is, with "/5" for a different note in the bass.
    ///
    /// A tune is notes by their number in the scale: "5" for a beat, "5:.5"
    /// for half of one, "3':2" the third an octave up for two, "7," the
    /// seventh an octave down, "b6" flattened, "-" a rest. The bar lines are
    /// only there to be checked against.
    struct Section {
        let chords: String
        var lead = ""
        var answer = ""
    }

    /// One pass through a section: which groove is under it, and who plays the tune and the answer.
    struct Part {
        let section: String
        let groove: String
        var lead: Voice?
        var up = 0
        var double: Voice?
        var doubleUp = 0
        var answer: Voice?
        var answerUp = 0
        var answerGain = 0.8

        init(_ section: String, _ groove: String, lead: Voice? = nil, up: Int = 0, double: Voice? = nil, doubleUp: Int = 0,
             answer: Voice? = nil, answerUp: Int = 0, answerGain: Double = 0.8) {
            self.section = section
            self.groove = groove
            self.lead = lead
            self.up = up
            self.double = double
            self.doubleUp = doubleUp
            self.answer = answer
            self.answerUp = answerUp
            self.answerGain = answerGain
        }
    }

    /// One note of a tune: when (in beats from the start of its section), how long, and how high (MIDI).
    struct Tone {
        let at: Double
        let length: Double
        let midi: Int
    }

    /// A chord as it lies in its section: when, how long, and its notes.
    struct Chord {
        var at: Double
        let length: Double
        /// The root and the bass, as pitch classes (0 is C).
        let root: Int
        let bass: Int
        /// The chord's notes, in semitones above the root.
        let steps: [Int]
        let name: String

        /// Every pitch class that belongs to it.
        var tones: Set<Int> { Set(steps.map { (root + $0) % 12 } + [bass]) }
    }

    /// A note as the synthesiser gets it: seconds, not beats.
    struct Note {
        let role: Role
        let voice: Voice
        /// MIDI, and not always a whole number: the pad's two halves are a little either side.
        let pitch: Double
        let start: Double
        let length: Double
        let velocity: Double
        let gain: Double
        /// -1 left to 1 right.
        let pan: Double
        /// How much of it goes to the echo.
        let send: Double
    }

    /// Numbers that come out the same every time, so a piece is played the same every time.
    struct Dice {
        var state: UInt64

        mutating func next() -> UInt64 {
            state &+= 0x9E37_79B9_7F4A_7C15
            var z = state
            z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
            z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
            return z ^ (z >> 31)
        }

        /// 0 up to 1.
        mutating func unit() -> Double { Double(next() >> 11) / Double(1 << 53) }

        /// -1 to 1, mostly near the middle.
        mutating func spread() -> Double { (unit() + unit() + unit()) * 2 / 3 - 1 }
    }

    static let kinds: [String: [Int]] = [
        "": [0, 4, 7], "m": [0, 3, 7], "M7": [0, 4, 7, 11], "m7": [0, 3, 7, 10], "7": [0, 4, 7, 10],
        "6": [0, 4, 7, 9], "m6": [0, 3, 7, 9], "add9": [0, 4, 7, 14], "M9": [0, 4, 7, 11, 14], "sus": [0, 5, 7],
        "dim": [0, 3, 6],
    ]

    struct Piece {
        let name: String
        let bands: [Band]
        /// The first note of the scale where the tune sits (MIDI).
        let tonic: Int
        var mode = Mode.major
        /// Beats in a bar, and beats in a minute. (In 6/8 a beat is a quaver.)
        let beats: Int
        let bpm: Double
        /// Where the off-beat quaver falls in its beat: 0.5 is straight, towards 0.67 swings.
        var swing = 0.5
        /// Beats between one echo and the next.
        var echo = 0.75
        let sections: [String: Section]
        let grooves: [String: Groove]
        let form: [Part]

        /// The same for a piece every time, from its name.
        var seed: UInt64 { name.utf8.reduce(0xCBF2_9CE4_8422_2325) { ($0 ^ UInt64($1)) &* 0x100_0000_01B3 } }

        var totalBeats: Double { form.reduce(0) { $0 + chords(of: $1.section).beats } }
        var seconds: Double { totalBeats * 60 / bpm }

        /// When a beat is, in seconds from the start, with the swing in.
        func seconds(at beat: Double) -> Double {
            let whole = beat.rounded(.down)
            let part = beat - whole
            let swung = part < 0.5 ? part * (swing / 0.5) : swing + (part - 0.5) * ((1 - swing) / 0.5)
            return (whole + swung) * 60 / bpm
        }

        // MARK: Reading a section

        /// "b7" as semitones above the tonic, and whatever came after it.
        private func degree(_ text: Substring) -> (semis: Int, rest: Substring)? {
            var rest = text
            var bend = 0
            while let first = rest.first, first == "b" || first == "#" {
                bend += first == "b" ? -1 : 1
                rest = rest.dropFirst()
            }
            guard let number = rest.first?.wholeNumberValue, (1...7).contains(number) else { return nil }
            return (mode.steps[number - 1] + bend, rest.dropFirst())
        }

        private func number(_ text: Substring) -> Double? { Double(text.hasPrefix(".") ? "0" + text : String(text)) }

        /// A tune as notes, how many beats it came to, and anything that couldn't be read or didn't fill its bars.
        func tune(_ text: String) -> (tones: [Tone], beats: Double, wrong: [String]) {
            var tones: [Tone] = []
            var wrong: [String] = []
            var at = 0.0
            for word in text.split(separator: " ") {
                if word == "|" {
                    let over = at.truncatingRemainder(dividingBy: Double(beats))
                    if over > 0.001 && over < Double(beats) - 0.001 { wrong.append("bar \(Int(at) / beats + 1) is \(over) beats long") }
                    continue
                }
                let halves = word.split(separator: ":", maxSplits: 1)
                let length = halves.count > 1 ? number(halves[1]) ?? 1 : 1
                if halves[0] != "-" {
                    if let (semis, marks) = degree(halves[0]), marks.allSatisfy({ $0 == "'" || $0 == "," }) {
                        let octaves = marks.reduce(0) { $0 + ($1 == "'" ? 1 : -1) }
                        tones.append(Tone(at: at, length: length, midi: tonic + semis + 12 * octaves))
                    } else {
                        wrong.append("can't read \(word)")
                    }
                }
                at += length
            }
            return (tones, at, wrong)
        }

        /// A section's chords in order, and how many beats they fill.
        func chords(_ text: String) -> (chords: [Chord], beats: Double, wrong: [String]) {
            var chords: [Chord] = []
            var wrong: [String] = []
            let measures = text.split(separator: "|")
            for (index, measure) in measures.enumerated() {
                let words = measure.split(separator: " ")
                let share = Double(beats) / Double(max(1, words.count))
                var at = Double(index * beats)
                for word in words {
                    let halves = word.split(separator: ":", maxSplits: 1)
                    let length = halves.count > 1 ? number(halves[1]) ?? share : share
                    let sides = halves[0].split(separator: "/", maxSplits: 1)
                    if let (semis, kind) = degree(sides[0]), let steps = HouseMusicScore.kinds[String(kind)] {
                        let root = ((tonic + semis) % 12 + 12) % 12
                        var bass = root
                        if sides.count > 1, let (under, _) = degree(sides[1]) { bass = ((tonic + under) % 12 + 12) % 12 }
                        chords.append(Chord(at: at, length: length, root: root, bass: bass, steps: steps, name: String(halves[0])))
                    } else {
                        wrong.append("can't read \(word)")
                    }
                    at += length
                }
            }
            return (chords, Double(measures.count * beats), wrong)
        }

        func chords(of section: String) -> (chords: [Chord], beats: Double, wrong: [String]) {
            chords(sections[section]?.chords ?? "")
        }

        // MARK: Playing it

        /// The lowest note of this pitch class at or above a floor.
        private func lowest(_ pitchClass: Int, from floor: Int) -> Int { floor + ((pitchClass - floor) % 12 + 12) % 12 }

        /// A chord's notes from the bottom, close together, none below `low`.
        /// A chord of four notes or more is played without its root: the bass
        /// has that, and left in it sits a semitone under a major seventh.
        private func voicing(_ chord: Chord, low: Int) -> [Int] {
            (chord.steps.count > 3 ? chord.steps.dropFirst() : chord.steps[...]).map { lowest(chord.root + $0, from: low) }.sorted()
        }

        /// The whole piece as notes with times: the tune and its answer as
        /// written, the grooves filled in from the chords, and everything a
        /// little off the grid and a little uneven, as hands are.
        func notes() -> [Note] {
            var dice = Dice(state: seed)
            var notes: [Note] = []
            let bar = Double(beats)
            let scale = Set(mode.steps.map { (tonic + $0) % 12 })

            // The chords of the whole piece end to end, so the bass can see what's coming.
            var harmony: [Chord] = []
            var starts: [Double] = []
            var total = 0.0
            for part in form {
                let read = chords(of: part.section)
                starts.append(total)
                harmony += read.chords.map { chord in
                    var chord = chord
                    chord.at += total
                    return chord
                }
                total += read.beats
            }
            guard !harmony.isEmpty else { return [] }
            func chord(at beat: Double) -> Int { max(0, (harmony.lastIndex { $0.at <= beat + 0.001 }) ?? 0) }

            func add(_ role: Role, _ voice: Voice, _ pitch: Double, at beat: Double, for length: Double, velocity: Double,
                     gain: Double, pan: Double, send: Double, loose: Double, late: Double = 0) {
                let start = seconds(at: beat) + dice.spread() * loose + late
                notes.append(Note(role: role, voice: voice, pitch: pitch, start: start,
                                  length: max(0.03, seconds(at: beat + length) - seconds(at: beat)),
                                  velocity: min(1, max(0.05, velocity * (1 + 0.1 * dice.spread()))),
                                  gain: gain, pan: pan, send: send))
            }
            /// How hard a note of a tune lands, by where it is in its bar.
            func weight(_ at: Double) -> Double {
                let place = at.truncatingRemainder(dividingBy: bar)
                if abs(place - place.rounded()) > 0.01 { return 0.68 }
                return place.rounded() == 0 ? 0.84 : 0.76
            }
            func line(_ text: String, _ role: Role, _ voice: Voice, up: Int, from: Double, gain: Double, pan: Double, send: Double) {
                // What's blown or held on a key stops a little short of the next note; what's struck rings as it likes.
                let held = voice == .flute || voice == .keys ? 0.96 : 1
                for tone in tune(text).tones {
                    add(role, voice, Double(tone.midi + 12 * up), at: from + tone.at, for: tone.length * held,
                        velocity: weight(tone.at), gain: gain, pan: pan, send: send, loose: 0.008)
                }
            }

            for (index, part) in form.enumerated() {
                guard let section = sections[part.section] else { continue }
                let from = starts[index]
                let to = index + 1 < starts.count ? starts[index + 1] : total

                if let voice = part.lead {
                    // A held note is louder for its size than a struck one, so the flute and the piano are turned down a little.
                    line(section.lead, .lead, voice, up: part.up, from: from, gain: voice == .flute || voice == .keys ? 0.8 : 1, pan: -0.08, send: 0.32)
                }
                if let voice = part.double {
                    line(section.lead, .lead, voice, up: part.doubleUp, from: from, gain: 0.42, pan: 0.12, send: 0.2)
                }
                if let voice = part.answer {
                    line(section.answer, .answer, voice, up: part.answerUp, from: from, gain: part.answerGain, pan: 0.36, send: 0.45)
                }

                guard let groove = grooves[part.groove] else { continue }
                var start = from
                while start < to - 0.001 {
                    for hit in groove.bass where start + hit.at < to - 0.001 {
                        let beat = start + hit.at
                        let here = harmony[chord(at: beat)]
                        let next = harmony[(chord(at: beat) + 1) % harmony.count]
                        let root = lowest(here.bass, from: 40)
                        let fifth = root >= 47 ? root - 5 : root + 7
                        let third = here.bass == here.root ? root + here.steps[1] : root
                        // A step of the scale into the next chord's root, from whichever side this one's on.
                        let goal = lowest(next.bass, from: 40)
                        var step = goal > root ? goal - 1 : goal + 1
                        if !scale.contains(((step % 12) + 12) % 12) { step += goal > root ? -1 : 1 }
                        let approach = goal == root ? fifth : step
                        let pitch: Int
                        switch hit.what {
                        case "f": pitch = fifth
                        case "t": pitch = third
                        case "o": pitch = root + 12
                        case "n": pitch = goal
                        case "a": pitch = approach
                        case "h": pitch = abs(beat - here.at) < 0.01 ? root : fifth
                        case "w":
                            let along = Int((beat - here.at).rounded())
                            if along == 0 {
                                pitch = root
                            } else if beat + 1 >= here.at + here.length - 0.01 {
                                pitch = approach
                            } else {
                                pitch = along % 2 == 1 ? third : fifth
                            }
                        default: pitch = root
                        }
                        add(.bass, .bass, Double(pitch), at: beat, for: hit.length, velocity: hit.velocity, gain: 0.9, pan: 0, send: 0, loose: 0.004)
                    }
                    for layer in groove.layers {
                        for hit in layer.hits where start + hit.at < to - 0.001 {
                            let beat = start + hit.at
                            let voiced = voicing(harmony[chord(at: beat)], low: layer.low)
                            for (order, letter) in hit.what.utf8.enumerated() {
                                let which = Int(letter) - 97
                                guard which >= 0, which < 8 else { continue }
                                let pitch = which < voiced.count ? voiced[which] : voiced[which % voiced.count] + 12
                                // More than one note at once is strummed, bottom first.
                                add(.comp, layer.voice, Double(pitch), at: beat, for: hit.length, velocity: hit.velocity,
                                    gain: layer.gain, pan: layer.pan, send: 0.15, loose: 0.006, late: 0.012 * Double(order))
                            }
                        }
                    }
                    for hit in groove.drums where start + hit.at < to - 0.001 {
                        let voices: [String: Voice] = ["w": .block, "b": .brush, "k": .kick, "c": .clap, "h": .hat]
                        let voice = voices[hit.what] ?? .shaker
                        let pan = voice == .shaker ? 0.4 : voice == .block ? -0.35 : voice == .kick ? 0 : voice == .clap ? 0.1 : voice == .hat ? 0.3 : 0.2
                        add(.drums, voice, 60, at: start + hit.at, for: hit.length, velocity: hit.velocity, gain: 1, pan: pan, send: 0.05, loose: 0.003)
                    }
                    start += Double(groove.bars) * bar
                }

                // The pad holds every chord for as long as it lasts, in two halves a few cents apart, one each side.
                if groove.pad > 0 {
                    for chord in harmony where chord.at >= from - 0.001 && chord.at < to - 0.001 {
                        for pitch in voicing(chord, low: 57) {
                            for side in [-1.0, 1.0] {
                                add(.pad, .pad, Double(pitch) + 0.05 * side, at: chord.at, for: chord.length, velocity: 0.7,
                                    gain: groove.pad * 0.5, pan: 0.7 * side, send: 0, loose: 0)
                            }
                        }
                    }
                }
            }
            return notes
        }
    }
}

// MARK: - The pieces

extension HouseMusicScore {
    /// Every piece there is: four that suit the day, four the evening and three the night (three of them do for two),
    /// three for the party at the Huzz House, and three for close to Tuttles.
    static let pieces: [Piece] = [morning, strolling, lemonade, puddles, goldenHour, fireflies, goodnight, pastBedtime, bonfireBounce, flamingos, bellyFlop,
                                  hollowLullaby, underTheStreet, middleOfTheCircle]

    // Close to Tuttles (Andrew, 2026-11-30: "when I get really close to Tuttles the music should become dark and
    // forboding"). Minor, slow and low: a music box gone wrong, a heartbeat, a clock, and the pad holding everything
    // a little too long.

    /// Two soft thumps close together, twice a bar of four: a heart, not a drum.
    private static let heartbeat = [Hit(0, "k", 0.2, 0.6), Hit(0.45, "k", 0.2, 0.42), Hit(2, "k", 0.2, 0.55), Hit(2.45, "k", 0.2, 0.38)]

    /// D minor in three: a music box waltz, the kind that plays in an empty room, over a clock that ticks on two and three.
    static let hollowLullaby = Piece(
        name: "Lullaby for a Hollow Thing", bands: [.dread], tonic: 62, mode: .minor, beats: 3, bpm: 66, echo: 1.5,
        sections: [
            "I": Section(chords: "1m | 1m"),
            "A": Section(
                chords: "1m | 6 | 4m | 5 | 1m | 3 | 4m 5 | 1m",
                lead: "5:1 3:1 1:1 | 6:1.5 5:.5 3:1 | 4:1 6:1 1':1 | 2:1 #7,:1 5,:1 | 5:1 1':1 5:1 | 3:1.5 5:.5 7:1 | 4:1 2:.5 #7,:1 2:.5 | 1:3"),
            "B": Section(
                chords: "1m | 1m/7 | 6 | 5 | 4m | 6 | 5 | 5",
                lead: "1':2 -:1 | 7:2 -:1 | 6:2 5:1 | #7:2 5:1 | 4:1 6:1 1':1 | 1':1.5 7:.5 6:1 | 5:3 | -:3"),
        ],
        grooves: [
            "tick": Groove(bass: [Hit(0, "r", 2.5, 0.7)], layers: [Layer(voice: .keys, low: 50, gain: 0.3, pan: -0.3, hits: [Hit(1, "bc", 1.8, 0.32)])],
                           pad: 0.4, drums: [Hit(1, "w", 0.1, 0.22), Hit(2, "w", 0.1, 0.18)]),
            "heart": Groove(bass: [Hit(0, "r", 2.8, 0.8)], pad: 0.55,
                            drums: [Hit(0, "k", 0.2, 0.55), Hit(0.4, "k", 0.2, 0.4), Hit(1, "w", 0.1, 0.2), Hit(2, "w", 0.1, 0.16)]),
        ],
        form: [
            Part("I", "tick"),
            Part("A", "tick", lead: .box, up: 1),
            Part("A", "heart", lead: .box, up: 1, double: .flute),
            Part("B", "heart", lead: .box, up: 1),
            Part("A", "tick", lead: .box, up: 1),
        ])

    /// A minor, very slow: a low flute over a drone and a heartbeat, the chord a semitone above home leaning on it.
    static let underTheStreet = Piece(
        name: "Under the Street", bands: [.dread], tonic: 57, mode: .minor, beats: 4, bpm: 58, echo: 1.5,
        sections: [
            "I": Section(chords: "1m | 1m"),
            "A": Section(
                chords: "1m | b2 | 1m | 5 | 6 | b2 | 5 | 1m",
                lead: "1:2 3:1 5:1 | 4:1 b2:3 | 1:4 | 5,:1 #7,:1 2:2 | 3:1 6:2 5:1 | 4:2 b2:2 | #7,:3 -:1 | 1:4"),
            "B": Section(
                chords: "4m | 4m | 1m | 1m | b2 | b2 | 5 | 5",
                lead: "6:2 4:2 | 5:1 4:1 3:2 | 1:4 | -:4 | b2':2 4':2 | 3':2 b2':2 | #7:2 2':2 | #7:4"),
        ],
        grooves: [
            "deep": Groove(bass: [Hit(0, "r", 3.8, 0.75)], pad: 0.6, drums: heartbeat),
            "drip": Groove(bass: [Hit(0, "r", 3.8, 0.7)], layers: [Layer(voice: .mallet, low: 64, gain: 0.3, pan: 0.4, hits: [Hit(1.5, "c", 0.3, 0.3), Hit(3.5, "b", 0.3, 0.25)])],
                           pad: 0.5, drums: heartbeat + [Hit(3, "w", 0.1, 0.2)]),
        ],
        form: [
            Part("I", "deep"),
            Part("A", "deep", lead: .flute),
            Part("A", "drip", lead: .flute, double: .box, doubleUp: 1),
            Part("B", "deep", lead: .keys),
            Part("A", "deep", lead: .flute),
        ])

    /// C minor: something creeping on tiptoe round the circle, the bass stepping down under it, and then a music box very high up.
    static let middleOfTheCircle = Piece(
        name: "The Middle of the Circle", bands: [.dread], tonic: 60, mode: .minor, beats: 4, bpm: 76, echo: 1,
        sections: [
            "I": Section(chords: "1m | 1m"),
            "A": Section(
                chords: "1m | 1m/7 | 6 | 5 | 1m | 1m/7 | 6 | 5",
                lead: "1:.5 -:.5 3:.5 -:.5 5:.5 -:.5 3:.5 -:.5 | 7,:.5 -:.5 3:.5 -:.5 5:.5 -:.5 3:.5 -:.5 | 6,:.5 -:.5 1:.5 -:.5 3:.5 -:.5 1:.5 -:.5 | "
                    + "5,:.5 -:.5 #7,:.5 -:.5 2:.5 -:.5 4:.5 -:.5 | 1:.5 -:.5 3:.5 -:.5 5:.5 -:.5 3:.5 -:.5 | 7,:.5 -:.5 3:.5 -:.5 5:.5 -:.5 3:.5 -:.5 | "
                    + "6,:.5 -:.5 1:.5 -:.5 3:.5 -:.5 1:.5 -:.5 | 5,:.5 #7,:.5 2:.5 4:.5 #7,:2"),
            "B": Section(
                chords: "4m | 2dim | 6 | 6 | 4m | 5 | 1m | 1m",
                lead: "1':2 6:2 | 4:2 6:2 | 3':4 | 1':2 7:2 | 6:2 4:2 | #7:2 2':2 | 1':4 | -:4"),
        ],
        grooves: [
            "creep": Groove(bass: [Hit(0, "r", 0.8, 0.8), Hit(1, "f", 0.8, 0.6), Hit(2, "r", 0.8, 0.7), Hit(3, "a", 0.8, 0.6)],
                            pad: 0.3, drums: [Hit(1, "w", 0.1, 0.28), Hit(3, "w", 0.1, 0.28), Hit(3.5, "b", 0.2, 0.2)]),
            "looming": Groove(bass: [Hit(0, "r", 3.8, 0.8)], layers: [Layer(voice: .keys, low: 48, gain: 0.4, pan: -0.3, hits: [Hit(0, "abc", 3.5, 0.4)])],
                              pad: 0.6, drums: heartbeat),
        ],
        form: [
            Part("I", "creep"),
            Part("A", "creep", lead: .pluck),
            Part("A", "creep", lead: .pluck, double: .box, doubleUp: 1),
            Part("B", "looming", lead: .box, up: 1),
            Part("A", "creep", lead: .pluck),
        ])

    // The party (Andrew, 2026-11-30: "when I get close to the huzz house can you fade in background music tracks
    // that are more like party music"). Straight, quick, a kick on every beat and a clap on two and four.

    private static let floor = Hit.run("k", to: 4, by: 1, length: 0.2, [1, 0.9]) + [Hit(1, "c", 0.2, 0.8), Hit(3, "c", 0.2, 0.85)]
    private static let offHats = Hit.run("h", from: 0.5, to: 4, by: 1, length: 0.05, [0.6])
    private static let allHats = Hit.run("h", to: 4, by: 0.5, length: 0.05, [0.3, 0.6])
    private static let octaves = zip([0, 0.5, 1, 1.5, 2, 2.5, 3, 3.5], ["r", "o", "r", "o", "r", "o", "r", "a"]).map { Hit($0, $1, $1 == "r" ? 0.4 : 0.3, $1 == "r" ? 0.9 : 0.6) }
    private static let stabs = [Hit(0.5, "bcd", 0.3, 0.55), Hit(1.5, "bcd", 0.3, 0.5), Hit(2.5, "bcd", 0.3, 0.55), Hit(3.5, "bcd", 0.3, 0.5)]

    /// C major, four on the floor: a bright lead with a music box an octave over it, and a marimba for the middle.
    static let bonfireBounce = Piece(
        name: "Bonfire Bounce", bands: [.party], tonic: 60, beats: 4, bpm: 122, echo: 0.5,
        sections: [
            "I": Section(chords: "1 | 1"),
            "A": Section(
                chords: "1 | 6m | 4 | 5 | 1 | 6m | 4 | 5",
                lead: "5:.5 5:.5 3:.5 5:.5 6:1 5:1 | 3:.5 3:.5 1:.5 3:.5 5:1 -:1 | 6:.5 6:.5 4:.5 6:.5 1':1 6:1 | 5:1.5 4:.5 2:1 -:1 | "
                    + "5:.5 5:.5 3:.5 5:.5 6:1 1':1 | 1':.5 6:.5 5:.5 3:.5 5:1 -:1 | 6:.5 1':.5 6:.5 4:.5 6:1 4:1 | 5:1 2':1 1':2"),
            "B": Section(
                chords: "4 | 5 | 3m | 6m | 4 | 5 | 1 | 1",
                lead: "1':1 6:.5 1':.5 4:2 | 2':1 7:.5 2':.5 5:2 | 7:1 5:.5 7:.5 3:2 | 1':1 6:.5 1':.5 6:2 | "
                    + "1':.5 1':.5 6:.5 1':.5 4':1 1':1 | 2':.5 2':.5 7:.5 2':.5 5':1 2':1 | 3':1 1':1 5:1 1':1 | 1':3 -:1"),
        ],
        grooves: [
            "floor": Groove(bass: octaves, layers: [Layer(voice: .keys, pan: -0.25, hits: stabs)], drums: floor + offHats),
            "lift": Groove(bass: octaves, layers: [Layer(voice: .keys, pan: -0.25, hits: stabs)], pad: 0.5, drums: floor + allHats),
            "count": Groove(bass: [Hit(0, "r", 0.4, 0.9), Hit(2, "r", 0.4, 0.8)], drums: Hit.run("k", to: 4, by: 1, length: 0.2, [1, 0.9]) + offHats),
        ],
        form: [
            Part("I", "count"),
            Part("A", "floor", lead: .synth),
            Part("A", "lift", lead: .synth, double: .box, doubleUp: 1),
            Part("B", "lift", lead: .mallet, up: 0),
            Part("A", "lift", lead: .synth, double: .box, doubleUp: 1),
        ])

    /// G major, a little slower and bouncier, the bass on the off-beat: guitar chops, and a tune that keeps coming back to one note.
    static let flamingos = Piece(
        name: "Flamingos on the Lawn", bands: [.party], tonic: 67, beats: 4, bpm: 112, swing: 0.56, echo: 0.75,
        sections: [
            "I": Section(chords: "1 | 4"),
            "A": Section(
                chords: "1 | 4 | 1 | 5 | 1 | 4 | 2m 5 | 1",
                lead: "3:.5 3:.5 -:.5 3:.5 5:1 3:1 | 4:.5 4:.5 -:.5 4:.5 6:1 4:1 | 3:.5 3:.5 -:.5 3:.5 5:.5 6:.5 5:1 | 2:1 7,:1 2:2 | "
                    + "3:.5 3:.5 -:.5 3:.5 5:1 1':1 | 6:.5 6:.5 -:.5 6:.5 1':1 6:1 | 4:.5 6:.5 4:1 2:.5 5:.5 7:1 | 1':2 -:2"),
            "B": Section(
                chords: "6m | 4 | 1 | 5 | 6m | 4 | 5 | 5",
                lead: "6:1 1':1 3':1.5 1':.5 | 6:1 1':1 4':2 | 5:1 1':1 3':1.5 1':.5 | 2':1 7:1 5:2 | "
                    + "6:1 1':1 3':1.5 1':.5 | 4':1 1':1 6:2 | 5:.5 7:.5 2':1 5:.5 7:.5 2':1 | 2':1 4':1 2':1 7:1"),
        ],
        grooves: [
            "hop": Groove(
                bass: [Hit(0, "r", 0.4, 0.9), Hit(1.5, "r", 0.4, 0.7), Hit(2, "f", 0.4, 0.8), Hit(3, "r", 0.3, 0.7), Hit(3.5, "a", 0.3, 0.6)],
                layers: [Layer(voice: .pluck, pan: 0.3, hits: [Hit(1, "bcd", 0.2, 0.6), Hit(2.5, "bcd", 0.2, 0.5), Hit(3, "bcd", 0.2, 0.6)])],
                drums: floor + offHats + [Hit(2.5, "w", 0.1, 0.4)]),
            "wide": Groove(
                bass: octaves,
                layers: [Layer(voice: .keys, pan: -0.25, hits: stabs), Layer(voice: .pluck, pan: 0.3, hits: [Hit(1, "bcd", 0.2, 0.5), Hit(3, "bcd", 0.2, 0.5)])],
                pad: 0.5, drums: floor + allHats),
        ],
        form: [
            Part("I", "hop"),
            Part("A", "hop", lead: .mallet),
            Part("A", "hop", lead: .mallet, double: .synth),
            Part("B", "wide", lead: .synth),
            Part("A", "wide", lead: .mallet, double: .synth, doubleUp: 1),
        ])

    /// D, with its seventh flattened, and the quickest of the three: one riff, over and over, getting bigger.
    static let bellyFlop = Piece(
        name: "Belly Flop", bands: [.party], tonic: 62, mode: .mixolydian, beats: 4, bpm: 128, echo: 0.5,
        sections: [
            "I": Section(chords: "1 | 1"),
            "A": Section(
                chords: "1 | 1 | 7 | 4 | 1 | 1 | 7 | 4",
                lead: "1:.5 1:.5 3:.5 5:.5 -:.5 5:.5 6:.5 5:.5 | 1':1 5:.5 3:.5 5:2 | 7:.5 7:.5 2':.5 4':.5 -:.5 4':.5 2':.5 7:.5 | 6:1 4:.5 1:.5 4:2 | "
                    + "1:.5 1:.5 3:.5 5:.5 -:.5 5:.5 6:.5 5:.5 | 1':1 2':.5 3':.5 5':2 | 4':.5 4':.5 2':.5 7:.5 -:.5 7:.5 2':.5 4':.5 | 3':1 1':1 1':2"),
            "B": Section(
                chords: "4 | 4 | 1 | 1 | 4 | 4 | 5 | 5",
                lead: "6:1.5 1':.5 4':2 | 4':.5 3':.5 1':.5 6:.5 1':2 | 5:1.5 1':.5 3':2 | 3':.5 2':.5 1':.5 5:.5 1':2 | "
                    + "6:1.5 1':.5 4':2 | 4':.5 5':.5 4':.5 1':.5 6:2 | 5:1 7:1 2':1 5':1 | 5':2 -:2"),
        ],
        grooves: [
            "drive": Groove(bass: Hit.run("r", to: 4, by: 0.5, length: 0.35, [0.9, 0.6]), layers: [Layer(voice: .keys, pan: -0.25, hits: stabs)], drums: floor + allHats),
            "big": Groove(
                bass: octaves, layers: [Layer(voice: .keys, pan: -0.25, hits: stabs), Layer(voice: .mallet, pan: 0.3, hits: Hit.run("d", to: 4, by: 1, length: 0.2, [0.5]))],
                pad: 0.6, drums: floor + allHats + [Hit(3.5, "c", 0.2, 0.5)]),
            "count": Groove(bass: [Hit(0, "r", 0.4, 0.9)], drums: Hit.run("k", to: 4, by: 1, length: 0.2, [1, 0.9]) + allHats),
        ],
        form: [
            Part("I", "count"),
            Part("A", "drive", lead: .synth),
            Part("A", "big", lead: .synth, double: .mallet, doubleUp: 1),
            Part("B", "big", lead: .synth, double: .box, doubleUp: 1),
            Part("A", "big", lead: .synth, double: .mallet, doubleUp: 1),
        ])

    private static let quavers = Hit.run("s", to: 4, by: 0.5, length: 0.1, [0.4, 0.7])

    /// G major, a swung bounce: a music box, with its own octave over it from the second time, and a guitar answering.
    static let morning = Piece(
        name: "Morning on Avalon", bands: [.day], tonic: 67, beats: 4, bpm: 100, swing: 0.58, echo: 1,
        sections: [
            "I": Section(chords: "1add9 | 4/5", lead: "-:4 | -:3 1:.5 2:.5"),
            "A": Section(
                chords: "1add9 | 6m7 | 4M7 | 5 | 3m7 | 6m7 | 2m7 57 | 1",
                lead: "3:1 5:.5 6:.5 5:1 3:1 | 1:.5 2:.5 3:1 1:1 -:1 | 6:1 1':.5 2':.5 1':1 6:1 | 5:.5 6:.5 5:1 2:1 -:1 | "
                    + "3:1 5:.5 7:.5 5:1 3:1 | 6:.5 7:.5 1':1 6:1 -:1 | 2':1 1':.5 6:.5 5:1 6:.5 7:.5 | 1':2 -:2",
                answer: "-:4 | -:2.5 5,:.5 6,:.5 1:.5 | -:4 | -:2.5 7,:.5 2:.5 5:.5 | -:4 | -:2.5 3:.5 5:.5 6:.5 | -:4 | -:2 5:.5 6:.5 5:.5 3:.5"),
            "B": Section(
                chords: "4M7 | 5 | 3m7 | 6m7 | 4M7 | 4m6 | 1 | 2m7 57",
                lead: "1':1.5 7:.5 6:1 1':1 | 2':1.5 1':.5 7:2 | 7:1.5 6:.5 5:1 7:1 | 1':1.5 7:.5 6:2 | "
                    + "6:.5 1':.5 3':1.5 1':.5 6:1 | b6:.5 1':.5 2':1.5 1':.5 b6:1 | 5:1 3:.5 5:.5 1':2 | 6:1 4:1 2:1 -:.5 5:.5",
                answer: "-:4 | -:2.5 2:.5 5:.5 2:.5 | -:4 | -:2.5 3:.5 6:.5 3:.5 | -:4 | -:4 | -:4 | -:4"),
            "O": Section(chords: "4M7 4m6 | 1add9", lead: "1':1 6:1 1':1 b6:1 | 5:1 3:1 1:2"),
        ],
        grooves: [
            "bounce": Groove(
                bass: [Hit(0, "r", 0.9, 0.9), Hit(1.5, "r", 0.4, 0.5), Hit(2, "h", 0.9, 0.8), Hit(3.5, "a", 0.45, 0.55)],
                layers: [Layer(voice: .keys, pan: -0.25, hits: [Hit(1, "bcd", 0.4, 0.55), Hit(3, "bcd", 0.4, 0.5)])],
                drums: quavers + [Hit(1, "w", 0.1, 0.45), Hit(3, "w", 0.1, 0.55)]),
            "float": Groove(
                bass: [Hit(0, "r", 1.8, 0.8), Hit(2, "h", 1.8, 0.65)],
                layers: [Layer(voice: .keys, pan: -0.25, hits: zip([0, 0.5, 1, 1.5, 2, 2.5, 3, 3.5], ["a", "b", "c", "d", "c", "b", "c", "b"]).map { Hit($0, $1, 0.6, 0.45) })],
                pad: 0.8,
                drums: Hit.run("s", from: 0.5, to: 4, by: 1, length: 0.1, [0.5])),
            "close": Groove(
                bass: [Hit(0, "r", 1.8, 0.8), Hit(2, "h", 1.8, 0.65)],
                layers: [Layer(voice: .keys, pan: -0.25, hits: [Hit(0, "abcd", 1.9, 0.5), Hit(2, "abcd", 1.9, 0.45)])],
                pad: 0.8),
        ],
        form: [
            Part("I", "bounce", lead: .box),
            Part("A", "bounce", lead: .box),
            Part("A", "bounce", lead: .box, double: .box, doubleUp: 1, answer: .pluck),
            Part("B", "float", lead: .flute, answer: .pluck),
            Part("A", "bounce", lead: .box, double: .box, doubleUp: 1, answer: .pluck),
            Part("O", "close", lead: .box, double: .box, doubleUp: 1),
        ])

    /// F major, properly swung, a walking bass: somebody whistling on the way to the shops.
    static let strolling = Piece(
        name: "Strolling to the Shops", bands: [.day], tonic: 65, beats: 4, bpm: 92, swing: 0.64, echo: 1,
        sections: [
            "I": Section(chords: "1M7 6m7 | 2m7 57"),
            "A": Section(
                chords: "1M7 6m7 | 2m7 57 | 1M7 6m7 | 2m7 57 | 4M7 | 3m7 6m7 | 2m7 57 | 1",
                lead: "5,:.5 6,:.5 1:1 3:1.5 1:.5 | 2:1 4:.5 2:.5 7,:1 -:1 | 5,:.5 6,:.5 1:1 3:1 5:1 | 6:1.5 5:.5 2:2 | "
                    + "1':1 6:.5 1':.5 3':1 1':1 | 7:1 5:.5 7:.5 1':1 6:1 | 6:1 4:.5 2:.5 5,:1 7,:1 | 1:2 -:2",
                answer: "-:4 | -:3 2:.5 4:.5 | -:4 | -:2.5 7,:.5 2:.5 4:.5 | -:4 | -:4 | -:4 | -:2 3:.5 5:.5 6:.5 5:.5"),
            "B": Section(
                chords: "6m7 | 2m7 | 57 | 1M7 | 6m7 | 2m7 | b7 | 57",
                lead: "3:1.5 1:.5 6,:2 | 4:1.5 2:.5 6,:1 1:1 | 2:1 7,:.5 2:.5 4:1 2:1 | 3:3 -:1 | "
                    + "3:1.5 1:.5 6,:1 1:.5 3:.5 | 4:1.5 2:.5 6:2 | 4:1 2:.5 4:.5 b7:2 | 5:1 4:.5 2:.5 7,:1 -:1"),
            "O": Section(chords: "b7 | 1M7", lead: "2:1 4:1 b7:1 2':1 | 3':4"),
        ],
        grooves: [
            "walk": Groove(
                bass: [Hit(0, "w", 0.95, 0.85), Hit(1, "w", 0.95, 0.7), Hit(2, "w", 0.95, 0.8), Hit(3, "w", 0.95, 0.7)],
                layers: [Layer(voice: .keys, pan: -0.25, hits: [Hit(0, "bcd", 0.7, 0.5), Hit(1.5, "bcd", 0.45, 0.5)])],
                drums: Hit.run("s", to: 4, by: 0.5, length: 0.1, [0.3, 0.5]) + [Hit(1, "b", 0.2, 0.6), Hit(3, "b", 0.2, 0.7)]),
            "two": Groove(
                bass: [Hit(0, "w", 1.8, 0.8), Hit(2, "w", 1.8, 0.7)],
                layers: [Layer(voice: .pluck, pan: 0.25, hits: [Hit(1, "bcd", 0.5, 0.5), Hit(2.5, "bc", 0.4, 0.4), Hit(3, "bcd", 0.5, 0.45)])],
                pad: 0.6,
                drums: [Hit(1, "b", 0.2, 0.55), Hit(3, "b", 0.2, 0.6)]),
            "close": Groove(
                bass: [Hit(0, "r", 3.6, 0.8)],
                layers: [Layer(voice: .keys, pan: -0.25, hits: [Hit(0, "abcd", 3.6, 0.5)])],
                pad: 0.6),
        ],
        form: [
            Part("I", "walk"),
            Part("A", "walk", lead: .flute),
            Part("A", "walk", lead: .flute, answer: .mallet, answerUp: 1),
            Part("B", "two", lead: .keys),
            Part("A", "walk", lead: .flute, answer: .mallet, answerUp: 1),
            Part("O", "close", lead: .flute),
        ])

    /// D major, a slow bossa: a nylon guitar over an electric piano, with a woodblock keeping the clave.
    static let lemonade = Piece(
        name: "Lemonade on the Porch", bands: [.day, .evening], tonic: 62, beats: 4, bpm: 100,
        sections: [
            "I": Section(chords: "1M7 | 4M7 | 1M7 | 4/5"),
            "A": Section(
                chords: "1M7 | 4M7 | 3m7 | 6m7 | 2m7 | 57 | 1M7 | 1M7",
                lead: "-:.5 5:.5 3:.5 5:1 7:1.5 | -:.5 6:.5 4:.5 6:1 1':1.5 | 2':1 7:.5 5:1 7:.5 5:1 | 6:2.5 -:1.5 | "
                    + "-:.5 6:.5 4:.5 6:1 1':1.5 | -:.5 7:.5 5:.5 7:1 2':1.5 | 3':1 2':.5 7:1 5:.5 6:1 | 5:2.5 -:1.5",
                answer: "-:4 | -:4 | -:4 | -:2.5 1:.5 3:.5 5:.5 | -:4 | -:4 | -:4 | -:2.5 3:.5 2:.5 1:.5"),
            "B": Section(
                chords: "6m7 | 2m7 | 6m7 | 2m7 | 4M7 | 3m7 | 2m7 | 57",
                lead: "3':2 1':1 6:1 | 2':1.5 1':.5 6:2 | 3':2 1':1 6:1 | 4':1.5 2':.5 6:2 | "
                    + "3':1.5 1':.5 6:1 1':1 | 2':1.5 7:.5 5:1 7:1 | 1':1.5 6:.5 4:1 6:1 | 7:1 5:1 2:1 -:1"),
            "O": Section(chords: "b2M7 | 1M7", lead: "-:.5 4:.5 b6:.5 1':2.5 | 3':4"),
        ],
        grooves: [
            "bossa": Groove(
                bars: 2,
                bass: [0, 4].flatMap { [Hit($0, "r", 1.3, 0.7), Hit($0 + 1.5, "f", 0.45, 0.45), Hit($0 + 2, "f", 1.3, 0.6), Hit($0 + 3.5, "n", 0.45, 0.45)] },
                layers: [Layer(voice: .keys, gain: 0.4, pan: -0.25, hits: [Hit(0, "abcd", 1, 0.5), Hit(1.5, "bcd", 1, 0.45), Hit(3, "bcd", 0.8, 0.45), Hit(4.5, "bcd", 1, 0.45), Hit(6, "bcd", 1.2, 0.45)])],
                pad: 0.6,
                drums: Hit.run("s", to: 8, by: 0.5, length: 0.1, [0.55, 0.35]) + [0, 1.5, 3, 5, 6.5].map { Hit($0, "w", 0.1, 0.45) }),
            "close": Groove(
                bass: [Hit(0, "r", 3.6, 0.8)],
                layers: [Layer(voice: .keys, pan: -0.25, hits: [Hit(0, "abcd", 3.6, 0.5)])],
                pad: 0.7),
        ],
        form: [
            Part("I", "bossa"),
            Part("A", "bossa", lead: .pluck),
            Part("A", "bossa", lead: .pluck, answer: .mallet, answerUp: 1),
            Part("B", "bossa", lead: .flute),
            Part("A", "bossa", lead: .pluck, answer: .mallet, answerUp: 1),
            Part("O", "close", lead: .pluck),
        ])

    /// B flat major, a waltz for a wet afternoon: an electric piano, a plucked oom-pah-pah, and drops from a music box.
    static let puddles = Piece(
        name: "Puddles", bands: [.day, .evening], tonic: 58, beats: 3, bpm: 100, echo: 1,
        sections: [
            "I": Section(chords: "1 | 1M7 | 1 | 4/5"),
            "A": Section(
                chords: "1 | 1M7 | 6m7 | 6m7 | 4M7 | 4m6 | 1 | 5 | 1 | 1M7 | 6m7 | 6m7 | 2m7 | 57 | 1 | 1",
                lead: "5:1 3:1 5:1 | 7:2 5:1 | 6:1 5:1 3:1 | 3:2 -:1 | 6:1 4:1 6:1 | 1':2 b6:1 | 5:1 3:1 1:1 | 2:2 -:1 | "
                    + "5:1 3:1 5:1 | 7:2 5:1 | 6:1 5:1 3:1 | 3:2 5:.5 6:.5 | 1':1 6:1 4:1 | 2:2 7,:1 | 1:5 -:1"),
            "B": Section(
                chords: "2m7 | 57 | 1M7 | 6m7 | 2m7 | 57 | 1 | 1 | 4M7 | 57 | 3m7 | 6m7 | 2m7 | 2m7 | 4/5 | 5",
                lead: "4:1 6:1 1':1 | 2':2 7:1 | 3:1 5:1 7:1 | 1':2 6:1 | 4:1 6:1 1':1 | 2':1 1':1 7:1 | 1':5 -:1 | "
                    + "3':2 1':1 | 2':2 7:1 | 2':1 7:1 5:1 | 6:2 5:.5 6:.5 | 1':1 6:1 4:1 | 6:2 4:1 | 5:1 6:1 1':1 | 2':2 -:1"),
            "O": Section(chords: "4M7 | 4m6 | 1 | 1", lead: "6:1 4:1 6:1 | 1':2 b6:1 | 5:1 3:1 1:4"),
        ],
        grooves: [
            "rain": Groove(
                bars: 4,
                bass: [0, 3, 6, 9].map { Hit($0, "r", 1.2, 0.8) },
                layers: [
                    Layer(voice: .pluck, pan: 0.25, hits: [0, 3, 6, 9].flatMap { [Hit($0 + 1, "bcd", 0.5, 0.5), Hit($0 + 2, "bcd", 0.5, 0.42)] }),
                    // The rain: a drop here and there, never quite where the last bar's were.
                    Layer(voice: .box, low: 79, gain: 0.34, pan: 0.5, hits: [
                        Hit(0.5, "d", 0.5, 0.45), Hit(2.5, "b", 0.5, 0.35), Hit(4, "c", 0.5, 0.4), Hit(5.5, "d", 0.5, 0.35),
                        Hit(6.5, "c", 0.5, 0.45), Hit(8, "d", 0.5, 0.35), Hit(8.5, "b", 0.5, 0.3), Hit(10.5, "c", 0.5, 0.4), Hit(11.5, "d", 0.5, 0.35),
                    ]),
                ],
                pad: 0.5,
                drums: [0, 3, 6, 9].flatMap { [Hit($0 + 1, "s", 0.1, 0.55), Hit($0 + 2, "s", 0.1, 0.45)] }),
            "stream": Groove(
                bass: [Hit(0, "r", 2.6, 0.75)],
                layers: [Layer(voice: .pluck, pan: 0.25, hits: zip([0, 0.5, 1, 1.5, 2, 2.5], ["a", "b", "c", "d", "c", "b"]).map { Hit($0, $1, 0.6, 0.45) })],
                pad: 0.8,
                drums: [Hit(1, "s", 0.1, 0.5), Hit(2, "s", 0.1, 0.4)]),
        ],
        form: [
            Part("I", "rain"),
            Part("A", "rain", lead: .keys),
            Part("B", "stream", lead: .flute, up: 1),
            Part("A", "rain", lead: .keys),
            Part("O", "rain", lead: .keys),
        ])

    /// A major in a lilting 6/8, with the flattened seventh for the colour of the sky: a flute over a guitar.
    static let goldenHour = Piece(
        name: "Golden Hour", bands: [.evening], tonic: 69, beats: 6, bpm: 168, echo: 3,
        sections: [
            "I": Section(chords: "1 | 1add9"),
            "A": Section(
                chords: "1 | 5 | 6m7 | 4M7 | 1 | 5 | 4 b7 | 1",
                lead: "5:2 6:1 5:2 3:1 | 2:3 -:1 5,:1 7,:1 | 1:2 3:1 6:2 5:1 | 3:3 -:3 | "
                    + "5:2 6:1 5:2 3:1 | 2:3 5:2 7:1 | 1':2 6:1 2':2 b7:1 | 1':3 -:3",
                answer: "-:6 | -:6 | -:6 | -:3 3':1 1':1 6:1 | -:6 | -:6 | -:6 | -:3 5:1 1':1 3':1"),
            "B": Section(
                chords: "4M7 | 1 | 4M7 | 1 | 2m7 | 3m7 | 4 | 5",
                lead: "6:2 1':1 3':3 | 1':2 5:1 3:3 | 6:2 1':1 3':3 | 3':1 2':1 1':1 5:3 | "
                    + "4:2 6:1 1':3 | 5:2 7:1 2':3 | 6:2 1':1 4':3 | 3':1 2':2 7:2 5:1"),
            "O": Section(chords: "4 | b7 | 1 | 1add9", lead: "1':2 6:1 4:3 | 2:2 4:1 b7:3 | 1':9 -:3"),
        ],
        grooves: [
            "lilt": Groove(
                bass: [Hit(0, "r", 2.6, 0.8), Hit(3, "h", 2, 0.55)],
                layers: [Layer(voice: .pluck, gain: 0.8, pan: 0.25, hits: zip([0, 1, 2, 3, 4, 5], ["a", "c", "d", "b", "c", "d"]).map { Hit($0, $1, 1.5, $0 == 0 || $0 == 3 ? 0.5 : 0.4) })],
                pad: 0.8,
                drums: [Hit(2, "s", 0.2, 0.5), Hit(5, "s", 0.2, 0.55)]),
        ],
        form: [
            Part("I", "lilt"),
            Part("A", "lilt", lead: .flute),
            Part("A", "lilt", lead: .flute, answer: .box),
            Part("B", "lilt", lead: .keys),
            Part("A", "lilt", lead: .flute, answer: .box),
            Part("O", "lilt", lead: .flute),
        ])

    /// E mixolydian, slow and open: a guitar picking out a few notes at a time, and a music box blinking back.
    static let fireflies = Piece(
        name: "Fireflies", bands: [.evening, .night], tonic: 64, mode: .mixolydian, beats: 4, bpm: 84,
        sections: [
            "I": Section(chords: "1 | 1"),
            "A": Section(
                chords: "1 | 7 | 4 | 1 | 1 | 7 | 4 | 1",
                lead: "5:.5 6:.5 1':1 -:1 5:1 | 4:.5 5:.5 7:1 -:1 4:1 | 3:.5 4:.5 6:1 -:1 6:.5 4:.5 | 3:2 -:2 | "
                    + "5:.5 6:.5 1':1 -:1 5:1 | 4:.5 5:.5 7:1 -:.5 2':.5 7:1 | 1':1 6:.5 5:.5 4:1 6:1 | 5:3 -:1",
                answer: "-:2 3:.5 5:.5 -:1 | -:2 2:.5 4:.5 -:1 | -:2 6:.5 1':.5 -:1 | -:2 5:.5 1':.5 3':1 | "
                    + "-:2 3:.5 5:.5 -:1 | -:4 | -:4 | -:2 1':.5 3':.5 5':1"),
            "B": Section(
                chords: "5m7 | 4 | 5m7 | 4 | 2m7 | 4 | 7 | 7",
                lead: "2':2 7:1 5:1 | 6:1.5 5:.5 4:2 | 2':2 7:1 5:1 | 6:1.5 1':.5 6:2 | "
                    + "4:1 6:1 1':1 6:1 | 1':1.5 6:.5 4:2 | 2:1 4:1 7:2 | 2':3 -:1"),
            "O": Section(chords: "7 | 1", lead: "2:1 4:1 7:2 | 5:1 3:1 1:2"),
        ],
        grooves: [
            "glow": Groove(
                bass: [Hit(0, "r", 2.4, 0.55), Hit(2.5, "f", 1.2, 0.4)],
                layers: [Layer(voice: .keys, gain: 0.4, pan: -0.25, hits: [Hit(0, "a", 2, 0.45), Hit(1, "b", 2, 0.4), Hit(2, "c", 2, 0.4), Hit(3, "d", 1, 0.38)])],
                pad: 0.6,
                drums: Hit.run("s", from: 0.5, to: 4, by: 1, length: 0.1, [0.4, 0.5])),
        ],
        form: [
            Part("I", "glow"),
            Part("A", "glow", lead: .pluck, answer: .box, answerUp: 1, answerGain: 0.5),
            Part("A", "glow", lead: .pluck, answer: .box, answerUp: 1, answerGain: 0.5),
            Part("B", "glow", lead: .keys),
            Part("A", "glow", lead: .pluck, answer: .box, answerUp: 1, answerGain: 0.5),
            Part("O", "glow", lead: .pluck),
        ])

    /// C major in three: a music-box lullaby, with an electric piano humming a line under it the second time.
    static let goodnight = Piece(
        name: "Goodnight, Avalon", bands: [.night], tonic: 72, beats: 3, bpm: 76, echo: 1,
        sections: [
            "I": Section(chords: "1 | 1"),
            "A": Section(
                chords: "1 | 4M7 | 1 | 5 | 6m7 | 4M7 | 57 | 1",
                lead: "5:2 3:1 | 6:2 4:1 | 5:2 1':1 | 7:2 -:1 | 1':2 6:1 | 6:2 4:1 | 5:1 4:1 2:1 | 1:3",
                answer: "3:3 | 4:3 | 3:3 | 2:3 | 3:3 | 4:3 | 4:3 | 3:3"),
            "B": Section(
                chords: "4M7 | 1 | 4M7 | 1 | 6m7 | 2m7 | 5 | 5",
                lead: "6:1 1':1 4':1 | 3':2 1':1 | 6:1 1':1 4':1 | 3':2 5':1 | 3':1 1':1 6:1 | 1':1 6:1 4:1 | 5:1 7:1 2':1 | 2':2 -:1"),
            "O": Section(chords: "4M7 | 4M7 | 1 | 1", lead: "6:2 4:1 | 6:3 | 5:2 3:1 | 1:3"),
        ],
        grooves: [
            "cradle": Groove(
                bass: [Hit(0, "r", 2.7, 0.7)],
                layers: [Layer(voice: .box, low: 60, gain: 0.5, pan: 0.2, hits: zip([0, 0.5, 1, 1.5, 2, 2.5], ["a", "c", "d", "c", "b", "c"]).map { Hit($0, $1, 0.9, $0 == 0 ? 0.42 : 0.34) })],
                pad: 0.75),
        ],
        form: [
            Part("I", "cradle"),
            Part("A", "cradle", lead: .box),
            Part("A", "cradle", lead: .box, answer: .keys, answerUp: -1, answerGain: 0.4),
            Part("B", "cradle", lead: .box),
            Part("A", "cradle", lead: .box, answer: .keys, answerUp: -1, answerGain: 0.4),
            Part("O", "cradle", lead: .box),
        ])

    /// E flat major, as slow as it goes: an electric piano that waits a beat before every phrase, over a strummed chord and a pad.
    static let pastBedtime = Piece(
        name: "Past Bedtime", bands: [.night], tonic: 63, beats: 4, bpm: 72,
        sections: [
            "I": Section(chords: "1M9 | 4M7"),
            "A": Section(
                chords: "1M9 | 4M7 | 1M9 | 4M7 | 6m7 | 2m7 | 4/5 | 1M9",
                lead: "-:1 5:1 3:2 | -:1 6:1 3:2 | -:1 5:1 7:2 | 1':3 -:1 | -:1 1':1 5:2 | -:1 6:1 4:2 | -:1 4:1 2:2 | 3:3 -:1",
                answer: "-:4 | -:4 | -:4 | -:2 6:.5 1':.5 3':1 | -:4 | -:4 | -:4 | -:2 5:.5 7:.5 2':1"),
            "B": Section(
                chords: "4M7 | 4M7 | 1M9 | 1M9 | 4M7 | 4M7 | 2m7 | 4/5",
                lead: "-:1 6:1 1':1 3':1 | 3':1 2':1 1':2 | -:1 5:1 7:1 2':1 | 2':1 1':1 5:2 | "
                    + "-:1 6:1 1':1 3':1 | 3':1 2':1 1':2 | -:1 4:1 6:1 1':1 | 1':1 6:1 5:2"),
            "O": Section(chords: "4M7 | 1M9", lead: "-:1 6:1 1':1 3':1 | 2':1 1':1 5:2"),
        ],
        grooves: [
            "drowse": Groove(
                bass: [Hit(0, "r", 3.6, 0.6)],
                layers: [Layer(voice: .pluck, gain: 0.6, pan: 0.25, hits: [Hit(0, "abcd", 2.5, 0.4), Hit(2.5, "c", 1, 0.3)])],
                pad: 0.7),
        ],
        form: [
            Part("I", "drowse"),
            Part("A", "drowse", lead: .keys, answer: .box, answerUp: 1),
            Part("B", "drowse", lead: .flute),
            Part("A", "drowse", lead: .keys, answer: .box, answerUp: 1),
            Part("O", "drowse", lead: .keys),
        ])
}

// MARK: - The synthesiser

/// Notes into sound. Everything's built from sine waves (read from a table of
/// one, or left to ring on from their own last two samples), a string that's
/// plucked (a loop of noise that smooths itself as it goes round) and noise
/// through a filter or two, so there's nothing in it sharp enough to fold
/// back as a whistle; and every note comes up from nothing and goes back to
/// it, so nothing clicks.
enum HouseSynth {
    /// Samples a second. Plenty for music this soft, and a quarter less to work out than a CD's.
    static let rate = 32_000.0

    struct Sound {
        let left: [Float]
        let right: [Float]

        var seconds: Double { Double(left.count) / HouseSynth.rate }
    }

    /// One turn of a sine wave, and a sample or two more so that reading between two never runs off the end.
    private static let wave: [Float] = (0...2049).map { Float(sin(Double($0) / 2048 * 2 * .pi)) }

    @inline(__always)
    private static func sine(_ wave: UnsafePointer<Float>, _ turns: Float) -> Float {
        let place = (turns - turns.rounded(.down)) * 2048
        let whole = Int(place)
        return wave[whole] + (wave[whole + 1] - wave[whole]) * (place - Float(whole))
    }

    /// A piece as samples. `keep` leaves notes out (to hear one part alone);
    /// `levelled` is whether it's brought to the loudness everything's played at.
    static func render(_ piece: HouseMusicScore.Piece, keep: ((HouseMusicScore.Note) -> Bool)? = nil, levelled: Bool = true) -> Sound {
        let frames = max(1, Int((piece.seconds * rate).rounded()))
        var left = [Float](repeating: 0, count: frames)
        var right = [Float](repeating: 0, count: frames)
        var send = [Float](repeating: 0, count: frames)
        let room = Int(rate * 8)
        let scratch = UnsafeMutablePointer<Float>.allocate(capacity: room)
        let string = UnsafeMutablePointer<Float>.allocate(capacity: 4096)
        defer {
            scratch.deallocate()
            string.deallocate()
        }
        var noise = HouseMusicScore.Dice(state: piece.seed &+ 77)
        let notes = piece.notes()

        wave.withUnsafeBufferPointer { wave in
            guard let wave = wave.baseAddress else { return }
            for note in notes where keep?(note) ?? true {
                let (count, trim) = sound(note, into: scratch, room: room, string: string, noise: &noise, wave: wave)
                // Where it goes: a note that runs past the end carries on from the beginning.
                var at = Int((note.start * rate).rounded()) % frames
                if at < 0 { at += frames }
                let angle = Float((note.pan + 1) * .pi / 4)
                let gain = Float(note.gain) * trim
                let toLeft = gain * cos(angle), toRight = gain * sin(angle), toSend = gain * Float(note.send)
                for i in 0..<count {
                    let x = scratch[i]
                    left[at] += x * toLeft
                    right[at] += x * toRight
                    send[at] += x * toSend
                    at += 1
                    if at == frames { at = 0 }
                }
            }
        }

        echo(send, into: &left, &right, every: Int(piece.echo * 60 / piece.bpm * rate))
        left = tidy(left)
        right = tidy(right)
        if levelled { level(&left, &right) }
        return Sound(left: left, right: right)
    }

    // MARK: The mix

    /// Echoes that go from one side to the other and back, each duller and
    /// quieter than the last. Run round the piece twice and kept the second
    /// time, so the echoes of the end are there at the beginning.
    private static func echo(_ send: [Float], into left: inout [Float], _ right: inout [Float], every gap: Int) {
        let gap = max(1, min(gap, send.count))
        var lineLeft = [Float](repeating: 0, count: gap), lineRight = [Float](repeating: 0, count: gap)
        var dullLeft: Float = 0, dullRight: Float = 0
        let dull = Float(1 - exp(-2 * Double.pi * 2600 / rate))
        var at = 0
        for pass in 0..<2 {
            for i in 0..<send.count {
                dullLeft += dull * (lineLeft[at] - dullLeft)
                dullRight += dull * (lineRight[at] - dullRight)
                lineLeft[at] = send[i] + 0.5 * dullRight
                lineRight[at] = 0.7 * dullLeft
                if pass == 1 {
                    left[i] += 0.3 * dullLeft
                    right[i] += 0.3 * dullRight
                }
                at += 1
                if at == gap { at = 0 }
            }
        }
    }

    /// Takes off anything too low to hear (so the wave sits about zero) and
    /// rounds the top off a little. Twice round, as the echo is, for the join.
    private static func tidy(_ samples: [Float]) -> [Float] {
        var out = samples
        let rumble = Float(1 - exp(-2 * Double.pi * 28 / rate))
        let soften = Float(1 - exp(-2 * Double.pi * 7000 / rate))
        var floor: Float = 0, smooth: Float = 0
        for pass in 0..<2 {
            for i in 0..<samples.count {
                floor += rumble * (samples[i] - floor)
                smooth += soften * (samples[i] - floor - smooth)
                if pass == 1 { out[i] = smooth }
            }
        }
        return out
    }

    /// Every piece to about the same loudness, and none with a peak over -9 dB:
    /// quiet enough to sit under the taps and chimes.
    private static func level(_ left: inout [Float], _ right: inout [Float]) {
        var peak: Float = 0
        var power = 0.0
        for i in 0..<left.count {
            peak = max(peak, abs(left[i]), abs(right[i]))
            power += Double(left[i] * left[i] + right[i] * right[i])
        }
        let loudness = Float((power / Double(2 * max(1, left.count))).squareRoot())
        guard peak > 0, loudness > 0 else { return }
        let gain = min(0.355 / peak, 0.075 / loudness)
        for i in 0..<left.count {
            left[i] *= gain
            right[i] *= gain
        }
    }

    // MARK: The instruments

    /// One note into `out`, from its first sample to its last: how many
    /// samples that was, and how loud this instrument sits beside the others.
    private static func sound(_ note: HouseMusicScore.Note, into out: UnsafeMutablePointer<Float>, room: Int, string: UnsafeMutablePointer<Float>,
                              noise: inout HouseMusicScore.Dice, wave: UnsafePointer<Float>) -> (count: Int, trim: Float) {
        let hz = Float(440 * pow(2, (note.pitch - 69) / 12))
        let velocity = Float(note.velocity)
        let seconds = Float(note.length)
        switch note.voice {
        case .box:
            // A music box: the note, a little of its octave, and the ping of the comb's tooth.
            return (struck(hz, velocity, [(1, 1, 0.6), (2, 0.26, 0.26), (6.27, 0.2, 0.07)], out, room), 0.5)
        case .mallet:
            // A marimba: shorter and rounder, with the bar's own high partial for the knock.
            return (struck(hz, velocity, [(1, 1, 0.3), (4, 0.26, 0.06), (9.2, 0.07, 0.02)], out, room), 0.62)
        case .keys: return (keys(hz, seconds, velocity, out, room, wave), 0.5)
        case .pluck: return (pluck(hz, seconds, velocity, out, room, string, &noise), 0.95)
        case .flute: return (flute(hz, seconds, velocity, out, room, wave), 0.4)
        case .pad: return (pad(hz, seconds, velocity, out, room, wave), 0.11)
        case .bass: return (bass(hz, seconds, velocity, out, room), 0.31)
        case .shaker: return (hiss(velocity, rise: 0.006, fall: 0.028, from: 3800, to: 7500, for: 0.11, out, &noise), 0.6)
        case .brush: return (hiss(velocity, rise: 0.016, fall: 0.07, from: 1300, to: 4200, for: 0.3, out, &noise), 0.7)
        case .block: return (struck(1150, velocity, [(1, 1, 0.02), (1.5, 0.5, 0.012)], out, room, tuned: false), 0.5)
        case .synth: return (synth(hz, seconds, velocity, out, room), 0.3)
        case .kick: return (kick(velocity, out, room), 0.95)
        case .clap: return (hiss(velocity, rise: 0.002, fall: 0.055, from: 900, to: 4600, for: 0.2, out, &noise), 0.75)
        case .hat: return (hiss(velocity, rise: 0.001, fall: 0.018, from: 6000, to: 11000, for: 0.07, out, &noise), 0.45)
        }
    }

    /// A bright lead for a party: the first few partials of a buzz, in at once and held, with a little wobble.
    private static func synth(_ hz: Float, _ seconds: Float, _ velocity: Float, _ out: UnsafeMutablePointer<Float>, _ room: Int) -> Int {
        let count = min(room, Int((seconds + 0.06) * Float(rate)))
        let held = min(count, Int(seconds * Float(rate)))
        guard count > 0 else { return 0 }
        let step = 2 * Double.pi * Double(hz) / rate
        var turns = 0.0
        for i in 0..<count {
            let t = Double(i) / rate
            turns += step * (1 + 0.004 * sin(2 * Double.pi * 5.5 * t))
            var y = 0.0, n = 1.0
            while n <= 7, Double(hz) * n < 6000 {
                y += sin(turns * n) / n * (n.truncatingRemainder(dividingBy: 2) == 0 ? 0.6 : 1)
                n += 1
            }
            out[i] = velocity * Float(y * (0.55 + 0.45 * exp(-t / 0.18))) * 0.6
        }
        ramp(out, count, rise: 128, fall: max(256, count - held))
        return count
    }

    /// A kick drum: a low note that starts higher and drops, and is gone in a third of a second.
    private static func kick(_ velocity: Float, _ out: UnsafeMutablePointer<Float>, _ room: Int) -> Int {
        let count = min(room, Int(0.32 * rate))
        guard count > 0 else { return 0 }
        var turns = 0.0
        for i in 0..<count {
            let t = Double(i) / rate
            turns += 2 * Double.pi * (48 + 110 * exp(-t / 0.035)) / rate
            out[i] = velocity * Float(sin(turns) * exp(-t / 0.11))
        }
        ramp(out, count, rise: 16, fall: count / 4)
        return count
    }

    /// Brings a note up from nothing over its first samples and down to nothing over its last.
    private static func ramp(_ out: UnsafeMutablePointer<Float>, _ count: Int, rise: Int, fall: Int) {
        let rise = min(rise, count), fall = min(fall, count)
        for i in 0..<rise { out[i] *= Float(i) / Float(rise) }
        for i in 0..<fall { out[count - 1 - i] *= Float(i) / Float(fall) }
    }

    /// Anything hit and left to ring: a few partials, each with its own
    /// loudness and how long it takes to die away (as it would at the A above
    /// middle C: lower notes ring longer). Partials too high to be pleasant
    /// are left out. Each is a sine that dies away by itself: the sum of its
    /// last two samples, weighted, which is all a ringing thing is.
    private static func struck(_ hz: Float, _ velocity: Float, _ partials: [(ratio: Float, level: Float, ring: Float)],
                               _ out: UnsafeMutablePointer<Float>, _ room: Int, tuned: Bool = true) -> Int {
        let stretch = tuned ? (440 / hz).squareRoot() : 1
        let longest = partials.reduce(Float(0)) { hz * $1.ratio < 7000 ? max($0, $1.ring * stretch) : $0 }
        let count = min(room, Int(Float(rate) * min(longest * 5.5, 3)))
        guard count > 1 else { return 0 }
        out.update(repeating: 0, count: count)
        for (index, partial) in partials.enumerated() where hz * partial.ratio < 7000 {
            let ring = Double(partial.ring * stretch)
            let turn = 2 * Double.pi * Double(hz * partial.ratio) / rate
            let shrink = exp(-1 / (ring * rate))
            // Hit softly it's duller as well as quieter.
            let level = Double(partial.level * (index == 0 ? velocity : velocity * min(1, velocity * 1.3)))
            let a = 2 * shrink * cos(turn), b = shrink * shrink
            var last = 0.0, before = -level * sin(turn) / shrink
            for i in 1..<min(count, Int(ring * 7 * rate)) {
                let y = a * last - b * before
                before = last
                last = y
                out[i] += Float(y)
            }
        }
        ramp(out, count, rise: 64, fall: 640)
        return count
    }

    /// An electric piano: one sine bending another, most at the moment the
    /// key goes down (the bark), settling to something close to a plain tone.
    private static func keys(_ hz: Float, _ seconds: Float, _ velocity: Float, _ out: UnsafeMutablePointer<Float>, _ room: Int, _ wave: UnsafePointer<Float>) -> Int {
        let count = min(room, Int((seconds + 0.2) * Float(rate)))
        let held = min(count, Int(seconds * Float(rate)))
        guard count > 0 else { return 0 }
        let step = hz / Float(rate)
        let mellow = min(1, (330 / hz).squareRoot())
        var bite = (1.6 * velocity + 0.3) * mellow / (2 * .pi)
        let rest = 0.25 * mellow / (2 * .pi)
        let biteFall = exp(-1 / (0.2 * Float(rate)))
        var level = velocity
        let fall = exp(-1 / (1.5 * pow(262 / hz, 0.35) * Float(rate)))
        var turns: Float = 0
        for i in 0..<count {
            out[i] = level * sine(wave, turns + (rest + bite) * sine(wave, turns))
            turns += step
            if turns >= 1 { turns -= 1 }
            level *= fall
            bite *= biteFall
        }
        ramp(out, count, rise: 128, fall: count - held)
        return count
    }

    /// A nylon string: a burst of soft noise going round a loop as long as
    /// the note's wave, averaged each time round so the brightness goes first.
    private static func pluck(_ hz: Float, _ seconds: Float, _ velocity: Float, _ out: UnsafeMutablePointer<Float>, _ room: Int,
                              _ line: UnsafeMutablePointer<Float>, _ noise: inout HouseMusicScore.Dice) -> Int {
        let count = min(room, Int(min(seconds + 0.7, 3.6) * Float(rate)))
        let held = min(count, Int(seconds * Float(rate)))
        guard count > 0 else { return 0 }
        // The loop is a whole number of samples, the averaging half a sample more, and a filter that only delays makes up the rest: that's what keeps it in tune.
        let wavelength = Float(rate) / hz
        var size = Int(wavelength - 0.5)
        var part = wavelength - 0.5 - Float(size)
        if part < 0.15 {
            size -= 1
            part += 1
        }
        size = max(2, min(4096, size))
        let bend = (1 - part) / (1 + part)

        // The pluck itself: noise, softened (more for a gentle one), centred on zero and brought to one size.
        var smooth: Float = 0, smoother: Float = 0
        let soften = 0.16 + 0.24 * velocity
        for pass in 0..<2 {
            for i in 0..<size {
                if pass == 0 { line[i] = Float(Int32(truncatingIfNeeded: noise.next() >> 32)) / 2_147_483_648 }
                smooth += soften * (line[i] - smooth)
                smoother += soften * (smooth - smoother)
                if pass == 1 { line[i] = smoother }
            }
        }
        var mean: Float = 0, peak: Float = 0
        for i in 0..<size { mean += line[i] }
        mean /= Float(size)
        for i in 0..<size {
            line[i] -= mean
            peak = max(peak, abs(line[i]))
        }
        for i in 0..<size { line[i] *= velocity / max(peak, 0.0001) }

        let keep = pow(10, -3 * wavelength / (Float(rate) * 3))
        let body = Float(1 - exp(-2 * Double.pi * Double(min(7000, 3000 + 6 * hz)) / rate))
        var at = 0, before = line[size - 1], wasIn: Float = 0, wasOut: Float = 0, warm: Float = 0
        for i in 0..<count {
            let x = line[at]
            let average = 0.5 * (x + before)
            before = x
            let y = bend * average + wasIn - bend * wasOut
            wasIn = average
            wasOut = y
            line[at] = y * keep
            warm += body * (x - warm)
            out[i] = warm
            at += 1
            if at == size { at = 0 }
        }
        ramp(out, count, rise: 48, fall: count - held)
        return count
    }

    /// A soft flute, or somebody whistling: nearly a plain tone, coming in
    /// gently, with a waver that starts once the note's been held a moment.
    private static func flute(_ hz: Float, _ seconds: Float, _ velocity: Float, _ out: UnsafeMutablePointer<Float>, _ room: Int, _ wave: UnsafePointer<Float>) -> Int {
        let count = min(room, Int((seconds + 0.12) * Float(rate)))
        let held = min(count, Int(seconds * Float(rate)))
        guard count > 0 else { return 0 }
        let step = hz / Float(rate)
        let second = 0.22 * min(1, 800 / hz), third = 0.08 * min(1, 600 / hz)
        let waverStep = 4.7 / Float(rate)
        let rise = min(held, Int(0.045 * Float(rate)))
        var turns: Float = 0, waver: Float = 0
        for i in 0..<count {
            let time = Float(i) / Float(rate)
            let depth = 0.004 * min(1, max(0, (time - 0.15) / 0.35))
            var x = sine(wave, turns) + second * sine(wave, turns * 2) + third * sine(wave, turns * 3)
            // Up and down as a quarter of a sine squared: no corner at either end.
            if i < rise {
                let s = sine(wave, 0.25 * Float(i) / Float(rise))
                x *= s * s
            }
            if i >= held {
                let s = sine(wave, 0.25 * Float(count - i) / Float(count - held))
                x *= s * s
            }
            out[i] = velocity * x
            turns += step * (1 + depth * sine(wave, waver))
            if turns >= 1 { turns -= 1 }
            waver += waverStep
            if waver >= 1 { waver -= 1 }
        }
        return count
    }

    /// The pad: a soft, slightly hollow tone that takes half a second to arrive and longer to leave.
    private static func pad(_ hz: Float, _ seconds: Float, _ velocity: Float, _ out: UnsafeMutablePointer<Float>, _ room: Int, _ wave: UnsafePointer<Float>) -> Int {
        let count = min(room, Int((seconds + 0.9) * Float(rate)))
        let held = min(count, Int(seconds * Float(rate)))
        guard count > 0 else { return 0 }
        let rise = min(held, Int(0.6 * Float(rate)))
        let turn = 2 * Double.pi * Double(hz) / rate
        let a = 2 * cos(turn), b = 2 * cos(3 * turn)
        var one = 0.0, oneBefore = -sin(turn), three = 0.0, threeBefore = -0.1 * sin(3 * turn)
        for i in 0..<count {
            var x = Float(one + three)
            (one, oneBefore) = (a * one - oneBefore, one)
            (three, threeBefore) = (b * three - threeBefore, three)
            // Up and down as a quarter of a sine squared: no corner at either end.
            if i < rise {
                let s = sine(wave, 0.25 * Float(i) / Float(rise))
                x *= s * s
            }
            if i >= held {
                let s = sine(wave, 0.25 * Float(count - i) / Float(count - held))
                x *= s * s
            }
            out[i] = velocity * x
        }
        return count
    }

    /// An upright bass, more or less: a sine with enough of its octave and
    /// the fifth above that for a phone's speaker to find it, plucked and
    /// let go.
    private static func bass(_ hz: Float, _ seconds: Float, _ velocity: Float, _ out: UnsafeMutablePointer<Float>, _ room: Int) -> Int {
        let count = min(room, Int((seconds + 0.09) * Float(rate)))
        let held = min(count, Int(seconds * Float(rate)))
        guard count > 0 else { return 0 }
        let turn = 2 * Double.pi * Double(hz) / rate
        let a = 2 * cos(turn), b = 2 * cos(2 * turn), c = 2 * cos(3 * turn)
        var one = 0.0, oneBefore = -sin(turn), two = 0.0, twoBefore = -0.32 * sin(2 * turn), three = 0.0, threeBefore = -0.12 * sin(3 * turn)
        var pluck: Float = 0.5
        let fall = exp(-1 / (0.3 * Float(rate)))
        for i in 0..<count {
            out[i] = velocity * (0.5 + pluck) * Float(one + two + three)
            (one, oneBefore) = (a * one - oneBefore, one)
            (two, twoBefore) = (b * two - twoBefore, two)
            (three, threeBefore) = (c * three - threeBefore, three)
            pluck *= fall
        }
        ramp(out, count, rise: 256, fall: count - held)
        return count
    }

    /// A shaker or a brush: noise with the bottom and the top taken off, up quickly and away.
    private static func hiss(_ velocity: Float, rise: Float, fall: Float, from low: Double, to high: Double, for seconds: Float,
                             _ out: UnsafeMutablePointer<Float>, _ noise: inout HouseMusicScore.Dice) -> Int {
        let count = Int(seconds * Float(rate))
        let under = Float(1 - exp(-2 * Double.pi * low / rate)), over = Float(1 - exp(-2 * Double.pi * high / rate))
        let away = exp(-1 / (fall * Float(rate)))
        var bottom: Float = 0, top: Float = 0, level = velocity
        for i in 0..<count {
            let x = Float(Int32(truncatingIfNeeded: noise.next() >> 32)) / 2_147_483_648
            bottom += under * (x - bottom)
            top += over * (x - bottom - top)
            out[i] = level * top
            level *= away
        }
        ramp(out, count, rise: Int(rise * Float(rate)), fall: count / 3)
        return count
    }
}

// MARK: - What the app talks to

/// The music under the house. `start(hour:)` when the house comes on screen,
/// `stop()` when it goes, and `on` for the switch in its settings.
@MainActor
@Observable
final class HouseMusic {
    static let shared = HouseMusic()

    /// Whether the music plays at all: the user's choice, kept from one launch to the next, and on until they say otherwise.
    var on: Bool = UserDefaults.standard.object(forKey: "house.music") as? Bool ?? true {
        didSet {
            guard on != oldValue else { return }
            UserDefaults.standard.set(on, forKey: "house.music")
            if !on {
                player.stop()
            } else if let since {
                player.play(hour: since.hour + Date().timeIntervalSince(since.at) / 3600)
            }
        }
    }

    /// The name of the piece that's playing (nil when it's silent).
    private(set) var playing: String?

    @ObservationIgnored private let player = HouseMusicPlayer()
    /// The hour the house was last on screen from, and when that was (nil while it's away).
    @ObservationIgnored private var since: (hour: Double, at: Date)?

    private init() {
        player.heard = { [weak self] name in
            Task { @MainActor in self?.playing = name }
        }
    }

    /// The house is on screen: start playing (it fades in). Safe to call again, and
    /// worth calling again when the app comes back to the front.
    func start(hour: Double) {
        since = (hour, Date())
        if on { player.play(hour: hour) }
    }

    /// The house has gone: fade out and stop.
    func stop() {
        since = nil
        player.stop()
    }

    /// Whoever's walking has come near the Huzz House, or gone away from it: the party's pieces fade in over
    /// whatever was playing, and out again for the town's own.
    func party(_ near: Bool) {
        guard near != partying else { return }
        partying = near
        settle()
    }

    /// Whoever's walking has come close to Tuttles, or gone away from him: his pieces come in over whatever was playing
    /// (a party included), and go again.
    func dread(_ near: Bool) {
        guard near != dreading else { return }
        dreading = near
        settle()
    }

    @ObservationIgnored private(set) var partying = false
    @ObservationIgnored private(set) var dreading = false
    @ObservationIgnored private var special: HouseMusicScore.Band?

    /// Which pieces are wanted now, if not the time of day's: Tuttles's over a party's.
    private func settle() {
        let band: HouseMusicScore.Band? = dreading ? .dread : partying ? .party : nil
        guard band != special else { return }
        special = band
        player.special(band)
    }
}

/// The engine, and everything that happens off the main thread: all of it on
/// one queue, as MathAudio's is, with the rendering on another so that a
/// piece being worked out never holds up a fade.
private final class HouseMusicPlayer: @unchecked Sendable {
    /// Something to play: a rendered piece, or a recording read as it goes.
    private struct Track {
        let name: String
        let format: AVAudioFormat
        let frames: Double
        let buffer: AVAudioPCMBuffer?
        let file: AVAudioFile?
        /// How loud its deck is turned: recordings come much hotter than the pieces are rendered.
        let level: Float
    }

    /// Told the name of each piece as it starts, and nil when it's gone quiet. Set once, before anything's played.
    var heard: (@Sendable (String?) -> Void)?

    private let queue = DispatchQueue(label: "house.music")
    private let studio = DispatchQueue(label: "house.music.render", qos: .utility)
    private let engine = AVAudioEngine()
    private let decks = [AVAudioPlayerNode(), AVAudioPlayerNode()]
    private let bus = AVAudioMixerNode()
    private let space = AVAudioUnitReverb()
    private var built = false
    private var timer: DispatchSourceTimer?

    /// The house is on screen and the music's on.
    private var wanted = false
    /// The pieces that are wanted instead of the time of day's (a party's, or Tuttles's); and the next one's to come
    /// in as soon as it's ready, over whatever's playing, not when that's done.
    private var special: HouseMusicScore.Band?
    private var hurry = false
    /// The hour it was when the house came on screen, and when that was.
    private var clock = (hour: 12.0, at: Date())
    /// How far up the whole thing is faded, 0 to 1.
    private var level: Float = 0
    /// Which deck the piece that's playing is on, the piece, and the one it's taking over from.
    private var deck = 0
    private var now: Track?
    private var leaving: Track?
    /// How far through crossing from one piece to the next, 0 to 1 (nil when not).
    private var cross: Float?
    /// The piece that's ready to follow, and whether one's being got ready.
    private var coming: Track?
    private var fetching = false
    /// Goes up each time the music stops, so that a piece rendered for the last time round isn't played in this one.
    private var turn = 0
    /// Ticks spent with the engine stopped under the music.
    private var waited = 0
    /// What's been played, the latest last (only the last few are kept).
    private var history: [String] = []
    /// The recordings in MathAssets/music, if there are any, and the ones still to play this time through.
    private var recordings: [URL] = []
    private var shuffled: [URL] = []

    private static let rendered = AVAudioFormat(standardFormatWithSampleRate: HouseSynth.rate, channels: 2)!
    private static let wide = AVAudioFormat(standardFormatWithSampleRate: 44100, channels: 2)!
    /// Seconds: one piece into the next, up from silence, down to it, and how long before the end the next piece is got ready.
    private static let crossing = 2.0, fadeIn = 1.5, fadeOut = 1.0, ahead = 14.0
    private static let step = 0.04

    func play(hour: Double) {
        queue.async { [self] in
            clock = (hour, Date())
            wanted = true
            guard wake() else {
                wanted = false
                return
            }
            if now == nil, coming == nil, !fetching { fetch() }
            if timer == nil {
                let timer = DispatchSource.makeTimerSource(queue: queue)
                timer.schedule(deadline: .now() + Self.step, repeating: Self.step, leeway: .milliseconds(10))
                timer.setEventHandler { [weak self] in self?.tick() }
                timer.resume()
                self.timer = timer
            }
        }
    }

    func stop() {
        queue.async { [self] in
            wanted = false
            // Nothing's sounding yet: there's nothing to fade.
            if now == nil { rest() }
        }
    }

    /// The party's on, or Tuttles is near, or neither any more: whatever's being got ready is dropped, and something of
    /// the right kind is got ready instead, to cross over to as soon as it's there.
    func special(_ band: HouseMusicScore.Band?) {
        queue.async { [self] in
            guard band != special else { return }
            special = band
            guard wanted else { return }
            coming = nil
            fetching = false
            turn += 1
            hurry = now != nil
            fetch()
        }
    }

    // MARK: The engine

    /// Builds the engine the first time and starts it if it isn't going. False if it won't start, and then nothing plays.
    private func wake() -> Bool {
        if !built {
            let nodes: [AVAudioNode] = decks + [bus, space]
            for node in nodes { engine.attach(node) }
            for deck in decks { engine.connect(deck, to: bus, format: Self.rendered) }
            engine.connect(bus, to: space, format: Self.wide)
            engine.connect(space, to: engine.mainMixerNode, format: Self.wide)
            space.loadFactoryPreset(.mediumHall)
            space.wetDryMix = 22
            bus.outputVolume = 0
            let folder = MathAssets.folder.appending(path: "music")
            let files = (try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)) ?? []
            recordings = files.filter { ["m4a", "mp3", "wav"].contains($0.pathExtension.lowercased()) }.sorted { $0.path < $1.path }
            // The sound's gone somewhere else (headphones in or out): the engine has stopped itself, and wants starting again.
            NotificationCenter.default.addObserver(forName: .AVAudioEngineConfigurationChange, object: engine, queue: nil) { [weak self] _ in
                guard let self else { return }
                self.queue.async {
                    if self.wanted { _ = self.wake() }
                }
            }
            built = true
        }
        guard !engine.isRunning else { return true }
        #if os(iOS)
        // As Math's sound has it: under whatever else the phone is playing, and silent with the switch.
        let session = AVAudioSession.sharedInstance()
        if session.category != .ambient { try? session.setCategory(.ambient, options: [.mixWithOthers]) }
        try? session.setActive(true)
        #endif
        try? engine.start()
        guard engine.isRunning else { return false }
        // It had stopped under a piece: that piece again, from its beginning.
        if let track = now {
            decks[1 - deck].stop()
            leaving = nil
            cross = nil
            begin(track, on: deck, volume: track.level)
        }
        return true
    }

    private func begin(_ track: Track, on index: Int, volume: Float) {
        guard engine.isRunning else { return }
        let deck = decks[index]
        deck.stop()
        if deck.outputFormat(forBus: 0) != track.format {
            engine.disconnectNodeOutput(deck)
            engine.connect(deck, to: bus, format: track.format)
        }
        if let buffer = track.buffer {
            // Looping, in case the next piece is late: it joins itself, so it can go round again.
            deck.scheduleBuffer(buffer, at: nil, options: [.loops], completionHandler: nil)
        } else if let file = track.file {
            file.framePosition = 0
            deck.scheduleFile(file, at: nil, completionHandler: nil)
        }
        deck.volume = volume
        deck.play()
    }

    /// How many samples of its piece a deck has played.
    private func played(_ index: Int) -> Double? {
        let deck = decks[index]
        guard deck.isPlaying, let rendered = deck.lastRenderTime, rendered.isSampleTimeValid,
              let time = deck.playerTime(forNodeTime: rendered) else { return nil }
        return Double(time.sampleTime)
    }

    /// Quiet: everything stopped and let go of, and the engine paused until the house is back.
    private func rest() {
        timer?.cancel()
        timer = nil
        if built {
            decks.forEach { $0.stop() }
            bus.outputVolume = 0
            engine.pause()
        }
        level = 0
        now = nil
        leaving = nil
        coming = nil
        cross = nil
        fetching = false
        hurry = false
        turn += 1
        heard?(nil)
    }

    // MARK: What's next

    /// Gets the next thing ready: a recording if there are any, or else a piece for this time of day, rendered on the side.
    private func fetch() {
        // (A party has its own pieces, and so does Tuttles, whatever recordings there are for the town.)
        while !recordings.isEmpty, special == nil {
            if shuffled.isEmpty {
                shuffled = recordings.shuffled()
                // Not the one that's just finished, straight away again.
                if shuffled.count > 1, shuffled.last?.deletingPathExtension().lastPathComponent == history.last { shuffled.swapAt(0, shuffled.count - 1) }
            }
            let url = shuffled.removeLast()
            if let file = try? AVAudioFile(forReading: url), file.length > 0 {
                coming = Track(name: url.deletingPathExtension().lastPathComponent, format: file.processingFormat,
                               frames: Double(file.length), buffer: nil, file: file, level: 0.4)
                if now == nil || hurry { hurry = false; advance() }
                return
            }
            // One that can't be read isn't tried again.
            recordings.removeAll { $0 == url }
            shuffled.removeAll { $0 == url }
        }

        let hour = clock.hour + Date().timeIntervalSince(clock.at) / 3600
        let band = special ?? HouseMusicScore.Band.at(hour: hour)
        // Never the one that's just been, and where there are enough to choose from not the one before it either.
        let pool = HouseMusicScore.pieces.filter { $0.bands.contains(band) }
        let lately = history.suffix(max(1, pool.count / 2))
        guard let piece = pool.filter({ !lately.contains($0.name) }).randomElement()
            ?? pool.filter({ $0.name != history.last }).randomElement() ?? pool.randomElement() else { return }
        fetching = true
        let turn = self.turn
        // The first piece is being waited for; the ones after it have a quarter of a minute in hand, and can take their time.
        studio.async(qos: now == nil ? .userInitiated : .utility) { [self] in
            let sound = HouseSynth.render(piece)
            let buffer = AVAudioPCMBuffer(pcmFormat: Self.rendered, frameCapacity: AVAudioFrameCount(sound.left.count))
            if let buffer, let channels = buffer.floatChannelData {
                buffer.frameLength = AVAudioFrameCount(sound.left.count)
                sound.left.withUnsafeBufferPointer { channels[0].update(from: $0.baseAddress!, count: $0.count) }
                sound.right.withUnsafeBufferPointer { channels[1].update(from: $0.baseAddress!, count: $0.count) }
            }
            queue.async { [self] in
                guard turn == self.turn else { return }
                fetching = false
                guard let buffer, buffer.frameLength > 0 else { return }
                coming = Track(name: piece.name, format: Self.rendered, frames: Double(buffer.frameLength), buffer: buffer, file: nil, level: 1)
                if now == nil || hurry { hurry = false; advance() }
            }
        }
    }

    /// Starts the piece that's ready: straight in if nothing's playing, or else on the other deck, to cross over to.
    private func advance() {
        guard wanted, engine.isRunning, let track = coming else { return }
        coming = nil
        if now != nil {
            // Already crossing: whatever was on the way out is cut short.
            deck = 1 - deck
            leaving = now
            cross = 0
        }
        begin(track, on: deck, volume: now == nil ? track.level : 0)
        now = track
        history = Array((history + [track.name]).suffix(4))
        heard?(track.name)
    }

    /// Twenty-five times a second while there's music: moves the fades along, and watches for the end of the piece.
    private func tick() {
        let step = Float(Self.step)
        if wanted, now != nil, level < 1 {
            level = min(1, level + step / Float(Self.fadeIn))
        } else if !wanted {
            level = max(0, level - step / Float(Self.fadeOut))
            if level == 0 {
                rest()
                return
            }
        }
        bus.outputVolume = level * level

        guard wanted else { return }
        // The sound's been taken away (a phone call, say) and nobody's said it's back: try once a second, and wait if not.
        if !engine.isRunning {
            waited += 1
            guard waited % 25 == 0, wake() else { return }
        }
        waited = 0

        if let along = cross, let track = now {
            let next = min(1, along + step / Float(Self.crossing))
            decks[deck].volume = track.level * sin(next * .pi / 2)
            decks[1 - deck].volume = (leaving?.level ?? 0) * cos(next * .pi / 2)
            cross = next
            if next >= 1 {
                decks[1 - deck].stop()
                leaving = nil
                cross = nil
            }
            return
        }

        guard let track = now else {
            if coming == nil, !fetching { fetch() }
            return
        }
        // How long it has to go. (A piece that's gone round again, or a recording that's run out, has less than none.)
        guard let played = played(deck) else { return }
        let left = (track.frames - played) / track.format.sampleRate
        if left < Self.ahead, coming == nil, !fetching { fetch() }
        if left <= Self.crossing, coming != nil { advance() }
    }
}
