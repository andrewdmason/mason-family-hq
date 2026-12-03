import simd
import SwiftUI

// What's on screen for walking about (HouseWalk.swift, HouseWalkabout.swift):
// the keys that steer on the Mac and the thumb-stick that does on the phone;
// the button for using whatever's in reach; what somebody's just said; and
// the cards for the things that take choosing: what to leave at a door, what
// to plant, how much to put towards something for the town, and the book of
// finds.

// MARK: - Steering

#if os(macOS)
/// The keys held down, for walking: W A S D or the arrows, with Shift to run.
@MainActor
private final class HouseHeldKeys {
    var down: Set<UInt16> = []
    var shift = false

    static let left: Set<UInt16> = [0, 123], right: Set<UInt16> = [2, 124], up: Set<UInt16> = [13, 126], back: Set<UInt16> = [1, 125]
    static let steering = left.union(right).union(up).union(back)

    /// Where they point: across the screen and up it.
    var way: SIMD2<Float> {
        func held(_ keys: Set<UInt16>) -> Float { down.isDisjoint(with: keys) ? 0 : 1 }
        let v = SIMD2(held(Self.right) - held(Self.left), held(Self.up) - held(Self.back))
        return simd_length(v) > 0 ? simd_normalize(v) : v
    }
}

/// Walking by the keys, while the town's on screen: W A S D or the arrows steer (Shift runs; on a scooter or
/// an eBike W goes, S brakes, and A and D turn it), E or Space
/// uses what's in reach, and 1, 2 and 3 wave, shake a head and hop (or, with replies waiting on the card,
/// pick one). A key typed into a text field, or with ⌘ held, or while a sheet's up, is left alone.
private struct HouseWalkKeys: ViewModifier {
    let stage: HouseStage
    let use: () -> Void
    /// Picks the nth reply on the card, if there are replies waiting: true if it did.
    let pick: (Int) -> Bool
    @State private var monitor: Any?
    @State private var resigned: Any?
    @State private var keys = HouseHeldKeys()

    func body(content: Content) -> some View {
        content
            .onAppear {
                guard monitor == nil else { return }
                let (keys, stage, use, pick) = (keys, stage, use, pick)
                monitor = NSEvent.addLocalMonitorForEvents(matching: [.keyDown, .keyUp, .flagsChanged]) { event in
                    MainActor.assumeIsolated {
                        // (A card that's up is a window of its own, and the keys are its: to answer with, to close it by.)
                        let typing = event.window?.firstResponder is NSText || event.window?.attachedSheet != nil || event.window?.sheetParent != nil
                            || event.modifierFlags.contains(.command)
                        if typing {
                            // Whatever was held is let go of: its key-up may go to the sheet.
                            if !keys.down.isEmpty { keys.down = []; stage.steer(.zero) }
                            return event
                        }
                        switch event.type {
                        case .flagsChanged:
                            keys.shift = event.modifierFlags.contains(.shift)
                            stage.steer(keys.way, running: keys.shift, driving: true)
                            return event
                        case .keyUp:
                            guard HouseHeldKeys.steering.contains(event.keyCode) else { return event }
                            keys.down.remove(event.keyCode)
                            stage.steer(keys.way, running: keys.shift, driving: true)
                            return nil
                        default:
                            if HouseHeldKeys.steering.contains(event.keyCode) {
                                keys.down.insert(event.keyCode)
                                stage.steer(keys.way, running: keys.shift, driving: true)
                                return nil
                            }
                            guard !event.isARepeat else { return [14, 49, 18, 19, 20].contains(event.keyCode) ? nil : event }
                            switch event.keyCode {
                            case 14, 49: use(); return nil
                            case 18: if !pick(0) { stage.emote(0) }; return nil
                            case 19: if !pick(1) { stage.emote(1) }; return nil
                            case 20: if !pick(2) { stage.emote(2) }; return nil
                            default: return event
                            }
                        }
                    }
                }
                // The window's left behind with a key held: nobody goes on walking into a wall.
                resigned = NotificationCenter.default.addObserver(forName: NSWindow.didResignKeyNotification, object: nil, queue: .main) { _ in
                    MainActor.assumeIsolated {
                        keys.down = []
                        stage.steer(.zero)
                    }
                }
            }
            .onDisappear {
                if let monitor { NSEvent.removeMonitor(monitor) }
                if let resigned { NotificationCenter.default.removeObserver(resigned) }
                monitor = nil
                resigned = nil
                stage.steer(.zero)
            }
    }
}
#endif

