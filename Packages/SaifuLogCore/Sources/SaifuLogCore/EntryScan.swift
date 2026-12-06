import Foundation

/// 正規化済みの一行を文字単位で読み、金額・日付・割り勘の人数を拾い出して、件ごとの区間に分ける。
///
/// ルールベースの解析、AI の出力の検査（`ExtractedEntry`・`AmountParser`）、日付の表記の解釈
/// （`DateExpression`）がすべてここを通る。数字の読み方を 1 か所にまとめ、どこで読んでも同じ結果に
/// なるようにするため。
///
/// 文字の位置は `[Character]` の添字で持つ。メモを作るときに「使った部分」を
/// 位置で取り除く必要があり、String.Index より扱いやすいため。
struct EntryScan {
    struct Amount: Hashable, Sendable {
        /// 金額（円）。マイナスを付けて書かれていても正の数で持つ。
        var value: Int
        /// 入力中の位置。前の「¥」「-」「1人あたり」と後ろの「円」も含む。
        var range: Range<Int>
        /// 「1人あたり3000」「1人3000」のように、1 人分として書かれた額か。割り勘でもこの額は割らない。
        var isPerPerson = false
        /// 「返金 -500」のようにマイナスを付けて書かれたか。返金として収入で記録する。
        var isNegative = false
        /// 品目に続けた「-」（「ランチ-850」）を、マイナスではなく品目と金額の区切りとして読んだか。
        /// AI が「-」を見て収入（返金）と返しても、収入の手がかりにしない（`ExtractedEntry`）。
        var hasSeparatorHyphen = false
        /// 同じ区間で正の金額の後ろに置いたマイナスの額（「ランチ 850(-100引き)」の -100）か。
        /// 値引きの説明なので、その件の金額にも返金（収入）にもしない。`segments()` が付ける。
        var isDiscount = false
        /// 「500×3」のような掛け算の単価（個数でない方）。掛け算でなければ nil。
        /// AI が単価だけを抜き出しても、掛けた額の金額と突き合わせられるようにするため。
        var unitPrice: Int?
        /// 前後の語から読んだ、この額の役目（「税込1100円」「100円引き」「合計1250」「おつり150円」「ポイント100」）。
        /// 役目の語は金額の範囲に含める（メモから除くときに一緒に除けるように）。
        var role: Role = .primary
        /// その件の金額として採らない額か（値引きの説明、税抜きの値段、合計、おつり、ポイントなど）。
        /// AI が返した金額とも突き合わせない。`segments()` が付ける。
        var isSupplementary = false

        /// 主な金額に添えて書く額の役目。
        ///
        /// レシートや話し言葉では、払った額のほかに税抜きの値段・値引き・合計・おつり・ポイントを並べて書く。
        /// 最後の金額を採る決まりのままだと、これらが別の件になるか、払った額と入れ替わるため、語で見分ける。
        enum Role: Hashable, Sendable {
            /// ふつうの金額。
            case primary
            /// 税込みの額。同じ件に税抜きの値段が並んでいても、払った額としてこちらを採る。
            case taxIncluded
            /// 税抜きの値段。同じ件にほかの額があれば採らず、メモにも残さない。
            case taxExcluded
            /// マイナスを付けずに書いた値引き（「100円引き」「値引き100」）。同じ件の金額から引き、メモに残す。
            case deduction
            /// 合計の行。前に件があれば記録せず、メモにも残さない（前の件を足した額なので、記録すると二重になる）。
            case total
            /// おつり・お預かり。払った額ではないので、いつも記録せず、メモにも残さない。
            case change
            /// ポイント。円ではないので、いつも記録しない（メモには残す）。
            case points

            /// 記録しうる額か。おつりとポイントは、ほかに金額が無くても記録しない。
            var isRecordable: Bool {
                self != .change && self != .points
            }

            /// この額だけで 1 件になるか。値引きと合計は、前に件があればその件に添える（「、合計1250」は前の件の一部）。
            var standsAlone: Bool {
                self == .primary || self == .taxIncluded || self == .taxExcluded
            }

            /// その件の金額に採らなかったとき、メモから除くか。税抜きの値段・合計・おつりは記録した額と違う金額が
            /// メモに並んで紛らわしいので除く。値引きとポイントは、記録した額の理由になるので残す。
            var isOmittedFromMemo: Bool {
                self == .taxExcluded || self == .total || self == .change
            }
        }
    }

    /// 日付の言い回し 1 つ（「昨日」「9/26」「2025年9月26日」「26日」など）。
    struct DatePhrase: Hashable, Sendable {
        /// 入力中の位置。後ろの助詞（「昨日の」の「の」）も含む。
        var range: Range<Int>
        /// 何日前か（負の数は未来の日）。「9/31」のように日付として成り立たなければ nil。
        var daysAgo: Int?
    }

    /// 割り勘の語と、その語に最も近い「N人」の組。
    struct SplitPhrase: Hashable, Sendable {
        var count: Int
        var wordRange: Range<Int>
        var countRange: Range<Int>

        var lowerBound: Int { min(wordRange.lowerBound, countRange.lowerBound) }
    }

    /// 1 件分の区間と、その件に割り当てた金額・日付・割り勘。
    struct Segment: Hashable, Sendable {
        var range: Range<Int>
        /// その件の金額。1 人分として書かれた額があればそれを、無ければ区間の最後の金額を採る（値引きの額は採らない）。
        var amount: Amount
        /// 区間の中の金額すべて（入力の順）。AI が返した金額の突き合わせに使う。
        var amounts: [Amount]
        /// その件の日付（何日前か）。日付が書かれていなければ nil（今日）。
        var daysAgo: Int?
        /// 区間に書かれた日付と、この件に割り当てた日付。AI が返した日付の突き合わせに使う。
        var dateCandidates: [Int]
        /// その件にかかる割り勘。1 人分の額（`Amount.isPerPerson`）のときも入るので、割るかは使う側で決める。
        var split: SplitPhrase?

        /// `amounts[index]` をその件の金額に採ったときに記録する額。マイナスを付けずに書いた値引き（「850 100円引き」の
        /// 100）を引いた額にする。引ききれない値引き（採った額以上）は書き間違いとみなして引かない。
        func recordedValue(at index: Int) -> Int {
            let amount = amounts[index]
            let deduction = amounts.indices
                .filter { $0 != index && amounts[$0].role == .deduction && !amounts[$0].isNegative }
                .reduce(0) { $0 + amounts[$1].value }
            return deduction < amount.value ? amount.value - deduction : amount.value
        }
    }

    let chars: [Character]
    /// 日付・時刻・電話番号など、金額ではないと読み終えた文字。メモから除く。
    private(set) var consumed: [Bool]
    /// 日付の形で書かれているが、日付として成り立たなかった文字（「9/31」、9 月の「31日」、2026 年の「2月29日」）。
    /// 金額にはしないが、メモには残す。黙って消すと今日の記録として保存され、読めなかったことに気づけないため。
    private var unreadDate: [Bool]
    /// 金額とみなした数字（入力の順）。
    private(set) var amounts: [Amount] = []
    /// 日付の言い回し（入力の順）。
    private(set) var dates: [DatePhrase] = []
    /// 「N人」「N名」の N と位置（入力の順）。割り勘の語が無くても入る。
    private(set) var people: [(count: Int, range: Range<Int>)] = []
    /// 割り勘の語と人数の組（語の順）。
    private(set) var splits: [SplitPhrase] = []
    /// 金額を先に書く並び（「850 ランチ 400 コーヒー」）か。区切り方が変わる。
    private var amountFirst = false

    init(_ normalizedText: String, now: Date, calendar: Calendar) {
        chars = Array(normalizedText)
        consumed = Array(repeating: false, count: chars.count)
        unreadDate = consumed
        scanDateWords()
        scanNumericDates(now: now, calendar: calendar)
        scanAmounts()
        scanSplits()
        // 金額から書き始め、最後の金額の後ろにも語があるときだけ、金額を先に書く並びとみなす
        // （「850 ランチ 400 コーヒー」）。最後が金額で終わる入力（「109で服 5000」）は、ふつうの並びで
        // 最初の数字が品目の一部。金額を先に書く並びとして読むと、「109」と「5000」の 2 件に割れてしまう。
        // 合計・値引き・おつり・ポイントの額は、それだけで 1 件にならないので数えない（「850 ランチ 400 コーヒー 合計1250」）。
        let entryAmounts = amounts.filter(\.role.standsAlone)
        if entryAmounts.count >= 2,
           let first = chars.indices.first(where: { !consumed[$0] && !chars[$0].isWhitespace }),
           first == entryAmounts[0].range.lowerBound {
            let last = entryAmounts[entryAmounts.count - 1].range.upperBound
            amountFirst = (last..<chars.count).contains { isWordCharacter(at: $0) }
        }
    }

    /// 入力にある日付のうち、最初に書かれたものが何日前か。日付が無ければ nil。
    var daysAgo: Int? {
        dates.sorted { $0.range.lowerBound < $1.range.lowerBound }.lazy.compactMap(\.daysAgo).first
    }

    // MARK: - 区切り

