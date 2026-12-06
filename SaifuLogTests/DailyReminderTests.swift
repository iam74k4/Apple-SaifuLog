import Foundation
import SaifuLogCore
import Testing
@testable import SaifuLog

/// 記録のリマインダー（`DailyReminder`）。オンとオフ・通知の許可・予約する日時を、端末の通知に触れない予約先
/// （`StubCenter`）で確かめる。通知が実際に出るところはシミュレータのテストでは確かめない。
@MainActor
struct DailyReminderTests {
    /// 結果を決めた予約先。予約し直された日時を残す。
    final class StubCenter: ReminderNotificationScheduling, @unchecked Sendable {
        var status: ReminderAuthorization = .authorized
        /// 許可を求められたときの答え。
        var grants = true
        private(set) var requestCount = 0
        /// 予約し直された回ごとの日時。
        private(set) var replacements: [[DateComponents]] = []
        private(set) var lastTitle = ""
        private(set) var lastBody = ""

        func authorization() async -> ReminderAuthorization { status }

        func requestAuthorization() async -> Bool {
            requestCount += 1
            status = grants ? .authorized : .denied
            return grants
        }

        func replaceReminders(at dates: [DateComponents], title: String, body: String) async {
            replacements.append(dates)
            lastTitle = title
            lastBody = body
        }
    }

    @MainActor
    final class Fixture {
        let suiteName = "DailyReminderTests.\(UUID().uuidString)"
        let defaults: UserDefaults
        let center = StubCenter()
        var now = TestSupport.now
        private(set) var reminder: DailyReminder!

        init() throws {
            defaults = try #require(UserDefaults(suiteName: suiteName))
            reminder = makeReminder()
        }

        deinit {
            UserDefaults.standard.removePersistentDomain(forName: suiteName)
        }

        /// 同じ設定の領域と予約先で、新しく作る（アプリを起動し直したとき）。
        func makeReminder() -> DailyReminder {
            DailyReminder(defaults: defaults, center: center, now: { [unowned self] in now })
        }

        func enable(lastRecordedAt: Date? = nil) async {
            await reminder.setEnabled(true, lastRecordedAt: lastRecordedAt, calendar: TestSupport.calendar)
        }

        /// 予約し直された日（最後の回）。
        var scheduledDays: [Int] { center.replacements.last?.compactMap(\.day) ?? [] }
    }

    @Test("既定はオフで、オフの間は通知の許可も予約も触らない")
    func offByDefault() async throws {
        let fixture = try Fixture()
        var asked = false

        await fixture.reminder.refresh(calendar: TestSupport.calendar) {
            asked = true
            return nil
        }

        #expect(!fixture.reminder.isEnabled)
        #expect(fixture.reminder.time == .default)
        #expect(fixture.center.replacements.isEmpty)
        #expect(fixture.center.requestCount == 0)
        // オフなら、記録を読みにも行かない。
        #expect(!asked)
    }

    @Test("オンにすると許可を求め、今日から 7 日分を 21:00 に予約する")
    func enablingSchedulesSevenDays() async throws {
        let fixture = try Fixture()
        fixture.center.status = .notDetermined

        await fixture.enable()

        #expect(fixture.reminder.isEnabled)
        #expect(fixture.center.requestCount == 1)
        #expect(fixture.defaults.bool(for: AppSettings.dailyReminderEnabled))
        // いまは 9/28 12:00。
        #expect(fixture.scheduledDays == [28, 29, 30, 1, 2, 3, 4])
        #expect(fixture.center.replacements.last?.allSatisfy { $0.hour == 21 && $0.minute == 0 } == true)
        // 通知の文に数字（金額）を入れない。
        #expect(!fixture.center.lastTitle.isEmpty)
        let text = fixture.center.lastTitle + fixture.center.lastBody
        let hasDigit = text.contains { $0.isNumber }
        #expect(!hasDigit)
    }

    @Test("許可を断られたら、オフのまま知らせる")
    func deniedKeepsOff() async throws {
        let fixture = try Fixture()
        fixture.center.status = .notDetermined
        fixture.center.grants = false

        await fixture.enable()

        #expect(!fixture.reminder.isEnabled)
        #expect(fixture.reminder.failure == .notAllowed)
        #expect(!fixture.defaults.bool(for: AppSettings.dailyReminderEnabled))
        #expect(fixture.center.replacements.isEmpty)
    }

    @Test("iPhone の設定で通知をオフにしてあれば、許可を求めずに知らせる")
    func alreadyDeniedDoesNotAsk() async throws {
        let fixture = try Fixture()
        fixture.center.status = .denied

        await fixture.enable()

        #expect(fixture.center.requestCount == 0)
        #expect(fixture.reminder.failure == .notAllowed)
        #expect(!fixture.reminder.isEnabled)
    }

