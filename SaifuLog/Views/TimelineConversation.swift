import SaifuLogCore
import SwiftData
import SwiftUI

// ホームのタイムラインの会話の部品。送った文を自分の吹き出し（右寄せ・灰色の塗り）に、アプリの返事をカード（左寄せ・面の色）に
// 出し、日が替わるところに日付の見出しを置く（docs/design.md §2・§9）。
//
// タイムラインは行をすべて測る（`HomeView` の `TimelineScrollView`）ので、行ごとの部品は HStack・ViewThatFits の測り直しを
// 避けて組む（右寄せ・左寄せは幅いっぱいの枠の端に置き、行の並べ方は同じ形に置く Layout にする）。

// MARK: - 送信

/// タイムラインの 1 回の送信（送った文と、そこから記録したもの）。記録からその場で組み立て、保存しない（コアの `TimelineSend`）。
struct EntrySend: Identifiable {
    /// 送信の ID（送信のいちばん古い記録の ID）。
    let id: PersistentIdentifier
    /// 記録したもの（書いた順）。空にはならない。
    let entries: [Entry]
    /// 送った文（レシートは「レシート: 店名 合計 ¥…」の要約）。
    let originalText: String
    /// どこから送ったか（ひとこと入力・声・レシート）。
    let source: EntrySource
    /// 送った日時（いちばん古い記録の記録した日時）。タイムラインの並びと日付の見出しに使う。
    let sentAt: Date

    /// 記録した日時の古い順に並べた記録を、送信ごとにまとめる（古い順）。
    ///
    /// まとめるのに読んだ値（送った文・入力元・記録した日時）はそのまま持つ（描くたびに記録から読み直さない。どれも直しても
    /// 変わらない値）。
    static func sends(from entries: [Entry]) -> [EntrySend] {
        let records = entries.map {
            TimelineSend.Record(id: $0.persistentModelID, originalText: $0.originalText, source: $0.source, createdAt: $0.createdAt)
        }
        return TimelineSend.groupRanges(of: records).map { range in
            let first = records[range.lowerBound]
            return EntrySend(
                id: first.id, entries: Array(entries[range]), originalText: first.originalText, source: first.source,
                sentAt: first.createdAt
            )
        }
    }
}

// MARK: - 自分の吹き出し

/// 自分が送ったもの（送った文・質問）の吹き出し。右に寄せ、灰色の面（`Theme.userBubble`）に墨の文字で出す。左に寄せる返事の
/// 吹き出し（空色。`replyBubbleSurface`）とは、寄せる側と色で見分ける。前の配色の山吹で塗っていた時期もあったが、送るたびに山吹の大きな塊が並んで、
/// 送信ボタンや予算の進捗バーより目立ったため、灰色にした（デザイン案の質問の画面と同じ考え方）。押せるものではない。
struct UserMessageBubble: View {
    let text: String
    /// 文の前に添える記号（声で入れた文のマイク・レシートの印）。nil なら添えない。
    var symbol: String?
    /// VoiceOver が読む文（「送った文: …」「質問: …」）。
    let accessibilityLabel: Text

    var body: some View {
        content
            .foregroundStyle(Theme.ink)
            // 折り返すときも各行を吹き出しの右の端にそろえる（右寄せで出しているため）。
            .multilineTextAlignment(.trailing)
            .padding(EdgeInsets(top: 10, leading: 14, bottom: 10, trailing: 14))
            .background(Theme.userBubble, in: Self.shape)
            .trailingMessage()
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(accessibilityLabel)
    }

    /// 吹き出しの形。右上の角だけを小さくして、自分の側（右）から出た吹き出しに見せる（返事の吹き出しは左上。チャットのアプリの
    /// ように、話した側の上の角をとがらせる。前は右下で、返事はとがった角の無いカードだった）。
    static var shape: UnevenRoundedRectangle {
        UnevenRoundedRectangle(topLeadingRadius: 18, bottomLeadingRadius: 18, bottomTrailingRadius: 18, topTrailingRadius: 6)
    }

    @ViewBuilder
    private var content: some View {
        if let symbol {
            // 記号のある吹き出し（声・レシート）は少ないので、HStack で並べる。
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Image(systemName: symbol)
                    .font(.footnote.weight(.semibold))
                Text(verbatim: text)
            }
        } else {
            Text(verbatim: text)
        }
    }
}

/// 送信の吹き出し（送った文を、打ったとおりに）。声で入れた文にはマイクを、レシートには印を添える（レシートの要約は
/// 「レシート: 店名 合計 ¥…」なので、語は繰り返さない）。
struct SentTextBubble: View {
    let send: EntrySend

    var body: some View {
        UserMessageBubble(text: send.originalText, symbol: Self.symbol(for: send.source), accessibilityLabel: accessibilityLabel)
    }

    /// 文の前に添える記号（入力元ごと）。読み取っている間の吹き出し（`PendingRecordView`）も同じものを添える。
    static func symbol(for source: EntrySource) -> String? {
        switch source {
        // 前の版の Apple Pay の支払いの記録は、ふつうの記録と同じに出す（打った文が無いので、ふつうは吹き出しを出さない）。
        case .text, .wallet: nil
        case .voice: "mic.fill"
        case .receipt: "receipt"
        // CSV から読み込んだ記録の送った文（元は打った文かレシートの要約）。読み込んだものと分かるようにする。
        case .imported: "square.and.arrow.down"
        // くり返しの記録は打った文が無いので、ふつうは吹き出しを出さない（元の文が空）。
        case .recurring: "arrow.triangle.2.circlepath"
        }
    }

    /// レシートの要約は「レシート: …」と名乗っているので、そのまま読む。送った文は、質問の吹き出しの「質問: …」と同じ形で読む。
    private var accessibilityLabel: Text {
        send.source == .receipt ? Text(verbatim: send.originalText) : Text("送った文: \(send.originalText)")
    }
}

/// 記録として送り、読み取っている間の、送った文の吹き出しと返事のカード（「読み取っています…」。`HomeModel.pendingRecord`）。
///
/// 読み取りは AI だと 1 秒以上かかることがある。その間に何も出ないと、送った文が入力欄から消えただけに見え、送れたのか
/// 分からないため（質問の「計算しています…」と同じ形）。読み取りが終わったら、記録した送信（`SentTextBubble` と
/// `RecordedReplyCard`）に替わる。吹き出しと返事の間は、記録した送信（別々の行）と同じくタイムラインの行どうしの間（12pt）にする。
struct PendingRecordView: View {
    let pending: HomeModel.PendingRecord

