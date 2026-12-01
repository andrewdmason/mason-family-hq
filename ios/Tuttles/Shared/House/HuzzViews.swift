import SwiftUI

// What's on screen for the Huzz House (HuzzWalk.swift): the card that comes
// up when one of them's spoken to, with what she's saying, what he can say
// back, and what there is to do (talk, a present, somewhere to go); and his
// book of who's who out there: hearts, birthdays, what each likes as far as
// he's found out, what he's told her, and the notes they've sent.

enum HuzzLook {
    static let heart = Color(red: 0.94, green: 0.33, blue: 0.45)
    static let ink = HouseWalkLook.ink

    static func colour(_ hex: String) -> Color { Color(MathLookKit.color(hex)) }

    static func symbol(_ taste: HuzzTaste) -> (name: String, tint: Color, says: String) {
        switch taste {
        case .love: ("heart.fill", heart, "Loves it")
        case .like: ("hand.thumbsup.fill", .green, "Likes it")
        case .meh: ("minus.circle.fill", .gray, "It's all right")
        case .dislike: ("hand.thumbsdown.fill", .orange, "Not for her")
        }
    }
}

/// Ten hearts, as many filled as she has for him, and how far along the next one is.
struct HuzzHearts: View {
    let points: Int
    var size: Font = .caption

    var body: some View {
        let full = HuzzRules.hearts(points), part = Double(points % HuzzRules.heart) / Double(HuzzRules.heart)
        HStack(spacing: 2) {
            ForEach(0..<HuzzRules.most, id: \.self) { i in
                Image(systemName: i < full ? "heart.fill" : "heart")
                    .foregroundStyle(i < full ? HuzzLook.heart : HuzzLook.heart.opacity(i == full && part > 0 ? 0.35 + 0.5 * part : 0.3))
            }
        }
        .font(size)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(full) of \(HuzzRules.most) hearts")
    }
}

/// One of them, as a picture: her figure on her own colour.
struct HuzzPortrait: View {
    let look: MathLook
    let tall: Float
    let colour: String
    var width: CGFloat = 86
    /// Drawn as a flat badge, not her figure: for a long list, and for a picture of the card with no scene in it.
    var symbol: String? = nil

    var body: some View {
        ZStack {
            LinearGradient(colors: [HuzzLook.colour(colour).opacity(0.55), HuzzLook.colour(colour).opacity(0.2)], startPoint: .top, endPoint: .bottom)
            if let symbol {
                Image(systemName: symbol).font(.system(size: width * 0.42, weight: .bold)).foregroundStyle(.white)
            } else {
                MathPreview(look: look, height: tall)
            }
        }
        .frame(width: width, height: symbol == nil ? width * 1.18 : width)
        .clipShape(.rect(cornerRadius: symbol == nil ? 20 : width / 2))
    }
}

/// A row of the card: a picture, what it is, a line about it, and something at the end of it.
private struct HuzzRow<Trailing: View>: View {
    let symbol: String
    var tint: Color = HuzzLook.heart
    let title: String
    var blurb: String = ""
    var dimmed = false
    var key: Int? = nil
    let action: () -> Void
    @ViewBuilder let trailing: () -> Trailing

    var body: some View {
        Button(action: action) {
            HStack(spacing: 12) {
                #if os(macOS)
                if let key {
                    Text("\(key)")
                        .font(.system(.footnote, design: .rounded).weight(.heavy))
                        .frame(width: 22, height: 22)
                        .background(Color.primary.opacity(0.1), in: .rect(cornerRadius: 6))
                }
                #endif
                if key == nil { Image(systemName: symbol).font(.title3).foregroundStyle(tint).frame(width: 30) }
                VStack(alignment: .leading, spacing: 2) {
                    Text(title).font(.system(.headline, design: .rounded).weight(.heavy)).multilineTextAlignment(.leading)
                    if !blurb.isEmpty { Text(blurb).font(.footnote).foregroundStyle(.secondary).multilineTextAlignment(.leading) }
                }
                Spacer(minLength: 6)
                trailing()
            }
            .padding(.horizontal, 14).padding(.vertical, 11)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Color.primary.opacity(0.05), in: .rect(cornerRadius: 18))
            .contentShape(.rect)
            .opacity(dimmed ? 0.5 : 1)
        }
        .buttonStyle(.plain)
        .disabled(dimmed)
    }
}

