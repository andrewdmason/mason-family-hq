#if DEBUG
import AppKit
import AVFoundation
import SceneKit
import SwiftUI

/// For checking how the games look at a Mac window's shape with someone at
/// the Mac: `--render-run=<file.png>` (Math's run, a few seconds in) or
/// `--render-town=<file.png>` (the street, opened on their own house), with
/// `--render-size=<w>x<h>` (1440x900 by default) and `--render-at=<seconds>`
/// (how far into the run, 3 by default). The scene is drawn straight into the
/// picture: no window opens, nothing comes to the front, no sound plays, and
/// it quits. Played as the demo's kid, on a house of its own. Debug builds only.
@MainActor
enum DebugRender {
    /// True if it was asked for (and the app then quits).
    static func start() {
        let run = Launch.value("render-run"), town = Launch.value("render-town"), walk = Launch.value("render-walk")
        let reading = Launch.value("render-reading"), reveal = Launch.value("render-reveal"), today = Launch.value("render-today")
        let dashboard = Launch.value("render-dashboard"), study = Launch.value("render-study"), known = Launch.value("render-known")
        let raise = Launch.value("render-raise")
        if let folder = Launch.value("render-music") { renderMusic(to: folder) }
        if let folder = Launch.value("render-babble") { renderBabble(to: folder) }
        let sections = Launch.value("render-sections")
        guard raise != nil || sections != nil || run != nil || town != nil || walk != nil || reading != nil || reveal != nil || today != nil || dashboard != nil || study != nil || known != nil else { return }
        NSApp.setActivationPolicy(.prohibited)
        let parts = (Launch.value("render-size") ?? "1440x900").split(separator: "x").compactMap { Double($0) }
        let size = parts.count == 2 ? CGSize(width: parts[0], height: parts[1]) : CGSize(width: 1440, height: 900)
        let owner = UUID(uuidString: "00000000-0000-0000-0000-00000000d0e1")!
        MathStore.shared.open(for: owner, name: "Oscar", level: .lower)
        HouseStore.shared.open(for: owner, name: "Oscar")
        if let sections { renderSections(to: sections, size: size) }
        if let reading { renderReading(to: reading, size: size) }
        if let reveal { renderReveal(to: reveal, size: size) }
        if let today { renderToday(to: today, size: size) }
        if let dashboard { renderDashboard(to: dashboard) }
        if let study { renderStudy(to: study) }
        if let known { renderKnown(to: known) }
        if let raise { renderRaise(to: raise, size: size) }
        if let run { renderRun(to: run, size: size) }
        if let town { renderTown(to: town, size: size) }
        if let walk { renderWalk(to: walk, size: size) }
        exit(0)
    }