    var body: some View {
        VStack(spacing: 12) {
            UserMessageBubble(
                text: pending.text, symbol: SentTextBubble.symbol(for: pending.source),
                accessibilityLabel: Text("送った文: \(pending.text)")
            )
            HStack(spacing: 8) {
                ProgressView()
                    .accessibilityHidden(true)
                Text("読み取っています…")
                    .foregroundStyle(Theme.inkSecondary)
            }
            .accessibilityElement(children: .combine)
            .replyBubbleSurface()
            .leadingReply()
        }
    }
}

// MARK: - アプリの返事

/// 送信へのアプリの返事（記録したもの）のカード。左に寄せる（右の自分の吹き出しと見分けるため）。質問の回答カードと
/// 同じ見た目（`replyBubbleSurface`）。
///
/// 直前の送信とくり返しの記録には、見出しに「記録しました」（2 件以上なら件数も）を出し、直前の送信なら右に「取り消す」を出す。「取り消す」は時間では
/// 引っ込めない（次の文を送る・取り消す・その記録を直す・記録先を切り替える・開き直すまで。`HomeModel.canUndo`）。記録ごとに
/// 1 行（`RecordedReplyRow`）を並べ、行を押すと ⑥ 直すを開く。割り勘などの説明の文は、その記録の行の下に添える（`RecordedReplyRow`）。
/// 直前の送信の返事には、最後に今月の状況の一行（`ReplyStatusLine`）を添える（「取り消す」と同じ間だけ）。
///
/// 記録ごとの縦の並びにしてあるので、あとで記録ごとの選択肢（カテゴリを選ぶボタンなど）を行の下に足せる。
struct RecordedReplyCard: View {
    let send: EntrySend
    /// 今日。日付に年を添えるかの基準と、今月の状況の一行の「今月」にする。
    let today: Date
    /// 「取り消す」を出すか（直前の送信で、まだ取り消せるとき）。
    let canUndo: Bool
    /// 今月の状況の一行を出すか。直前の送信の返事で、「取り消す」を出している間（`canUndo` と同じ値を渡す。見出しの高さを
    /// 確かめるテストで分けられるように、別に受け取る）。
    var showsStatus = false
    /// カテゴリを聞き返している記録（`HomeModel.categoryQuestionIDs`）。その記録の行の下にカテゴリのボタンを出す。
    var askingCategory: Set<PersistentIdentifier> = []
    /// 返事の下に出すヒント（直前の送信だけ。`HomeModel.replyHint`）。無ければ出さない。
    var hint: ReplyHints.Hint?
    let undo: () -> Void
    let edit: (Entry) -> Void
    /// 削除を求める（確認は呼び出し側で出す）。
    let requestDelete: (Entry) -> Void
    /// 聞き返したカテゴリを選ぶ（「その他のまま」は `.other`）。
    var chooseCategory: (Entry, EntryCategory) -> Void = { _, _ in }
    /// 聞き返した記録のために、カテゴリを作る画面を開く（作ったらその記録のカテゴリにする）。
    var createCategory: (Entry) -> Void = { _ in }
    /// その記録の中身で、くり返しの記録を作る画面を開く（長押しの「毎月くり返す」）。
    var makeRecurring: (Entry) -> Void = { _ in }

    @Environment(\.calendar) private var calendar

    /// 見出し（「記録しました」）を出すか。直前の送信と、くり返しの記録（上に送った文の吹き出しが無いので、何の返事かを示す）
    /// だけに出す。前は過去の返事のすべてに出していて、同じ見出しが会話に並び、記録の行が埋もれたため。
    private var showsHeader: Bool {
        showsStatus || canUndo || send.source == .recurring
    }

    var body: some View {
        LeadingStack(spacing: 2) {
            if showsHeader {
                RecordedReplyHeader(count: send.entries.count, source: send.source, undo: canUndo ? undo : nil)
            }
            // たいていの送信は 1 件なので、1 件のときは行を並べる入れ物（`LeadingStack`・ForEach）を挟まない（行はすべて測るため）。
            // 記録ごとの一言や選択肢を足すときは、行の下（ここと ForEach の中）に並べる。
            if send.entries.count == 1 {
                row(send.entries[0])
            } else {
                LeadingStack(spacing: 12) {
                    ForEach(send.entries) { entry in
                        row(entry)
                    }
                }
            }
            if showsStatus {
                ReplyStatusLine(today: today, calendar: calendar, entries: send.entries)
            }
            if let hint {
                ReplyHintLine(hint: hint)
                    .padding(.top, 10)
            }
        }
        // 見出しは 44pt の高さの真ん中に文字があるので、上の余白を詰めて、下の余白とつり合わせる。
        .replyBubbleSurface(topPadding: showsHeader ? 0 : 10)
        .leadingReply()
    }

    /// 記録 1 件の行。カテゴリを聞き返している記録は、行の下に聞き返しを添える（聞き返すのは直前の送信だけなので、たいていの
    /// 行は入れ物を挟まない。行はすべて測るため）。
    @ViewBuilder
    private func row(_ entry: Entry) -> some View {
        let recorded = RecordedReplyRow(
            entry: entry, sentAt: send.sentAt, today: today, edit: { edit(entry) }, requestDelete: { requestDelete(entry) },
            // くり返しの記録から記録したものは、もうくり返しているので出さない。
            makeRecurring: entry.source == .recurring ? nil : { makeRecurring(entry) }
        )
        if askingCategory.contains(entry.persistentModelID) {
            LeadingStack(spacing: 10) {
                recorded
                CategoryQuestionView(entry: entry, choose: { chooseCategory(entry, $0) }, create: { createCategory(entry) })
            }
        } else {
            recorded
        }
    }
}

/// 返事の行の下の、カテゴリの聞き返し（「その他」になり、品目が辞書にも覚えにも当たらない支出。`CategoryMemory.asksCategory`）。
///
/// 選んだカテゴリにその記録を直し、品目とカテゴリの組を覚えて次から使う（`HomeModel.chooseCategory`）。「その他のまま」も覚える
/// （同じ品目でもう聞き返さない）。記録は済んでいるので、選ばずに次を送ってもよい（あとからチャットの「それ日用品」や、記録を
/// 押して開く ⑥ でも直せる）。
/// ボタンは横に送れる 1 行に並べる（折り返すと返事のカードが 3 行分ほど高くなり、タイムラインを押し上げるため）。
struct CategoryQuestionView: View {
    let entry: Entry
    let choose: (EntryCategory) -> Void
    /// カテゴリを作る画面を開く（「＋ カテゴリを作る」。作れる数に届いていれば出さない）。
    var create: (() -> Void)?

    @Environment(\.categoryCatalog) private var catalog

    /// 覚える品目（割り勘などの説明を除いたメモ）。品目の無い記録（金額だけ）は覚えられないので、覚えることは書かない。
    private var item: String {
        CategoryMemory.item(ofMemo: entry.memo, amount: entry.amount, isIncome: entry.isIncome)
    }

