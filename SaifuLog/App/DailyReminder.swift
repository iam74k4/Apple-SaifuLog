import Foundation
import Observation
import os
import SaifuLogCore
import UserNotifications

/// 通知の許可の状態（`UNAuthorizationStatus` を、ここで要る 3 つにまとめたもの）。
enum ReminderAuthorization: Sendable {
    /// まだ聞いていない。
    case notDetermined
    /// 断られた（iPhone の設定でオフにした）。
    case denied
    /// 出せる。
    case authorized
}

/// 通知の予約先。テストでは、端末の通知に触れない代わりに差し替える。
protocol ReminderNotificationScheduling: Sendable {
    func authorization() async -> ReminderAuthorization
    /// 許可を求める（最初の 1 回だけ iOS が尋ねる）。許されたら true。
    func requestAuthorization() async -> Bool
    /// 記録のリマインダーの予約をすべて外し、`dates` の日時に予約し直す。出し終えて通知センターに残っている分も片づける。
    func replaceReminders(at dates: [DateComponents], title: String, body: String) async
}

/// 記録のリマインダー（設定の「記録のリマインダー」。docs/design.md §9）。アプリで 1 つ（`SaifuLogApp`）。
///
/// その日にまだ記録していないときだけ、決めた時刻に 1 回、端末の中の通知を出す。既定はオフ。通知は端末の中で予約するだけで、
/// サーバーも外への通信も無い。通知の文に家計の中身（金額・品目）は入れない（ロック画面に出るため）。
///
/// 予約はこれからの数日分を 1 日ずつ（`ReminderSchedule`）。ホームが出たとき・前面に戻ったとき・記録が変わったときに
/// `refresh` で予約し直し、今日もう記録していれば今日の分を外す。アプリを開かないまま日数がたつと、予約が尽きて止まる。
///
/// 設定は UserDefaults（`AppSettings`）に置く。App を作る時点では読まず（ロック中に裏で起こされると空の内容を覚えるため）、
/// 最初の `refresh` か設定の画面が出たときに読む（どちらも保存先を開いた後の前面の画面）。
@MainActor
@Observable
final class DailyReminder {
    private static let logger = Logger(subsystem: "com.iam74k4.SaifuLog", category: "reminder")

    /// オンにできなかった理由（アラートを出す）。
    enum Failure: Identifiable, Equatable {
        /// 通知が許可されていない（iPhone の設定でオフ、または尋ねられて断った）。
        case notAllowed

        var id: Self { self }
    }

    /// オンか。
    private(set) var isEnabled = false
    /// 通知を出す時刻。
    private(set) var time = ReminderTime.default
    /// オンにできなかった（アラートを出す）。
    var failure: Failure?
    /// 許可を確かめている途中（トグルを押せなくする）。
    private(set) var isChanging = false

    @ObservationIgnored private let defaults: UserDefaults
    @ObservationIgnored private let center: any ReminderNotificationScheduling
    @ObservationIgnored private let now: () -> Date
    @ObservationIgnored private var isLoaded = false
    /// 前に予約した日時。同じなら予約し直さない（記録のたびに呼ばれるため）。
    @ObservationIgnored private var lastScheduled: [DateComponents]?
    /// 予約の順番。許可を待つ間に次の予約が始まっていたら、古いほうは何もしない。
    @ObservationIgnored private var generation = 0

    init(
        defaults: UserDefaults = .standard,
        center: any ReminderNotificationScheduling = SystemReminderCenter(),
        now: @escaping () -> Date = { .now }
    ) {
        self.defaults = defaults
        self.center = center
        self.now = now
    }

    /// 設定を読む（最初の 1 回だけ）。設定の画面が出たときにも呼ぶ。
    func load() {
        guard !isLoaded else { return }
        isLoaded = true
        isEnabled = defaults.bool(for: AppSettings.dailyReminderEnabled)
        time = ReminderTime(minutesFromMidnight: defaults.integer(for: AppSettings.dailyReminderMinutes))
    }

    /// 予約し直す（ホームが出た・前面に戻った・日付が変わった・記録が変わった）。オフなら何もしない。
    /// - Parameters:
    ///   - calendar: 日を区切る暦（画面の暦）。
    ///   - lastRecordedAt: 利用者が自分で入れた、いちばん新しい記録の日時を読む（オンのときだけ呼ぶ）。
    func refresh(calendar: Calendar, lastRecordedAt: () -> Date?) async {
        load()
        guard isEnabled else { return }
        await schedule(lastRecordedAt: lastRecordedAt(), calendar: calendar)
    }