    /// 「スーパー2480とドラッグ1200」のような複数件の入力を、1 件ずつの区間に分ける。
    ///
    /// - 金額を含まない区間は次の区間につなげる（「ランチとコーヒー 1200」は 1 件）。
    ///   末尾に金額の無い区間が残ったら、直前の区間につなげる。記録できる金額が 1 つも無ければ空配列
    ///   （おつり・ポイントの額は記録しないので、金額の無い部分として扱う）
    /// - 合計や値引きの額だけの区間（「、合計1250」）は、前の区間に添える（前に区間が無ければ、その額で 1 件）。
    ///   件より先に書いた合計が同じ文の後ろの件をまとめた額なら（「合計900 コーヒー400 ケーキ500」）、次の区間に添える
    ///   （`leadsLaterEntries(_:in:)`）
    /// - 「、」「。」「/」などの強い区切りで分かれた部分を 1 つの文とみなし、日付と割り勘は文ごとに割り当てる
    ///   （「昨日 焼肉12000 4人で割り勘、今日 ランチ 850」のランチは割らず、今日にする）
    ///   - 日付: その件の区間に書かれた日付。無ければ、同じ文の最後の件の後ろに置いた日付
    ///     （「スーパー2480とドラッグ1200 昨日」）、前の件の日付（先頭に置いた共通の日付を引き継ぐ）、
    ///     最後に独立して置いた日付（「ランチ850、コーヒー400、昨日」）の順に使う
    ///   - 割り勘: その件の区間に書かれた割り勘。無ければ、同じ文の最後の件の後ろ・最初の件の前に置いた
    ///     割り勘（「焼肉12000と飲み物3000 3人で割り勘」は両方割る）、最後に独立して置いた割り勘の順に使う。
    ///     割り勘は前の件から引き継がない
    func segments() -> [Segment] {
        guard amounts.contains(where: \.role.isRecordable) else { return [] }
        let inAmount = amountMask()

        // 区切りの位置。width 0 は文字を挟まない境目（「スーパー2480ドラッグ1200」）。
        // afterAmount は、金額の直後の「と」・空白で区切ったか。
        var cuts: [(position: Int, width: Int, isStrong: Bool, afterAmount: Bool)] = []
        for i in chars.indices where !consumed[i] && !inAmount[i] {
            if Self.clauseSeparators.contains(chars[i]) {
                cuts.append((i, 1, true, false))
            } else if isWeakSeparator(at: i) {
                cuts.append((i, 1, false, !Self.weakSeparators.contains(chars[i])))
            } else if startsEntryWithoutSeparator(at: i) {
                cuts.append((i, 0, false, true))
            }
        }
        var pieces: [Piece] = []
        var start = 0
        var afterStrong = true
        var afterAmount = false
        for cut in cuts {
            pieces.append((start..<cut.position, afterStrong, afterAmount))
            start = cut.position + cut.width
            afterStrong = cut.isStrong
            afterAmount = cut.afterAmount
        }
        pieces.append((start..<chars.count, afterStrong, afterAmount))

        // 金額の無い区間を前後につなげ、件と文（clause）を決める。
        var drafts: [(range: Range<Int>, amounts: [Amount], clause: Int)] = []
        var pendingStart: Int?
        var startsClause = true
        var clause = -1
        // 最後の件の後ろに、強い区切りを挟んで置いた金額の無い部分（「、昨日」）の始まり。
        var trailingStart: Int?
        for (index, piece) in pieces.enumerated() {
            if piece.afterStrong { startsClause = true }
            // おつり・ポイントの額は記録しないので、その額だけの部分は金額の無い部分として扱う。
            let pieceAmounts = amounts.filter { piece.range.contains($0.range.lowerBound) && $0.role.isRecordable }
            guard !pieceAmounts.isEmpty else {
                // 金額の直後の空白で切れた、金額の無い部分（「焼肉 12000 割り勘 4人、カフェ 800」の「割り勘 4人」）は、
                // 直前の件の続き。次の件につなげると、強い区切りを越えて割り勘や日付が次の件にかかってしまう。
                if piece.afterAmount, pendingStart == nil, let last = drafts.indices.last {
                    drafts[last].range = drafts[last].range.lowerBound..<piece.range.upperBound
                    continue
                }
                if pendingStart == nil { pendingStart = piece.range.lowerBound }
                if !drafts.isEmpty, piece.afterStrong, trailingStart == nil { trailingStart = piece.range.lowerBound }
                continue
            }
            // 合計や値引きの額だけの部分（「ランチ850、コーヒー400、合計1250」の「合計1250」）は、前の件に添える。
            // 1 件にすると、前の件を足した額や値引きの額を、別の支出として二重に記録するため。前に件が無ければ
            // （「スーパー 合計2480」）、その額で 1 件にする。
            if !pieceAmounts.contains(where: \.role.standsAlone), let last = drafts.indices.last {
                drafts[last].range = drafts[last].range.lowerBound..<piece.range.upperBound
                drafts[last].amounts += pieceAmounts
                pendingStart = nil
                trailingStart = nil
                continue
            }
            // 件より先に書いた合計（「合計900 コーヒー400 ケーキ500」の「合計900」）も、後ろの件をまとめた額なら、記録せずに
            // 次の件に添える（後ろに書いた合計と同じく、記録すると二重になるため）。
            if drafts.isEmpty, leadsLaterEntries(index, in: pieces) {
                if pendingStart == nil { pendingStart = piece.range.lowerBound }
                continue
            }
            if startsClause {
                clause += 1
                startsClause = false
            }
            drafts.append(((pendingStart ?? piece.range.lowerBound)..<piece.range.upperBound, pieceAmounts, clause))
            pendingStart = nil
            trailingStart = nil
        }
        if pendingStart != nil, let last = drafts.indices.last {
            drafts[last].range = drafts[last].range.lowerBound..<chars.count
        }

        // 文ごとの、最後の件の後ろ・最初の件の前に置いた日付と割り勘。
        let validDates = dates.filter { $0.daysAgo != nil }.sorted { $0.range.lowerBound < $1.range.lowerBound }
        var clauseTrailingDate: [Int: Int] = [:]
        var clauseTrailingSplit: [Int: SplitPhrase] = [:]
        var clauseLeadingSplit: [Int: SplitPhrase] = [:]
        var lastDraftOfClause: [Int: Int] = [:]
        var firstDraftOfClause: [Int: Int] = [:]
        for (k, draft) in drafts.enumerated() {
            lastDraftOfClause[draft.clause] = k
            if firstDraftOfClause[draft.clause] == nil { firstDraftOfClause[draft.clause] = k }
        }
        for (clause, k) in lastDraftOfClause {
            let draft = drafts[k]
            let afterAmounts = draft.amounts.last!.range.upperBound
            clauseTrailingDate[clause] = validDates.first {
                draft.range.contains($0.range.lowerBound) && $0.range.lowerBound >= afterAmounts
            }?.daysAgo
            clauseTrailingSplit[clause] = splits.first {
                draft.range.contains($0.wordRange.lowerBound) && $0.lowerBound >= afterAmounts
            }
        }
        for (clause, k) in firstDraftOfClause {
            let draft = drafts[k]
            let beforeAmounts = draft.amounts[0].range.lowerBound
            clauseLeadingSplit[clause] = splits.first {
                draft.range.contains($0.wordRange.lowerBound) && $0.wordRange.upperBound <= beforeAmounts
                    && $0.countRange.upperBound <= beforeAmounts
            }
        }
        let trailingDate = trailingStart.flatMap { start in validDates.first { $0.range.lowerBound >= start }?.daysAgo }
        let trailingSplit = trailingStart.flatMap { start in splits.first { $0.lowerBound >= start } }

        var result: [Segment] = []
        for (k, draft) in drafts.enumerated() {
            let isLastOfClause = lastDraftOfClause[draft.clause] == k
            let isFirstOfClause = firstDraftOfClause[draft.clause] == k
            let ownDates = validDates.filter { draft.range.contains($0.range.lowerBound) }.compactMap(\.daysAgo)

            var daysAgo = ownDates.first
            if daysAgo == nil, !isLastOfClause { daysAgo = clauseTrailingDate[draft.clause] }
            if daysAgo == nil, let previous = result.last { daysAgo = previous.daysAgo }
            if daysAgo == nil { daysAgo = trailingDate }

            var split = splits.first { draft.range.contains($0.wordRange.lowerBound) }
            if split == nil, !isLastOfClause { split = clauseTrailingSplit[draft.clause] }
            if split == nil, !isFirstOfClause { split = clauseLeadingSplit[draft.clause] }
            if split == nil { split = trailingSplit }

            var candidates = ownDates
            if let daysAgo, !candidates.contains(daysAgo) { candidates.append(daysAgo) }
            // 区間の中の金額すべて（記録しないおつり・ポイントも、メモから除くために含める）。
            var segmentAmounts = amounts.filter { draft.range.contains($0.range.lowerBound) }
            guard let chosen = Self.chooseAmount(in: &segmentAmounts) else { continue }
            result.append(Segment(
                range: draft.range,
                amount: chosen,
                amounts: segmentAmounts,
                daysAgo: daysAgo,
                dateCandidates: candidates,
                split: split
            ))
        }
        return result
    }

    /// 区切りで分けた部分（`segments()` の途中）。
    private typealias Piece = (range: Range<Int>, afterStrong: Bool, afterAmount: Bool)

    /// `pieces[index]`（合計の額だけの、件より先に書いた部分）が、同じ文の後ろの件をまとめた合計か。
    ///
    /// 合計の語と金額だけ（「合計900」）なら、後ろの件の見出しの合計とみなす。品目も書いたもの（「カフェ 合計1200」）は、
    /// 後ろの件の金額を足した額と同じときだけにする（「スーパー 合計2480 カフェ 400」は、スーパーの合計とカフェの 2 件として
    /// 読む。品目の合計だけを書いた記録（「スーパー 合計2480」）を、後ろに続けた別の件のせいで消さないため）。
    private func leadsLaterEntries(_ index: Int, in pieces: [Piece]) -> Bool {
        let own = amounts.filter { pieces[index].range.contains($0.range.lowerBound) && $0.role.isRecordable }
        guard let total = own.last(where: { $0.role == .total }), !own.contains(where: \.role.standsAlone) else {
            return false
        }
        var later: [Amount] = []
        for piece in pieces[(index + 1)...] {
            if piece.afterStrong { break }
            later += amounts.filter { piece.range.contains($0.range.lowerBound) && $0.role.standsAlone }
        }
        guard !later.isEmpty else { return false }
        if text(in: pieces[index].range, excluding: own.map(\.range)).isEmpty { return true }
        return later.reduce(0) { $0 + $1.value } == total.value
    }

    /// 1 件の区間の金額から、その件の金額を選ぶ。採らない額には `isDiscount`・`isSupplementary` を付ける。
    ///
    /// 1 人分の額 → 税込みの額 → 最後のふつうの額の順に採る。ふつうの額も税込みの額も無ければ（「スーパー 合計2480」
    /// 「クーポン 100円引き」）、添えた額（おつり・ポイントを除く）の最後を採る。
    private static func chooseAmount(in amounts: inout [Amount]) -> Amount? {
        // 正の金額の後ろに置いたマイナスの額（「ランチ 850(-100引き)」）は値引きの説明。最後の金額として採ると、
        // 850 円の支出が 100 円の返金（収入）にすり替わるため、その件の金額の候補から外す。
        if let firstPositive = amounts.firstIndex(where: { !$0.isNegative && $0.role.isRecordable }) {
            for j in amounts.indices where j > firstPositive && amounts[j].isNegative {
                amounts[j].isDiscount = true
            }
        }
        // 税込みの額があれば、同じ件のほかのふつうの額は税抜きの値段（「ランチ 1000円 (税込1100円)」の 1000）。
        // 払った額は税込みの額なので、ほかの額は採らず、メモからも除く。
        if amounts.contains(where: { $0.role == .taxIncluded && !$0.isDiscount }) {
            for j in amounts.indices
            where amounts[j].role == .primary && !amounts[j].isPerPerson && !amounts[j].isNegative {
                amounts[j].role = .taxExcluded
            }
        }
        let preferred = amounts.indices.filter {
            !amounts[$0].isDiscount && (amounts[$0].role == .primary || amounts[$0].role == .taxIncluded)
        }
        let usable = preferred.isEmpty
            ? amounts.indices.filter { !amounts[$0].isDiscount && amounts[$0].role.isRecordable }
            : preferred
        for j in amounts.indices where !usable.contains(j) {
            amounts[j].isSupplementary = true
        }
        let chosen = usable.last { amounts[$0].isPerPerson }
            ?? usable.last { amounts[$0].role == .taxIncluded }
            ?? usable.last
        return chosen.map { amounts[$0] }
    }

