import SwiftUI

// When something a kid does raises a section's likely stanine (Andrew,
// 2026-12-23): the whole app gives way to a celebration (RaiseCelebration.swift),
// and that's what pays a gem and some coins (RaisePay).
//
// The website only ever raises what it sends, a stanine at a time. The best
// celebrated is kept with their house (HouseStore.note(best:)),
// which every device shares, so it's celebrated once wherever they are.

/// The best a section's likely stanine has been.
struct StanineMark: Hashable {
    var low: Int
    var high: Int
    /// The middle of the range, in thousandths of the section right. Older builds go by it, and so does where the
    /// website starts from.
    var share: Int

    init(low: Int, high: Int, share: Int) { (self.low, self.high, self.share) = (low, high, share) }

    init?(_ level: VocabLevel, _ section: ReadinessPayload.Section) {
        guard let now = section.now, let range = StanineRange(level, section.kind, low: now.low, high: now.high) else { return nil }
        self.init(low: range.low, high: range.high, share: Int(((now.low + now.high) * 500).rounded()))
    }

    static func key(_ level: VocabLevel, _ kind: SectionKind) -> String { "stanine.\(level.rawValue).\(kind.rawValue)" }

    /// As it's kept among the house's feats.
    init?(_ feats: [String: Int], _ key: String) {
        guard let low = feats[key + ".low"], let high = feats[key + ".high"], let share = feats[key + ".share"] else { return nil }
        self.init(low: low, high: high, share: share)
    }

    func feats(_ key: String) -> [String: Int] { [key + ".low": low, key + ".high": high, key + ".share": share] }

    /// Whether this is up on `best`: a higher number at one end, and neither lower. (What's sent only goes up, and
    /// only when the middle of the real estimate has: src/lib/tuttles/stanine-steps.ts.)
    func isUp(on best: StanineMark) -> Bool {
        low >= best.low && high >= best.high && (low > best.low || high > best.high)
    }

    var text: String { low == high ? "\(low)" : "\(low)–\(high)" }
    var spoken: String { low == high ? "\(low)" : "\(low) to \(high)" }
}

/// A section that's gone up.
struct Raise: Hashable, Identifiable {
    let level: VocabLevel
    let kind: SectionKind
    let from: StanineMark
    let to: StanineMark

    var id: String { payKey }
    var key: String { StanineMark.key(level, kind) }
    var payKey: String { "\(key):\(to.low)-\(to.high)" }

    /// What's gone up, and where any section with nothing kept yet starts from.
    static func find(_ kid: ReadinessPayload.Kid, feats: [String: Int]) -> (raises: [Raise], starts: [String: Int]) {
        var raises: [Raise] = [], starts: [String: Int] = [:]
        for section in kid.sections {
            guard let now = StanineMark(kid.level, section) else { continue }
            let key = StanineMark.key(kid.level, section.kind)
            if let best = StanineMark(feats, key) {
                if now.isUp(on: best) { raises.append(Raise(level: kid.level, kind: section.kind, from: best, to: now)) }
            } else {
                starts.merge(now.feats(key)) { $1 }
            }
        }
        return (raises, starts)
    }
}

extension Readiness {
    /// They've just finished some practice, and the website has it.
    func practiced(_ store: ChatStore) async {
        guard !store.isDemo, !store.asParent else { return }
        await load(store)
    }

    /// See whether anything's gone up. Only with the website reached: another device may have celebrated it already.
    func lookForRaises(_ store: ChatStore) async {
        guard !lookingForRaises, !store.isDemo, !store.asParent, let kid = mine, let asked = whose else { return }
        lookingForRaises = true
        defer { lookingForRaises = false }
        store.openHouse()
        // (It may be in the middle of syncing for something else.)
        var reached = false
        for _ in 0..<5 where !reached {
            reached = await HouseStore.shared.sync(with: store)
            if !reached { try? await Task.sleep(for: .seconds(1)) }
        }
        guard reached, whose == asked, store.using == asked, let owner = store.ownerID, HouseStore.shared.owner == owner else { return }
        var (found, starts) = Raise.find(kid, feats: HouseStore.shared.state.feats)
        if !starts.isEmpty {
            HouseStore.shared.note(best: starts)
            await HouseStore.shared.sync(with: store)
        }
        // On a parent's device being used as a kid, only what's gone up while it has been: otherwise a parent
        // having a look would get the celebration, and the kid wouldn't.
        if store.actingKid != nil {
            for section in kid.sections {
                guard let now = StanineMark(kid.level, section) else { continue }
                let key = owner.uuidString + StanineMark.key(kid.level, section.kind)
                let first = firstSeen[key] ?? now
                firstSeen[key] = first
                if !now.isUp(on: first) { found.removeAll { $0.kind == section.kind } }
            }
        }
        guard whose == asked, store.using == asked else { return }
        raises = found
    }

