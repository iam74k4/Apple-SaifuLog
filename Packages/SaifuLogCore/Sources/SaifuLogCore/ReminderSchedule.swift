import Foundation

/// 記録のリマインダーを出す時刻（時と分）。保存には 0 時からの分（21:00 なら 1260）を使う。
public struct ReminderTime: Hashable, Sendable {
    /// 既定の時刻（21:00。1 日の支払いが済んだ夜）。
    public static let `default` = ReminderTime(hour: 21, minute: 0)

    /// 0〜23。
    public let hour: Int
    /// 0〜59。
    public let minute: Int

    /// 時と分から作る。外の値は範囲の中に収める。
    public init(hour: Int, minute: Int) {
        self.hour = min(max(hour, 0), 23)
        self.minute = min(max(minute, 0), 59)
    }

    /// 保存した数（0 時からの分）から作る。1 日の外の数は既定の時刻にする（壊れた値で通知が出なくなるのを避ける）。
    public init(minutesFromMidnight: Int) {
        guard (0..<(24 * 60)).contains(minutesFromMidnight) else {
            self = .default
            return
        }
        self.init(hour: minutesFromMidnight / 60, minute: minutesFromMidnight % 60)
    }

    /// 保存に使う数（0 時からの分）。
    public var minutesFromMidnight: Int { hour * 60 + minute }
}

/// 記録のリマインダーをいつ出すか（docs/design.md §9 の記録のリマインダーの決め事）。
///
/// 毎日くり返す通知を 1 つ予約するのではなく、これからの数日分を 1 日ずつ予約する。くり返す通知は「今日はもう記録した」日だけを
/// 飛ばせず、アプリを開かなくなった後もずっと鳴り続けるため。1 日ずつなら、記録した日の分だけを外せ、開かないまま
/// `dayCount` 日たてば自然に止まる（使わなくなった人を追いかけない）。アプリを開くたびと記録のたびに予約し直す。
public enum ReminderSchedule {
    /// 先まで予約しておく日数。
    public static let dayCount = 7

    /// これから通知を出す日時（古い順）。
    /// - Parameters:
    ///   - now: いま。
    ///   - time: 通知を出す時刻。
    ///   - lastRecordedAt: いちばん新しく記録した日時（使った日ではなく、記録した日時）。今日なら、今日の分は出さない。
    ///   - calendar: 日を区切る暦（端末の暦と時間帯）。
    ///   - dayCount: 予約する日数。
    public static func fireDates(
        now: Date, time: ReminderTime, lastRecordedAt: Date?, calendar: Calendar, dayCount: Int = ReminderSchedule.dayCount
    ) -> [Date] {
        let recordedToday = lastRecordedAt.map { calendar.isDate($0, inSameDayAs: now) } ?? false
        let today = calendar.startOfDay(for: now)
        var dates: [Date] = []
        var offset = 0
        // 夏時間の切り替えでその時刻の無い日は、暦が近い時刻にずらす（その日の通知を抜かさない）。日を作れなかったときに
        // 日数がそろうよう、少し先まで見る。
        while dates.count < dayCount, offset < dayCount + 3 {
            defer { offset += 1 }
            guard let day = calendar.date(byAdding: .day, value: offset, to: today),
                  let date = calendar.date(bySettingHour: time.hour, minute: time.minute, second: 0, of: day),
                  calendar.isDate(date, inSameDayAs: day)
            else { continue }
            // 今日の分は、時刻がまだ先で、今日の記録が無いときだけ。
            if offset == 0, recordedToday || date <= now { continue }
            dates.append(date)
        }
        return dates
    }
}