private extension HuzzRow where Trailing == EmptyView {
    init(symbol: String, tint: Color = HuzzLook.heart, title: String, blurb: String = "", dimmed: Bool = false, key: Int? = nil, action: @escaping () -> Void) {
        self.init(symbol: symbol, tint: tint, title: title, blurb: blurb, dimmed: dimmed, key: key, action: action) { EmptyView() }
    }
}

/// With one of them: what she's saying, and what there is to say or do.
struct HuzzSheet: View {
    let walkabout: HouseWalkabout
    /// For a picture of it (no scene in the portrait).
    var flat = false
    @Environment(\.dismiss) private var dismiss
    private let house = HouseStore.shared

    private var desk: HuzzDesk { walkabout.huzz }

    var body: some View {
        if let card = desk.card {
            VStack(alignment: .leading, spacing: 0) {
                header(card)
                if flat { content(card) } else { ScrollView { content(card) } }
            }
        }
    }

    private func content(_ card: HuzzDesk.Card) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            speech(card)
            switch card.panel {
            case .replies: replies(card)
            case .gifts: gifts(card)
            case .places: places(card)
            case .parting: parting(card)
            case .menu: menu(card)
            }
        }
        .padding(.horizontal, 14)
        .padding(.bottom, 24)
    }

    // MARK: Who it is

    @ViewBuilder
    private func header(_ card: HuzzDesk.Card) -> some View {
        let girl = HuzzHouse.girl(card.who), state = desk.state
        HStack(alignment: .center, spacing: 12) {
            if let girl {
                HuzzPortrait(look: girl.look, tall: girl.tall, colour: girl.colour, symbol: flat ? girl.symbol : nil)
            } else {
                HuzzPortrait(look: HuzzHouse.nanaLook, tall: HuzzHouse.nanaTall, colour: "c9566b", symbol: flat ? "house.fill" : nil)
            }
            VStack(alignment: .leading, spacing: 3) {
                Text(girl?.name ?? "Nana Huzz").font(.system(.title2, design: .rounded).weight(.heavy))
                if let girl {
                    if walkabout.role == "kid" {
                        Text(card.title ?? state.stage(girl.id).title).font(.system(.subheadline, design: .rounded).weight(.semibold)).foregroundStyle(.secondary)
                        HuzzHearts(points: state.bond(girl.id).points)
                        let words = state.bond(girl.id).words
                        Label("Words right: \(words)", systemImage: "textformat.abc")
                            .font(.system(.caption, design: .rounded).weight(.semibold))
                            .foregroundStyle(words <= state.bond(girl.id).hearts && words < HuzzRules.most ? HuzzLook.heart : .secondary)
                            .accessibilityIdentifier("huzz.words")
                    } else {
                        Text(girl.tagline).font(.system(.subheadline, design: .rounded).weight(.semibold)).foregroundStyle(.secondary)
                    }
                } else {
                    Text("It's her house. Her rules.").font(.system(.subheadline, design: .rounded).weight(.semibold)).foregroundStyle(.secondary)
                }
            }
            Spacer(minLength: 6)
            if walkabout.role == "kid" { HousePurse() }
        }
        .padding(.horizontal, 18)
        .padding(.top, 18)
        .padding(.bottom, 12)
        // (Clear of the Mac's close button.)
        #if os(macOS)
        .padding(.trailing, 34)
        #endif
    }

    private func speech(_ card: HuzzDesk.Card) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            // (Typed out as she says it, in her voice; a tap hurries it along.)
            Text(desk.speech.typed(card.text))
                .font(.system(.title3, design: .rounded))
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(.rect)
                .onTapGesture { desk.speech.finish() }
                .accessibilityLabel(card.text)
                .onChange(of: card.text, initial: true) { if !flat { desk.speech.say(card.text, voice: .huzz(card.who)) } }
                .onDisappear { desk.speech.stop() }
            if card.gained != nil || card.note != nil {
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    if let gained = card.gained, gained != 0 {
                        Label(gained > 0 ? "+\(gained)" : "\(gained)", systemImage: gained > 0 ? "heart.fill" : "heart.slash.fill")
                            .font(.system(.subheadline, design: .rounded).weight(.heavy))
                            .padding(.horizontal, 10).padding(.vertical, 4)
                            .foregroundStyle(.white)
                            .background(gained > 0 ? HuzzLook.heart : Color.gray, in: .capsule)
                            .accessibilityIdentifier("huzz.gained")
                    }
                    if let note = card.note {
                        Text(note).font(.system(.footnote, design: .rounded).weight(.semibold)).foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
            }
        }
        .padding(.horizontal, 16).padding(.vertical, 14)
        .foregroundStyle(HuzzLook.ink)
        .background(.white.opacity(0.92), in: .rect(cornerRadius: 20))
        .shadow(color: .black.opacity(0.08), radius: 6, y: 2)
        .padding(.bottom, 4)
        .accessibilityIdentifier("huzz.said")
    }

    // MARK: What there is to do

    @ViewBuilder
    private func menu(_ card: HuzzDesk.Card) -> some View {
        if let girl = HuzzHouse.girl(card.who), walkabout.role == "kid" {
            let state = desk.state, id = girl.id, stage = state.stage(id), taken = desk.taken(id)
            let kind = desk.talkKind(id)
            HuzzRow(symbol: kind == "word" ? "textformat.abc" : "bubble.left.and.bubble.right.fill",
                    title: kind == "say" ? "Talk" : kind == "talk" ? "Keep talking" : kind == "word" ? "She's got something else to tell you" : "Pass the time",
                    blurb: kind == "say" ? "Listen to what she says. There's one of your words in it. \(desk.talksLeft) talks left today."
                        : kind == "talk" ? "You knew the word. Now she's talking."
                        : kind == "word" ? "Because Vocab's done today. There's another of your words in it." : "Just talking. Nothing counts.",
                    action: { desk.talk() })
                .keyboardShortcut(.defaultAction)
                .accessibilityIdentifier("huzz.talk")
            if let lost = desk.lost, lost.found, lost.girl.id == id {
                HuzzRow(symbol: "sparkles", tint: .orange, title: "Give back her \(HuzzScript.voice(id)?.lost ?? "thing")", blurb: "You found it on the beach.", action: { desk.giveBack() })
            }
            let gave = desk.gave(id)
            HuzzRow(symbol: "gift.fill", title: "Give her something", blurb: gave ? "One present a day. Tomorrow." : "From your pockets, or bought now.", dimmed: gave,
                    action: { desk.show(.gifts) })
                .accessibilityIdentifier("huzz.gift")
            let outing = desk.outingTrouble(id)
            HuzzRow(symbol: "figure.2", title: "Go somewhere together", blurb: outing ?? "The pier, a fire on the beach, a belly-flop contest.", dimmed: outing != nil,
                    action: { desk.show(.places) })
                .accessibilityIdentifier("huzz.out")
            if state.steady == id {
                if !state.dinner {
                    let trouble = desk.dinnerTrouble()
                    HuzzRow(symbol: "fork.knife", tint: .orange, title: "Dinner at Mom & Dad's", blurb: trouble ?? "It's time she met them.", dimmed: trouble != nil, action: { desk.dinner() })
                }
                if !state.home {
                    let trouble = desk.moveTrouble()
                    HuzzRow(symbol: "house.fill", tint: .orange, title: "Ask her to move in", blurb: trouble ?? "To your house on Avalon. The van's \(HuzzRules.van) coins.", dimmed: trouble != nil,
                            action: { desk.askMove() }) { if trouble == nil { HousePrice(coins: HuzzRules.van, gems: 0) } }
                }
                Button("Have the talk\u{2026}") { desk.show(.parting) }
                    .font(.system(.footnote, design: .rounded).weight(.semibold))
                    .foregroundStyle(.secondary)
                    .buttonStyle(.plain)
                    .padding(.top, 6).padding(.horizontal, 6)
            } else if stage >= .close, taken == nil {
                let trouble = desk.steadyTrouble(id)
                HuzzRow(symbol: "heart.circle.fill", title: "Ask her to go steady", blurb: trouble ?? "With a bracelet. She's been hoping you'd ask.", dimmed: false,
                        action: { desk.askSteady() }) { HousePrice(coins: HuzzRules.bracelet, gems: 0) }
                    .accessibilityIdentifier("huzz.steady")
            }
        } else {
            HuzzRow(symbol: "hand.wave.fill", tint: .orange, title: "Goodbye", action: { dismiss() })
                .keyboardShortcut(.defaultAction)
        }
    }

    private func replies(_ card: HuzzDesk.Card) -> some View {
        // (They come up once she's finished saying it.)
        let typing = desk.speech.line == card.text && desk.speech.typing
        return ForEach(Array(card.replies.enumerated()), id: \.element.id) { n, reply in
            HuzzRow(symbol: "bubble.right.fill", title: reply.text, key: n + 1, action: { desk.reply(reply.id) })
                .keyboardShortcut(KeyEquivalent(Character("\(n + 1)")), modifiers: [])
                .accessibilityIdentifier("huzz.reply.\(n)")
                .disabled(typing)
                .opacity(typing ? 0 : 1)
                .offset(y: typing ? 6 : 0)
                .accessibilityHidden(typing)
                .animation(.easeOut(duration: 0.22).delay(Double(n) * 0.05), value: typing)
        }
    }

    private func back(_ title: String) -> some View {
        HStack {
            Button { desk.menu() } label: { Label("Back", systemImage: "chevron.left").font(.system(.subheadline, design: .rounded).weight(.heavy)) }
                .buttonStyle(.plain)
                .foregroundStyle(HuzzLook.heart)
            Spacer()
            Text(title).font(.system(.footnote, design: .rounded).weight(.heavy)).foregroundStyle(.secondary)
        }
        .padding(.horizontal, 6).padding(.top, 4)
    }

    @ViewBuilder
    private func gifts(_ card: HuzzDesk.Card) -> some View {
        back("One present a day")
        ForEach(desk.offers(card.who)) { offer in
            HuzzRow(symbol: offer.gift.symbol, tint: offer.count == nil ? HuzzLook.heart : .orange, title: offer.gift.name,
                    blurb: offer.trouble ?? offer.known.map { HuzzLook.symbol($0).says + ", last time." } ?? (offer.count.map { "From your pockets. You have \($0)." } ?? ""),
                    dimmed: offer.trouble != nil, action: { desk.give(offer.gift) }) {
                HStack(spacing: 8) {
                    if let known = offer.known {
                        let look = HuzzLook.symbol(known)
                        Image(systemName: look.name).foregroundStyle(look.tint)
                    }
                    if offer.count == nil { HousePrice(coins: offer.gift.coins, gems: 0) } else { Text("Free").font(.system(.subheadline, design: .rounded).weight(.heavy)) }
                }
            }
        }
    }

    @ViewBuilder
    private func places(_ card: HuzzDesk.Card) -> some View {
        back("One outing a day")
        ForEach(desk.outings(card.who)) { outing in
            HuzzRow(symbol: outing.place.symbol, tint: .teal, title: outing.place.name,
                    blurb: outing.trouble ?? outing.known.map { $0 == .love ? "She loves it here." : $0 == .dislike ? "Not her kind of place." : "She liked it here." } ?? outing.place.blurb,
                    dimmed: outing.trouble != nil, action: { desk.go(outing.place) }) {
                HStack(spacing: 8) {
                    if let known = outing.known, known != .like {
                        let look = HuzzLook.symbol(known)
                        Image(systemName: look.name).foregroundStyle(look.tint)
                    }
                    if outing.place.coins > 0 { HousePrice(coins: outing.place.coins, gems: 0) }
                }
            }
        }
    }

    @ViewBuilder
    private func parting(_ card: HuzzDesk.Card) -> some View {
        let name = HuzzHouse.girl(card.who)?.name ?? "her"
        back("Are you sure?")
        Text("Tell \(name) you'd rather be friends. She'll go back to the Huzz House, and to five hearts. Nobody can be asked to go steady for \(HuzzRules.coolDays) days after.")
            .font(.system(.footnote, design: .rounded)).foregroundStyle(.secondary).padding(.horizontal, 6)
        HuzzRow(symbol: "heart.slash.fill", tint: .gray, title: "Tell her, kindly", action: { desk.part() })
        HuzzRow(symbol: "heart.fill", title: "No. Stay together", action: { desk.menu() })
    }
}