    /// 設定のトグルを押した。オンにするときは通知の許可を確かめ（まだなら iOS が尋ねる）、許されなければオフのまま知らせる。
    func setEnabled(_ enabled: Bool, lastRecordedAt: Date?, calendar: Calendar) async {
        load()
        guard enabled != isEnabled, !isChanging else { return }
        guard enabled else {
            isEnabled = false
            defaults.set(false, for: AppSettings.dailyReminderEnabled)
            await clear()
            return
        }
        isChanging = true
        defer { isChanging = false }
        var authorization = await center.authorization()
        if authorization == .notDetermined {
            authorization = await center.requestAuthorization() ? .authorized : .denied
        }
        guard authorization == .authorized else {
            failure = .notAllowed
            return
        }
        isEnabled = true
        defaults.set(true, for: AppSettings.dailyReminderEnabled)
        await schedule(lastRecordedAt: lastRecordedAt, calendar: calendar)
    }

    /// 設定で時刻を変えた。
    func setTime(_ time: ReminderTime, lastRecordedAt: Date?, calendar: Calendar) async {
        load()
        guard time != self.time else { return }
        self.time = time
        defaults.set(time.minutesFromMidnight, for: AppSettings.dailyReminderMinutes)
        guard isEnabled else { return }
        await schedule(lastRecordedAt: lastRecordedAt, calendar: calendar)
    }

    private func schedule(lastRecordedAt: Date?, calendar: Calendar) async {
        generation += 1
        let current = generation
        // iPhone の設定で通知をオフにされていたら、出せない。オンのままに見せず、オフに戻す（もう一度オンにすれば案内が出る）。
        guard await center.authorization() == .authorized else {
            guard current == generation else { return }
            Self.logger.info("通知が許可されていないので、記録のリマインダーをオフに戻しました")
            isEnabled = false
            defaults.set(false, for: AppSettings.dailyReminderEnabled)
            lastScheduled = nil
            return
        }
        guard current == generation, isEnabled else { return }
        let dates = ReminderSchedule.fireDates(now: now(), time: time, lastRecordedAt: lastRecordedAt, calendar: calendar)
            .map { calendar.dateComponents([.year, .month, .day, .hour, .minute], from: $0) }
        guard dates != lastScheduled else { return }
        lastScheduled = dates
        await center.replaceReminders(at: dates, title: Self.title, body: Self.body)
    }

    private func clear() async {
        generation += 1
        lastScheduled = nil
        await center.replaceReminders(at: [], title: "", body: "")
    }

    /// 通知の題。家計の中身（金額・品目）は入れない。
    static var title: String {
        String(localized: LocalizedStringResource(
            "今日の記録はありますか？", comment: "記録のリマインダーの通知の題。その日にまだ記録していないときに、決めた時刻に出す"
        ))
    }

    /// 通知の本文。
    static var body: String {
        String(localized: LocalizedStringResource(
            "使ったものを、ひとことで記録できます。", comment: "記録のリマインダーの通知の本文"
        ))
    }
}

/// 端末の通知（`UNUserNotificationCenter`）に予約する。
struct SystemReminderCenter: ReminderNotificationScheduling {
    /// 予約に付ける名前。日数ぶんの決まった名前にし、予約し直すときにまとめて外す。
    static let identifiers = (0..<ReminderSchedule.dayCount).map { "dailyReminder.\($0)" }

    func authorization() async -> ReminderAuthorization {
        switch await UNUserNotificationCenter.current().notificationSettings().authorizationStatus {
        case .notDetermined: .notDetermined
        case .denied: .denied
        default: .authorized
        }
    }

    func requestAuthorization() async -> Bool {
        (try? await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound])) ?? false
    }

    func replaceReminders(at dates: [DateComponents], title: String, body: String) async {
        let center = UNUserNotificationCenter.current()
        center.removePendingNotificationRequests(withIdentifiers: Self.identifiers)
        // 出し終えた分も片づける（アプリを開いたら、もう要らない）。
        center.removeDeliveredNotifications(withIdentifiers: Self.identifiers)
        for (identifier, date) in zip(Self.identifiers, dates) {
            let content = UNMutableNotificationContent()
            content.title = title
            content.body = body
            content.sound = .default
            let trigger = UNCalendarNotificationTrigger(dateMatching: date, repeats: false)
            // 予約できなくても記録は止めない（次に開いたときにまた予約する）。
            try? await center.add(UNNotificationRequest(identifier: identifier, content: content, trigger: trigger))
        }
    }
}

#if DEBUG
/// UI テストの予約先（DEBUG のビルドだけ）。いつも許可されていることにし、端末の通知には触れない（シミュレータで許可の
/// 問いかけを出さず、テストの後に通知を残さないため）。
struct InertReminderCenter: ReminderNotificationScheduling {
    func authorization() async -> ReminderAuthorization { .authorized }
    func requestAuthorization() async -> Bool { true }
    func replaceReminders(at dates: [DateComponents], title: String, body: String) async {}
}
#endif
