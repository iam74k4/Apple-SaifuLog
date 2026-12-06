import Foundation
import SwiftUI

/// アプリ自身の設定（UserDefaults）の 1 項目。キーと既定値を組にして持つ。
///
/// キーの文字列を画面ごとに書くと、綴りの違いで別の設定として読み書きしたり、既定値が画面ごとに
/// 食い違ったりするため、`AppSettings` に並べたものだけを使う。
struct AppSetting<Value: Sendable>: Sendable {
    /// 保存に使うキー。一度出したら変えないこと（変えると、利用者の設定が既定値に戻る）。
    let key: String
    let defaultValue: Value
}

/// アプリ自身の設定の一覧。
///
/// 保存先は `UserDefaults.standard`（このアプリ専用の領域）だけにする。プライバシーマニフェスト
/// （PrivacyInfo.xcprivacy）に書いた UserDefaults の利用理由 CA92.1（アプリ自身だけが読み書きする）は、
/// この使い方に限られるため。App Group の共有の領域（ウィジェットなどと共有する）に置くなら、先に
/// マニフェストへ理由 1C8F.1 を足し、PRIVACY.md も見直す。
/// 家計の記録そのもの（金額やメモ）はここに置かない。SwiftData の保存先に置き、データ保護を効かせる。
enum AppSettings {
    /// 初回の案内（ようこそ）を終えたか。
    /// 案内を出す前の版から使っていて記録がある端末は、案内を出さずに true にする（`OnboardingModel.needsOnboarding`）。
    static let hasCompletedOnboarding = AppSetting(key: "hasCompletedOnboarding", defaultValue: false)
    /// iCloud と同期するか（設定の「iCloud で同期」）。この版より前の置き場所。いまは `LaunchSettingsStore` のファイルに置き、
    /// ファイルがまだ無いときに値を移すためだけに読む（UserDefaults は、ロック中に裏で起こされると読めず、空の内容を覚えて
    /// しまうため）。
    static let iCloudSyncEnabled = AppSetting(key: "iCloudSyncEnabled", defaultValue: false)
    /// アプリのロック（設定の「Face ID でロック」）がオンか。この版より前の置き場所。いまは `LaunchSettingsStore` のファイルに
    /// 置き、ファイルがまだ無いときに値を移すためだけに読む（`iCloudSyncEnabled` と同じ理由）。
    static let appLockEnabled = AppSetting(key: "appLock.enabled", defaultValue: false)
    /// 記録の返事の下に、チャットでの直し方のヒントを出した回数（`ReplyHints`）。
    static let correctionHintShownCount = AppSetting(key: "replyHint.correction.shownCount", defaultValue: 0)
    /// チャットか直す画面で一度でも記録を直したか（直し方を知っているので、もうヒントを出さない）。
    static let hasCorrectedEntry = AppSetting(key: "replyHint.correction.done", defaultValue: false)
    /// 記録のリマインダー（設定の「記録のリマインダー」）がオンか。既定はオフ（利用者がオンにしたときだけ通知する）。
    /// ここ（UserDefaults）に置いてよいのは、読むのが前面の画面（ホームと設定）からだけのため（`DailyReminder`）。
    static let dailyReminderEnabled = AppSetting(key: "dailyReminder.enabled", defaultValue: false)
    /// 記録のリマインダーを出す時刻（0 時からの分。`ReminderTime`）。既定は 21:00。
    static let dailyReminderMinutes = AppSetting(key: "dailyReminder.minutes", defaultValue: 21 * 60)
    /// 記録の返事の下に、記録のリマインダーの案内を出したか（1 回だけ出す。`ReplyHints`）。
    static let reminderHintShown = AppSetting(key: "replyHint.reminder.shown", defaultValue: false)

    /// すべての設定のキー。重なりが無いことをテストで確かめる。
    ///
    /// 前の版の「週の始まり」のキー（"weekStart"）は使わない（週の始まりは端末の設定に合わせるようにした。前の版で選んだ値が
    /// 端末に残っているので、別の設定に使い回すと読み違える）。カレンダーのヒントのキー（"replyHint.calendar.shownCount"・
    /// "replyHint.calendar.done"）も同じく使わない（カレンダーを月の画面に移し、ヒントをやめた）。
    static var allKeys: [String] {
        [
            hasCompletedOnboarding.key, iCloudSyncEnabled.key, appLockEnabled.key,
            correctionHintShownCount.key, hasCorrectedEntry.key,
            dailyReminderEnabled.key, dailyReminderMinutes.key, reminderHintShown.key,
        ]
    }
}

extension AppStorage where Value == Bool {
    /// 画面から設定を読み書きする。`@AppStorage(AppSettings.hasCompletedOnboarding) private var hasCompletedOnboarding`
    init(_ setting: AppSetting<Bool>, store: UserDefaults? = nil) {
        self.init(wrappedValue: setting.defaultValue, setting.key, store: store)
    }
}

extension UserDefaults {
    /// 画面の外（保存先を開くときなど）から設定を読む。まだ書いていなければ既定値。
    func bool(for setting: AppSetting<Bool>) -> Bool {
        object(forKey: setting.key) as? Bool ?? setting.defaultValue
    }

    func set(_ value: Bool, for setting: AppSetting<Bool>) {
        set(value, forKey: setting.key)
    }

    func integer(for setting: AppSetting<Int>) -> Int {
        object(forKey: setting.key) as? Int ?? setting.defaultValue
    }

    func set(_ value: Int, for setting: AppSetting<Int>) {
        set(value, forKey: setting.key)
    }
}