extension View {
    /// Walking by the keys, on the Mac. (The phone has the stick: `HouseStick`.)
    func houseWalkKeys(_ stage: HouseStage, pick: @escaping (Int) -> Bool = { _ in false }, use: @escaping () -> Void) -> some View {
        #if os(macOS)
        modifier(HouseWalkKeys(stage: stage, use: use, pick: pick))
        #else
        self
        #endif
    }
}

/// A stick for a thumb, on the phone: pushed any way, they walk that way; pushed right to its edge, they run.
struct HouseStick: View {
    let stage: HouseStage
    @State private var push = CGSize.zero
    private let reach: CGFloat = 44

    var body: some View {
        ZStack {
            Circle().fill(.white.opacity(0.22)).frame(width: reach * 2 + 26, height: reach * 2 + 26)
                .glassEffect(.regular.tint(.white.opacity(0.35)), in: .circle)
            Circle().fill(.white.opacity(0.85)).frame(width: 46, height: 46)
                .shadow(color: .black.opacity(0.2), radius: 3, y: 1)
                .offset(push)
        }
        .contentShape(.circle)
        .gesture(DragGesture(minimumDistance: 0)
            .onChanged { drag in
                let far = hypot(drag.translation.width, drag.translation.height)
                let k = far > reach ? reach / far : 1
                push = CGSize(width: drag.translation.width * k, height: drag.translation.height * k)
                // (Up the screen is up the stick, which is a smaller y.)
                stage.steer(SIMD2(Float(push.width / reach), Float(-push.height / reach)), running: far > reach * 1.35)
            }
            .onEnded { _ in
                withAnimation(.snappy(duration: 0.15)) { push = .zero }
                stage.steer(.zero)
            })
        .accessibilityLabel("Walk")
        .accessibilityIdentifier("house.stick")
    }
}

// MARK: - What's in reach, and what's said

/// The button for whatever's in reach: "Water the tulips". On the Mac it says which key does the same.
struct HouseUseButton: View {
    let target: HouseTarget
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 8) {
                #if os(macOS)
                Text("E")
                    .font(.system(.footnote, design: .rounded).weight(.heavy))
                    .frame(width: 22, height: 22)
                    .background(.white.opacity(0.9), in: .rect(cornerRadius: 6))
                    .foregroundStyle(HouseWalkLook.ink)
                #endif
                Image(systemName: target.symbol)
                Text(target.label).lineLimit(1).minimumScaleFactor(0.75)
            }
            .font(.system(.headline, design: .rounded).weight(.heavy))
            .padding(.horizontal, 16).padding(.vertical, 11)
            .foregroundStyle(HouseWalkLook.ink)
        }
        .buttonStyle(.plain)
        .glassEffect(.regular.tint(.white.opacity(0.7)).interactive(), in: .capsule)
        .accessibilityIdentifier("house.use")
    }
}

/// The horn of whatever's being ridden, or its bell.
struct HouseBellButton: View {
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: "bell.fill")
                .font(.system(.headline, design: .rounded).weight(.heavy))
                .padding(12)
                .foregroundStyle(HouseWalkLook.ink)
        }
        .buttonStyle(.plain)
        .glassEffect(.regular.tint(.white.opacity(0.7)).interactive(), in: .circle)
        .accessibilityLabel("Ring the bell")
        .accessibilityIdentifier("house.bell")
    }
}

enum HouseWalkLook {
    static let ink = Color(red: 0.35, green: 0.23, blue: 0.16)
}

/// What somebody's just said, or what something says of itself: who, the words, and a line under them. With
/// replies to pick from (Tuttles waiting on an answer), a button for each under it, and only the cross closes it.
/// Somebody talking (a `voice` on what's said) has it typed out and babbled as it goes (HouseBabble.swift): a tap
/// hurries it to the end, and the replies come up once it's all said.
struct HouseSaidCard: View {
    let said: HouseWalkabout.Said
    /// What types it out; without one, it's all there at once.
    var speech: HouseSpeech? = nil
    var answer: (Int) -> Void = { _ in }
    let close: () -> Void