    var body: some View {
        LeadingStack(spacing: 6) {
            Text("カテゴリはどれですか？")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(Theme.ink)
            ScrollView(.horizontal) {
                HStack(spacing: 8) {
                    ForEach(catalog.all.filter { $0 != .other }) { category in
                        chip(category: category, label: catalog.label(for: category))
                    }
                    chip(category: .other, label: Text("その他のまま"))
                    // デザイン案の「＋ 衣服を作る」。当てはまるカテゴリが無いときに、その場で作れるようにする。
                    if let create, catalog.customs.count < CategoryCatalog.maximumCustomCount {
                        createChip(create)
                    }
                }
            }
            .scrollIndicators(.hidden)
            // 吹き出しの左右の余白（`replyBubbleSurface`）の外まで送れるようにする。余白の内側で切ると、右の端のボタンが途中で
            // 切れて見えるため。並べ始めはほかの行と同じ位置にそろえる。
            .contentMargins(.horizontal, ReplyBubble.horizontalPadding, for: .scrollContent)
            .padding(.horizontal, -ReplyBubble.horizontalPadding)
            if CategoryMemory.key(for: item) != nil {
                Text("選ぶと、次から「\(item)」の記録にも使います。")
                    .font(.caption)
                    .foregroundStyle(Theme.inkSecondary)
            }
        }
        .accessibilityElement(children: .contain)
    }