/// His book of the Huzz House: everyone he's met and how things stand, what he's found out, and the notes they've sent.
struct HuzzBookSheet: View {
    let walkabout: HouseWalkabout
    var flat = false
    @State private var open: String?
    private let house = HouseStore.shared

    private var desk: HuzzDesk { walkabout.huzz }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                Text("The Huzz House").font(.system(.title3, design: .rounded).weight(.heavy))
                Spacer()
                HousePurse()
            }
            .padding(.horizontal, 18).padding(.top, 20).padding(.bottom, 10)
            #if os(macOS)
            .padding(.trailing, 34)
            #endif
            if flat { pages } else { ScrollView { pages } }
        }
    }

    private var pages: some View {
        let state = desk.state, today = MathStore.day()
        return VStack(alignment: .leading, spacing: 8) {
            if state.bonds.isEmpty {
                Text("Out past Kelsey, where Palm Ct ends, Bay Rd runs down through the wood to the beach. Nana Huzz keeps a house there, and eight girls board with her. Go and say hello.")
                    .font(.system(.body, design: .rounded)).padding(.horizontal, 6)
            } else {
                standing(state)
            }
            HuzzRow(symbol: "figure.walk", tint: .teal, title: "Take me there", blurb: "Straight to the turning place in front of the house.", action: { desk.goThere() })
                .accessibilityIdentifier("huzz.go")

            section("Who's who")
            let met = state.met
            ForEach(met.compactMap(HuzzHouse.girl)) { girl in person(girl, state, today) }
            let strangers = HuzzHouse.girls.filter { !met.contains($0.id) }
            if !strangers.isEmpty {
                Text(strangers.count == HuzzHouse.girls.count ? "Eight girls live there. You haven't met any of them yet." : "\(strangers.count) you haven't met yet.")
                    .font(.footnote).foregroundStyle(.secondary).padding(.horizontal, 6)
            }

            let notes = state.mail.filter { $0.day <= today }.reversed()
            if !notes.isEmpty {
                section("Notes")
                ForEach(Array(notes)) { mail in
                    VStack(alignment: .leading, spacing: 3) {
                        Text(HuzzHouse.girl(mail.from)?.name ?? "The Huzz House").font(.system(.subheadline, design: .rounded).weight(.heavy))
                        Text(mail.text).font(.system(.footnote, design: .rounded)).fixedSize(horizontal: false, vertical: true)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 14).padding(.vertical, 10)
                    .background(Color.primary.opacity(0.05), in: .rect(cornerRadius: 18))
                }
            }

            section("How it works")
            Text("Know your words. Every real talk starts with her telling you something, and there's one of your Vocab words in it. Only one of the things you can say back makes sense if you know the word. Say that, and she goes on talking. Say one of the others, and she's put off, and that's the talk for the day. She has a heart for every word she's heard you get right, and no more: presents and outings can't get you past it. After that: listen, be kind, be funny, tell the truth. Each of them warms to different things, and every one has a present she loves and one she can't stand. A hundred points is a heart. At \(HuzzRules.dateHearts) hearts she'll go out somewhere with you, once your practice is done. At \(HuzzRules.steadyHearts), after \(HuzzRules.steadyDates) outings, you can ask her to go steady. At \(HuzzRules.moveHearts), once she's met Mom and Dad, she can move in. Nothing's lost by staying away.")
                .font(.footnote).foregroundStyle(.secondary).padding(.horizontal, 6)
        }
        .padding(.horizontal, 14)
        .padding(.bottom, 24)
    }

    private func section(_ text: String) -> some View {
        Text(text).font(.system(.footnote, design: .rounded).weight(.heavy)).foregroundStyle(.secondary).padding(.horizontal, 6).padding(.top, 10)
    }

    private func standing(_ state: HuzzState) -> some View {
        let outing = desk.beenOut
        var lines = ["Conversations left today: \(desk.talksLeft)."]
        if !walkabout.vocabDone || !walkabout.mathDone { lines.append("One more for each of Vocab's ten minutes and Math's goal.") }
        lines.append(outing ? "You've been out today." : walkabout.vocabDone || walkabout.mathDone ? "An outing's still to be had." : "No outings till some practice is done: Nana's rule.")
        if let lost = desk.lost {
            lines.append(lost.found ? "You've found \(lost.girl.name)'s \(HuzzScript.voice(lost.girl.id)?.lost ?? "thing"). Take it to her." : "\(lost.girl.name)'s lost something on the beach.")
        }
        return Text(lines.joined(separator: " "))
            .font(.system(.footnote, design: .rounded).weight(.semibold))
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 14).padding(.vertical, 11)
            .background(HuzzLook.heart.opacity(0.1), in: .rect(cornerRadius: 18))
    }

    @ViewBuilder
    private func person(_ girl: HuzzGirl, _ state: HuzzState, _ today: String) -> some View {
        let bond = state.bond(girl.id), shown = open == girl.id || flat && state.met.first == girl.id
        VStack(alignment: .leading, spacing: 8) {
            Button { open = shown ? nil : girl.id } label: {
                HStack(spacing: 12) {
                    HuzzPortrait(look: girl.look, tall: girl.tall, colour: girl.colour, width: 40, symbol: girl.symbol)
                    VStack(alignment: .leading, spacing: 2) {
                        HStack(spacing: 6) {
                            Text(girl.name).font(.system(.headline, design: .rounded).weight(.heavy))
                            if HuzzHouse.birthday(girl, on: today) { Image(systemName: "birthday.cake.fill").foregroundStyle(.orange).font(.caption) }
                        }
                        Text("\(state.stage(girl.id).title) · \(desk.whereabouts(girl))").font(.footnote).foregroundStyle(.secondary).lineLimit(1)
                    }
                    Spacer(minLength: 6)
                    HuzzHearts(points: bond.points, size: .caption2)
                    Image(systemName: shown ? "chevron.up" : "chevron.down").font(.caption.weight(.bold)).foregroundStyle(.secondary)
                }
                .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("huzz.who.\(girl.id)")
            if shown { about(girl, bond, state) }
        }
        .padding(.horizontal, 14).padding(.vertical, 11)
        .background(Color.primary.opacity(0.05), in: .rect(cornerRadius: 18))
    }

    private static func together(_ days: Int) -> String {
        days <= 0 ? "Since today." : days == 1 ? "A day together." : "\(days) days together."
    }

    private func fact(_ title: String, _ text: String) -> some View {
        VStack(alignment: .leading, spacing: 1) {
            Text(title).font(.system(.caption, design: .rounded).weight(.heavy)).foregroundStyle(.secondary)
            Text(text).font(.system(.footnote, design: .rounded)).fixedSize(horizontal: false, vertical: true)
        }
    }

    @ViewBuilder
    private func about(_ girl: HuzzGirl, _ bond: HuzzBond, _ state: HuzzState) -> some View {
        Text(girl.about).font(.system(.footnote, design: .rounded)).fixedSize(horizontal: false, vertical: true)
        fact("Birthday", girl.birthdayName + ". A present on the day counts three times over.")
        if let brother = desk.taken(girl.id) { fact("Going steady", "With \(brother).") }
        fact("Words she's heard you get right", "\(bond.words). She has a heart for each, and no more."
             + (bond.known.isEmpty ? "" : " Lately: " + bond.known.suffix(12).reversed().joined(separator: ", ") + "."))
        if !bond.learned.isEmpty { fact("What you've found out", bond.learned.joined(separator: " ")) }
        let tried = bond.gifts.keys.sorted().compactMap { id in HuzzHouse.gift(id).flatMap { gift in HuzzTaste(rawValue: bond.gifts[id] ?? 0).map { (gift, $0) } } }
        if !tried.isEmpty {
            fact("Presents", [HuzzTaste.love, .like, .meh, .dislike].compactMap { taste in
                let names = tried.filter { $0.1 == taste }.map(\.0.name)
                return names.isEmpty ? nil : "\(HuzzLook.symbol(taste).says): \(names.joined(separator: ", "))."
            }.joined(separator: " "))
        }
        if !bond.places.isEmpty {
            fact("Where you've been", bond.places.compactMap { id in HuzzHouse.place(id).map { place in
                let taste = girl.taste(place: id)
                return place.name + (taste == .love ? " (she loves it)" : taste == .dislike ? " (not her kind of place)" : "")
            } }.joined(separator: ". ") + ".")
        }
        let told = bond.told.keys.sorted().compactMap { id in HuzzHouse.question(id)?.answers.first { $0.id == bond.told[id] }?.fact }
        if !told.isEmpty { fact("What she knows about you", told.map { "That \($0)." }.joined(separator: " ")) }
        if state.steady == girl.id {
            fact(state.home ? "At home" : "Going steady", (state.home ? girl.perkLine + " " : "") + Self.together(state.daysSteady(MathStore.day())))
        }
        // How his brother stands with her, for what it's worth.
        let rivals = walkabout.people.filter { !$0.grown && $0.id != walkabout.me }.compactMap { p in (p.state?.hearts.bond(girl.id)).flatMap { $0.met == nil ? nil : "\(p.name): \($0.hearts)" } }
        if !rivals.isEmpty { fact("Hearts she has for your brother", rivals.joined(separator: ", ")) }
    }
}