    /// Still being said.
    private var typing: Bool { speech.map { $0.line == said.text && $0.typing } ?? false }

    var body: some View {
        Group {
            if said.replies.isEmpty {
                Button { if typing { speech?.finish() } else { close() } } label: {
                    card(cross: Image(systemName: "xmark").font(.caption.weight(.bold)).foregroundStyle(.secondary))
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("house.said")
            } else {
                card(cross: Button(action: close) {
                    Image(systemName: "xmark").font(.caption.weight(.bold)).foregroundStyle(.secondary).padding(6).contentShape(.rect)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Close"))
                .accessibilityIdentifier("house.said")
            }
        }
        .onChange(of: said.id, initial: true) { speech?.say(said.text, voice: said.voice) }
        .onDisappear { speech?.stop() }
    }

    private func card(cross: some View) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 7) {
                Image(systemName: said.symbol).foregroundStyle(TuttlesLook.accent)
                Text(said.who).font(.system(.headline, design: .rounded).weight(.heavy))
                Spacer(minLength: 8)
                cross
            }
            Text(speech?.typed(said.text) ?? AttributedString(said.text))
                .font(.system(.body, design: .rounded))
                .multilineTextAlignment(.leading)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(.rect)
                .onTapGesture { speech?.finish() }
                .accessibilityLabel(said.text)
            if let footnote = said.footnote {
                Text(footnote).font(.system(.footnote, design: .rounded).weight(.semibold)).foregroundStyle(.secondary)
                    .multilineTextAlignment(.leading)
            }
            if !said.replies.isEmpty {
                VStack(alignment: .leading, spacing: 6) {
                    ForEach(Array(said.replies.enumerated()), id: \.offset) { n, reply in
                        Button { answer(n) } label: {
                            HStack(spacing: 8) {
                                #if os(macOS)
                                Text("\(n + 1)")
                                    .font(.system(.caption, design: .rounded).weight(.heavy))
                                    .frame(width: 20, height: 20)
                                    .background(.white.opacity(0.9), in: .rect(cornerRadius: 5))
                                #endif
                                Text(reply).font(.system(.subheadline, design: .rounded).weight(.bold)).multilineTextAlignment(.leading)
                                Spacer(minLength: 0)
                            }
                            .padding(.horizontal, 12).padding(.vertical, 8)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .background(TuttlesLook.accent.opacity(0.12), in: .rect(cornerRadius: 12))
                            .contentShape(.rect)
                        }
                        .buttonStyle(.plain)
                        .accessibilityIdentifier("house.reply.\(n)")
                    }
                }
                .padding(.top, 4)
                // (Room kept for them while it's said, so the card doesn't jump when they come.)
                .opacity(typing ? 0 : 1)
                .offset(y: typing ? 6 : 0)
                .allowsHitTesting(!typing)
                .accessibilityHidden(typing)
                .animation(.easeOut(duration: 0.22), value: typing)
            }
        }
        .padding(.horizontal, 16).padding(.vertical, 13)
        .frame(maxWidth: 460, alignment: .leading)
        .foregroundStyle(HouseWalkLook.ink)
        .background(.white.opacity(0.92), in: .rect(cornerRadius: 20))
        .shadow(color: .black.opacity(0.18), radius: 10, y: 3)
    }
}

// MARK: - The cards

/// A row of one of the walkabout's cards: a picture, what it is, a line about it, and what it costs or does.
private struct HouseWalkRow<Trailing: View>: View {
    let symbol: String
    var tint: Color = TuttlesLook.accent
    let title: String
    let blurb: String
    var dimmed = false
    var picked = false
    let action: () -> Void
    @ViewBuilder let trailing: () -> Trailing