    /// カテゴリのボタン（カテゴリの色の丸と名前）。色だけで見分けさせないよう、名前をいつも出す。
    private func chip(category: EntryCategory, label: Text) -> some View {
        Button {
            choose(category)
        } label: {
            HStack(spacing: 6) {
                Circle()
                    .fill(catalog.color(for: category))
                    .frame(width: 8, height: 8)
                    .accessibilityHidden(true)
                label
                    .lineLimit(1)
            }
            .font(.subheadline)
            .foregroundStyle(Theme.ink)
            .padding(.horizontal, 12)
            .frame(minHeight: 36)
            .background {
                Capsule()
                    .fill(Theme.replyControl)
                    .stroke(Theme.replyRule, lineWidth: 1)
            }
            // 見た目は 36pt の高さにし、押せる範囲は上下の余白まで広げて 44pt にする。
            .padding(.vertical, 4)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityHint(category == .other ? Text("この記録をその他のままにします") : Text("この記録のカテゴリにします"))
        .accessibilityIdentifier(AccessibilityID.Reply.categoryChoice(category.id))
    }

    /// 「＋ カテゴリを作る」。ほかのボタンと形をそろえ、文字は強調の色にする（押すと画面が開くことを見分けられるように）。
    private func createChip(_ create: @escaping () -> Void) -> some View {
        Button(action: create) {
            Label {
                Text("カテゴリを作る")
            } icon: {
                Image(systemName: "plus")
                    .font(.footnote.weight(.semibold))
            }
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(Theme.accentText)
            .lineLimit(1)
            .padding(.horizontal, 12)
            .frame(minHeight: 36)
            .background {
                Capsule()
                    .fill(Theme.replyControl)
                    .stroke(Theme.replyRule, lineWidth: 1)
            }
            .padding(.vertical, 4)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityHint("新しいカテゴリを作って、この記録のカテゴリにします")
        .accessibilityIdentifier(AccessibilityID.Reply.createCategory)
    }
}

/// 返事の見出し。「記録しました」（2 件以上なら件数）と、取り消せるときだけ右の端に「取り消す」。くり返しの記録から記録した
/// ものは「くり返しの記録」にし、印もくり返しの記号にする（打った文への返事ではなく、アプリが記録したことが分かるように）。
///
/// 高さは「取り消す」の有無で変えない（44pt）。次の文を送ると前の返事の「取り消す」が消えるので、高さが変わると、その瞬間に
/// タイムラインの行がずれて見えるため。1 行に収まらなければ（アクセシビリティサイズの文字）、「取り消す」を下の行に置く。
private struct RecordedReplyHeader: View {
    let count: Int
    let source: EntrySource
    /// 取り消す。取り消せないときは nil（「取り消す」を出さない）。
    let undo: (() -> Void)?

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @ScaledMetric(relativeTo: .subheadline) private var checkWidth = 16

    /// 「記録しました」。訳した文字を先に引いておく。`Text("記録しました")` のままだと、送信の数だけあるカードごとに訳の表を引いて
    /// 装飾つきの文字に組み立て直し、行をすべて測るタイムライン（`HomeView` の `TimelineScrollView`）を開くのが目に見えて遅くなった。
    private static let recordedText = String(localized: "記録しました")
    /// 「くり返しの記録」。設定の行の名前（英語では一覧を指す複数形）とは別のキーにする。
    private static let recurringText = String(
        localized: "くり返しの記録（返事の見出し）", defaultValue: "くり返しの記録",
        comment: "ホームの返事の見出し。くり返しの記録から 1 件を記録したとき"
    )

    /// 見出しの文。前の版の Apple Pay の支払いの記録（`.wallet`）も「記録しました」にする（いまは作らない記録なので、別の見出しを
    /// 持たない）。
    private var titleText: String {
        switch (source, count > 1) {
        case (.recurring, true): String(localized: "くり返しの記録（\(count)件）")
        case (.recurring, false): Self.recurringText
        case (_, true): String(localized: "記録しました（\(count)件）")
        case (_, false): Self.recordedText
        }
    }

    /// 見出しの前の印（記録はチェック、くり返しの記録はくり返しの記号）。
    private var symbolName: String {
        switch source {
        case .recurring: "arrow.triangle.2.circlepath"
        case .text, .voice, .receipt, .wallet, .imported: "checkmark"
        }
    }

    /// チェックの印を添えるか。アクセシビリティサイズの文字では省き、見出しの文に幅を使わせる。
    private var showsCheck: Bool {
        !dynamicTypeSize.isAccessibilitySize
    }

    var body: some View {
        Group {
            if let undo {
                SplitRowLayout(spacing: 12, stackedSpacing: 0, stacksAtTrailingEdge: false) {
                    title
                    undoButton(undo)
                }
            } else {
                title
            }
        }
        .font(.subheadline)
        .frame(minHeight: 44)
    }

    /// 印は HStack（Label）ではなく文字に重ねて置く（HStack は伸び縮みの幅を調べるために文字を測り直すため）。
    private var title: some View {
        Text(verbatim: titleText)
            .foregroundStyle(Theme.inkSecondary)
            .padding(.leading, showsCheck ? checkWidth + 4 : 0)
            .overlay(alignment: .leading) {
                if showsCheck {
                    Image(systemName: symbolName)
                        .font(.subheadline.weight(.bold))
                        .foregroundStyle(Theme.accentText)
                        .frame(width: checkWidth)
                        .accessibilityHidden(true)
                }
            }
    }

    private func undoButton(_ undo: @escaping () -> Void) -> some View {
        Button(action: undo) {
            // 文字の色は本文と同じ墨（ダークは白）なので、取り消しの記号を添えて、押せるボタンだと分かるようにする。
            Label("取り消す", systemImage: "arrow.uturn.backward")
                .fontWeight(.semibold)
                .foregroundStyle(Theme.accentText)
                .lineLimit(1)
                // 押せる範囲を 44pt 四方以上にする（見出しの高さも 44pt にそろえてある）。
                .frame(minWidth: 44, minHeight: 44)
                .contentShape(.rect)
        }
        .accessibilityHint(undoHint)
        .accessibilityIdentifier(AccessibilityID.Reply.undoButton)
    }

    private var undoHint: Text {
        switch source {
        case .receipt: Text("レシートから記録したものを消します")
        case .recurring: Text("くり返しの記録から記録したものを消します。その月の分はもう記録しません")
        case .text, .voice: Text("記録を消して、送った文を入力欄に戻します")
        // 前の版の Apple Pay の支払いの記録は、いまは作らないので「取り消す」を出すことは無い（取り消せるのは直前の送信だけで、
        // 開き直すと引っ込める）。打った文が無く入力欄にも戻さないので、説明は添えない。
        // CSV から読み込んだ記録も、直前の送信にならないので「取り消す」を出すことは無い。
        case .wallet, .imported: Text(verbatim: "")
        }
    }
}

/// 返事の 1 行（記録 1 件）。カテゴリの印・品目（無ければカテゴリ名）・カテゴリ名（使った日が送った日と違えば日付も）・金額を
/// 並べ、押すと ⑥ 直すを開く（右の「›」で押せることを示す）。長押しのメニューに「直す」と「削除」を出す。
///
/// 品目と金額は、1 行に収まるときだけ横に並べ、収まらなければ金額を品目の下の行の右の端に置く（`SplitRowLayout`。金額は桁の
/// 途中で折り返さず、収まらなければ縮める）。アクセシビリティサイズの文字では、左の印を省いて中身に幅を使わせる。
///
/// 解析がメモに説明を書き足した記録（割り勘・1 人分の額。コアの `EntryMemoNote`）は、品目（「焼肉」）だけを見出しにし、説明を
/// 行の下の文にする（「¥12,000 を4人で割り勘。立て替えた ¥9,000 はメモに残しました。」`ReplyTexts.note(for:)`）。メモそのものは
/// 変えない（⑥ のメモの欄と CSV には説明が書かれたまま）。メモを直した記録は、書き足した形でなくなるので、メモをそのまま見出しにする。
///
/// カレンダーの選んだ日の記録にも同じ行を使う（記録の値の控え `LedgerCalendarModel.DayRecord` を渡す）。
struct RecordedReplyRow<Record: LedgerEntryDisplaying>: View {
    let entry: Record
    /// 送った日時。使った日がこの日と違うときだけ、日付を添える（「昨日 焼肉…」の昨日）。
    let sentAt: Date
    /// 今日。日付に年を添えるかの基準にする。
    let today: Date
    /// 「直す」のシートを出す。
    let edit: () -> Void
    /// 削除を求める（確認は呼び出し側で出す）。
    let requestDelete: () -> Void
    /// その記録の中身で、くり返しの記録を作る画面を開く（長押しの「毎月くり返す」）。nil なら出さない。
    var makeRecurring: (() -> Void)?

    @Environment(\.calendar) private var calendar
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.displayScale) private var displayScale
    @Environment(\.categoryCatalog) private var catalog
    @Environment(\.paymentCards) private var cards
    @ScaledMetric(relativeTo: .body) private var tileSize = 36

    private var showsTile: Bool {
        !dynamicTypeSize.isAccessibilitySize
    }

    var body: some View {
        let text = Self.text(of: entry)
        return Button(action: edit) {
            label(item: text.item, note: text.note)
                .contentShape(.rect)
        }
        // 文字の色は行の中で決めているので、tint に染めない形にする（押している間は薄くなる）。
        .buttonStyle(.plain)
        .contentShape(.contextMenuPreview, .rect(cornerRadius: 12))
        .contextMenu {
            Button("直す", systemImage: "pencil", action: edit)
            if let makeRecurring {
                Button("毎月くり返す", systemImage: "arrow.triangle.2.circlepath", action: makeRecurring)
            }
            Button("削除", systemImage: "trash", role: .destructive, action: requestDelete)
        }
        // VoiceOver では 1 件を 1 つのボタンとして、品目・金額・カテゴリ・日付の順に読ませる（ボタンが中の文を並べた順に読む。
        // 印と「›」は読ませない）。ダブルタップで ⑥ を開く。
        .accessibilityHint("記録を直す画面を開きます")
        // 長押しのメニューは VoiceOver から見つけにくいので、直す・削除を操作の一覧にも出す。
        .accessibilityAction(named: "直す", edit)
        .accessibilityActions {
            if let makeRecurring {
                Button("毎月くり返す", action: makeRecurring)
            }
        }
        .accessibilityAction(named: "削除", requestDelete)
        .accessibilityIdentifier(AccessibilityID.Reply.row)
    }

    /// 見出しにする品目と、行の下に添える説明の文（解析が説明を書き足していない記録・メモや金額を直した記録は nil）。
    static func text(of entry: Record) -> (item: String, note: String?) {
        guard let note = EntryMemoNote(memo: entry.memo, amount: entry.amount, isIncome: entry.isIncome) else {
            return (entry.memo, nil)
        }
        return (note.item, ReplyTexts.note(for: note))
    }

    /// 行の中身。説明を書き足した記録は、行の下に説明の文を置く（カードの左の端から。印の下も使い、文に幅を使わせる）。
    /// たいていの記録は説明を持たないので、そのときは行を並べる入れ物（`LeadingStack`）を挟まない（行はすべて測るため）。
    @ViewBuilder
    private func label(item: String, note: String?) -> some View {
        if let note {
            LeadingStack(spacing: 6) {
                row(title: item)
                Text(verbatim: note)
                    .font(.subheadline)
                    .foregroundStyle(Theme.inkSecondary)
            }
        } else {
            row(title: item)
        }
    }

    /// カテゴリの印・品目と金額と種別の行。
    ///
    /// 行の右に「›」は置かない（行全体が押せ、どの行にも同じ印が並ぶと、金額の右に縦の列ができて会話が重く見えたため）。
    ///
    /// - Parameter title: 品目（説明を書き足した記録は、説明を除いた品目）。空なら種別を見出しにする。
    private func row(title: String) -> some View {
        ReplyRowLayout(hasLeadingTile: showsTile, spacing: 12, displayScale: displayScale) {
            if showsTile {
                tile
            }
            content(title: title)
        }
    }

    private func content(title: String) -> some View {
        // 品目が無いときは見出しが種別なので、下の行に種別は繰り返さない（同じ語が 2 回出て、VoiceOver でも 2 回読まれるため）。
        // 払ったカードがあれば、種別に続けて名前を添える（前は直す画面を開かないと、カードで払った記録になったか分からなかった）。
        let kindParts = [title.isEmpty ? nil : entry.kindText(in: catalog), cardName].compactMap(\.self)
        let kind = kindParts.isEmpty ? nil : kindParts.joined(separator: "・")
        let date = dateText
        return LeadingStack(spacing: 2) {
            // 品目と金額の間は 16pt 空ける（吹き出しは中身の幅に合わせるので、この間がそのまま品目と金額の間になる）。
            SplitRowLayout(spacing: 16, stackedSpacing: 2, alwaysStacks: title.contains(where: \.isNewline)) {
                Text(verbatim: title.isEmpty ? entry.kindText(in: catalog) : title)
                    .font(.body.weight(.semibold))
                    .foregroundStyle(Theme.ink)
                Text(verbatim: amountText)
                    .font(.title3.weight(.semibold))
                    .monospacedDigit()
                    .foregroundStyle(entry.isIncome ? Theme.income : Theme.ink)
                    // 金額は桁の途中で改行させない。収まらなければ縮めて 1 行に収める。
                    .lineLimit(1)
                    .minimumScaleFactor(0.5)
            }
            if kind != nil || date != nil {
                detail(kind: kind, date: date)
                    .font(.caption)
                    .foregroundStyle(Theme.inkSecondary)
            }
        }
    }

    /// 種別（カテゴリ名か「収入」）と、使った日が送った日と違えば日付。
    @ViewBuilder
    private func detail(kind: String?, date: String?) -> some View {
        if let kind, let date {
            // 1 行に収まらなければ（アクセシビリティサイズの文字）、日付を次の行に移す（日付の途中で折り返さない）。区切りの点は
            // 種別の側に付ける（日本語では「・」を行の頭に置かないため）。
            AdaptiveRowLayout(stacksWhenNeeded: dynamicTypeSize.isAccessibilitySize, spacing: 0, stackAlignment: .leading) {
                Text("\(kind)・")
                    // 区切りの点は読ませない。
                    .accessibilityLabel(Text(verbatim: kind))
                Text(verbatim: date)
            }
        } else if let text = kind ?? date {
            Text(verbatim: text)
        }
    }

    /// 払ったカードの名前。カードで払っていない・一覧に無いカード（ほかの端末で消した）なら nil。
    private var cardName: String? {
        guard !entry.cardID.isEmpty else { return nil }
        return cards.first { $0.id == entry.cardID }?.name
    }

    /// 使った日（送った日と違うときだけ）。今年でなければ年も添える。
    private var dateText: String? {
        guard !calendar.isDate(entry.spentAt, inSameDayAs: sentAt) else { return nil }
        let format: Date.FormatStyle = entry.showsYear(today: today, calendar: calendar)
            ? .dateTime.year().month().day() : .dateTime.month().day()
        return entry.spentAt.formatted(format)
    }

    private var amountText: String {
        entry.isIncome ? YenFormatter.signedString(from: entry.amount) : YenFormatter.string(from: entry.amount)
    }

    /// カテゴリの印（収入は円の印）。ダークでもライトの色（濃い色）で塗る（白い記号を読めるように。`Palette.category`）。
    private var tile: some View {
        Image(systemName: entry.isIncome ? "yensign" : catalog.symbolName(for: entry.category))
            .font(.system(size: tileSize * 0.45, weight: .semibold))
            .foregroundStyle(Theme.onCategory)
            .frame(width: tileSize, height: tileSize)
            .background(
                entry.isIncome ? Theme.income : catalog.color(for: entry.category), in: .rect(cornerRadius: tileSize * 0.28)
            )
            .environment(\.colorScheme, .light)
            .accessibilityHidden(true)
    }
}

/// 直前の送信の返事の最後の行。送った支出のカテゴリの今月の件数と合計（「カフェは今月 3 件・¥1,350」。`ReplyTexts.categoryTally`）と、
/// 今月の状況を、ホームの帯と同じ数字で言う（「今月あと ¥…（1日あたり ¥…）」「今月の予算を ¥… 超えています」、収入だけの送信は
/// 「今月の収入 ¥…」。予算を決めていなければ出さない。`ReplyTexts.status`）。カテゴリの行は、今月に使った「その他」でない支出が
/// あるときだけ（前の月の日付の記録や「その他」には出さない）。どちらもコードが数えた数字で、AI の無い端末でも出す。
///
/// 数字は帯と同じ読み込みと計算（今月の記録と予算の @Query と `MonthSummaryHeader.figures`）で、記録を直す・消す・予算を変える・
/// iCloud で取り込むと、その場で変わる（送ったときの数字の写しではない）。そのため出すのは直前の送信の返事だけにする（「取り消す」と
/// 同じ間）。前の送信の返事にも出すと、いまの数字がその送信のときの数字のように読めてしまい、送信は保存しないので、送ったときの
/// 数字を残すこともできない。直前の返事にあれば、送った直後に目を向ける場所で「あといくら使えるか」が分かる。
private struct ReplyStatusLine: View {
    let today: Date
    /// 直前の送信の記録。
    let entries: [Entry]