    /// `--render-music=<folder>`: the town's pieces written out as .wav files to listen to, those of one band only with
    /// `--render-band=<day|evening|night|party|dread>`. Nothing's played; it quits when they're written.
    private static func renderMusic(to folder: String) {
        NSApp.setActivationPolicy(.prohibited)
        let band = Launch.value("render-band")
        let pieces = HouseMusicScore.pieces.filter { piece in band.map { name in piece.bands.contains { "\($0)" == name } } ?? true }
        let format = AVAudioFormat(standardFormatWithSampleRate: HouseSynth.rate, channels: 2)!
        for piece in pieces {
            let sound = HouseSynth.render(piece)
            guard let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: AVAudioFrameCount(sound.left.count)), let channels = buffer.floatChannelData else { continue }
            buffer.frameLength = AVAudioFrameCount(sound.left.count)
            sound.left.withUnsafeBufferPointer { channels[0].update(from: $0.baseAddress!, count: $0.count) }
            sound.right.withUnsafeBufferPointer { channels[1].update(from: $0.baseAddress!, count: $0.count) }
            let url = URL(fileURLWithPath: folder).appending(path: piece.name + ".wav")
            do {
                let file = try AVAudioFile(forWriting: url, settings: format.settings)
                try file.write(from: buffer)
                print("MUSIC \(url.path) \(Int(sound.seconds))s")
            } catch {
                print("MUSIC failed \(piece.name): \(error)")
            }
        }
        exit(0)
    }

    /// `--render-babble=<folder>`: everybody in town saying a line of their own, the way the card says it, as .wav
    /// files to listen to. Nothing's played; it quits when they're written.
    private static func renderBabble(to folder: String) {
        NSApp.setActivationPolicy(.prohibited)
        var lines: [(name: String, voice: HouseVoice, text: String)] = [
            ("tuttles", .tuttles, "Can you hear it? The hum. Under the street. It's been going since Sunday. It's in B flat, and it's getting closer."),
            ("nana", .huzz("nana"), "It's my house. My rules. Wipe your feet, and don't touch the good cushions!"),
        ]
        for resident in HouseNeighbours.residents {
            lines.append((resident.id, .resident(resident.id), resident.chatter.first ?? "Hello there. Lovely day for it, isn't it?"))
        }
        for girl in HuzzHouse.girls { lines.append((girl.id, .huzz(girl.id), "Oh, hi! Did you come all the way down Bay Road just to see me?")) }
        let format = AVAudioFormat(standardFormatWithSampleRate: Double(HouseBabble.rate), channels: 1)!
        for line in lines {
            let samples = HouseBabble.render(line.text, voice: line.voice)
            guard let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: AVAudioFrameCount(samples.count)), let channel = buffer.floatChannelData else { continue }
            buffer.frameLength = AVAudioFrameCount(samples.count)
            samples.withUnsafeBufferPointer { channel[0].update(from: $0.baseAddress!, count: $0.count) }
            let url = URL(fileURLWithPath: folder).appending(path: line.name + ".wav")
            do {
                let file = try AVAudioFile(forWriting: url, settings: format.settings)
                try file.write(from: buffer)
                print("BABBLE \(url.path) peak \(samples.reduce(0) { max($0, abs($1)) }) nan \(samples.contains { $0.isNaN })")
            } catch {
                print("BABBLE failed \(line.name): \(error)")
            }
        }
        exit(0)
    }

    /// `--render-reading=<file.png>`: a Reading passage part done, or with `--reading-review` marked and
    /// open on a miss; `--reading-lower` for the Lower Level's, `--render-question=<n>` to open another
    /// question, `--dark` in the dark. Drawn without a window, so plain sheets stand in for the glass
    /// and the passage is plain text rather than the text view, cut off at the bottom instead of scrolling.
    private static func renderReading(to path: String, size: CGSize) {
        let level: VocabLevel = CommandLine.arguments.contains("--reading-lower") ? .lower : .middle
        guard let passage = ReadingBank.passages(level).first else { exit(1) }
        let attempt = ReadingAttempt.sample(passage, level: level, marked: CommandLine.arguments.contains("--reading-review"))
        // (As read already: a lesson being typed has nothing in it at the first moment, which is all a picture sees.)
        attempt.misses.forEach { attempt.markSeen($0) }
        if let question = Launch.value("render-question").flatMap(Int.init) { attempt.go(to: question - 1) }
        let dark = CommandLine.arguments.contains("--dark")
        let view = ReadingSessionView(attempt: attempt, plain: true, close: {})
            .frame(width: size.width, height: size.height)
            .environment(\.colorScheme, dark ? .dark : .light)
        let renderer = ImageRenderer(content: view)
        renderer.scale = 2
        guard let image = renderer.cgImage,
              let png = NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:]) else { exit(1) }
        try? png.write(to: URL(fileURLWithPath: path))
    }

    /// `--render-sections=<folder>`: each of the practice tests' screens, a file each, on the demo's sections.
    /// Drawn by a window that's never shown, since they scroll.
    private static func renderSections(to folder: String, size: CGSize) {
        let store = ChatStore()
        SectionStore.shared.open(DemoSections.payload(.middle))
        // (A view that's never on screen doesn't run its own loading.)
        Task { await ParentSections.shared.load(store) }
        RunLoop.main.run(until: .now + 0.2)
        let taken = SectionStore.shared.results[0], section = SectionStore.shared.section(taken.section)!
        var tried = taken
        let misses = taken.misses(in: section)
        tried.retried[misses[1]] = section.questions[misses[1]].answer
        func attempt(_ kind: SectionKind) -> SectionAttempt {
            let attempt = SectionAttempt(DemoSections.section(kind, .middle))
            attempt.pick(1)
            attempt.toggleCross(0)
            attempt.toggleFlag()
            return attempt
        }
        let kid = DemoSections.kids[1]
        let miss = kid.results[0].misses(in: kid.sections[0])[0]
        var screens: [(String, AnyView)] = [
            ("home", AnyView(SectionsHomeView())),
            ("math", AnyView(SectionSessionView(attempt: attempt(.math), finished: { _ in }, close: {}))),
            ("reading", AnyView(SectionSessionView(attempt: attempt(.reading), finished: { _ in }, close: {}))),
            ("score", AnyView(SectionOutcomeView(section: section, result: taken, retry: { _, _ in }, close: {}))),
            ("miss", AnyView(SectionOutcomeView(section: section, result: tried, retry: { _, _ in }, close: {}, open: misses[0]))),
            ("lesson", AnyView(SectionOutcomeView(section: section, result: tried, retry: { _, _ in }, close: {}, open: misses[1]))),
            ("readiness", AnyView(ReadinessCharts(kid: DemoReadiness.kid(DemoFamily.sebastian)).padding(30))),
            ("parent", AnyView(NavigationStack { ParentSectionsView().macPage() })),
            ("parent-score", AnyView(NavigationStack { ParentSectionView(kid: kid.id, id: kid.results[0].section) })),
            ("parent-question", AnyView(NavigationStack { ParentSectionView(kid: kid.id, id: kid.results[0].section, open: miss) })),
        ]
        screens.append(("parent-queue", AnyView(NavigationStack { ReviewQueueView(kid: kid.id) })))
        if let picture = DemoSections.section(.math, .middle).questions[0].image.flatMap({ Data(base64Encoded: $0) }).flatMap(NSImage.init(data:)) {
            screens.append(("picture", AnyView(SectionPictureViewer(image: picture, close: {}))))
        }
        for (name, screen) in screens {
            let window = NSWindow(contentRect: CGRect(origin: .zero, size: size), styleMask: [.titled], backing: .buffered, defer: false)
            let host = NSHostingView(rootView: screen.environment(store).frame(width: size.width, height: size.height))
            window.contentView = host
            window.appearance = NSAppearance(named: CommandLine.arguments.contains("--dark") ? .darkAqua : .aqua)
            host.layoutSubtreeIfNeeded()
            RunLoop.main.run(until: .now + 1.5)
            guard let picture = host.bitmapImageRepForCachingDisplay(in: host.bounds) else { continue }
            host.cacheDisplay(in: host.bounds, to: picture)
            try? picture.representation(using: .png, properties: [:])?.write(to: URL(fileURLWithPath: folder).appending(path: name + ".png"))
        }
    }

    /// `--render-reveal=<file.png>`: a passage's score once it's landed, with `--render-rights=11011`
    /// saying which were right (all five by default), or with `--render-chest` the chest it won, shut.
    private static func renderReveal(to path: String, size: CGSize) {
        let rights = (Launch.value("render-rights") ?? "11111").map { $0 == "1" }
        let view = ReadingReveal(rights: rights, ms: 262_000, level: .lower, number: 3,
                                 dayDone: CommandLine.arguments.contains("--render-day-done"), settled: true,
                                 atChest: CommandLine.arguments.contains("--render-chest"), done: {})
            .frame(width: size.width, height: size.height)
        let renderer = ImageRenderer(content: view)
        renderer.scale = 2
        guard let image = renderer.cgImage,
              let png = NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:]) else { exit(1) }
        try? png.write(to: URL(fileURLWithPath: path))
    }

    /// `--render-known=<file.png>`: how far along each kid of the demo is with the words that matter
    /// most, `--dark` in the dark. Drawn without a window, so without the glass.
    private static func renderKnown(to path: String) {
        let dark = CommandLine.arguments.contains("--dark")
        let view = VStack(spacing: 40) {
            VocabKnownMeter(known: DemoVocab.known(.middle))
            VocabKnownMeter(known: DemoVocab.known(.lower))
        }
        .padding(30)
        .frame(width: 420)
        .background(dark ? Color(white: 0.12) : .white)
        .environment(\.colorScheme, dark ? .dark : .light)
        let renderer = ImageRenderer(content: view)
        renderer.scale = 2
        guard let image = renderer.cgImage,
              let png = NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:]) else { exit(1) }
        try? png.write(to: URL(fileURLWithPath: path))
    }

    /// `--render-raise=<file.png>`: a likely stanine's celebration, at the height of it.
    private static func renderRaise(to path: String, size: CGSize) {
        let renderer = ImageRenderer(content: RaiseCelebration(raise: .demo, done: {}, finished: true).frame(width: size.width, height: size.height))
        renderer.scale = 2
        guard let image = renderer.cgImage,
              let png = NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:]) else { exit(1) }
        try? png.write(to: URL(fileURLWithPath: path))
    }

    /// `--render-study=<file.png>`: a kid's Today on the demo's day (`--today-done`, `--today-off`
    /// as in the demo), `--dark` in the dark. Drawn without a window, so without the glass.
    private static func renderStudy(to path: String) {
        DemoFamily.open(DemoFamily.sebastian)
        let plan = DemoStudyPlan.plan(DemoFamily.sebastian)
        guard let day = plan.day(plan.today) else { exit(1) }
        let dark = CommandLine.arguments.contains("--dark")
        Readiness.shared.openDemo(DemoFamily.sebastian)
        let view = VStack(spacing: 16) {
            TodayPage(plan: plan, day: day, plain: true)
            ReadinessCard(plain: true)
        }
            .padding(30)
            .frame(width: 760)
            .background(dark ? Color(white: 0.12) : Color(red: 0.99, green: 0.95, blue: 0.93))
            .environment(ChatStore())
            .environment(\.colorScheme, dark ? .dark : .light)
        let renderer = ImageRenderer(content: view)
        renderer.scale = 2
        guard let image = renderer.cgImage,
              let png = NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:]) else { exit(1) }
        try? png.write(to: URL(fileURLWithPath: path))
    }

    /// `--render-today=<file.png>`: the top of Reading's page with two of today's three done
    /// (`--render-day-done` for all three), and some days of the last two weeks.
    /// `--render-dashboard=<file.png>`: the Parent Dashboard on the demo's numbers, `--dark` in the dark.
    /// Drawn without a window, so its sections are stacked plainly rather than in the form's grouped boxes.
    private static func renderDashboard(to path: String) {
        Readiness.shared.openDemoFamily()
        let dark = CommandLine.arguments.contains("--dark")
        let view = NavigationStack {
            VStack(alignment: .leading, spacing: 28) { ParentDashboardSections(payload: DemoDashboard.payload) }
                .padding(30)
                .frame(width: 760)
                .background(dark ? Color(white: 0.12) : Color(red: 0.99, green: 0.95, blue: 0.93))
        }
        .environment(\.colorScheme, dark ? .dark : .light)
        let renderer = ImageRenderer(content: view)
        renderer.scale = 2
        guard let image = renderer.cgImage,
              let png = NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:]) else { exit(1) }
        try? png.write(to: URL(fileURLWithPath: path))
    }

    private static func renderToday(to path: String, size: CGSize) {
        let day = MathStore.day()
        let scores = CommandLine.arguments.contains("--render-day-done") ? [5, 3, 4] : [5, 3]
        let todays = scores.enumerated().map { index, right in
            ReadingResult(passage: "p\(index)", level: .lower, picked: [], correct: right, total: 5, ms: 250_000, at: Date())
        }
        var perDay: [String: Int] = [day: todays.count]
        for (back, count) in [(1, 3), (2, 3), (3, 3), (4, 1), (6, 3), (7, 2), (9, 3), (10, 3)] { perDay[VocabDay.add(day, -back)] = count }
        let next = ReadingBank.passages(.lower).first.map { (passage: $0, number: 12) }
        let view = ReadingToday(todays: todays, next: todays.count < 3 ? next : nil, left: 34, today: day, perDay: perDay, streak: 3, plain: true)
            .padding(30)
            .frame(width: 760)
            .background(Color(red: 0.99, green: 0.93, blue: 0.90))
        let renderer = ImageRenderer(content: view)
        renderer.scale = 2
        guard let image = renderer.cgImage,
              let png = NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:]) else { exit(1) }
        try? png.write(to: URL(fileURLWithPath: path))
    }

    /// `--render-walk=<file.png>`: the town with someone walking about it, as the demo has it (a brother's
    /// house, things left at the door, a pond part paid for). `--render-place=<x>,<z>` puts them down there;
    /// `--render-go=<across>,<up>,<seconds>;…` holds the keys that way for that long, one after another;
    /// `--render-use=<n>` then uses whatever's in reach that many times; `--render-far=<metres>` and
    /// `--render-quarters=<n>` say where it's looked at from; `--render-hour=<h>` the time of day;
    /// `--render-fill=<n>` builds every room; `--render-parent` plays Dad; `--render-pond` has the pond paid for. What they could reach and what was
    /// said is printed, on lines starting WALK.
    private static func renderWalk(to path: String, size: CGSize) {
        func numbers(_ name: String) -> [[Float]] {
            (Launch.value(name) ?? "").split(separator: ";").map { $0.split(separator: ",").compactMap { Float($0) } }
        }
        let stage = HouseStage()
        let house = HouseStore.shared
        let me = owner()
        var theirs = HouseState()
        theirs.rooms = ["bedroom", "living", "kitchen"]
        theirs.settle()
        theirs.garden = ["bed.0": HousePlant(kind: "tulip", planted: "2020-01-01", watered: ["2020-01-02"]), "bed.2": HousePlant(kind: "carrot", planted: MathStore.day())]
        let brother = HouseNeighbour(kid: "brother", name: "Sebastian", me: false, state: theirs, look: .sebastian)
        house.demo(coins: 5000, gems: 40, fill: Launch.value("render-fill").flatMap(Int.init), street: [brother], town: HouseWalkabout.demoTown(me: me, brother: "brother"))
        if CommandLine.arguments.contains("--render-pond") {
            for project in HouseProjects.all { house.post("chip", data: .init(project: project.id, coins: project.cost)) }
            _ = house.perform(.tool("rod", coins: 0))
            _ = house.perform(.tool("net", coins: 0))
        }
        stage.setAspect(Float(size.width / size.height))
        stage.setSky(.at(hour: Launch.value("render-hour").flatMap(Double.init) ?? 15, dayOfYear: 172))
        stage.setDecorating(true)
        let walkabout = HouseWalkabout(stage: stage)
        let grown = CommandLine.arguments.contains("--render-parent")
        walkabout.begin(playing: true, grown: grown)
        walkabout.vocabDone = true
        walkabout.mathDone = true
        walkabout.vocab = [
            HuzzWord(word: "swift", meaning: "moving very fast", example: "The swift rabbit darted into the bushes.", right: "fast",
                     wrong: [.init(text: "slow", why: "Slow is the opposite of swift."), .init(text: "strong", why: "Strong animals can be powerful, but swift is about speed, not strength."),
                             .init(text: "active", why: "Active just means busy moving; it does not say how fast.")]),
            HuzzWord(word: "keen", meaning: "very eager or interested", example: "Maya is keen to join the chess club.", right: "eager",
                     wrong: [.init(text: "bored", why: "Bored is the opposite of keen; a keen person is excited to do something."), .init(text: "clean", why: "Clean rhymes with keen, but it means not dirty."),
                             .init(text: "nervous", why: "Nervous is a jumpy feeling too, but it means worried, not eager.")]),
            HuzzWord(word: "fraud", meaning: "dishonest trickery used to gain money", example: "The online charity turned out to be a fraud.", right: "scam",
                     wrong: [.init(text: "honesty", why: "Honesty is the opposite of fraud, which is dishonest trickery."), .init(text: "joke", why: "A joke can trick people, but it is harmless fun, not stealing money."),
                             .init(text: "crime", why: "Fraud is one kind of crime, but crime is far too general.")]),
            HuzzWord(word: "urgent", meaning: "needing attention right away", example: "The doctor got an urgent phone call.", right: "pressing",
                     wrong: [.init(text: "unimportant", why: "Unimportant things can wait; urgent things cannot."), .init(text: "loud", why: "Alarms are loud, but urgent means it must be handled now, not noisy.")]),
        ]
        // (Each by its id in Vocab, so its scene's played: HuzzScenes.swift.)
        walkabout.vocab = walkabout.vocab.map { word in
            var word = word
            word.id = "w:" + word.word
            return word
        }
        walkabout.words = [.init(word: "abundant", meaning: "More than enough.", example: "The garden had an abundant crop of tomatoes"),
                           .init(word: "candid", meaning: "honest and direct", example: nil),
                           .init(word: "meander", meaning: "To wander with no hurry.", example: nil), .init(word: "frugal", meaning: "Careful with money.", example: nil)]
        var shown = [walkabout.parentsShown(), HouseShown(kid: "brother", name: "Sebastian", mine: false, state: theirs, look: .sebastian)]
        if !grown { shown.append(HouseShown(kid: me, name: house.name, mine: true, state: house.state, look: MathStore.shared.look)) }
        stage.show(shown)
        stage.fly(to: .house(walkabout.home), animated: false)
        // `--render-odd=<scene>` has one of the odd things going on; `--render-quiet` leaves the town empty of people and cars.
        if let odd = Launch.value("render-odd") { walkabout.forcedScene = HouseBustle.Scene(rawValue: odd) }
        if !CommandLine.arguments.contains("--render-quiet") { stage.bustle.start() }
        // `--render-cult=<rank>` (0 to 7, HouseCult.swift) has them that far into the Order, with everything a rank's had to do for it
        // done; `--render-cult=<rank>:<truths>` with that many words said truly. `--render-order=<file.png>` draws its card at the end.
        stage.cult.start()
        let cult = (Launch.value("render-cult") ?? "0").split(separator: ":").compactMap { Int($0) }
        house.forgetCult(as: CultRank(rawValue: cult.first ?? 0) ?? .stranger, truths: cult.count > 1 ? cult[1] : nil)
        // `--render-cult-mark=chalice,…`: and with those done besides (the Last Question answered, say, at `--render-cult=5:24`).
        for mark in (Launch.value("render-cult-mark") ?? "").split(separator: ",") { _ = house.perform(.cult(.mark(String(mark)))) }
        walkabout.refresh()
        guard let device = MTLCreateSystemDefaultDevice() else { exit(2) }
        let renderer = SCNRenderer(device: device, options: nil)
        renderer.scene = stage.scene
        renderer.pointOfView = stage.cameraNode
        renderer.delegate = stage
        var frame = 0
        let start = CACurrentMediaTime()
        func run(_ seconds: Float) {
            for _ in 0..<max(1, Int(seconds * 60)) {
                renderer.update(atTime: start + Double(frame) / 60)
                RunLoop.main.run(until: Date().addingTimeInterval(0.0005))
                frame += 1
            }
        }
        run(0.5)
        if let at = numbers("render-place").first, at.count == 2 { stage.warp(to: SIMD2(at[0], at[1])) }
        // `--render-near=<id>`: put down beside the first thing to use whose id starts that way ("talk:", "sign:pond").
        if let near = Launch.value("render-near") {
            if let target = stage.usable.first(where: { $0.id.hasPrefix(near) }) {
                stage.warp(to: SIMD2(target.at.x, target.at.z) + SIMD2(0.7, 0.7))
            } else {
                print("WALK nothing to use called \(near): \(Set(stage.usable.map { String($0.id.prefix(while: { $0 != ":" })) }).sorted())")
            }
        }
        // `--render-hood=<id>`: put down beside one of the Order's hoods ("wick", "cinder"), wherever they've got to.
        if let hood = Launch.value("render-hood") {
            if let at = stage.cult.place(of: hood) { stage.warp(to: at + SIMD2(0.9, 0.6)) } else { print("WALK no hood called \(hood)") }
        }
        // `--render-script=use,0,1,use,2`: uses what's in reach and picks replies, in that order, each printed.
        func script() {
            for step in (Launch.value("render-script") ?? "").split(separator: ",").map(String.init) {
                if step == "use" {
                    walkabout.refresh()
                    run(0.2)
                    print("WALK use=\(walkabout.prompt?.label ?? "-")")
                    walkabout.said = nil
                    walkabout.use()
                    run(0.6)
                } else if let n = Int(step) {
                    walkabout.speech.finish()
                    print("WALK   pick \(n) of \(walkabout.said?.replies ?? []): \(walkabout.answer(n) ? "picked" : "nothing to answer")")
                    run(0.3)
                }
                if let said = walkabout.said { print("WALK said=\(said.who): \(said.text) [\(said.footnote ?? "")] \(said.replies)") }
                if let toast = walkabout.toast { print("WALK toast=\(toast)") }
            }
        }
        // `--render-rent`: then rents whatever's in reach (a scooter, an eBike: `--render-near=ride:`) before going
        // anywhere, so the legs are ridden.
        if CommandLine.arguments.contains("--render-rent") {
            walkabout.refresh()
            run(0.2)
            print("WALK rent=\(walkabout.prompt?.label ?? "-") coins=\(house.coins)")
            walkabout.use()
            run(0.3)
            print("WALK riding=\(stage.riding?.rawValue ?? "-") coins=\(house.coins) toast=\(walkabout.toast ?? "-")")
        }
        // `--render-ride=bike` (or `scooter`): on one where they stand, with nothing rented. `--render-drive`: the legs
        // are the keys' (up goes, across turns), not a stick's.
        if let kind = Launch.value("render-ride").flatMap(HouseRide.Kind.init(rawValue:)) {
            if let yaw = Launch.value("render-yaw").flatMap(Float.init), let w = stage.whereabouts { stage.warp(to: SIMD2(w.at.x, w.at.z), yaw: yaw) }
            stage.ride(kind)
            run(0.1)
        }
        for leg in numbers("render-go") where leg.count == 3 {
            stage.steer(SIMD2(leg[0], leg[1]), running: CommandLine.arguments.contains("--render-run-keys"), driving: CommandLine.arguments.contains("--render-drive"))
            run(leg[2])
            // (`--render-hold`: the picture's of that moment, the keys still down: somebody in the air.)
            if !CommandLine.arguments.contains("--render-hold") {
                stage.steer(.zero)
                run(0.2)
                walkabout.refresh()
                run(0.1)
            }
            if let w = stage.whereabouts {
                print(String(format: "WALK leg at=%.2f,%.2f,%.2f house=%@ floor=%d riding=%@ doing=%@", w.at.x, w.at.y, w.at.z, w.house ?? "-", w.floor,
                             stage.riding?.rawValue ?? "-", HouseWhereabouts.word(w.doing)))
                if let toast = walkabout.toast { print("WALK toast=\(toast)") }
            }
        }
        script()
        let uses = Launch.value("render-use").flatMap(Int.init) ?? 0
        for _ in 0..<uses {
            walkabout.refresh()
            run(0.2)
            print("WALK use=\(walkabout.prompt?.label ?? "-")")
            walkabout.said = nil
            walkabout.use()
            run(1.2)
            if let said = walkabout.said { print("WALK said=\(said.who): \(said.text) [\(said.footnote ?? "")]") }
            if let toast = walkabout.toast { print("WALK toast=\(toast)") }
            if let sheet = walkabout.sheet { print("WALK sheet=\(sheet.id)"); walkabout.sheet = nil }
        }
        // `--render-answer=<n>,<n>,…`: then picks those replies to what's been said, one after another (Tuttles).
        for n in (Launch.value("render-answer") ?? "").split(separator: ",").compactMap({ Int($0) }) {
            if let said = walkabout.said { print("WALK replies=\(said.replies)") }
            print("WALK answer \(n): \(walkabout.answer(n) ? "picked" : "nothing to answer")")
            if let said = walkabout.said { print("WALK said=\(said.who): \(said.text) [\(said.footnote ?? "")]") }
        }
        if uses > 0 { print("WALK music party=\(HouseMusic.shared.partying) dread=\(HouseMusic.shared.dreading)") }
        // `--render-said=<file.png>`: what's just been said, as its card draws it.
        if let file = Launch.value("render-said"), let said = walkabout.said {
            let renderer = ImageRenderer(content: HouseSaidCard(said: said, close: {}).padding(20).frame(width: 520).background(Color(red: 0.55, green: 0.72, blue: 0.5)))
            renderer.scale = 2
            if let image = renderer.cgImage, let png = NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:]) {
                try? png.write(to: URL(fileURLWithPath: file))
            }
        }
        // `--render-huzz=<who>`: speak to one of the Huzz House (or "nana"), wherever they're standing.
        // `--render-huzz-set=<girl>:<points>:<dates>;…` has things already that far along with her (`:steady`, `:home` after it for more);
        // `--render-huzz-do=talk,reply:0,give:surfwax,go:pier,steady,dinner,move,part,menu;…` does those in turn, each printed on a HUZZ line;
        // `--render-card=<file.png>` draws the card as it then stands, and `--render-book=<file.png>` his book.
        stage.huzz.start()
        house.forgetHuzz()
        if let hour = Launch.value("huzz-hour").flatMap(Int.init) { HuzzDesk.forced = hour }
        for (nth, entry) in (Launch.value("render-huzz-set") ?? "").split(separator: ";").enumerated() {
            let parts = entry.split(separator: ":").map(String.init)
            guard parts.count >= 2, let points = Int(parts[1]) else { continue }
            let day = MathStore.day()
            _ = house.perform(.huzz(.meet(girl: parts[0], day: "2020-01-01")))
            // (A heart for every word she's heard him get right: enough of them for the points asked for, and one over.)
            for n in 0...(points / 100) { _ = house.perform(.huzz(.said(girl: parts[0], word: "word\(n)", right: true, second: false, points: 0, taken: false, day: String(format: "2019-01-%02d", n + 1)))) }
            for talk in ["t0", "t1", "t2", "e4", "t6", "e8"] where points >= (talk == "e8" ? 800 : talk == "t6" ? 600 : talk == "e4" ? 400 : 0) {
                _ = house.perform(.huzz(.talk(girl: parts[0], talk: talk, told: nil, learned: nil, points: 0, taken: false, day: "2020-01-0\(talk.last ?? "0")")))
            }
            for n in 0..<(parts.count > 2 ? Int(parts[2]) ?? 0 : 0) { _ = house.perform(.huzz(.date(girl: parts[0], place: "pier", points: 0, coins: 0, taken: false, day: "2020-02-0\(n + 1)"))) }
            _ = house.perform(.huzz(.favour(girl: parts[0], points: points, taken: false, day: "2020-03-0\(nth + 1)")))
            if parts.contains("steady") || parts.contains("home") { _ = house.perform(.huzz(.steady(girl: parts[0], coins: 0, day: "2020-04-01"))) }
            if parts.contains("home") {
                _ = house.perform(.huzz(.dinner(points: 0)))
                _ = house.perform(.huzz(.move(coins: 0, day: day)))
            }
            print("HUZZ set \(parts[0]) points=\(house.state.hearts.bond(parts[0]).points) stage=\(house.state.hearts.stage(parts[0]))")
        }
        if Launch.value("render-huzz-set") != nil {
            var again = shown.filter { !$0.mine }
            let partner = walkabout.huzz.partner(of: house.state.huzz)
            if !grown { again.append(HouseShown(kid: me, name: house.name, mine: true, state: house.state, look: MathStore.shared.look, partner: partner?.look, people: partner.map { [walkabout.myName, $0.name] } ?? [])) }
            stage.show(again)
        }
        walkabout.refresh()
        run(0.3)
        if let who = Launch.value("render-huzz") {
            let desk = walkabout.huzz
            func report(_ what: String) {
                guard let card = desk.card else { print("HUZZ \(what): no card"); return }
                print("HUZZ \(what): [\(card.who)] \(card.text.replacingOccurrences(of: "\n", with: " / "))" + (card.gained.map { " (\($0 > 0 ? "+" : "")\($0))" } ?? "") + (card.note.map { " {\($0)}" } ?? ""))
                for reply in card.replies { print("HUZZ   \(reply.id): \(reply.text)") }
            }
            if let target = stage.usable.first(where: { $0.id == "huzz:\(who)" }) {
                stage.warp(to: SIMD2(target.at.x, target.at.z) + SIMD2(0.9, 1.1))
                run(0.4)
                print("HUZZ reach=\(walkabout.prompt?.label ?? "-")")
            } else {
                print("HUZZ nobody called \(who) is out: \(stage.usable.filter { $0.id.hasPrefix("huzz:") }.map(\.id))")
            }
            desk.use(who)
            report("open")
            if let said = walkabout.said { print("HUZZ said=\(said.who): \(said.text)") }
            for step in (Launch.value("render-huzz-do") ?? "").split(separator: ",").map(String.init) {
                let parts = step.split(separator: ":").map(String.init)
                switch parts[0] {
                case "talk": desk.talk()
                case "reply": desk.reply(parts.count > 1 ? Int(parts[1]) ?? 0 : 0)
                // The reply that shows he knows the word (`know`), or the first that doesn't (`blunder`).
                case "know", "blunder":
                    let scene = HuzzScenes.all.values.first { $0.line == desk.card?.text }
                    let right = desk.card?.replies.first { reply in
                        scene.map { $0.right.say == reply.text } ?? walkabout.vocab.contains { reply.text.contains($0.right) && (desk.card?.note ?? "").contains("\u{201C}\($0.word)\u{201D}") }
                    }
                    let pick = parts[0] == "know" ? right : desk.card?.replies.first { $0.id != right?.id }
                    if let pick { desk.reply(pick.id) }
                case "give": if parts.count > 1, let gift = HuzzHouse.gift(parts[1...].joined(separator: ":")) { desk.give(gift) }
                case "go": if parts.count > 1, let place = HuzzHouse.place(parts[1]) { desk.go(place) }
                case "back": desk.giveBack()
                case "steady": desk.askSteady()
                case "dinner": desk.dinner()
                case "move": desk.askMove()
                case "part": desk.part()
                case "gifts": desk.show(.gifts)
                case "places": desk.show(.places)
                case "menu": desk.menu()
                case "open": desk.use(parts.count > 1 ? parts[1] : who)
                default: break
                }
                report(step)
                run(0.2)
            }
            let hearts = house.state.hearts
            print("HUZZ state words=\(hearts.bond(who).words) points=\(hearts.bond(who).points) hearts=\(hearts.bond(who).hearts) stage=\(hearts.stage(who)) steady=\(hearts.steady ?? "-") home=\(hearts.home) left=\(desk.talksLeft) mail=\(hearts.mail.count) coins=\(house.coins)")
            if let path = Launch.value("render-card") { picture(HuzzSheet(walkabout: walkabout, flat: true).frame(width: 540).background(Color(white: 0.96)), to: path) }
            walkabout.sheet = nil
        }
        if let path = Launch.value("render-book") { picture(HuzzBookSheet(walkabout: walkabout, flat: true).frame(width: 540).background(Color(white: 0.96)), to: path) }
        print("HUZZ out=\(stage.huzz.out.joined(separator: ",")) nodes=\(stage.huzz.node.childNodes.map { "\($0.name ?? "?")@\(Int($0.presentation.simdPosition.x)),\(Int($0.presentation.simdPosition.y)),\(Int($0.presentation.simdPosition.z))\($0.presentation.isHidden ? "H" : "")" }.joined(separator: " "))")
        let order = house.state.order
        print("CULT rank=\(order.rank.title) truths=\(order.truths) marks=\(order.marks.sorted().joined(separator: ",")) robed=\(order.robed) ending=\(order.ending ?? "-") cut=\(stage.cultCut.joined()) away=\(stage.cult.away.joined(separator: ",")) goal=\(HouseCult.goal(order))")
        if let path = Launch.value("render-order") { picture(CultSheet(walkabout: walkabout, flat: true).frame(width: 540).background(Color(white: 0.96)), to: path) }
        if let far = Launch.value("render-far").flatMap(Float.init) { stage.pinch(by: CGFloat(stage.looking.distance / far)) }
        if let q = Launch.value("render-quarters").flatMap(Int.init) { for _ in 0..<q { stage.turn(1) } }
        walkabout.refresh()
        run(CommandLine.arguments.contains("--render-hold") ? 0.02 : 1.0)
        if let w = stage.whereabouts {
            print(String(format: "WALK at=%.2f,%.2f,%.2f house=%@ floor=%d doing=%@", w.at.x, w.at.y, w.at.z, w.house ?? "-", w.floor, "\(w.doing)"))
        }
        print("WALK prompt=\(walkabout.prompt?.label ?? "-") purse=\(house.coins),\(house.gems)")
        let image = renderer.snapshot(atTime: start + Double(frame) / 60, with: size, antialiasingMode: .multisampling4X)
        guard let cg = image.cgImage(forProposedRect: nil, context: nil, hints: nil),
              let png = NSBitmapImageRep(cgImage: cg).representation(using: .png, properties: [:]) else { exit(3) }
        try? png.write(to: URL(fileURLWithPath: path))
    }

    /// A view of SwiftUI's own (no glass, no scene in it), drawn straight into a picture.
    private static func picture(_ view: some View, to path: String) {
        let renderer = ImageRenderer(content: view)
        renderer.scale = 2
        guard let image = renderer.nsImage, let tiff = image.tiffRepresentation, let rep = NSBitmapImageRep(data: tiff),
              let png = rep.representation(using: .png, properties: [:]) else { print("HUZZ no picture"); return }
        try? png.write(to: URL(fileURLWithPath: path))
    }

    private static func renderRun(to path: String, size: CGSize) {
        let session = MathSession()
        session.start()
        let game = session.game
        let at = Launch.value("render-at").flatMap(Double.init) ?? 3
        draw(game.scene, camera: game.cameraNode, delegate: game, size: size, steps: Int(at * 60), to: path)
    }

    private static func renderTown(to path: String, size: CGSize) {
        let stage = HouseStage()
        let house = HouseStore.shared
        stage.setAspect(Float(size.width / size.height))
        stage.setSky(.at(hour: 15, dayOfYear: 172))
        stage.setDecorating(true)
        let me = owner()
        stage.show([HouseShown(kid: me, name: house.name, mine: true, state: house.state, look: MathStore.shared.look)], staged: true)
        stage.fly(to: .house(me), animated: false)
        draw(stage.scene, camera: stage.cameraNode, delegate: stage, size: size, steps: 90, to: path)
    }

    private static func owner() -> String { HouseStore.shared.owner?.uuidString.lowercased() ?? "me" }

    private static func draw(_ scene: SCNScene, camera: SCNNode, delegate: SCNSceneRendererDelegate, size: CGSize, steps: Int, to path: String) {
        guard let device = MTLCreateSystemDefaultDevice() else { exit(2) }
        let renderer = SCNRenderer(device: device, options: nil)
        renderer.scene = scene
        renderer.pointOfView = camera
        renderer.delegate = delegate
        // Frames a sixtieth of a second apart, as the screen has them, for the game to move on by.
        let start = CACurrentMediaTime()
        for i in 0..<max(1, steps) {
            renderer.update(atTime: start + Double(i) / 60)
            RunLoop.main.run(until: Date().addingTimeInterval(0.001))
        }
        let image = renderer.snapshot(atTime: start + Double(steps) / 60, with: size, antialiasingMode: .multisampling4X)
        guard let cg = image.cgImage(forProposedRect: nil, context: nil, hints: nil),
              let png = NSBitmapImageRep(cgImage: cg).representation(using: .png, properties: [:]) else { exit(3) }
        try? png.write(to: URL(fileURLWithPath: path))
    }
}
#endif
