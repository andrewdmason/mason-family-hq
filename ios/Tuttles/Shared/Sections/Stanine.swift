import SwiftUI

// About what stanine a section would have earned on the real ISEE (Andrew,
// 2026-12-23). An estimate: ERB publishes how many right makes which scaled
// score, and the scaled scores a quarter, half and three quarters of the
// applicants to a grade came under, but not where each stanine starts. So the
// scaled score is placed between those three on a normal curve, which gets all
// four stanines of ERB's own sample report right (SectionTests).

struct Stanine: Hashable {
    let low: Int
    let high: Int

    var text: String { low == high ? "\(low)" : "\(low)–\(high)" }
    var spoken: String { low == high ? "\(low)" : "\(low) to \(high)" }

    /// Fewer questions than this say too little.
    static let fewest = 20

    /// From "What to Expect on the ISEE" (ERB, 2021; its norms are 2018–2019's): the scaled scores for
    /// none right and all right, and the quartiles of the applicants to the boys' grades, 6th for the
    /// Lower Level and 8th for the Middle.
    struct Norm {
        let none: Double, all: Double
        let quarter: Double, half: Double, threeQuarters: Double

        static func of(_ level: VocabLevel, _ kind: SectionKind) -> Norm? {
            switch (level, kind) {
            case (.lower, .verbal): .init(none: 769, all: 896, quarter: 836, half: 854, threeQuarters: 867)
            case (.lower, .quantitative): .init(none: 782, all: 897, quarter: 842, half: 859, threeQuarters: 874)
            case (.lower, .reading): .init(none: 776, all: 899, quarter: 827, half: 845, threeQuarters: 868)
            case (.lower, .math): .init(none: 797, all: 892, quarter: 848, half: 863, threeQuarters: 875)
            case (.middle, .verbal): .init(none: 791, all: 906, quarter: 850, half: 870, threeQuarters: 883)
            case (.middle, .quantitative): .init(none: 809, all: 917, quarter: 859, half: 875, threeQuarters: 892)
            case (.middle, .reading): .init(none: 779, all: 907, quarter: 851, half: 872, threeQuarters: 886)
            case (.middle, .math): .init(none: 820, all: 922, quarter: 864, half: 879, threeQuarters: 895)
            // The grown-ups' Vocab, which has no ISEE.
            case (.adult, _): nil
            }
        }

        /// The stanine a scaled score comes to, before rounding: 5 is the middle, and each is half a standard deviation.
        func exact(_ scaled: Double) -> Double {
            let side = scaled >= half ? threeQuarters - half : half - quarter
            return 5 + 2 * 0.6745 * (scaled - half) / side
        }
    }

    /// Nil when there are too few questions for it to mean anything.
    init?(_ level: VocabLevel, _ kind: SectionKind, right: Int, of total: Int) {
        guard total >= Self.fewest, let norm = Norm.of(level, kind) else { return nil }
        // ERB's tables climb by the same step for each one right, to within 3 points.
        let exact = min(9, max(1, norm.exact(norm.none + (norm.all - norm.none) * Double(right) / Double(total))))
        let near = exact.rounded()
        // Close to one, that one; between two, both.
        var low = Int(near), high = Int(near)
        if abs(exact - near) > 0.25 { low = Int(exact.rounded(.down)); high = Int(exact.rounded(.up)) }
        // (Three quartiles can't say how rare every one right is. It's the best there is.)
        if right == total { low = max(8, low); high = 9 }
        self.low = low
        self.high = high
    }
}

extension SectionResult {
    /// On what was right when time ran out: the real test stops there.
    var stanine: Stanine? { Stanine(level, kind, right: inTime, of: total) }
}