    var body: some View {
        Button(action: action) {
            HStack(spacing: 12) {
                Image(systemName: symbol).font(.title3).foregroundStyle(tint).frame(width: 30)
                VStack(alignment: .leading, spacing: 2) {
                    Text(title).font(.system(.headline, design: .rounded).weight(.heavy))
                    if !blurb.isEmpty { Text(blurb).font(.footnote).foregroundStyle(.secondary).multilineTextAlignment(.leading) }
                }
                Spacer(minLength: 6)
                trailing()
            }
            .padding(.horizontal, 14).padding(.vertical, 11)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(picked ? TuttlesLook.accent.opacity(0.14) : Color.primary.opacity(0.05), in: .rect(cornerRadius: 18))
            .overlay(RoundedRectangle(cornerRadius: 18).strokeBorder(TuttlesLook.accent, lineWidth: picked ? 2 : 0))
            .contentShape(.rect)
            .opacity(dimmed ? 0.55 : 1)
        }
        .buttonStyle(.plain)
    }
}

private struct HouseWalkHeader: View {
    let title: String

    var body: some View {
        HStack {
            Text(title).font(.system(.title3, design: .rounded).weight(.heavy))
            Spacer()
            HousePurse()
        }
        .padding(.horizontal, 18)
        .padding(.top, 20)
        .padding(.bottom, 10)
        // (Clear of the Mac's close button.)
        #if os(macOS)
        .padding(.trailing, 34)
        #endif
    }
}

private func houseWalkSection(_ text: String) -> some View {
    Text(text)
        .font(.system(.footnote, design: .rounded).weight(.heavy))
        .foregroundStyle(.secondary)
        .padding(.horizontal, 6)
        .padding(.top, 10)
}

/// A capsule that does something for a price, or says it can't yet.
private struct HouseGiveButton: View {
    let word: String
    let coins: Int
    let afford: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(spacing: 1) {
                Text(afford ? word : "Not yet").font(.system(.caption, design: .rounded).weight(.heavy))
                HousePrice(coins: coins, gems: 0)
            }
            .padding(.horizontal, 14).padding(.vertical, 7)
            .foregroundStyle(afford ? .white : .primary)
        }
        .glassEffect(.regular.tint(afford ? TuttlesLook.accent : .gray.opacity(0.4)).interactive(), in: .capsule)
    }
}

/// At somebody's door: a note, something for the step, something for their house, a find, or a surprise for the lawn.
struct HouseVisitSheet: View {
    let walkabout: HouseWalkabout
    /// Whose house.
    let key: String
    @State private var note = ""
    @State private var room: String?
    @State private var picked: String?
    private let house = HouseStore.shared