    @Environment(\.calendar) private var calendar
    @Environment(\.categoryCatalog) private var catalog
    @ScaledMetric(relativeTo: .subheadline) private var iconWidth = 16
    @Query private var records: [Entry]
    @Query private var budgets: [Budget]

    init(today: Date, calendar: Calendar, entries: [Entry]) {
        self.today = today
        self.entries = entries
        _records = Query(Entry.monthDescriptor(containing: today, calendar: calendar))
    }

    var body: some View {
        let figures = MonthSummaryHeader.figures(records: records, budgets: budgets, today: today, calendar: calendar)
        let isIncomeOnly = entries.allSatisfy(\.isIncome)
        let sentences = [
            tally,
            ReplyTexts.status(summary: figures.summary, budget: figures.budget, isIncomeOnly: isIncomeOnly),
        ].compactMap { $0 }
        if !sentences.isEmpty {
            lines(sentences)
                // 行どうしの間（12pt）と同じだけ空ける（見出しと行の間の 2pt に足す）。出さないときに間だけが残らないよう、中で空ける。
                .padding(.top, 10)
        }
    }

    /// 送った支出のうち、今月に使った「その他」でない最初のカテゴリの、今月の件数と合計。数字は帯と同じ今月の記録から数える。
    private var tally: ReplySentence? {
        guard let month = ReportPeriod.thisMonth.interval(now: today, calendar: calendar),
              let category = entries.first(where: {
                  !$0.isIncome && $0.category != .other && $0.spentAt >= month.start && $0.spentAt < month.end
              })?.category
        else { return nil }
        let summary = LedgerSummary(records: records, interval: month, calendar: calendar)
        guard let total = summary.expenseByCategory[category], let count = summary.expenseCountByCategory[category] else { return nil }
        return ReplyTexts.categoryTally(categoryName: catalog.localizedName(for: category), count: count, total: total)
    }

