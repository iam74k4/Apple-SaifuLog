import Foundation
import Testing
@testable import SaifuLogCore

@Suite("記録のリマインダー")
struct ReminderScheduleTests {
    static let nine = ReminderTime(hour: 21, minute: 0)

    @Test("時刻は 0 時からの分で保存でき、壊れた数は既定の時刻にする")
    func time() {
        #expect(ReminderTime.default.minutesFromMidnight == 21 * 60)
        #expect(ReminderTime(minutesFromMidnight: 8 * 60 + 5) == ReminderTime(hour: 8, minute: 5))
        #expect(ReminderTime(minutesFromMidnight: -1) == .default)
        #expect(ReminderTime(minutesFromMidnight: 24 * 60) == .default)
        #expect(ReminderTime(hour: 30, minute: 99) == ReminderTime(hour: 23, minute: 59))
    }

    @Test("今日の記録が無く、時刻がまだ先なら、今日から 7 日分を出す")
    func startsToday() {
        // 9/28 12:00。
        let dates = ReminderSchedule.fireDates(now: Fixture.now, time: Self.nine, lastRecordedAt: nil, calendar: Fixture.calendar)

        #expect(dates.count == 7)
        #expect(dates.first == Fixture.date(2026, 9, 28, hour: 21))
        // 月をまたいでも 1 日ずつ。
        #expect(dates.last == Fixture.date(2026, 10, 4, hour: 21))
    }

    @Test("今日すでに記録していれば、今日の分は出さず、明日から")
    func skipsTodayWhenRecorded() {
        let dates = ReminderSchedule.fireDates(
            now: Fixture.now, time: Self.nine, lastRecordedAt: Fixture.date(2026, 9, 28, hour: 8), calendar: Fixture.calendar
        )

        #expect(dates.count == 7)
        #expect(dates.first == Fixture.date(2026, 9, 29, hour: 21))
    }

    @Test("昨日の記録では、今日の分を止めない")
    func yesterdayRecordDoesNotSkipToday() {
        let dates = ReminderSchedule.fireDates(
            now: Fixture.now, time: Self.nine, lastRecordedAt: Fixture.date(2026, 9, 27, hour: 23, minute: 59),
            calendar: Fixture.calendar
        )

        #expect(dates.first == Fixture.date(2026, 9, 28, hour: 21))
    }

    @Test("今日の時刻を過ぎていれば（ちょうども）、明日から")
    func skipsTodayAfterTime() {
        let atNine = Fixture.date(2026, 9, 28, hour: 21)
        let dates = ReminderSchedule.fireDates(now: atNine, time: Self.nine, lastRecordedAt: nil, calendar: Fixture.calendar)

        #expect(dates.first == Fixture.date(2026, 9, 29, hour: 21))
        #expect(dates.count == 7)
    }

    @Test("日は暦の時間帯で区切る")
    func usesCalendarTimeZone() {
        // 日本時間の 9/28 12:00 は、ニューヨークでは 9/27 23:00。ニューヨークの 21:00 は過ぎているので 9/28 から。
        let newYork = Fixture.calendar(firstWeekday: 1, timeZone: "America/New_York")
        let dates = ReminderSchedule.fireDates(now: Fixture.now, time: Self.nine, lastRecordedAt: nil, calendar: newYork)

        let first = newYork.dateComponents([.month, .day, .hour], from: dates[0])
        #expect(first.month == 9)
        #expect(first.day == 28)
        #expect(first.hour == 21)
    }

    @Test("夏時間でその時刻の無い日も抜かさず、1 日に 1 回ずつ出す")
    func keepsOnePerDayAcrossDaylightSaving() {
        // ニューヨークは 2027-03-14 の 2:00 が 3:00 に飛ぶ（2:30 は無い。暦は 3:00 にずらす）。
        let newYork = Fixture.calendar(firstWeekday: 1, timeZone: "America/New_York")
        let now = newYork.date(from: DateComponents(year: 2027, month: 3, day: 13, hour: 12))!
        let dates = ReminderSchedule.fireDates(
            now: now, time: ReminderTime(hour: 2, minute: 30), lastRecordedAt: nil, calendar: newYork
        )

        #expect(dates.count == 7)
        // 古い順で、3/14 から 3/20 まで 1 日に 1 回ずつ。
        #expect(dates == dates.sorted())
        #expect(dates.map { newYork.component(.day, from: $0) } == Array(14...20))
        #expect(newYork.component(.hour, from: dates[0]) == 3)
        #expect(newYork.dateComponents([.hour, .minute], from: dates[1]) == DateComponents(hour: 2, minute: 30))
    }
}