    var body: some View {
        let presents = walkabout.presents(for: key)
        VStack(alignment: .leading, spacing: 0) {
            HouseWalkHeader(title: "For \(walkabout.dwellers(key))")
            ScrollView {
                VStack(alignment: .leading, spacing: 8) {
                    HStack(spacing: 10) {
                        Image(systemName: "pencil.line").foregroundStyle(TuttlesLook.accent)
                        TextField("A few words to go with it", text: $note)
                            .font(.system(.body, design: .rounded))
                            .submitLabel(.done)
                            .onChange(of: note) { if note.count > 110 { note = String(note.prefix(110)) } }
                            .accessibilityIdentifier("house.visit.note")
                    }
                    .padding(.horizontal, 14).padding(.vertical, 11)
                    .background(Color.primary.opacity(0.05), in: .rect(cornerRadius: 18))
                    let words = note.trimmingCharacters(in: .whitespacesAndNewlines)
                    HouseWalkRow(symbol: "envelope.fill", title: "Leave just the note", blurb: words.isEmpty ? "Write something above first." : "Free. They'll find it at the door.",
                                 dimmed: words.isEmpty, action: { walkabout.leave(note: note, at: key) }) { Text("Free").font(.system(.subheadline, design: .rounded).weight(.heavy)) }
                        .disabled(words.isEmpty)

                    houseWalkSection("For the doorstep")
                    ForEach(HouseWalkabout.keepsakes, id: \.id) { keepsake in
                        let free = keepsake.id == "bouquet" && house.state.carrying("bouquet") > 0
                        let afford = free || house.coins >= keepsake.coins
                        HouseWalkRow(symbol: keepsake.id == "bouquet" ? "camera.macro" : keepsake.id == "cookies" ? "birthday.cake.fill" : "balloon.2.fill",
                                     title: keepsake.name, blurb: free ? "One you picked from your own garden." : keepsake.blurb, dimmed: !afford,
                                     action: { walkabout.leave(keepsake: keepsake.id, note: note, at: key) }) {
                            if free { Text("Free").font(.system(.subheadline, design: .rounded).weight(.heavy)) } else { HousePrice(coins: keepsake.coins, gems: 0) }
                        }
                    }

                    let finds = walkabout.carriedFinds
                    if !finds.isEmpty {
                        houseWalkSection("From your pockets")
                        ForEach(finds, id: \.kind.id) { entry in
                            HouseWalkRow(symbol: "sparkles", tint: .orange, title: entry.kind.name, blurb: "You have \(entry.count). It goes in their book of finds.",
                                         action: { walkabout.leave(find: entry.kind, at: key) }) { Text("Free").font(.system(.subheadline, design: .rounded).weight(.heavy)) }
                        }
                    }

                    if !presents.isEmpty {
                        houseWalkSection("For their house")
                        ScrollView(.horizontal) {
                            HStack(spacing: 8) {
                                ForEach(presents, id: \.room.id) { entry in
                                    let on = (room ?? presents[0].room.id) == entry.room.id
                                    Button { room = entry.room.id; picked = nil } label: {
                                        Text(entry.room.name)
                                            .font(.system(.subheadline, design: .rounded).weight(.heavy))
                                            .padding(.horizontal, 12).padding(.vertical, 8)
                                            .foregroundStyle(on ? .white : .primary)
                                            .background(on ? TuttlesLook.accent : Color.primary.opacity(0.07), in: .capsule)
                                            .contentShape(.capsule)
                                    }
                                    .buttonStyle(.plain)
                                }
                            }
                        }
                        .scrollIndicators(.hidden)
                        if let entry = presents.first(where: { $0.room.id == (room ?? presents[0].room.id) }) {
                            ForEach(entry.items.sorted { ($0.item.coins, $0.item.id) < ($1.item.coins, $1.item.id) }, id: \.item.id) { pair in
                                let on = picked == pair.item.id, afford = house.coins >= pair.item.coins
                                HouseWalkRow(symbol: "gift.fill", title: pair.item.name, blurb: "\(pair.spot.title). \(pair.item.blurb)", dimmed: !afford, picked: on,
                                             action: { picked = pair.item.id }) {
                                    if on {
                                        HouseGiveButton(word: "Give", coins: pair.item.coins, afford: afford) { walkabout.leave(item: pair.item, note: note, at: key) }
                                    } else {
                                        HousePrice(coins: pair.item.coins, gems: 0)
                                    }
                                }
                            }
                        }
                    }

                    houseWalkSection("A surprise for the lawn")
                    let done = walkabout.surprised(key)
                    ForEach(HouseWalkabout.surprises, id: \.id) { surprise in
                        let afford = house.coins >= surprise.coins
                        HouseWalkRow(symbol: "party.popper.fill", tint: .pink, title: surprise.name, blurb: done ? "One surprise a day for each house." : surprise.blurb,
                                     dimmed: done || !afford, action: { walkabout.leave(surprise: surprise.id, at: key) }) { HousePrice(coins: surprise.coins, gems: 0) }
                            .disabled(done)
                    }
                }
                .padding(.horizontal, 14)
                .padding(.bottom, 24)
            }
        }
    }
}

/// What to plant in a plot: a seed they're carrying goes in for nothing, or one's bought now.
struct HousePlantSheet: View {
    let walkabout: HouseWalkabout
    let plot: String
    private let house = HouseStore.shared

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HouseWalkHeader(title: "Plant something")
            ScrollView {
                VStack(alignment: .leading, spacing: 8) {
                    Text("It's a sprout today, and grows for each day it's watered: ready after two more. If somebody else waters it, it comes up gold.")
                        .font(.footnote).foregroundStyle(.secondary).padding(.horizontal, 6)
                    ForEach(walkabout.seeds(), id: \.kind.id) { seed in
                        let free = seed.carried > 0, afford = free || house.coins >= seed.kind.seed
                        HouseWalkRow(symbol: seed.kind.flower ? "camera.macro" : "carrot.fill", tint: seed.kind.flower ? .pink : .green, title: seed.kind.title,
                                     blurb: seed.kind.blurb + (seed.kind.flower ? " Picked as a bunch to give somebody." : " Picked for \(seed.kind.pays) coins: twice that, gold."),
                                     dimmed: !afford, action: { walkabout.plant(seed.kind, in: plot) }) {
                            if free {
                                Text("Free (\(seed.carried))").font(.system(.subheadline, design: .rounded).weight(.heavy))
                            } else {
                                HousePrice(coins: seed.kind.seed, gems: 0)
                            }
                        }
                    }
                }
                .padding(.horizontal, 14)
                .padding(.bottom, 24)
            }
        }
    }
}

