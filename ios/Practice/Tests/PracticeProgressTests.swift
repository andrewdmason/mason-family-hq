import Foundation
import Testing
@testable import Practice

@Suite struct Progress {
    private func day(_ date: String, minutes: Int) -> PracticedDay {
        PracticedDay(date: date, seconds: minutes * 60)
    }

    @Test func weeksStartOnMonday() {
        let monday = PracticeDay.parse("2026-11-09")
        #expect(PracticeProgress.weekStart("2026-11-09") == monday)
        #expect(PracticeProgress.weekStart("2026-11-12") == monday)
        #expect(PracticeProgress.weekStart("2026-11-15") == monday)
        #expect(PracticeProgress.weekStart("2026-11-16") != monday)
    }

    /// The same practice as the check made of the website's chart.
    @Test func addsUpWeekByWeekThroughThisOneWithQuietWeeksFlat() {
        let weeks = PracticeProgress.weeks(
            [day("2026-12-02", minutes: 60), day("2026-11-10", minutes: 60), day("2026-11-25", minutes: 120)],
            today: "2026-12-12"
        )
        #expect(weeks.map { PracticeProgress.label($0.start) } == ["Nov 9", "Nov 16", "Nov 23", "Nov 30", "Dec 7"])
        #expect(weeks.map(\.seconds) == [3600, 0, 7200, 3600, 0])
        #expect(weeks.map(\.totalHours) == [1, 1, 3, 4, 4])
    }

    @Test func entriesInTheSameWeekAddTogether() {
        let weeks = PracticeProgress.weeks([day("2026-12-07", minutes: 10), day("2026-12-07", minutes: 5), day("2026-12-13", minutes: 20)], today: "2026-12-13")
        #expect(weeks.map(\.seconds) == [35 * 60])
    }

    /// The daily entries no practice went into don't start the chart early.
    @Test func entriesWithoutPracticeDontCount() {
        #expect(PracticeProgress.weeks([day("2026-10-01", minutes: 0)], today: "2026-12-12").isEmpty)
        #expect(PracticeProgress.weeks([day("2026-10-01", minutes: 0), day("2026-12-08", minutes: 5)], today: "2026-12-12").count == 1)
    }

    /// Across the year's end and both clock changes, a week never goes missing.
    @Test func aLongRunHasEveryWeek() {
        let weeks = PracticeProgress.weeks([day("2026-01-05", minutes: 30)], today: "2027-01-04")
        #expect(weeks.count == 53)
        #expect(weeks.last?.totalSeconds == 1800)
    }

    @Test func labelsAtMostFourWeeks() {
        for count in [1, 3, 4, 5, 9, 53] {
            let weeks = (0..<count).map { PracticeWeek(start: Date(timeIntervalSince1970: Double($0) * 7 * 86_400), seconds: 0, totalSeconds: 0) }
            let labels = PracticeProgress.labelled(weeks)
            #expect(labels.count <= 4 && labels.first == weeks[0].start)
        }
    }
}