    /// `i` の文字（「と」・空白・「+」）で件を区切るか。「、」などの強い区切りは `clauseSeparators`。
    ///
    /// 「と」と空白は、語の一部や語の間にも出てくるので、金額の直後にあるときだけ区切りとみなす。
    /// 空白は、金額の後ろに空白を挟んで書いた人数や数量の句（「焼肉12000 4人で割り勘」「ビール 500 2本」）の直後でも区切る。
    /// 金額を先に書く並び（「850 ランチ 400 コーヒー」）では、反対に次の金額の直前で区切る。
    /// どちらの並びでも、次の金額が前の金額の説明（1 人分の額・値引き・税込み・合計など）なら空白では区切らない
    /// （`continuesPreviousAmount(after:)`）。
    private func isWeakSeparator(at i: Int) -> Bool {
        let c = chars[i]
        if Self.weakSeparators.contains(c) { return true }
        guard c == "と" || c.isWhitespace else { return false }
        if amountFirst {
            // 語の後ろ、次の金額の前（「850 ランチ 400」の 400 の前）。「850 900」のように金額が続くところでは区切らない。
            guard let next = nextNonSpace(from: i + 1), amounts.contains(where: { $0.range.lowerBound == next }),
                  let previous = previousNonSpace(before: i)
            else { return false }
            if c.isWhitespace, continuesPreviousAmount(after: i) { return false }
            return !amounts.contains { $0.range.upperBound == previous + 1 }
        }
        // 同じ文でほかの件より先に書いた値引き（「クーポン100円引き ランチ 850」）の直後では区切らない。
        // 値引きは後ろの金額の説明で、区切ると値引きの額だけで別の支出（¥100）になるため。
        if endsLeadingDeduction(at: i) { return false }
        // 「と」は金額の直後（「2480とドラッグ」「850円と」）だけ。「ひとり」「おとうふ」「とんかつ」の
        // ように語の中や頭の「と」で割ると、メモが語の途中で切れた記録ができるため。
        if c == "と" { return endsAmount(at: i) }
        // 金額の直後の空白は、次に語が続くなら区切る（「パン200 おとうふ100」「ランチ850 とんかつ弁当900」）。
        // 金額の後ろの人数や数量の句の直後の空白も同じ（「焼肉12000 4人で割り勘 ランチ 850」）。区切らないと、
        // 後ろの件と 1 件にまとめられ、前の金額が消えて、割り勘が後ろの件の金額にかかるため。
        guard endsAmount(at: i) || endsPhraseAfterAmount(at: i),
              let next = nextNonSpace(from: i + 1), !continuesPreviousAmount(after: i)
        else { return false }
        // 次が割り勘の語なら、前の件の続き（「焼肉 12000 割り勘 4人 カフェ 800」の「割り勘 4人」）。
        // ここで区切ると、割り勘が後ろの件の金額にかかるため。
        if startsSplitWord(at: next) { return false }
        // 次が日付・時刻として読み終えた数字なら区切る（「9/26 ランチ 850 9/27 カフェ 400」の 9/27 の前）。
        // 語で書いた日付（「昨日」）と同じ扱いにする。区切らないと、前の金額が消えて 1 件になるため。
        // 後ろに語が続かない日付（「ランチ 850 9/26」）は、金額の無い部分として前の件に戻る。
        if consumed[next] { return true }
        // 次が金額なら区切らない。「ランチ 850 900」は 1 件として読む。金額でない数字（「ビール 500 2本」の 2本、
        // 「ランチ 850 2F」の 2F）からは区切るが、その後ろに金額が無ければ、金額の無い部分として前の件に戻る。区切らないと、
        // 「ランチ 850 2F カフェ 400」の 2F の後ろの件と 1 件にまとめられ、前の金額が消えるため。
        return !amounts.contains { $0.range.lowerBound == next }
    }

    /// 空白 `i` の直前までが、金額の後ろに空白を挟んで続けた人数・数量・割り勘の句（「焼肉12000 4人で割り勘」の
    /// 「4人で割り勘」、「ビール 500 2本」の「2本」、「焼肉 12000 割り勘 4人」の「割り勘 4人」）か。
    private func endsPhraseAfterAmount(at i: Int) -> Bool {
        var end = i
        var sawPhrase = false
        while let last = previousNonSpace(before: end) {
            if endsAmount(at: last + 1) { return sawPhrase }
            // 空白で区切った 1 語をさかのぼる。
            var start = last
            while start > 0, !chars[start - 1].isWhitespace { start -= 1 }
            guard startsQuantityPhrase(at: start) || startsSplitWord(at: start) else { return false }
            sawPhrase = true
            end = start
        }
        return false
    }

    /// `i` から割り勘の語（「割り勘」「わりかん」…）が始まるか。
    private func startsSplitWord(at i: Int) -> Bool {
        !consumed[i] && Self.splitWords.contains { has($0, at: i) }
    }

    /// `i` から人数や数量の句（「4人」「2本」「3-4人」「2〜3杯」）が始まるか。金額や日付として読んだ数字は除く。
    private func startsQuantityPhrase(at i: Int) -> Bool {
        guard let run = digitRun(at: i), !amounts.contains(where: { $0.range.contains(i) }) else { return false }
        var end = run.end
        if end + 1 < chars.count, Self.rangeSigns.contains(chars[end]), let upper = digitRun(at: end + 1) {
            end = upper.end
        }
        return Self.startsQuantity(chars, at: end)
    }

    /// `i` の後ろで次に出てくる金額が、前の金額と同じ件の説明か。
    ///
    /// - 同じ文の中の 1 人分の額（「焼肉 12000 ひとり3000」「12000 焼肉 4人で割り勘 1人3000」の 1人3000）。
    ///   総額と 1 人分の額を別の件にすると、同じ支出を 2 度記録してしまう
    /// - すぐ後ろ（空白だけを挟む）か括弧の中の、役目の語の付いた額（「ランチ 1000円 (税込1100円)」「850 値引き100」
    ///   「コーヒー400 合計1250」「850円 おつり150円」）。払った額の言い換えや内訳で、別の支出ではない
    /// - 金額のすぐ後ろ（空白だけを挟む）か括弧の中のマイナスの額（「ランチ 1000 -200」「ランチ 850 (-100引き)」）。
    ///   値引きの説明で、別の返金の記録ではない。語を挟んだもの（「ランチ 850 返金 -500」）は別の件
    private func continuesPreviousAmount(after i: Int) -> Bool {
        guard let next = amounts.first(where: { $0.range.lowerBound > i }) else { return false }
        let between = i..<next.range.lowerBound
        if between.contains(where: { !consumed[$0] && Self.clauseSeparators.contains(chars[$0]) }) { return false }
        if next.isPerPerson { return true }
        guard let start = nextNonSpace(from: i + 1) else { return false }
        let followsDirectly = start == next.range.lowerBound
            || (Self.openingPunctuation.contains(chars[start]) && nextNonSpace(from: start + 1) == next.range.lowerBound)
        if next.role != .primary { return followsDirectly }
        return next.isNegative && endsAmount(at: i) && followsDirectly
    }

    /// 区切りの文字を挟まずに次の件が始まるか（「スーパー2480ドラッグ1200」の「ド」の前）。
    ///
    /// 型番や店名の数字（「iPhone15ケース2000」「セブン11で500」「100円ショップで500円」）で割らないよう、
    /// 次の条件がすべてそろうときだけ区切る。
    /// - 金額の直後から次の金額の直前までが、カタカナの 1 語だけ（空白を挟まない）。
    ///   「ドラクエ12ソフト 8000」「コーラ500ペットボトル 160」のように、語の後ろに空白を置いて金額を
    ///   書いたものは、数字が品目の一部（型番や容量）なので割らない
    /// - 金額が 2 桁以上で、前に英字が付いていない
    private func startsEntryWithoutSeparator(at i: Int) -> Bool {
        guard !amountFirst, Self.isKatakana(chars[i]),
              let amount = amounts.first(where: { $0.range.upperBound == i }), !endsLeadingDeduction(at: i)
        else { return false }
        if amount.range.lowerBound > 0, chars[amount.range.lowerBound - 1].isASCIILetter { return false }
        guard chars[amount.range].filter(\.isASCIIDigit).count >= 2,
              let next = amounts.first(where: { $0.range.lowerBound >= i })
        else { return false }
        var j = i
        while j < next.range.lowerBound, !consumed[j], Self.isKatakana(chars[j]) { j += 1 }
        return j == next.range.lowerBound
    }

    /// `i` の文字が、語の一部（使い終えておらず、空白や区切りの記号でない）か。
    private func isWordCharacter(at i: Int) -> Bool {
        !consumed[i] && !chars[i].isWhitespace && !Self.clauseSeparators.contains(chars[i])
            && !Self.weakSeparators.contains(chars[i])
    }

    /// `i` の直前で金額が終わっているか（`i` が金額の範囲のすぐ後ろか）。
    private func endsAmount(at i: Int) -> Bool {
        amounts.contains { $0.range.upperBound == i }
    }

    /// `i` の直前で終わる金額が、同じ文（強い区切りまで）のほかの件の金額より先に書いた値引き
    /// （「クーポン100円引き ランチ 850」の「100円引き」）か。
    ///
    /// 前に件のある値引き（「ランチ 850 100円引き カフェ 400」）は前の件の説明なので含めない。その直後では、
    /// これまでどおり次の件へ区切る。
    private func endsLeadingDeduction(at i: Int) -> Bool {
        guard let amount = amounts.first(where: { $0.range.upperBound == i }), amount.role == .deduction else {
            return false
        }
        let clauseStart = (0..<amount.range.lowerBound)
            .last { !consumed[$0] && Self.clauseSeparators.contains(chars[$0]) }
            .map { $0 + 1 } ?? 0
        return !amounts.contains {
            $0.role.standsAlone && (clauseStart..<amount.range.lowerBound).contains($0.range.lowerBound)
        }
    }

    private func amountMask() -> [Bool] {
        var mask = Array(repeating: false, count: chars.count)
        for amount in amounts {
            for i in amount.range { mask[i] = true }
        }
        return mask
    }

    // MARK: - メモ