    private func lines(_ sentences: [ReplySentence]) -> some View {
        LeadingStack(spacing: 10) {
            // 記録の行と分けて、返事の終わりに添えた一行だと分かるようにする（吹き出しの中の細い線）。
            Rectangle()
                .fill(Theme.replyRule)
                .frame(height: 1)
                .accessibilityHidden(true)
            LeadingStack(spacing: 4) {
                ForEach(sentences, id: \.text) { sentence in
                    line(sentence)
                }
            }
        }
    }

    private func line(_ sentence: ReplySentence) -> some View {
        Text(sentence.attributed(figureColor: sentence.isWarning ? Theme.danger : Theme.ink))
            .font(.subheadline)
            .monospacedDigit()
            .foregroundStyle(Theme.inkSecondary)
            // 予算を超えたときは、色だけでなくアイコンも添える（帯の「¥… オーバー」と同じ）。印は HStack ではなく文字に重ねる。
            .padding(.leading, sentence.isWarning ? iconWidth + 4 : 0)
            .overlay(alignment: Alignment(horizontal: .leading, vertical: .firstTextBaseline)) {
                if sentence.isWarning {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .font(.subheadline)
                        .foregroundStyle(Theme.danger)
                        .frame(width: iconWidth)
                        .accessibilityHidden(true)
                }
            }
            .accessibilityLabel(Text(verbatim: sentence.text))
    }
}

/// 直前の記録の返事の下に 1 行だけ出すヒント（`ReplyHints`）。ヒントだと分かるよう、電球の印を添え、本文より控えめにする。
struct ReplyHintLine: View {
    let hint: ReplyHints.Hint

    var body: some View {
        switch hint {
        case .correction:
            label(Text("違っていたら「それ日用品」「さっきのを900に直して」と送れば直せます"), systemImage: "lightbulb")
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(Text("ヒント: 違っていたら「それ日用品」「さっきのを900に直して」と送れば直せます"))
                .accessibilityIdentifier(AccessibilityID.Reply.correctionHint)
        case .registerCard:
            label(Text("設定の「カード」でカードを登録すると、「カードで」の記録をカードごとに数えます"), systemImage: "creditcard")
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(Text("ヒント: 設定の「カード」でカードを登録すると、「カードで」の記録をカードごとに数えます"))
        case .reminder:
            label(Text("設定の「記録のリマインダー」をオンにすると、記録していない日の夜にお知らせします"), systemImage: "bell")
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(Text("ヒント: 設定の「記録のリマインダー」をオンにすると、記録していない日の夜にお知らせします"))
                .accessibilityIdentifier(AccessibilityID.Reply.reminderHint)
        }
    }

    private func label(_ text: Text, systemImage: String) -> some View {
        Label {
            text
                .fixedSize(horizontal: false, vertical: true)
        } icon: {
            Image(systemName: systemImage)
                .accessibilityHidden(true)
        }
        .font(.footnote)
        .foregroundStyle(Theme.inkSecondary)
    }
}

// MARK: - 日付の見出し

/// タイムラインの日付の見出し（「今日」「昨日」「9月28日(月)」。今年でなければ年も）。日付だけで、金額は添えない（翌朝に送った
/// 「昨日 焼肉…」のように、見出しの下に別の日の支出が並ぶことがあり、合計を出すとその日に使った額と読み違えるため。
/// コアの `TimelineDay`）。
struct TimelineDayHeader: View {
    /// 見出しの日（その日の 0 時）。
    let day: Date
    /// 今日。「今日」「昨日」の基準にする。
    let today: Date

    @Environment(\.calendar) private var calendar

    var body: some View {
        label
            .font(.caption.weight(.semibold))
            .foregroundStyle(Theme.inkSecondary)
            .multilineTextAlignment(.center)
            .padding(.horizontal, 12)
            .padding(.vertical, 4)
            .background(Theme.surface, in: .capsule)
            .frame(maxWidth: .infinity)
            // 前の日の行との間を、行どうしの間より少し広く空ける。
            .padding(.top, 8)
            // VoiceOver の見出しの移動で、日ごとに飛べるようにする。
            .accessibilityAddTraits(.isHeader)
    }

    private var label: Text {
        switch TimelineDay.label(for: day, now: today, calendar: calendar) {
        case .today:
            Text("今日")
        case .yesterday:
            Text("昨日")
        case .date(let includesYear):
            Text(day, format: includesYear
                ? .dateTime.year().month().day().weekday(.abbreviated)
                : .dateTime.month().day().weekday(.abbreviated))
        }
    }
}

// MARK: - 見た目

extension View {
    /// アプリからの返事（記録しました・質問の回答・案内）の吹き出し。空色の面（`Theme.replyBubble`）で、左上の角だけを小さくする
    /// （左の側から出た吹き出しに見せる。自分の吹き出しは右上）。
    ///
    /// 幅は中身に合わせ、置いた場所より広くはしない（`ReplyBubbleWidth`。2026-11-16）。前は置いた場所いっぱいに広げた白いカードで、
    /// 「ランチ ¥850」の 1 行でも画面の幅の大きな面になり、品目と金額の間が大きく空いていた。中身が長ければ置いた場所の幅で折り返す。
    ///
    /// - Parameter topPadding: 上の余白。見出しが 44pt の高さを持つ返事（記録しました）は詰める。
    func replyBubbleSurface(topPadding: CGFloat = 10) -> some View {
        ReplyBubbleWidth {
            self.padding(
                EdgeInsets(
                    top: topPadding, leading: ReplyBubble.horizontalPadding, bottom: 10, trailing: ReplyBubble.horizontalPadding
                )
            )
        }
        // 面は 1 つの形で描く（枠は付けない。空色が地と見分けられるため。形を重ねると、行をすべて測るタイムラインを開くのが遅くなる）。
        .background(Theme.replyBubble, in: ReplyBubble.shape)
    }