/// One of the town's projects: how far along it is, who's put in, and putting some in.
struct HouseProjectSheet: View {
    let walkabout: HouseWalkabout
    let project: HouseProjects.Project
    private let house = HouseStore.shared

    var body: some View {
        let standing = walkabout.standing(of: project)
        let left = max(0, project.cost - standing.have)
        VStack(alignment: .leading, spacing: 0) {
            HouseWalkHeader(title: project.name)
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    Text(project.blurb).font(.system(.body, design: .rounded)).padding(.horizontal, 6)
                    VStack(alignment: .leading, spacing: 6) {
                        ProgressView(value: Double(min(standing.have, project.cost)), total: Double(project.cost)).tint(TuttlesLook.accent)
                        Text("\(standing.have.formatted()) of \(project.cost.formatted()) coins. Everyone's coins count.")
                            .font(.system(.footnote, design: .rounded).weight(.semibold)).foregroundStyle(.secondary)
                    }
                    .padding(.horizontal, 14).padding(.vertical, 12)
                    .background(Color.primary.opacity(0.05), in: .rect(cornerRadius: 18))
                    if !standing.givers.isEmpty {
                        VStack(alignment: .leading, spacing: 4) {
                            ForEach(standing.givers, id: \.name) { giver in
                                HStack {
                                    Text(giver.name).font(.system(.subheadline, design: .rounded).weight(.heavy))
                                    Spacer()
                                    HousePrice(coins: giver.coins, gems: 0)
                                }
                            }
                        }
                        .padding(.horizontal, 14).padding(.vertical, 10)
                        .background(Color.primary.opacity(0.05), in: .rect(cornerRadius: 18))
                    }
                    if left > 0 {
                        houseWalkSection("Chip in")
                        HStack(spacing: 8) {
                            ForEach(HouseProjects.shares.filter { $0 < left } + [left], id: \.self) { share in
                                let afford = house.coins >= share
                                Button { walkabout.chip(share, into: project) } label: {
                                    VStack(spacing: 1) {
                                        if share == left { Text("The rest").font(.system(.caption, design: .rounded).weight(.heavy)) }
                                        HousePrice(coins: share, gems: 0)
                                    }
                                    .frame(maxWidth: .infinity)
                                    .padding(.vertical, 10)
                                    .foregroundStyle(afford ? .white : .primary)
                                }
                                .glassEffect(.regular.tint(afford ? TuttlesLook.accent : .gray.opacity(0.4)).interactive(), in: .capsule)
                                .disabled(!afford)
                                .accessibilityIdentifier("house.chip.\(share)")
                            }
                        }
                    }
                }
                .padding(.horizontal, 14)
                .padding(.bottom, 24)
            }
        }
    }
}

/// Their book: what they're carrying, the tools, every kind of find there is and how many of each they've found.
struct HouseBookSheet: View {
    let walkabout: HouseWalkabout
    private let house = HouseStore.shared