    /// 区間の文字から、使い終えた部分と `excluding` を除き、空白と端の記号を整えた文字列。
    func text(in range: Range<Int>, excluding: [Range<Int>] = []) -> String {
        var raw = ""
        var skipped = false
        for i in range {
            guard (!consumed[i] || unreadDate[i]) && !excluding.contains(where: { $0.contains(i) }) else {
                skipped = true
                continue
            }
            // 金額などを除いた跡は語の区切りにする。詰めると、前後の語が 1 語になる（「ランチ850円カード払い」が
            // 「ランチカード払い」になり、払い方の言葉を品目から除けなかった）。ひらがなが続くとき（「ランチ850とコーヒー」の
            // 「と」）は、前の語につながる助詞なので詰める。
            if skipped, !raw.isEmpty, !Self.isHiragana(chars[i]) { raw.append(" ") }
            skipped = false
            raw.append(chars[i])
        }
        // 金額を除いた跡に残る空の括弧（「ランチ 1000円 (税込1100円)」の「()」）は落とす。
        raw = raw.replacingOccurrences(of: #"[(\[「【]\s*[)\]」】]"#, with: " ", options: .regularExpression)
        // 語の端に残った区切りの記号（「ランチ 850、100円引き」から 850 を除いた「、100円引き」の「、」）は落とす。
        var words = raw.split(whereSeparator: \.isWhitespace)
            .map { $0.trimmingCharacters(in: Self.wordEdgeSeparators) }
            .filter { !$0.isEmpty }
        // 空白で区切った跡に 1 語で残る「と」（「スーパー2480 と ドラッグ1200」の 2 件目の頭）は落とす。
        while words.first == "と" { words.removeFirst() }
        while words.last == "と" { words.removeLast() }
        var text = words.joined(separator: " ")
            .trimmingCharacters(in: Self.trimmedEdges)
        // 金額や割り勘の語を抜いた跡に残る助詞（「ランチで850」の「で」、「1000円を」の「を」）を落とす。
        // 先頭の「で」は「でんき」のような語の頭でありうるので、先頭は「を」だけにする。
        while let last = text.last, Self.trailingParticles.contains(last) {
            text.removeLast()
            text = text.trimmingCharacters(in: Self.trimmedEdges)
        }
        while text.first == "を" {
            text.removeFirst()
            text = text.trimmingCharacters(in: Self.trimmedEdges)
        }
        return text
    }

    /// 金額・日付・人数・割り勘の語をすべて除いた文字列。AI が返した品目から、品目でない部分を取り除くのに使う。
    func textWithoutNumbers() -> String {
        let ranges = amounts.map(\.range) + people.map(\.range) + splitWordRanges()
        return text(in: 0..<chars.count, excluding: ranges)
    }

    // MARK: - 日付

    /// 「昨日」「一昨日」などの語。同じ語が何度出てきても、すべて日付として使い終える。
    private mutating func scanDateWords() {
        for (word, days) in Self.dateWords {
            while let range = firstRange(of: word) {
                consumeDate(range, daysAgo: days)
            }
        }
    }

    /// 数字で書いた日付・時刻・電話番号を、金額を読む前に使い終える。
    ///
    /// 先に済ませるのは、「9/26」「12:30」「090-1234-5678」の数字を金額として読まないため。
    private mutating func scanNumericDates(now: Date, calendar: Calendar) {
        var i = 0
        while i < chars.count {
            guard let run = digitRun(at: i) else {
                i += 1
                continue
            }
            i = matchNumericDate(run, at: i, now: now, calendar: calendar) ?? run.end
        }
    }

    /// `i` から始まる数字の並びが日付・時刻・電話番号の表記なら使い終え、その後ろの位置を返す。
    private mutating func matchNumericDate(
        _ a: (value: Int, end: Int, length: Int), at i: Int, now: Date, calendar: Calendar
    ) -> Int? {
        let n = chars.count
        // 小数や時刻の後ろ半分（「1.5」の 5、「12:30」の 30）から読み始めない。
        if i >= 2, chars[i - 1] == "." || chars[i - 1] == ":", chars[i - 2].isASCIIDigit { return nil }

        // 「3日前」。1 年より前は書き間違いとみなして日付にしない。
        if has("日前", at: a.end), a.value <= 366 {
            return consumeDate(i..<(a.end + 2), daysAgo: a.value)
        }

        // 和暦（「R7/9/26」「令和7年9月26日」）。
        var eraBase: Int?
        var start = i
        if a.length <= 2 {
            if i >= 1, let base = Self.eraLetters[chars[i - 1]], i < 2 || !chars[i - 2].isASCIILetter, !consumed[i - 1] {
                eraBase = base
                start = i - 1
            } else if i >= 2, let era = Self.eraWords.first(where: { has($0.name, at: i - 2) }), !consumed[i - 2] {
                eraBase = era.base
                start = i - 2
            }
        }
        // 年の数字を西暦にする。4 桁はそのまま、2 桁は 2000 年代、和暦は元号の年から。
        let year: Int? = eraBase.map { $0 + a.value } ?? (a.length == 4 ? a.value : a.length == 2 ? 2000 + a.value : nil)
        // 日付の前に置いた「先月」「去年」のような語（「先月25日」「去年10/1」）。語の指す月・年で読み、語も日付として使い終える。
        // 語と組にならない日付（「去年25日」「先月10/1」「去年2025/10/1」）は、どの日か決められないので日付として読まない
        // （今日の記録にして、語と日付はメモに残す）。語を見ずに読むと、「先月25日」が今月の 25 日のような、違う月の日付で
        // 黙って記録されるため。
        let relative = relativePeriod(endingBefore: start)

        // 「2025年9月26日」。成り立たない日付（2026年2月30日）も、全体を日付の表記として使い終える。
        // 「年」「月」の後ろの空白（「2025年 9月 26日」）は読み飛ばす。
        if let year, has("年", at: a.end), let m = digitRun(at: skippingSpaces(from: a.end + 1)), m.length <= 2,
           has("月", at: m.end), let d = digitRun(at: skippingSpaces(from: m.end + 1)), d.length <= 2, has("日", at: d.end) {
            let days = relative == nil
                ? DateExpression.daysAgo(year: year, month: m.value, day: d.value, now: now, calendar: calendar) : nil
            return consumeDate((relative?.start ?? start)..<(d.end + 1), daysAgo: days)
        }
        // 「9月26日」。成り立たない日付（9月31日）も使い終える（「31日」だけを今月の日として読まないため）。
        // 年を指す語の後ろ（「昨年10月1日」）はその年の月日にする。
        if eraBase == nil, a.length <= 2, has("月", at: a.end), let d = digitRun(at: skippingSpaces(from: a.end + 1)),
           d.length <= 2, has("日", at: d.end) {
            let days: Int?
            if let relative {
                days = relative.daysAgo(month: a.value, day: d.value, now: now, calendar: calendar)
            } else {
                days = DateExpression.daysAgo(month: a.value, day: d.value, now: now, calendar: calendar)
            }
            return consumeDate((relative?.start ?? i)..<(d.end + 1), daysAgo: days)
        }

        // 「/」「-」「.」でつないだ日付（「2026/9/26」「25/9/26」「9/26」「9-26」「9.26」）と電話番号。
        if a.end < n, Self.dateSeparators.contains(chars[a.end]), let b = digitRun(at: a.end + 1) {
            let separator = chars[a.end]
            // 「-」「.」は日付のほかに、型番（「PS5-2」）・版（「ver1.2」）・小数（「1.5」）・幅（「3-4人」）にも使う。
            // 英字や「.」に続く数字は日付にしない（和暦の略記「R7」の R は除く）。「/」は日付のほかにほぼ使わないので見ない。
            let isDateContext = separator == "/" || eraBase != nil
                || !(i >= 1 && (chars[i - 1].isASCIILetter || chars[i - 1] == "."))
            // 3 つ組を先に見る。「25/9/26」の「25/9」だけを日付にすると、残った 26 が ¥26 の記録になるため。
            if b.end < n, chars[b.end] == separator, let c = digitRun(at: b.end + 1) {
                let followedByMore = c.end + 1 < n && chars[c.end] == separator && chars[c.end + 1].isASCIIDigit
                if !followedByMore, isDateContext, b.length <= 2, c.length <= 2,
                   year != nil || (separator == "/" && a.length <= 2) {
                    // 年から書いた日付は、年も含めて使い終える。年を残すと、2026 が ¥2,026 の記録になるため。
                    let days = relative == nil ? year.flatMap {
                        DateExpression.daysAgo(year: $0, month: b.value, day: c.value, now: now, calendar: calendar)
                    } : nil
                    return consumeDate((relative?.start ?? start)..<c.end, daysAgo: days)
                }
                // 「090-1234-5678」のように「-」で 3 つ以上つないだ数字（電話番号など）は、金額にも日付にもしない。
                if separator == "-", eraBase == nil {
                    var end = c.end
                    while end + 1 < n, chars[end] == "-", let next = digitRun(at: end + 1) { end = next.end }
                    consume(i..<end)
                    return end
                }
            }
            if eraBase == nil, a.length <= 2, b.length <= 2 {
                let days = DateExpression.daysAgo(month: a.value, day: b.value, now: now, calendar: calendar)
                // 後ろに人数や数量の語が続くもの（「3-4人」「2-3個」）は幅で、日付ではない。
                let followedByQuantity = Self.startsQuantity(chars, at: b.end)
                let isDate: Bool
                switch separator {
                case "/":
                    // 1〜2 桁どうしを「/」でつないだものは、日付として成り立たなくても（9/31、13/5）使い終える。
                    // 残すと、数字が金額になり、「/」で別の件にも分かれて、余計な記録が黙って増えるため。
                    isDate = true
                case "-":
                    isDate = days != nil && isDateContext && !followedByQuantity
                case ".":
                    // 「.」でつないだ月日は、日を 2 桁で書いたとき（「9.26」「10.05」）だけ日付にする。
                    // 「1.5」「10.5」は小数として書くことが多く、日付として読むと何か月も前や先の記録に黙ってなるため。
                    // 「8.5万」「1.5L」のように位や単位が続くものも小数として読む。
                    isDate = days != nil && isDateContext && !followedByQuantity && b.length == 2
                        && !isDecimalAmount(endingAt: b.end)
                default:
                    isDate = false
                }
                if isDate {
                    // 年を指す語の後ろ（「去年10/1」）はその年の月日にする。
                    guard let relative else { return consumeDate(i..<b.end, daysAgo: days) }
                    let combined = relative.daysAgo(month: a.value, day: b.value, now: now, calendar: calendar)
                    return consumeDate(relative.start..<b.end, daysAgo: combined)
                }
            }
        }

        // 「12:30」。時刻は金額にも区切りにもしない。
        if a.length <= 2, a.value <= 24, a.end < n, chars[a.end] == ":", let b = digitRun(at: a.end + 1),
           b.length == 2, b.value <= 59 {
            consume(i..<b.end)
            return b.end
        }

        // 「26日」。日だけのときは今月のその日。「3日間」「1日分」「2日目」「3日後」「2泊3日」は期間や順番、
        // 「1日1回」「1日あたり」は割合なので読まない。月を指す語の後ろ（「先月25日」「来月1日」）はその月の日にする。
        if eraBase == nil, a.length <= 2, (1...31).contains(a.value), has("日", at: a.end),
           !(a.end + 1 < n && Self.dayCountSuffixes.contains(chars[a.end + 1])), !(i >= 1 && chars[i - 1] == "泊"),
           !Self.perDayWords.contains(where: { has($0, at: a.end + 1) }),
           !(digitRun(at: a.end + 1).map { Self.startsQuantity(chars, at: $0.end) } ?? false) {
            let days: Int?
            if let relative {
                days = relative.daysAgo(day: a.value, now: now, calendar: calendar)
            } else {
                days = DateExpression.daysAgo(day: a.value, now: now, calendar: calendar)
            }
            return consumeDate((relative?.start ?? i)..<(a.end + 1), daysAgo: days)
        }
        return nil
    }

    /// 日付の前に置いた、月や年を語で指す言い回し（「先月」「去年の」）。
    private struct RelativePeriod {
        /// 語の始まり（日付の表記に含めて使い終える）。
        var start: Int
        /// 月を指す語か（false なら年を指す語）。
        var isMonth: Bool
        /// 今月・今年からずらす数（先月・去年は -1）。
        var offset: Int

        /// 語の後ろの日だけの表記（「先月25日」）が何日前か。月を指す語とだけ組にする（「去年25日」は何月か決められないので nil）。
        func daysAgo(day: Int, now: Date, calendar: Calendar) -> Int? {
            isMonth ? DateExpression.daysAgo(monthOffset: offset, day: day, now: now, calendar: calendar) : nil
        }

        /// 語の後ろの月日（「去年10/1」）が何日前か。年を指す語とだけ組にする（「先月10/1」は月を 2 つ書いていて決められないので nil）。
        func daysAgo(month: Int, day: Int, now: Date, calendar: Calendar) -> Int? {
            isMonth ? nil : DateExpression.daysAgo(yearOffset: offset, month: month, day: day, now: now, calendar: calendar)
        }
    }

    /// `start` の直前（空白と「の」を挟んでもよい）に置いた、月や年を語で指す言い回し（「先月」「先月の」「去年 」）。
    private func relativePeriod(endingBefore start: Int) -> RelativePeriod? {
        var end = start
        while end > 0, chars[end - 1].isWhitespace { end -= 1 }
        if end > 0, chars[end - 1] == "の", !consumed[end - 1] {
            end -= 1
            while end > 0, chars[end - 1].isWhitespace { end -= 1 }
        }
        for word in Self.relativePeriodWords {
            let wordStart = end - word.text.count
            guard wordStart >= 0, has(word.text, at: wordStart), !(wordStart..<end).contains(where: { consumed[$0] })
            else { continue }
            return RelativePeriod(start: wordStart, isMonth: word.isMonth, offset: word.offset)
        }
        return nil
    }

    /// 「9.26」の後ろに位や単位が続き、小数（「8.5万」「1.5L」）として読むべきか。
    private func isDecimalAmount(endingAt end: Int) -> Bool {
        guard end < chars.count else { return false }
        if Self.smallUnits[chars[end]] != nil || Self.bigUnits[chars[end]] != nil || chars[end] == "円" { return true }
        return Self.counters.contains { has($0, at: end) }
    }

    /// 日付の表記を使い終え、直後の助詞も一緒に使い終える。その後ろの位置を返す。
    ///
    /// 「昨日の飲み会」の「の」を残すと、メモが「の飲み会」になるため（助詞の見分け方は `takesParticle(at:)`）。
    /// 日付として成り立たないもの（`daysAgo` が nil）は、金額としては読まないが、メモには残す（`unreadDate`）。
    @discardableResult
    private mutating func consumeDate(_ range: Range<Int>, daysAgo: Int?) -> Int {
        var end = range.upperBound
        if end < chars.count, !consumed[end], takesParticle(at: end) {
            end += 1
        }
        consume(range.lowerBound..<end)
        if daysAgo == nil {
            for j in range.lowerBound..<end { unreadDate[j] = true }
        }
        dates.append(DatePhrase(range: range.lowerBound..<end, daysAgo: daysAgo))
        return end
    }

    /// 日付の直後の `i` の文字が、日付と一緒に使い終える助詞（「の」「は」「も」「に」）か。
    ///
    /// 次がひらがなのときは、語の頭（「昨日のり」「今日はちみつ」「昨日もやし」「昨日にんじん」）のことがあるので分けて見る。
    /// - 次が「お」「ご」（「昨日のお茶」「今日もご飯」）なら助詞。語の頭に付く丁寧の「お」「ご」なので
    /// - 「の」「は」は、続くひらがなが 1 文字だけ（「のり」「のど飴」「のみ」）か、知っている語（「はちみつ」）なら語の頭。
    ///   それ以外（「昨日のうどん」「昨日はそば」）は助詞。助詞として使うことが多いので、語の頭とみなすのは狭くする
    /// - 「も」「に」は語の頭とみなす（「もやし」「にんじん」「にら」）
    private func takesParticle(at i: Int) -> Bool {
        let c = chars[i]
        guard Self.dateParticles.contains(c) else { return false }
        guard i + 1 < chars.count, Self.isHiragana(chars[i + 1]) else { return true }
        if Self.honorificPrefixes.contains(chars[i + 1]) { return true }
        guard c == "の" || c == "は" else { return false }
        var runEnd = i + 1
        while runEnd < chars.count, Self.isHiragana(chars[runEnd]) { runEnd += 1 }
        if runEnd - (i + 1) == 1 { return false }
        return !Self.wordsStartingWithParticle.contains(String(chars[i..<runEnd]))
    }

    /// `i` から始まる、使い終えていない半角数字の並び。数字の途中からは読まない。
    private func digitRun(at i: Int) -> (value: Int, end: Int, length: Int)? {
        guard i < chars.count, chars[i].isASCIIDigit, !consumed[i],
              i == 0 || !chars[i - 1].isASCIIDigit
        else { return nil }
        var end = i
        var value = 0
        while end < chars.count, chars[end].isASCIIDigit, !consumed[end] {
            // 桁が多すぎるもの（電話番号など）は日付にならないので、桁あふれする前に打ち切る。
            guard end - i < Self.maximumDigits else { return nil }
            value = value * 10 + Int(chars[end].asciiValue! - 0x30)
            end += 1
        }
        return (value, end, end - i)
    }

    // MARK: - 金額と人数

    private mutating func scanAmounts() {
        let numbers = Self.numbers(in: chars, skipping: consumed)
        // 記号のすぐ後ろの数字（「コーヒー×2 800」の 2）。ほかに金額があれば個数とみなして捨てる。
        var afterMultiplySign: [Amount] = []
        var k = 0
        while k < numbers.count {
            let number = numbers[k]
            let end = number.range.upperBound

            // 「4人」「4名」。割り勘の語があるかは後で見る。「3人前」は量なので人数にしない。
            if number.isPlainInteger, !number.hasLeadingZero,
               (has("人", at: end) && !has("人前", at: end)) || has("名", at: end) {
                let upper = has("で", at: end + 1) ? end + 2 : end + 1
                // 「3-4人」の「3-」も人数の表記に含める（下の幅の読み方で金額にしなかった数字を、メモにも残さない）。
                var lower = number.range.lowerBound
                if k >= 1, isQuantityRange(numbers[k - 1], number) { lower = numbers[k - 1].range.lowerBound }
                people.append((number.value, lower..<upper))
                k += 1
                continue
            }
            // 「3-4人」「2〜3個」の 3・2 は人数や数量の幅の下限で、金額ではない（上限の方を人数や数量として読む）。
            if k + 1 < numbers.count, isQuantityRange(number, numbers[k + 1]) {
                k += 1
                continue
            }
            // 「500×3」。単価と個数を掛けた額を 1 つの金額にする。個数を金額として採らないため。
            if k + 1 < numbers.count, let product = product(of: number, and: numbers[k + 1]) {
                amounts.append(product)
                k += 2
                continue
            }
            if let amount = amount(from: number) {
                // 「×2」「x2」のように記号に続けて書いた数字は、個数のことが多い（前に単価が無い「コーヒー×2 800」）。
                // ほかに金額が無ければ金額として読む（「x 500」「×500」を「金額が無い」にしない）。
                let lower = number.range.lowerBound
                if lower >= 1, isMultiplySign(at: lower - 1), amount.range.lowerBound == lower {
                    afterMultiplySign.append(amount)
                } else {
                    amounts.append(amount)
                }
            }
            k += 1
        }
        removeNameNumbers()
        // 記録できる額が無いときだけ（おつり・ポイントの額は数えない）。
        if !amounts.contains(where: \.role.isRecordable) { amounts += afterMultiplySign }
    }

    /// 語に付いた数字の形（`removeNameNumbers()`）。
    private enum NameGlue {
        /// 語に付いていない。
        case none
        /// 後ろに英字か漢字が続く数字（「2次会」「3D」「4DX」「2F」）と、漢字の後ろの 1 桁（「単3」「第2」）。
        case word
        /// 名前の後ろに付けて、空白が続く数字。英字の後ろ（「iPhone15 」「PS5 」。桁によらない）か、語の後ろの 2 桁まで
        /// （「セブン11 」）。
        case name
    }

    /// 語や名前の一部の数字（「2次会」「3D」「単3」「iPhone15」「セブン11」）を、ほかに金額があれば金額から外す。
    ///
    /// 外さないと、最後の金額として採られて払った額がすり替わる（「飲み会 5000 2次会」が ¥2）か、名前の数字だけで別の件になる
    /// （「iPhone15 ケース 2000」が ¥15 と ¥2,000、「電池 400 単3」が ¥400 と ¥3）。外した数字はメモに語のまま残る。
    /// - 後ろに字が続く数字と、漢字の後ろの 1 桁（`NameGlue.word`）: 同じ文に、そうでないほかの金額があれば外す
    /// - 名前の後ろの数字（`NameGlue.name`）: 同じ文の後ろの、語に付いていない金額が、語から離して書いてあれば外す
    ///   （「iPhone15 ケース 2000」「セブン11 おにぎり 150」）。金額を品目に付けて書く並び（「もやし38 豆腐98 牛乳198」
    ///   「Netflix1490 Spotify980」）では、数字はそれぞれの品目の金額なので外さない
    ///
    /// ほかに金額が無ければ外さない（「PS5」「1100税込」だけなら、その数字を金額として記録し、返事で直せるようにする）。
    private mutating func removeNameNumbers() {
        let glue = amounts.map(nameGlue(of:))
        let clauses = amounts.map { clauseIndex(of: $0.range.lowerBound) }
        let removed = Set(amounts.indices.filter { k in
            switch glue[k] {
            case .none:
                return false
            case .word:
                return amounts.indices.contains {
                    $0 != k && clauses[$0] == clauses[k] && glue[$0] != .word && amounts[$0].role.isRecordable
                }
            case .name:
                guard let next = amounts.indices.first(where: {
                    $0 > k && clauses[$0] == clauses[k] && glue[$0] == .none && amounts[$0].role.isRecordable
                }) else { return false }
                return isWrittenApart(amounts[next])
            }
        })
        amounts = amounts.indices.filter { !removed.contains($0) }.map { amounts[$0] }
    }

    /// 金額が語や名前に付いた数字か。「¥」「-」「円」や役目の語・1 人分の言い回しの付いた額と掛け算は、金額として書いたものなので見ない。
    private func nameGlue(of amount: Amount) -> NameGlue {
        let range = amount.range
        guard amount.role == .primary, !amount.isPerPerson, !amount.isNegative, amount.unitPrice == nil,
              chars[range.lowerBound].isASCIIDigit, chars[range.upperBound - 1].isASCIIDigit
        else { return .none }
        let before = range.lowerBound > 0 && !consumed[range.lowerBound - 1] ? chars[range.lowerBound - 1] : nil
        let after = range.upperBound < chars.count && !consumed[range.upperBound] ? chars[range.upperBound] : nil
        // 「円」「税込」「込み」「引き」は金額に添える語なので、語の一部にしない。
        if let after, after.isASCIILetter || after.isKanji, !Self.amountSuffixes.contains(after),
           !Self.deductionSuffixes.contains(where: { has($0, at: range.upperBound) }) {
            return .word
        }
        let digits = range.count
        if let before, before.isKanji, digits == 1 { return .word }
        guard let before, let after, after.isWhitespace else { return .none }
        return before.isASCIILetter || (before.isJapaneseLetter && digits <= 2) ? .name : .none
    }

    /// 金額を語から離して書いたか（前が空白・記号・入力の頭）。「ケース 2000」は離して、「牛乳198」は語に付けて書いたもの。
    private func isWrittenApart(_ amount: Amount) -> Bool {
        let lower = amount.range.lowerBound
        return lower == 0 || !(chars[lower - 1].isLetter || chars[lower - 1].isASCIIDigit)
    }

    /// `position` が、強い区切り（「、」「。」・改行など）で分けた何番目の文にあるか。
    private func clauseIndex(of position: Int) -> Int {
        (0..<position).filter { !consumed[$0] && Self.clauseSeparators.contains(chars[$0]) }.count
    }

    /// `low` と `high` が「3-4人」「2〜3個」のような、人数や数量の幅か。
    private func isQuantityRange(_ low: NumberToken, _ high: NumberToken) -> Bool {
        let sign = low.range.upperBound
        guard low.isPlainInteger, high.isPlainInteger, sign < chars.count, Self.rangeSigns.contains(chars[sign]),
              !consumed[sign], high.range.lowerBound == sign + 1
        else { return false }
        return Self.startsQuantity(chars, at: high.range.upperBound)
    }

    /// 数字 1 つを金額として読む。量・日時・小数・電話番号などで金額でなければ nil。
    private func amount(from number: NumberToken) -> Amount? {
        let end = number.range.upperBound
        var upper = end
        var hasYenSuffix = false
        // 後ろの「円」（「850 円」のように空白を挟んでも含める）。
        if let next = nextNonSpace(from: end), chars[next] == "円", !consumed[next] {
            upper = next + 1
            hasYenSuffix = true
        } else if Self.counters.contains(where: { has($0, at: end) }) {
            // 「2杯」「3個」は数量で、金額ではない。
            return nil
        }
        // 小数は、位（万・千）か「円」が付くときだけ金額にする。「3.14」のような数字を金額にしないため。
        if number.hasFraction, !number.hasUnit, !hasYenSuffix { return nil }
        // 先頭が 0 の 2 桁以上（「09012345678」）は電話番号などで、金額ではない。
        if number.hasLeadingZero { return nil }
        guard number.value > 0 else { return nil }
        let prefix = amountPrefix(before: number.range.lowerBound)
        var role = prefix.role
        // 「100円引き」「100円オフ」。マイナスを付けた値引き（「-100引き」）は、値引きの説明として引かずに扱う
        // （`isDiscount`）ので、ここでは見ない。
        if role == .primary, !prefix.isNegative,
           let suffix = Self.deductionSuffixes.first(where: { has($0, at: upper) && endsWord(at: upper + $0.count) }) {
            role = .deduction
            upper += suffix.count
        }
        return Amount(
            value: number.value, range: prefix.lowerBound..<upper,
            isPerPerson: prefix.isPerPerson, isNegative: prefix.isNegative, hasSeparatorHyphen: prefix.hasSeparatorHyphen,
            role: role
        )
    }

    /// `i` で語が終わるか（入力の終わり・空白・区切りの記号・閉じ括弧）。「100円引き出し」の「引き」を値引きの語にしないため。
    private func endsWord(at i: Int) -> Bool {
        guard i < chars.count else { return true }
        let c = chars[i]
        return c.isWhitespace || Self.clauseSeparators.contains(c) || Self.weakSeparators.contains(c)
            || Self.closingPunctuation.contains(c)
    }

    /// 「500×3」「400 ×2」「3x500円」を、掛けた額の金額にする。掛け算の形でなければ nil。
    private func product(of left: NumberToken, and right: NumberToken) -> Amount? {
        // どちらかが個数（1〜999 の整数）のときだけ掛ける。「1200×1500」のような寸法を金額にしないため。
        let isQuantity = { (token: NumberToken) in token.isPlainInteger && !token.hasLeadingZero && (1...999).contains(token.value) }
        var j = left.range.upperBound
        if has("円", at: j) {
            j += 1
        } else if isQuantity(left), let counter = Self.counters.first(where: { has($0, at: j) }) {
            j += counter.count   // 「2個×300」
        }
        guard let sign = nextNonSpace(from: j), isMultiplySign(at: sign),
              let rightStart = nextNonSpace(from: sign + 1), rightStart == right.range.lowerBound
        else { return nil }
        guard isQuantity(left) || isQuantity(right), left.value > 0, right.value > 0,
              !(left.hasFraction && !left.hasUnit), !(right.hasFraction && !right.hasUnit)
        else { return nil }
        let (value, overflow) = left.value.multipliedReportingOverflow(by: right.value)
        guard !overflow, value <= Self.maximumValue else { return nil }
        var upper = right.range.upperBound
        if let next = nextNonSpace(from: upper), chars[next] == "円" {
            upper = next + 1
        } else if let counter = (Self.counters + ["人", "名"]).first(where: { has($0, at: upper) }) {
            // 「500×3本」の「本」、「850 × 2人」の「人」も金額の範囲に含め、メモに残さない。
            upper += counter.count
        }
        let prefix = amountPrefix(before: left.range.lowerBound)
        // 単価は個数でない方。どちらも個数の形（「3×500」）なら大きい方。
        let unitPrice = isQuantity(left) && isQuantity(right) ? max(left.value, right.value)
            : isQuantity(left) ? right.value : left.value
        return Amount(
            value: value, range: prefix.lowerBound..<upper,
            isPerPerson: prefix.isPerPerson, isNegative: prefix.isNegative, hasSeparatorHyphen: prefix.hasSeparatorHyphen,
            unitPrice: unitPrice, role: prefix.role
        )
    }

    /// 金額の前に付く「¥」「-」「1人あたり」「税込」「合計」などを読み、金額の範囲の始まりと、その額の役目を返す。
    private func amountPrefix(
        before start: Int
    ) -> (lowerBound: Int, isPerPerson: Bool, isNegative: Bool, hasSeparatorHyphen: Bool, role: Amount.Role) {
        var lower = start
        var isNegative = false
        var hasSeparatorHyphen = false
        // 「-500」「返金-500」「¥-500」「-¥500」「返金 ー500」。
        func takeMinus() {
            guard lower > 0, !consumed[lower - 1] else { return }
            let before: Character? = lower >= 2 ? chars[lower - 2] : nil
            switch chars[lower - 1] {
            case "-":
                // 金額のすぐ後ろの「-」（「850-100」）は、空白を挟んだ「850 -100」と同じく値引きの説明のマイナスにする。
                // 符号にしないと、後ろの 100 が最後の金額として採られ、¥850 の支出が ¥100 になるため。英字に続けた数字
                // （「PS5-2」の 5）は型番の一部なので除く。
                let followsAmount = amounts.contains {
                    $0.range.upperBound == lower - 1
                        && !($0.range.lowerBound > 0 && chars[$0.range.lowerBound - 1].isASCIILetter)
                }
                if let before, !followsAmount {
                    // 数字どうしの間の「-」（「9-26」「03-1234」）と、英字に続けた「-」（型番）は符号にしない。
                    if before.isASCIIDigit || before.isASCIILetter { return }
                    // 語に続けた「-」（「ランチ-850」）は、品目と金額の区切り。返金の語を書いたとき（「返金-500」）だけ符号にする。
                    // 符号にすると、品目と金額を「-」でつないだだけの支出が返金（収入）として記録されるため。区切りの「-」も
                    // 金額の範囲に含めて、メモに残さない（「スタバ-650 2杯」のメモが「スタバ- 2杯」にならないように）。
                    if before.isLetter, !mentionsRefund(before: lower - 1) {
                        lower -= 1
                        hasSeparatorHyphen = true
                        return
                    }
                }
            case "ー":
                // 日本語の入力では「-」が長音記号「ー」になる。語から離して置いたときだけ符号にする。
                // 「コーヒー500」の「ー」は語の一部。
                guard before.map({ $0.isWhitespace || Self.yenMarks.contains($0) || Self.openingPunctuation.contains($0) })
                        ?? true
                else { return }
            default:
                return
            }
            isNegative = true
            lower -= 1
        }
        takeMinus()
        if let previous = previousNonSpace(before: lower), Self.yenMarks.contains(chars[previous]), !consumed[previous] {
            lower = previous
            if !isNegative { takeMinus() }
        }
        // 「1人あたり3000」「一人 3000」。
        var isPerPerson = false
        let beforePrefix = previousNonSpace(before: lower).map { $0 + 1 } ?? lower
        for prefix in Self.perPersonPrefixes {
            let length = prefix.count
            let prefixStart = beforePrefix - length
            guard prefixStart >= 0, has(prefix, at: prefixStart),
                  !(prefixStart..<beforePrefix).contains(where: { consumed[$0] }),
                  prefixStart == 0 || !chars[prefixStart - 1].isASCIIDigit
            else { continue }
            isPerPerson = true
            lower = prefixStart
            break
        }
        // 「税込1100円」「合計: 1250」「おつり 150円」「ポイント100」。
        var role = Amount.Role.primary
        if !isPerPerson, let label = label(endingBefore: lower) {
            role = label.role
            lower = label.start
            // マイナスを付けた値引き（「値引き -100」）は、これまでどおり値引きの説明として引かずに扱う（`isDiscount`）。
            if isNegative, role == .deduction { role = .primary }
        }
        return (lower, isPerPerson, isNegative, hasSeparatorHyphen, role)
    }

    /// `end` より前の、その件の品目として書いた部分（同じ文の中で、前の金額より後ろ）に、返金の語（「返金」「返品」…）があるか。
    /// 前の件の文字は見ない（「ランチ-850 返金-500」の「返金」で、ランチまで返金にしないため）。
    private func mentionsRefund(before end: Int) -> Bool {
        var start = end
        while start > 0, !amounts.contains(where: { $0.range.upperBound == start }),
              consumed[start - 1] || !Self.clauseSeparators.contains(chars[start - 1]) {
            start -= 1
        }
        let text = String(chars[start..<end])
        return Self.refundWords.contains { text.contains($0) }
    }

    /// `start`（金額の始まり）の直前に置いた役目の語（「税込」「合計」「おつり」…）。語と金額の間の空白と「:」「=」は読み飛ばす。
    private func label(endingBefore start: Int) -> (role: Amount.Role, start: Int)? {
        guard var end = previousNonSpace(before: start) else { return nil }
        if chars[end] == ":" || chars[end] == "=" {
            guard let before = previousNonSpace(before: end) else { return nil }
            end = before
        }
        for label in Self.amountLabels {
            let labelStart = end - label.word.count + 1
            guard labelStart >= 0, has(label.word, at: labelStart),
                  !(labelStart...end).contains(where: { consumed[$0] }),
                  !label.needsWordStart || labelStart == 0 || !chars[labelStart - 1].isJapaneseLetter
            else { continue }
            return (label.role, labelStart)
        }
        return nil
    }

    private func isMultiplySign(at i: Int) -> Bool {
        guard !consumed[i] else { return false }
        if Self.multiplySigns.contains(chars[i]) { return true }
        // 英字の x は、英単語の一部（「max」）でないときだけ。
        guard chars[i] == "x" || chars[i] == "X" else { return false }
        return !(i > 0 && chars[i - 1].isASCIILetter) && !(i + 1 < chars.count && chars[i + 1].isASCIILetter)
    }

    // MARK: - 割り勘

    /// 割り勘の語ごとに、最も近い「N人」（2〜100 人）を組にする。
    ///
    /// 人数だけでは割り勘とみなさない（「4人でランチ 4000」は 4000 円を払ったのかもしれない）。
    /// 最も近い人数を採るのは、「友達3人と焼肉 12000 4人で割り勘」の 3 人で割らないため。
    private mutating func scanSplits() {
        var used = Set<Int>()
        for word in splitWordRanges() {
            let nearest = people.indices
                .filter { !used.contains($0) && (2...100).contains(people[$0].count) }
                .min { distance(people[$0].range, word) < distance(people[$1].range, word) }
            guard let nearest else { continue }
            used.insert(nearest)
            splits.append(SplitPhrase(count: people[nearest].count, wordRange: word, countRange: people[nearest].range))
        }
    }

    /// 割り勘の語の位置（入力の順）。
    private func splitWordRanges() -> [Range<Int>] {
        var ranges: [Range<Int>] = []
        var i = 0
        while i < chars.count {
            if !consumed[i], let word = Self.splitWords.first(where: { has($0, at: i) }) {
                ranges.append(i..<(i + word.count))
                i += word.count
            } else {
                i += 1
            }
        }
        return ranges
    }

    private func distance(_ a: Range<Int>, _ b: Range<Int>) -> Int {
        if a.upperBound <= b.lowerBound { return b.lowerBound - a.upperBound }
        if b.upperBound <= a.lowerBound { return a.lowerBound - b.upperBound }
        return 0
    }

    // MARK: - 数字の読み取り

    struct NumberToken: Equatable {
        var value: Int
        var range: Range<Int>
        /// 小数点も「万」「千」などの位も含まない整数か。日付や人数はこの形のときだけ読む。
        var isPlainInteger: Bool
        var hasFraction: Bool
        /// 「万」「千」などの位を含むか。
        var hasUnit: Bool
        /// 「090」のように 0 で始まる 2 桁以上の数字か。
        var hasLeadingZero: Bool
    }

    /// 「850」「1.5万」「25万」「1万2千500」「1千万」「5百」「1億2000万」を数に直して、位置とともに返す。
    ///
    /// 十・百・千を 1 つの「万のまとまり」の中で足し合わせ、万・億でまとまりを繰り上げる。
    /// 「1万5」「3千5」は話し言葉で 15000 / 3500 を指すので、位の後ろが 1 桁だけのときは 1 つ下の位として読む。
    /// `skipping` が真の文字（日付として使い終えた数字など）は読まない。
    static func numbers(in chars: [Character], skipping skipped: [Bool]) -> [NumberToken] {
        func isDigit(_ i: Int) -> Bool { i < chars.count && !skipped[i] && chars[i].isASCIIDigit }
        var result: [NumberToken] = []
        var i = 0
        while i < chars.count {
            guard isDigit(i) else {
                i += 1
                continue
            }
            let start = i
            let head = decimal(in: chars, skipping: skipped, from: i)
            i = head.end
            guard let headValue = head.value else { continue }

            var total: Decimal = 0          // 万・億で繰り上げた分
            var group: Decimal = 0          // いまの万のまとまり（千・百・十で足した分）
            var pending: Decimal? = headValue  // まだ位を付けていない数字
            var lastUnit: Decimal = 1       // 直前に使った位
            var smallLimit: Decimal = 10_000   // まとまりの中で次に使える位の上限（千→百→十の順）
            var bigLimit = Decimal.greatestFiniteMagnitude  // 次に使える大きな位の上限（億→万の順）
            var hasUnit = false
            var hasFraction = head.hasFraction
            var end = i

            func acceptsUnit(at index: Int) -> Bool {
                guard index < chars.count, !skipped[index] else { return false }
                if let unit = smallUnits[chars[index]] { return unit < smallLimit }
                if let unit = bigUnits[chars[index]] { return unit < bigLimit }
                return false
            }

            while acceptsUnit(at: i) {
                if let unit = smallUnits[chars[i]] {
                    guard let value = pending else { break }
                    group += value * unit
                    smallLimit = unit
                    lastUnit = unit
                } else if let unit = bigUnits[chars[i]] {
                    guard pending != nil || group > 0 else { break }
                    total += (group + (pending ?? 0)) * unit
                    group = 0
                    smallLimit = 10_000
                    bigLimit = unit
                    lastUnit = unit
                }
                pending = nil
                hasUnit = true
                i += 1
                end = i
                // 位の後ろの数字。次にまた位が続けばその位の数、続かなければ末尾の端数として読む。
                guard isDigit(i) else { continue }
                let rest = decimal(in: chars, skipping: skipped, from: i)
                guard let restValue = rest.value else { break }
                if acceptsUnit(at: rest.end) {
                    pending = restValue
                    hasFraction = hasFraction || rest.hasFraction
                    i = rest.end
                    continue
                }
                // 「1万2人」の 2 は人数なので、位の続きにしない。
                if startsQuantity(chars, at: rest.end) { break }
                if rest.digitCount == 1, !rest.hasFraction, lastUnit >= 10 {
                    group += restValue * (lastUnit / 10)   // 「1万5」「3千5」
                } else if restValue < lastUnit {
                    group += restValue                      // 「1万2000」「3千500」
                } else {
                    break                                   // 「1万20000」は別の数として読む
                }
                hasFraction = hasFraction || rest.hasFraction
                end = rest.end
                break
            }
            if !hasUnit, let value = pending { group += value }
            i = end

            if let int = roundedInt(total + group) {
                result.append(NumberToken(
                    value: int, range: start..<end,
                    isPlainInteger: !hasUnit && !hasFraction,
                    hasFraction: hasFraction,
                    hasUnit: hasUnit,
                    hasLeadingZero: chars[start] == "0" && head.digitCount >= 2
                ))
            }
        }
        return result
    }

    /// `from` から始まる「123」「1.5」を読む。桁が多すぎるもの（電話番号など）は value が nil。
    private static func decimal(
        in chars: [Character], skipping skipped: [Bool], from start: Int
    ) -> (value: Decimal?, end: Int, digitCount: Int, hasFraction: Bool) {
        func isDigit(_ i: Int) -> Bool { i < chars.count && !skipped[i] && chars[i].isASCIIDigit }
        var i = start
        while isDigit(i) { i += 1 }
        let integerDigits = i - start
        var hasFraction = false
        if i < chars.count, chars[i] == ".", !skipped[i], isDigit(i + 1) {
            hasFraction = true
            i += 1
            while isDigit(i) { i += 1 }
        }
        guard integerDigits <= maximumDigits else { return (nil, i, integerDigits, hasFraction) }
        let value = Decimal(string: String(chars[start..<i]), locale: Locale(identifier: "en_US_POSIX"))
        return (value, i, integerDigits, hasFraction)
    }

    private static func roundedInt(_ value: Decimal) -> Int? {
        guard value >= 0, value <= Decimal(maximumValue) else { return nil }
        return Int(NSDecimalNumber(decimal: value).doubleValue.rounded())
    }

    /// `index` から人数や数量の語（「人」「名」「本」「杯」…）が始まるか。
    private static func startsQuantity(_ chars: [Character], at index: Int) -> Bool {
        let rest = chars[min(index, chars.count)...]
        return (["人", "名"] + counters).contains { rest.starts(with: $0) }
    }

    // MARK: - 補助

    private func has(_ word: String, at index: Int) -> Bool {
        guard index >= 0 else { return false }
        var i = index
        for c in word {
            guard i < chars.count, chars[i] == c else { return false }
            i += 1
        }
        return true
    }

    /// まだ使っていない文字の中で、`word` が最初に現れる位置。
    private func firstRange(of word: String) -> Range<Int>? {
        let length = word.count
        guard length > 0, chars.count >= length else { return nil }
        for start in 0...(chars.count - length) where has(word, at: start) {
            let range = start..<(start + length)
            if !range.contains(where: { consumed[$0] }) { return range }
        }
        return nil
    }

    private mutating func consume(_ range: Range<Int>) {
        for i in range where i < consumed.count { consumed[i] = true }
    }

    /// `index` から空白を読み飛ばした位置（空白でなければ `index` のまま）。
    private func skippingSpaces(from index: Int) -> Int {
        nextNonSpace(from: index) ?? chars.count
    }

    /// `index` 以降で最初の空白でない文字の位置。
    private func nextNonSpace(from index: Int) -> Int? {
        var i = index
        while i < chars.count, chars[i].isWhitespace { i += 1 }
        return i < chars.count ? i : nil
    }

    /// `index` より前で最後の空白でない文字の位置。
    private func previousNonSpace(before index: Int) -> Int? {
        var i = index - 1
        while i >= 0, chars[i].isWhitespace { i -= 1 }
        return i >= 0 ? i : nil
    }

    private static func isKatakana(_ c: Character) -> Bool {
        guard let scalar = c.unicodeScalars.first, c.unicodeScalars.count == 1 else { return false }
        return (0x30A1...0x30FA).contains(scalar.value) || scalar.value == 0x30FC
    }

    private static func isHiragana(_ c: Character) -> Bool {
        guard let scalar = c.unicodeScalars.first, c.unicodeScalars.count == 1 else { return false }
        return (0x3041...0x3096).contains(scalar.value)
    }

    // MARK: - 辞書

    /// 12 桁（1 兆円未満）を超える数字は金額とみなさない。家計簿の 1 件としてありえず、
    /// 電話番号やカード番号の貼り付けを金額にしてしまうのを防ぐため。
    /// 上限の額は、記録を直すシートで保存できる上限（`EntryAmountInput.maximumAmount`）と同じものを使う
    /// （ひとことで記録できた額を、直すときに保存できないことがないように）。
    private static let maximumDigits = String(EntryAmountInput.maximumAmount).count
    private static let maximumValue = EntryAmountInput.maximumAmount

    private static let smallUnits: [Character: Decimal] = ["十": 10, "百": 100, "千": 1_000]
    private static let bigUnits: [Character: Decimal] = ["万": 10_000, "億": 100_000_000]

    /// 長い語を先に置く（「一昨日」を「昨日」より先に見ないと、1 日ずれる）。
    /// ひらがなの「きょう」は「きょうだい」などに当たるので入れない（今日は既定値なので困らない）。
    private static let dateWords: [(String, Int)] = [
        ("一昨日", 2), ("おととい", 2), ("おとつい", 2), ("昨日", 1), ("きのう", 1), ("今日", 0), ("本日", 0),
    ]

    /// 日付の前に置いて、月や年を指す語と、今月・今年からずらす数（`RelativePeriod`）。長い語を先に置く（「一昨年」を「昨年」、
    /// 「再来月」を「来月」より先に見ないと、1 年・1 か月ずれる）。
    private static let relativePeriodWords: [(text: String, isMonth: Bool, offset: Int)] = [
        ("先々月", true, -2), ("再来月", true, 2), ("先月", true, -1), ("前月", true, -1), ("今月", true, 0),
        ("来月", true, 1), ("翌月", true, 1),
        ("一昨年", false, -2), ("おととし", false, -2), ("再来年", false, 2), ("去年", false, -1), ("昨年", false, -1),
        ("前年", false, -1), ("今年", false, 0), ("本年", false, 0), ("来年", false, 1), ("翌年", false, 1),
    ]

    /// 日付の直後にあれば、日付と一緒に使い終える助詞（`takesParticle(at:)`）。
    private static let dateParticles: Set<Character> = ["の", "は", "も", "に"]
    /// 語の頭に付く丁寧の「お」「ご」。日付の後ろの助詞の次にあれば、助詞の方を使い終える（「昨日のお茶」）。
    private static let honorificPrefixes: Set<Character> = ["お", "ご"]
    /// 「の」「は」で始まり、ひらがなで書くことのある品目。日付の直後にあっても、頭の「の」「は」を助詞として取らない。
    /// ひらがなの続きがちょうどこの語のときだけ当てる（「のりんご」は「の」＋「りんご」）。
    private static let wordsStartingWithParticle: Set<String> = [
        "のりたま", "のどあめ", "のみもの", "はちみつ", "はみがき", "はぶらし", "はさみ", "はがき", "はんこ",
        "はんかち", "はまぐり", "はるさめ",
    ]
    /// 「N日」の後ろにあれば、日付ではなく期間や順番（「3日間」「1日分」「2日目」「3日後」）。
    private static let dayCountSuffixes: Set<Character> = ["前", "間", "分", "目", "後"]

    /// 「N日」の後ろにあれば、日付ではなく割合（「1日あたり」）。
    private static let perDayWords = ["あたり", "当たり", "につき", "ごと"]

    /// 年月日をつなぐ記号。
    private static let dateSeparators: Set<Character> = ["/", "-", "."]
    /// 和暦の略記（「R7/9/26」）と、その元号の 0 年にあたる西暦。
    private static let eraLetters: [Character: Int] = ["R": 2018, "r": 2018, "H": 1988, "h": 1988]
    private static let eraWords: [(name: String, base: Int)] = [("令和", 2018), ("平成", 1988)]

    private static let splitWords = ["割り勘", "割勘", "わりかん", "ワリカン"]

    private static let yenMarks: Set<Character> = ["¥", "\\"]
    /// 返金の語。語に続けた「-」（「返金-500」）は、この語があるときだけマイナスの符号にする。
    private static let refundWords = ["返金", "返品", "払い戻し", "払戻", "キャンセル", "キャッシュバック"]
    /// 人数や数量の幅（「3-4人」「2〜3個」）をつなぐ記号。
    private static let rangeSigns: Set<Character> = ["-", "~", "〜"]
    /// 長音記号「ー」の前にあっても符号として読む記号。
    private static let openingPunctuation: Set<Character> = ["(", "（", "[", "「", ":", "：", "="]
    /// 語の終わりとみなす閉じ括弧。
    private static let closingPunctuation: Set<Character> = [")", "）", "]", "」", "】"]

    /// 金額の前に置いて、その額の役目を表す語（`Amount.Role`）。長いものを先に置く。
    /// `needsWordStart` の語は、前がひらがな・カタカナ・漢字でないとき（語の頭にあるとき）だけ当てる。
    /// 「時計」「魚釣り」「一時預かり」の中の「計」「釣り」「預かり」を、合計やおつりの語にしないため。
    /// 「本体」は入れない（「ケース 3000 本体 50000」のように、別の品目の名前として書くことがあるため）。
    private static let amountLabels: [(word: String, role: Amount.Role, needsWordStart: Bool)] = [
        ("税込み", .taxIncluded, false), ("税込", .taxIncluded, false),
        ("税抜き", .taxExcluded, false), ("税抜", .taxExcluded, false), ("税別", .taxExcluded, false),
        ("本体価格", .taxExcluded, false),
        ("値引き", .deduction, false), ("値引", .deduction, false), ("割引き", .deduction, false), ("割引", .deduction, false),
        ("合計", .total, false), ("総計", .total, false), ("小計", .total, false), ("トータル", .total, false),
        ("計", .total, true),
        ("お預かり", .change, false), ("お預り", .change, false), ("預かり", .change, true), ("預り", .change, true),
        ("おつり", .change, false), ("お釣り", .change, false), ("釣り銭", .change, false), ("つり銭", .change, false),
        ("釣銭", .change, false), ("釣り", .change, true),
        ("ポイント", .points, false),
    ]
    /// 金額の後ろに置いて、マイナスを付けない値引きを表す語（「100円引き」）。長いものを先に置く。
    private static let deductionSuffixes = ["引き", "引", "オフ", "OFF", "off", "Off"]
    /// 金額のすぐ後ろに続けても、その数字を語の一部にしない漢字（「850円」「1100税込」「850込み」）。
    private static let amountSuffixes: Set<Character> = ["円", "税", "込"]
    private static let multiplySigns: Set<Character> = ["×", "✕", "*"]

    /// 1 人分の額を表す、金額の前の言い回し。長いものを先に置く。
    private static let perPersonPrefixes = [
        "1人あたり", "1人当たり", "1人につき", "1人分", "1人", "1名あたり", "1名当たり", "1名",
        "一人あたり", "一人当たり", "一人につき", "一人分", "一人",
        "ひとりあたり", "ひとり当たり", "ひとりにつき", "ひとり分", "ひとり",
    ]

    /// いつでも区切りとみなし、文の区切りにもなる記号。「・」は「光熱・通信」のように語の中でも使うので入れない。
    private static let clauseSeparators: Set<Character> = ["、", ",", "。", "\n", "\r", ";", "/"]
    /// いつでも区切りとみなすが、同じ文の中の区切りとして扱う記号。
    /// 「と」と空白は金額の直後だけ区切る（`isWeakSeparator(at:)`）。
    private static let weakSeparators: Set<Character> = ["+"]

    /// メモの語ごとに、端から取り除く区切りの記号。
    private static let wordEdgeSeparators = CharacterSet(charactersIn: "、,。;")
    /// メモの前後から取り除く記号。
    private static let trimmedEdges = CharacterSet.whitespacesAndNewlines
        .union(CharacterSet(charactersIn: "、,。.・/:;+-"))

    private static let trailingParticles: Set<Character> = ["を", "で"]

    /// 数字の直後にあれば、その数字は量や日時であって金額ではない。
    private static let counters = [
        "個", "本", "杯", "枚", "回", "泊", "冊", "点", "着", "足", "台", "缶", "箱", "袋", "皿", "錠", "粒",
        "匹", "頭", "羽", "部", "巻", "話", "席", "件", "人前", "時", "分", "秒", "日", "週", "ヶ月", "ヵ月",
        "ケ月", "カ月", "か月", "月", "年", "歳", "才", "度", "番", "階", "号", "位", "割", "倍", "均", "%",
        "kg", "g", "mg", "ml", "mL", "l", "L", "km", "m", "cm", "mm", "GB", "インチ",
        "ミリ", "センチ", "メートル", "キロ", "グラム", "リットル", "ギガ", "パック", "セット", "ダース",
        "カートン", "ポイント", "pt", "ページ", "カロリー", "kcal",
    ]
}

extension Character {
    /// 半角の英字か。
    var isASCIILetter: Bool {
        guard let ascii = asciiValue else { return false }
        return (0x41...0x5A).contains(ascii) || (0x61...0x7A).contains(ascii)
    }

    /// 漢字（「々」を含む）か。
    var isKanji: Bool {
        guard let scalar = unicodeScalars.first, unicodeScalars.count == 1 else { return false }
        return (0x4E00...0x9FFF).contains(scalar.value) || (0x3400...0x4DBF).contains(scalar.value)
            || scalar.value == 0x3005
    }

    /// ひらがな・カタカナ（長音記号「ー」を含む）・漢字か。語の途中かどうかを見るのに使う。
    var isJapaneseLetter: Bool {
        guard let scalar = unicodeScalars.first, unicodeScalars.count == 1 else { return false }
        return (0x3041...0x3096).contains(scalar.value) || (0x30A1...0x30FA).contains(scalar.value)
            || scalar.value == 0x30FC || isKanji
    }
}
