import Foundation

// The demo as one app (Andrew, 2026-12-23): what's done as a kid in it shows
// on that kid's Today and on the Parent Dashboard, and is still there after
// using it as someone else. Formulas, Reading and Practice Tests keep a file
// for each person as they always do, only somewhere thrown away; opening the
// app again starts the demo over.

/// Where what a device keeps for each person goes.
enum KeptFiles {
    static let folder: URL = ChatStore.demo
        ? .temporaryDirectory.appending(path: "tuttles-demo-\(UUID().uuidString)")
        : .applicationSupportDirectory.appending(path: Bundle.main.bundleIdentifier ?? "io.mason.tuttles")
}

@MainActor
enum DemoFamily {
    struct Kid {
        let id: UUID
        let name: String
        let level: VocabLevel
    }

    /// The ids are DemoChats' and DemoVocab's.
    static let oscar = Kid(id: UUID(uuidString: "00000000-0000-0000-0000-00000000000a")!, name: "Oscar", level: .lower)
    static let sebastian = Kid(id: UUID(uuidString: "00000000-0000-0000-0000-00000000000b")!, name: "Sebastian", level: .middle)
    /// The parent, at their own practice.
    private static let me = Kid(id: UUID(uuidString: "00000000-0000-0000-0000-0000000000d0")!, name: "Me", level: .lower)

    /// Whose practice is on screen: Sebastian's until the kids have loaded.
    /// `--formulas-lower` and the like have it be at the Lower Level.
    static func using(_ store: ChatStore) -> Kid {
        if store.asParent { return me }
        if let kid = store.actingKid { return kid.id == oscar.id ? oscar : sebastian }
        return CommandLine.arguments.contains { $0.hasSuffix("-lower") } ? oscar : sebastian
    }

    /// Opens what's kept for them, made up the first time.
    static func open(_ kid: Kid) {
        FormulasStore.shared.openDemo(kid)
        TimesStore.shared.openDemo(kid)
        SectionStore.shared.openDemo(kid)
        ReadingStore.shared.openDemo(kid)
    }

    static var daysLeft: Int {
        max(0, Calendar.current.dateComponents([.day], from: DashboardDates.date(MathStore.day()), to: DashboardDates.date("2027-01-11")).day ?? 0)
    }
}