    /// The next one to celebrate, paid for and noted as the best now. Nil if there's none left that hasn't been.
    func takeRaise(_ store: ChatStore) -> Raise? {
        while !raises.isEmpty {
            let raise = raises.removeFirst()
            if store.isDemo { return raise }
            guard whose == store.using, !store.asParent else { continue }
            store.openHouse()
            guard HouseStore.shared.owner == store.ownerID else { continue }
            HouseStore.shared.note(best: raise.to.feats(raise.key))
            let paid = HouseStore.shared.pay(key: raise.payKey, coins: RaisePay.coins, gems: RaisePay.gems, from: "stanine")
            Task { await HouseStore.shared.sync(with: store) }
            if paid { return raise }
        }
        return nil
    }
}

extension View {
    /// Goes on the whole app: a raise takes it over as soon as nothing's in the way.
    func celebratesRaises(_ menu: SideMenuState) -> some View { modifier(CelebratesRaises(menu: menu)) }
}

private struct CelebratesRaises: ViewModifier {
    let menu: SideMenuState
    @State private var showing: Raise?
    @Environment(ChatStore.self) private var store

    func body(content: Content) -> some View {
        content
            .task(id: Readiness.shared.raises) { await wait() }
            .takeover(item: $showing) { raise in
                RaiseCelebration(raise: raise) {
                    showing = nil
                    // Another section, if two went up at once.
                    Task { await wait() }
                }
                .id(raise)
            }
    }

    /// Not in the middle of a game, a section or anything else that's open: it waits for them to be out of it.
    private func wait() async {
        var clear = 0
        while !Readiness.shared.raises.isEmpty, showing == nil, !Task.isCancelled {
            clear = Takeover.isActive && !menu.running && !menu.locked && !Takeover.isBlocked ? clear + 1 : 0
            // (Twice, so it isn't the moment between one screen and the next.)
            if clear >= 2 {
                var still = Transaction()
                still.disablesAnimations = true
                let next = Readiness.shared.takeRaise(store)
                withTransaction(still) { showing = next }
                return
            }
            try? await Task.sleep(for: .seconds(0.6))
        }
    }
}

extension Raise {
    static let demo = Raise(level: .middle, kind: .verbal, from: .init(low: 4, high: 6, share: 660), to: .init(low: 5, high: 7, share: 720))
}

@MainActor
enum Takeover {
    /// The app's in front. (Asked of the system: a loop that's been going a while would only have the scene phase it started with.)
    static var isActive: Bool {
        #if os(iOS)
        UIApplication.shared.applicationState == .active
        #else
        NSApp.isActive
        #endif
    }

    /// Something's open over the app: a sheet, a game, an alert.
    static var isBlocked: Bool {
        #if os(iOS)
        UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.flatMap(\.windows)
            .contains { $0.rootViewController?.presentedViewController != nil }
        #else
        NSApp.windows.contains { $0.attachedSheet != nil }
        #endif
    }

    #if os(macOS)
    /// As big as the window it's over.
    static var size: CGSize {
        (NSApp.windows.first { $0.isVisible && $0.canBecomeMain } ?? NSApp.mainWindow)?.frame.size ?? CGSize(width: 1000, height: 700)
    }
    #endif
}

private extension View {
    /// The whole screen on the phone, the whole window on the Mac.
    func takeover<Item: Identifiable, Content: View>(item: Binding<Item?>, @ViewBuilder content: @escaping (Item) -> Content) -> some View {
        #if os(iOS)
        fullScreenCover(item: item, content: content)
        #else
        sheet(item: item) { item in
            let size = Takeover.size
            content(item).frame(width: size.width, height: size.height).interactiveDismissDisabled()
        }
        #endif
    }
}