    /// アプリからの返事として左に寄せ、右に余白を残す（アクセシビリティサイズの文字では幅を使わせる）。
    func leadingReply() -> some View {
        modifier(MessageSideMargin(margin: .trailing))
    }

    /// 自分が送ったものとして右に寄せ、左に余白を残す（アクセシビリティサイズの文字では幅を使わせる）。
    func trailingMessage() -> some View {
        modifier(MessageSideMargin(margin: .leading))
    }
}

/// 返事の吹き出しの寸法と形。
enum ReplyBubble {
    /// 吹き出しの左右の余白（中の横に送れるボタンの並びも、この幅だけ外まで送る）。
    static let horizontalPadding: CGFloat = 14

    /// 左上の角だけを小さくした形（自分の吹き出し `UserMessageBubble.shape` と左右を入れ替えた形）。
    static var shape: UnevenRoundedRectangle {
        UnevenRoundedRectangle(topLeadingRadius: 6, bottomLeadingRadius: 18, bottomTrailingRadius: 18, topTrailingRadius: 18)
    }
}

/// 吹き出しの幅を中身に合わせる並べ方。中身が 1 行で収まる幅（幅を決めずに測った幅）と、置いた場所の幅の狭い方を中身に
/// 提案する。中身は提案された幅いっぱいに並ぶ（返事の行は品目を左、金額を右の端に置く）ので、2 件の返事でも金額の列がそろう。
///
/// `.fixedSize` にしないのは、長い文を置いた場所の幅で折り返させるため。幅を決めずに測るのは中身ごとに 1 回だけにする
/// （タイムラインは行をすべて測るので、測り直しを増やさない）。
struct ReplyBubbleWidth: Layout {
    struct Cache {
        var idealWidth: CGFloat?
    }

    func makeCache(subviews: Subviews) -> Cache {
        Cache()
    }

    func updateCache(_ cache: inout Cache, subviews: Subviews) {
        cache.idealWidth = nil
    }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout Cache) -> CGSize {
        guard let content = subviews.first else { return .zero }
        let width = fittingWidth(of: content, proposal: proposal, cache: &cache)
        return content.sizeThatFits(ProposedViewSize(width: width, height: nil))
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout Cache) {
        subviews.first?.place(at: bounds.origin, proposal: ProposedViewSize(width: bounds.width, height: nil))
    }

    // 揃えの位置を中身に問い合わせない（`LeadingStack` と同じ。問い合わせると行の中まで測り直す）。
    func explicitAlignment(
        of guide: HorizontalAlignment, in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout Cache
    ) -> CGFloat? {
        nil
    }

    func explicitAlignment(
        of guide: VerticalAlignment, in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout Cache
    ) -> CGFloat? {
        nil
    }

    private func fittingWidth(of content: LayoutSubview, proposal: ProposedViewSize, cache: inout Cache) -> CGFloat {
        let ideal = cache.idealWidth ?? content.sizeThatFits(.unspecified).width
        cache.idealWidth = ideal
        guard let available = proposal.width, available.isFinite else { return ideal }
        return min(ideal, available)
    }
}

/// 会話の片側に寄せ、反対の側に 40pt の余白を残す。HStack と Spacer ではなく、余白を空けた幅いっぱいの枠の端に置く
/// （HStack は伸び縮みの幅を調べるために中身を測り直すため）。
private struct MessageSideMargin: ViewModifier {
    /// 余白を空ける側。
    let margin: HorizontalEdge

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    func body(content: Content) -> some View {
        content
            .padding(margin == .leading ? .leading : .trailing, dynamicTypeSize.isAccessibilitySize ? 0 : 40)
            .frame(maxWidth: .infinity, alignment: margin == .leading ? .trailing : .leading)
    }
}

// MARK: - 並べ方

/// 返事の行の並べ方。左のカテゴリの印（無いときもある）と中身を、
/// `HStack(alignment: .top, spacing:) { 印; 中身.frame(maxWidth: .infinity, alignment: .leading) }` のように置く
/// （中身には、行の幅から印と間を引いた幅を提案する）。
///
/// HStack にしないのは、タイムラインを開くときの手間を減らすため（`EntryBubbleRowLayout` と同じ理由。HStack は伸び縮みの幅を
/// 調べるために中身に幅 0 と無限大も提案し、そのたびに品目と金額の行が測り直される）。ここでは中身を実際の幅で 1 回だけ測る。
struct ReplyRowLayout: Layout {
    /// 1 つ目の子が左の印か（アクセシビリティサイズの文字では印を置かない）。
    let hasLeadingTile: Bool
    /// 印と中身の間。
    let spacing: CGFloat
    /// 画面の 1pt あたりの画素数。中身に提案する幅を画素の境目にそろえる。
    let displayScale: CGFloat

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout Void) -> CGSize {
        guard let parts = parts(of: subviews) else { return .zero }
        let tile = parts.tile?.sizeThatFits(.unspecified)
        let width = proposal.width.flatMap { $0.isFinite ? $0 : nil }
        let content = parts.content.sizeThatFits(contentProposal(width: width, tile: tile))
        let natural = fixedWidth(tile: tile) + content.width
        return CGSize(
            width: max(width ?? natural, natural),
            height: max(content.height, tile?.height ?? 0)
        )
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout Void) {
        guard let parts = parts(of: subviews) else { return }
        let tile = parts.tile?.sizeThatFits(.unspecified)
        var x = bounds.minX
        if let view = parts.tile, let tile {
            view.place(at: CGPoint(x: x, y: bounds.minY), proposal: ProposedViewSize(tile))
            x += tile.width + spacing
        }
        parts.content.place(
            at: CGPoint(x: x, y: bounds.minY), proposal: contentProposal(width: bounds.width, tile: tile)
        )
    }

    /// 行の中に独自の揃えは無いので、揃えを問われても中を測らずに既定の位置（nil）を返す。
    func explicitAlignment(
        of guide: HorizontalAlignment, in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout Void
    ) -> CGFloat? {
        nil
    }

    func explicitAlignment(
        of guide: VerticalAlignment, in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout Void
    ) -> CGFloat? {
        nil
    }

    private func parts(of subviews: Subviews) -> (tile: LayoutSubview?, content: LayoutSubview)? {
        if hasLeadingTile, subviews.count == 2 {
            return (subviews[0], subviews[1])
        }
        if subviews.count == 1 {
            return (nil, subviews[0])
        }
        return nil
    }

    /// 中身の左にある、中身以外の幅（印と間）。
    private func fixedWidth(tile: CGSize?) -> CGFloat {
        tile.map { $0.width + spacing } ?? 0
    }

    /// 中身に提案する大きさ。幅は画素の境目に切り下げる（丸めの誤差で境目をわずかに超えると、文字の幅が 1 画素広く測られるため）。
    /// 高さは提案しない（金額を `minimumScaleFactor` で縮めさせないため）。
    private func contentProposal(width: CGFloat?, tile: CGSize?) -> ProposedViewSize {
        let scale = max(displayScale, 1)
        return ProposedViewSize(
            width: width.map { max(0, (($0 - fixedWidth(tile: tile)) * scale + 0.0001).rounded(.down) / scale) },
            height: nil
        )
    }
}