    var body: some View {
        let state = house.state
        VStack(alignment: .leading, spacing: 0) {
            HouseWalkHeader(title: "Your book")
            ScrollView {
                VStack(alignment: .leading, spacing: 8) {
                    houseWalkSection("In your pockets")
                    HStack(spacing: 8) {
                        pocket("pawprint.fill", "Treats", state.carrying("treat"), "One for each of the day's goals. Charlie and Pippy live with whoever gave them the last one.")
                        pocket("camera.macro", "Bunches", state.carrying("bouquet"), "Flowers picked from your garden, to leave at a door.")
                    }
                    let seeds = HouseGarden.kinds.filter { state.carrying("seed:\($0.id)") > 0 }
                    if !seeds.isEmpty {
                        Text("Seeds: " + seeds.map { "\($0.title) ×\(state.carrying("seed:\($0.id)"))" }.joined(separator: ", "))
                            .font(.system(.footnote, design: .rounded).weight(.semibold)).foregroundStyle(.secondary).padding(.horizontal, 6)
                    }

                    houseWalkSection("Tools")
                    ForEach(HouseFinds.tools, id: \.id) { tool in
                        let has = state.tools.contains(tool.id), afford = house.coins >= tool.coins
                        HouseWalkRow(symbol: tool.id == "net" ? "ladybug.fill" : tool.id == "shovel" ? "arrow.down.to.line" : "fish.fill", tint: .brown, title: tool.name, blurb: tool.blurb,
                                     dimmed: !has && !afford, action: { if !has { walkabout.buy(tool: tool.id) } }) {
                            if has {
                                Label("Yours", systemImage: "checkmark").font(.system(.subheadline, design: .rounded).weight(.heavy)).foregroundStyle(.green)
                            } else {
                                HouseGiveButton(word: "Buy", coins: tool.coins, afford: afford) { walkabout.buy(tool: tool.id) }
                            }
                        }
                    }

                    let found = HouseFinds.kinds.filter { (state.found[$0.id] ?? 0) > 0 }.count
                    houseWalkSection("Finds: \(found) of \(HouseFinds.kinds.count) kinds")
                    Text("A few turn up around town every day, and more once Vocab's ten minutes and Math's goal are done. Every \(HouseFinds.prizeEvery) kinds is \(HouseFinds.prize) coins.")
                        .font(.footnote).foregroundStyle(.secondary).padding(.horizontal, 6)
                    ForEach(HouseFinds.Sort.allCases, id: \.self) { sort in
                        Text(sort.title + (sort.tool.map { tool in state.tools.contains(tool) ? "" : " (needs the \(HouseFinds.tools.first { $0.id == tool }?.name.lowercased() ?? tool))" } ?? ""))
                            .font(.system(.caption, design: .rounded).weight(.heavy)).foregroundStyle(.secondary).padding(.horizontal, 6).padding(.top, 4)
                        LazyVGrid(columns: [GridItem(.adaptive(minimum: 132), spacing: 8)], spacing: 8) {
                            ForEach(HouseFinds.kinds.filter { $0.sort == sort }) { kind in
                                let n = state.found[kind.id] ?? 0
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(n > 0 ? kind.name : "?").font(.system(.subheadline, design: .rounded).weight(.heavy))
                                    Text(n > 0 ? "Found \(n)" : "Not found yet").font(.caption).foregroundStyle(.secondary)
                                }
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .padding(.horizontal, 12).padding(.vertical, 9)
                                .background(n > 0 ? TuttlesLook.accent.opacity(0.12) : Color.primary.opacity(0.05), in: .rect(cornerRadius: 14))
                                .accessibilityElement(children: .combine)
                            }
                        }
                    }
                    let museum = walkabout.museumFilled
                    Text("The museum has \(museum.have) of its \(museum.of) plinths filled. It's on Russell St, south of the turning circle.")
                        .font(.footnote).foregroundStyle(.secondary).padding(.horizontal, 6).padding(.top, 8)

                    houseWalkSection("Sound")
                    Toggle(isOn: Binding(get: { HouseMusic.shared.on }, set: { HouseMusic.shared.on = $0 })) {
                        Label("Music in the town", systemImage: "music.note").font(.system(.headline, design: .rounded).weight(.heavy))
                    }
                    .tint(TuttlesLook.accent)
                    .padding(.horizontal, 14).padding(.vertical, 9)
                    .background(Color.primary.opacity(0.05), in: .rect(cornerRadius: 18))
                }
                .padding(.horizontal, 14)
                .padding(.bottom, 24)
            }
        }
    }

    private func pocket(_ symbol: String, _ name: String, _ n: Int, _ blurb: String) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            HStack(spacing: 6) {
                Image(systemName: symbol).foregroundStyle(TuttlesLook.accent)
                Text("\(name): \(n)").font(.system(.headline, design: .rounded).weight(.heavy))
            }
            Text(blurb).font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 12).padding(.vertical, 10)
        .background(Color.primary.opacity(0.05), in: .rect(cornerRadius: 18))
    }
}