    @Test("今日記録したら今日の分を外し、取り消したら戻す")
    func recordingTodayRemovesTodaysReminder() async throws {
        let fixture = try Fixture()
        await fixture.enable()
        #expect(fixture.scheduledDays.first == 28)

        await fixture.reminder.refresh(calendar: TestSupport.calendar) { TestSupport.date(2026, 9, 28, hour: 11) }
        #expect(fixture.scheduledDays == [29, 30, 1, 2, 3, 4, 5])

        // 取り消して、いちばん新しい記録が昨日になった。
        await fixture.reminder.refresh(calendar: TestSupport.calendar) { TestSupport.date(2026, 9, 27, hour: 20) }
        #expect(fixture.scheduledDays.first == 28)
    }

    @Test("予約が前と同じなら、予約し直さない")
    func skipsUnchangedSchedule() async throws {
        let fixture = try Fixture()
        await fixture.enable()
        let count = fixture.center.replacements.count

        await fixture.reminder.refresh(calendar: TestSupport.calendar) { nil }
        await fixture.reminder.refresh(calendar: TestSupport.calendar) { nil }

        #expect(fixture.center.replacements.count == count)
    }

    @Test("時刻を変えると覚え、その時刻で予約し直す")
    func changingTimeReschedules() async throws {
        let fixture = try Fixture()
        await fixture.enable()

        await fixture.reminder.setTime(ReminderTime(hour: 8, minute: 30), lastRecordedAt: nil, calendar: TestSupport.calendar)

        #expect(fixture.defaults.integer(for: AppSettings.dailyReminderMinutes) == 8 * 60 + 30)
        // 8:30 はもう過ぎている（いまは 12:00）ので、明日から。
        #expect(fixture.scheduledDays.first == 29)
        #expect(fixture.center.replacements.last?.allSatisfy { $0.hour == 8 && $0.minute == 30 } == true)
    }

    @Test("オフにすると、予約をすべて外す")
    func disablingClears() async throws {
        let fixture = try Fixture()
        await fixture.enable()

        await fixture.reminder.setEnabled(false, lastRecordedAt: nil, calendar: TestSupport.calendar)

        #expect(!fixture.reminder.isEnabled)
        #expect(!fixture.defaults.bool(for: AppSettings.dailyReminderEnabled))
        #expect(fixture.center.replacements.last == [])
    }

    @Test("起動し直しても、オンと時刻を覚えていて、最初の予約し直しで予約する")
    func remembersAcrossLaunches() async throws {
        let fixture = try Fixture()
        await fixture.enable()
        await fixture.reminder.setTime(ReminderTime(hour: 22, minute: 15), lastRecordedAt: nil, calendar: TestSupport.calendar)

        let relaunched = fixture.makeReminder()
        // 作っただけでは設定を読まない（App を作る時点で UserDefaults を読まないため）。
        #expect(!relaunched.isEnabled)

        await relaunched.refresh(calendar: TestSupport.calendar) { nil }

        #expect(relaunched.isEnabled)
        #expect(relaunched.time == ReminderTime(hour: 22, minute: 15))
        #expect(fixture.center.replacements.last?.first?.hour == 22)
    }

    @Test("オンの後で iPhone の設定の通知をオフにされたら、オフに戻す")
    func revokedPermissionTurnsOff() async throws {
        let fixture = try Fixture()
        await fixture.enable()
        fixture.center.status = .denied
        fixture.now = TestSupport.date(2026, 9, 29, hour: 9)

        await fixture.reminder.refresh(calendar: TestSupport.calendar) { nil }

        #expect(!fixture.reminder.isEnabled)
        #expect(!fixture.defaults.bool(for: AppSettings.dailyReminderEnabled))
    }

    @Test("いちばん新しい記録の日時は、自分で入れた記録だけを数える（くり返しの記録と読み込んだ記録は数えない）")
    func lastTypedAtIgnoresAutomaticRecords() throws {
        let context = try TestSupport.makeContext()
        let store = EntryStore(context: context)
        #expect(store.lastTypedAt() == nil)

        func entry(_ source: EntrySource, createdAt: Date) -> Entry {
            Entry(
                amount: 500, isIncome: false, category: .food, memo: "x", spentAt: createdAt, createdAt: createdAt,
                source: source, originalText: ""
            )
        }
        let typed = TestSupport.date(2026, 9, 26, hour: 9)
        try store.insert([
            entry(.text, createdAt: TestSupport.date(2026, 9, 25, hour: 9)),
            entry(.receipt, createdAt: typed),
            entry(.recurring, createdAt: TestSupport.date(2026, 9, 28, hour: 9)),
            entry(.imported, createdAt: TestSupport.date(2026, 9, 28, hour: 10)),
        ])

        #expect(store.lastTypedAt() == typed)
    }
}