/// 2 つの子（前・後ろ）を、1 行に収まれば前を左の端に・後ろを右の端に置き（1 行目の文字の下端をそろえる）、収まらなければ
/// 後ろを前の下の行に置く。子が 1 つなら左の端に置く。幅を提案されれば、その幅いっぱいを使う。
///
/// 1 行に収まるかは、どちらも折り返さない幅（理想の幅）で並べて入るかで決める（`IdealRowArrangement`）。
/// 品目が折り返すほど長いのに金額を横に並べると、金額が品目の 1 行目の右に並び、「…総額」「¥3,000」のように続けて読めて
/// しまうため。返事の行の品目と金額、見出しの「記録しました」と「取り消す」に使う。
struct SplitRowLayout: Layout {
    /// 横に並べるときの、前と後ろの間の最小。
    var spacing: CGFloat = 8
    /// 縦に積むときの、前と後ろの間。
    var stackedSpacing: CGFloat = 2
    /// 縦に積むとき、後ろを右の端に寄せるか（金額）。false なら左の端（ボタン）。
    var stacksAtTrailingEdge = true
    /// いつも縦に積むか（改行の入った品目。1 行目の右に金額が並ぶため）。
    var alwaysStacks = false

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout Void) -> CGSize {
        let width = proposal.width.flatMap { $0.isFinite ? $0 : nil }
        switch subviews.count {
        case 0:
            return .zero
        case 1:
            let size = subviews[0].sizeThatFits(ProposedViewSize(width: width, height: nil))
            return CGSize(width: max(width ?? size.width, size.width), height: size.height)
        default:
            if let row = row(width: width, subviews: subviews) {
                return CGSize(width: max(width ?? row.size.width, row.size.width), height: row.size.height)
            }
            let first = subviews[0].sizeThatFits(ProposedViewSize(width: width, height: nil))
            let second = subviews[1].sizeThatFits(ProposedViewSize(width: width, height: nil))
            return CGSize(
                width: max(width ?? 0, first.width, second.width), height: first.height + stackedSpacing + second.height
            )
        }
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout Void) {
        let childProposal = ProposedViewSize(width: bounds.width, height: nil)
        switch subviews.count {
        case 0:
            return
        case 1:
            subviews[0].place(at: bounds.origin, proposal: childProposal)
        default:
            if let row = row(width: bounds.width, subviews: subviews) {
                subviews[0].place(at: CGPoint(x: bounds.minX, y: bounds.minY + row.origins[0].y), proposal: row.childProposal)
                subviews[1].place(
                    at: CGPoint(x: bounds.maxX - row.widths[1], y: bounds.minY + row.origins[1].y), proposal: row.childProposal
                )
            } else {
                let first = subviews[0].sizeThatFits(childProposal)
                let second = subviews[1].sizeThatFits(childProposal)
                subviews[0].place(at: bounds.origin, proposal: childProposal)
                subviews[1].place(
                    at: CGPoint(
                        x: stacksAtTrailingEdge ? bounds.maxX - second.width : bounds.minX,
                        y: bounds.minY + first.height + stackedSpacing
                    ),
                    proposal: childProposal
                )
            }
        }
    }

    /// 行の中に独自の揃えは無いので、揃えを問われても中を測らずに既定の位置（nil）を返す。
    func explicitAlignment(
        of guide: HorizontalAlignment, in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout Void
    ) -> CGFloat? {
        nil
    }

    func explicitAlignment(
        of guide: VerticalAlignment, in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout Void
    ) -> CGFloat? {
        nil
    }

    /// 横に並べる形（理想の大きさで並べ、1 行目の文字の下端をそろえる）。1 行に収まらなければ nil（縦に積む）。
    private func row(width: CGFloat?, subviews: Subviews) -> IdealRowArrangement? {
        guard !alwaysStacks else { return nil }
        let row = IdealRowArrangement(
            subviews: subviews, alignment: .firstTextBaseline, spacing: spacing, proposal: ProposedViewSize(width: width, height: nil)
        )
        return row.fits(ProposedViewSize(width: width, height: nil)) ? row : nil
    }
}

/// 子を上から左の端にそろえて並べる（`VStack(alignment: .leading, spacing:)` と同じ大きさと位置）。返事のカードの見出しと行、
/// 行の中の品目と種別の行に使う。
///
/// VStack にしないのは、タイムラインを開くときの手間を減らすため。返事のカードは送信の数だけあり、行はすべて測る
/// （`HomeView` の `TimelineScrollView`）。VStack は子を並べるときに揃えの位置を子の中まで問い合わせるが、カードの中の子には独自の
/// 揃えが無いので、問い合わせずに左の端に置く（撮影用のデモの 50 件で、ホームを開いて最初に並べ終えるまでが 0.23 秒から 0.2 秒ほどに
/// 縮んだ。`TimelineStack` と同じ測り方）。
struct LeadingStack: Layout {
    /// 子の間。
    let spacing: CGFloat

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout Void) -> CGSize {
        // 子には幅だけを提案する（高さは提案しない。VStack が上から順に子を測るときと同じく、子は自分の高さで並ぶ）。
        let childProposal = ProposedViewSize(width: proposal.width, height: nil)
        var size = CGSize.zero
        for (index, subview) in subviews.enumerated() {
            let child = subview.sizeThatFits(childProposal)
            size.width = max(size.width, child.width)
            size.height += child.height + (index == 0 ? 0 : spacing)
        }
        return size
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout Void) {
        let childProposal = ProposedViewSize(width: bounds.width, height: nil)
        var y = bounds.minY
        for subview in subviews {
            let child = subview.sizeThatFits(childProposal)
            subview.place(at: CGPoint(x: bounds.minX, y: y), proposal: childProposal)
            y += child.height + spacing
        }
    }

    /// 並べ方の中に独自の揃えは無いので、揃えを問われても中を測らずに既定の位置（nil）を返す。
    func explicitAlignment(
        of guide: HorizontalAlignment, in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout Void
    ) -> CGFloat? {
        nil
    }

    func explicitAlignment(
        of guide: VerticalAlignment, in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout Void
    ) -> CGFloat? {
        nil
    }
}
