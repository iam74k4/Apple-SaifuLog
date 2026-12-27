# SaifuLog-Apple

ひとことで記録できる iPhone の家計簿アプリ「SaifuLog（サイフログ）」。文章の理解は
端末内の AI（Apple の Foundation Models）で行い、家計のデータを端末の外に出さない。

## 現在の到達点
- 初期構成の段階。プロジェクトの骨組み・CI/CD・ドキュメントと、**ひとこと入力・記録の直し・チャットで頼む操作（直す・消す・予算）・カテゴリの振り分けと聞き返しと修正の記憶・家計への質問・レシートの読み取り・月の予算・月のまとめ（内訳とカレンダー）・設定と CSV 書き出し・iCloud 同期（自分の端末どうし）・アプリのロック・ウィジェット・クレジットカード・記録のリマインダー・初回の案内の試作**まで。すべての機能を無料で、回数の制限なく使える（プレミアムと課金はやめた）。
  - 試作済み: 一行の読み取り（端末内 AI、使えない端末ではキーワード辞書）、タイムライン（会話の形。1 回の送信で記録したものを
    送信にまとめ（コアの `TimelineSend`。送信は保存せず、元の文・入力元が同じで記録した日時が 0.1 秒以内に続く記録をまとめる）、送った文を
    右寄せの自分の吹き出し（灰色。レシートは印つき。前の版で声で入れた記録はマイクの印）に、記録をアプリの返事のカード（左寄せの空色の吹き出しで、幅は中身に合わせる（`replyBubbleSurface`・`ReplyBubbleWidth`。2026-11-16。前は画面の幅いっぱいの白いカードだった）。記録ごとの行。「記録しました」の見出しと「取り消す」は直前の送信の返事と、
    自分の吹き出しの無いくり返しの記録の返事にだけ出し、前の返事は行だけにする（2026-11-15。前は過去の返事のすべてに出し、同じ見出しが会話に並んで記録の行が埋もれたため）。
    行を押すと ⑥（行の右の「›」はやめた。行全体が押せ、どの行にも同じ印が並ぶと金額の右に縦の列ができて会話が重く見えたため）。割り勘の説明は行の下の文、直前の返事の最後に、送った支出のカテゴリの今月の件数と合計（「カフェは今月 3 件・¥1,350」。今月に使った「その他」でない支出があるときだけ。どの端末でも。`ReplyTexts.categoryTally`）と、予算を決めていれば今月の状況の一行（今月使った額は帯にあるのでくり返さない）、最初の数回の記録の返事の下にヒントを 1 行（チャットでの直し方を 3 回まで。チャットか ⑥ で一度直すと出さない。回数は UserDefaults の `AppSettings`。`ReplyHints`・`HomeModel.replyHint`・`ReplyHintLine`。カードを登録していない端末で「カードで」と書いた支出には、代わりにカードの登録の案内（`.registerCard`。2026-11-16。前は黙ってカードなしにしていた）。カレンダーへのスワイプのヒントとそのキー `replyHint.calendar.*` は 2026-11-15 にやめた）に出し、暦の日が替わるところに日付だけの見出し（コアの `TimelineDay`）。質問の吹き出しと回答カードも
    同じ見た目。部品は `Views/TimelineConversation.swift`、送信は `EntrySend`。下端から開く。行は LazyVStack ではなく
    すべて測る並べ方（`TimelineStack`。VStack と同じ位置で、揃えを行の中まで問い合わせない）に並べ、読み込みは 50 件ずつ・300 件まで
    （記録の件数で数える。上限に届いたら月のまとめと CSV の書き出しを案内）。行の中も HStack・ViewThatFits・VStack の測り直しを
    避けて同じ形に置く Layout で組む（`ReplyRowLayout`・`SplitRowLayout`・`LeadingStack`）。LazyVStack の高さの見積もりの揺れで、
    大きな文字で開くと空に見えたため。`HomeView` の `TimelineScrollView`、確かめは `HomeTimelineLayoutTests`。帯の文字の大きさの
    上限は AX1）、記録の直後の「取り消す」（直前の送信の返事の見出し。時間では引っ込めず、次の送信・取り消し・その記録を直す・
    開き直しまで。入力欄の VoiceOver の操作にも）、長押しでの記録の削除（確認つき）、今月の支出と収入の合計、
    金額の聞き返し（2026-11-18。金額の書かれていない記録の文（「ランチ」）は記録せず、入力欄を空のまま「いくらでしたか？」と返し
    （`QuestionExchange.State.amountAsked`）、次に金額だけ（「850」「850円です」。コアの `AmountReply`）を送れば、聞き返した文に金額を
    足して（「ランチ 850」）1 行で送ったときと同じ道（`HomeModel.submit`）で読む。日時は聞き返した文を送ったとき。聞き返しの吹き出しは
    足した文の送信に置き換える。金額だけでない文・質問の候補・レシートの記録で聞き返しを終え、案内を `.noAmount` に替える（`HomeModel.amountQuestion`・
    `closeAmountQuestion`）。金額が書かれているのに読めなかったときは、前と同じく「金額が見つかりませんでした」と文を入力欄に戻す）。
    画面は縦向きのみ。見た目は iOS 26 の Liquid Glass に合わせ、ガラスは操作の層（帯の歯車・入力欄・ナビゲーションバー・下に浮くバー）にだけ使い、スクロールする中身の中にガラスのボタンを置かない。ホームの帯と入力欄は `safeAreaBar` に置き、上と下は `.scrollEdgeEffectStyle(.hard)`、帯は画面の地で塗る（流れた記録が大きな数字と入力欄の後ろに透けたため）。入力欄は 4 行まで折り返し、改行のキーで送る（`InputBar.sendOnReturn`。外付けのキーボードの Return は `onSubmit` で送る。前は 1 行のまま横に流れ、長い文の頭が見えなかった）。会話を少しでもスクロールするとキーボードを閉じる（`.scrollDismissesKeyboard(.immediately)`）（`docs/design.md` §7）。
    直す・作るシート（⑥・② 予算・くり返しの記録・⑤ レシート・カテゴリを作る・直す・カードを登録・直す）は、iOS 26 の標準の閉じる（×。左上）と確定（✓。右上）の
    ツールバーのボタンにし、下の大きな「保存」「記録する」はやめた。2 つから選ぶもの（⑥ とくり返しの記録の支出／収入、⑤ の品目ごと／まとめて1件）は
    標準の切り替え（segmented）にする。カテゴリの印はどの画面でも角を丸めた四角（`CategoryIcon`。返事の行と同じ。2026-11-15）。
    ⑥ 直す（返事の行を押す・長押しのメニュー・VoiceOver の操作（行と入力欄の「直す: …」）・⑦ の記録の一覧から開くシート。金額・品目・
    支出か収入か・カテゴリ・日付を直し、そこから削除もできる。`EditEntryModel` と `EntryStore.update`。割り勘の人数は記録に持たないので直せない。
    金額の欄（⑥・② 予算・くり返しの記録・⑤ レシート）は打っている間は区切りを入れず、欄を離れたときに「60,000」の形にそろえる
    （`formatsAmountAfterEditing`。打つたびに書き換えると、速く打った桁が落ちた））。
    ホームの帯（`SummaryHeader`。「今月使った」額を大きく、予算を決めていれば細いバーと「あと ¥…」か「¥… オーバー」だけ。1 日あたり・のこりの日数・
    今日までの目安・収入・予算のボタンは出さない（帯は会話の上に常に出ているので、数字を増やすほど会話の場所が減り、使った額が埋もれるため。細かい数字は
    月のまとめと会話の質問にある）。左の列（見出しと数字。押すと ⑦）と右の列（歯車。⑧）に分ける（前は数字の的が帯の幅いっぱいで歯車の真下まで
    広がり、歯車の少し下を押すと ⑦ が開いた）。⑦ と ⑧ は片方を出している間はもう片方を開かない）。
    月の全体の予算（② 予算を決める・⑧・会話の「今月の予算を5万にして」で決める。帯の数字は月のまとめと同じ `MonthlyReport` の数字）。予算は全体の 1 つだけ（カテゴリ別の予算はやめた。
    前の版で決めたカテゴリ別の行は `BudgetPlan.resolve` が読んで無視する。`BudgetScope.category` は古い行を読むために残す））。⑦ 月のまとめ（月の画面。ホームの帯の見出しと数字から横に進む。入口はここだけ。上のナビゲーションバーに「内訳 ／ カレンダー」の
    切り替え（`MonthlyReportModel.tab`。`.breakdown`・`.calendar`。最後に選んだ見方を、アプリを開いている間は次に開いたときも使う。`HomeModel.reportTab`）、下に浮くバー（Liquid Glass）に月送り（‹ 2026年11月 › を真ん中に、今月で
    なければ右に「今月」。今月より先と記録のある最初の月より前には進めない。前は中身の上にあり、戻るボタンの真下に ‹ が並んで押し間違えやすかった）。
    どちらの見方も、使った額（大きく）・収入があれば収入と収支を小さく 1 行・前の月との差（終わった月だけ。月の途中で前の月のまる 1 か月と比べない）の
    カードを共通に出す。内訳は、予算の残り（終わった月は「余った額」、今月で超えていなければ
    1 日あたりに使える額。いまの予算に決めた月から後だけ）・カテゴリ別の割合の帯（`BreakdownCompositionBar`）と行・行からその月の記録の一覧と ⑥（一覧も長押しで直す・削除。確認つき）・
    カードの記録がある月の支払い方法の内訳（行からその月のその支払い方法の記録の一覧。一覧はカテゴリと共通の `CategoryEntriesView` で、`ReportEntryFilter`）。
    1 日あたりの平均・今日までの目安・目安との比べは出さない（使った額と予算の残りが埋もれるため）。使った額のカードの下の AI の一言
    （`RecapFacts`・`FoundationModelsRecapRemarkWriter`・`RecapRemarkModel`）は 2026-11-15 にやめた（画面の数字を言い直すだけだったため）。
    `MonthlyReportView` と `MonthlyReportModel`（直すシートと削除の確認は一覧と共通の `ReportEntryModals`）、数字はコアの `MonthlyReport` と `CategoryBreakdown`）。
    ⑦ のカレンダーの見方（2026-11-15 に、ホームを左へスワイプした 2 枚目のページ ⑩ から ⑦ の切り替えに移した。見えない入口で見つけにくく、
    同じ月を 2 つの画面で見せていたため。ページ・会話へ戻るボタン・ページの帯（月送り・「今日」・使った額・「月のまとめ ›」）・帯の VoiceOver の
    操作「カレンダー」・⑦ の「この月のカレンダー」・`HomeModel.page`・`calendarPage`・`openCalendar(month:)` はやめた）。「いくら使ったか」だけが分かるようにする:
    月のカレンダー（日ごとに使った額だけ。今日と選んだ日の印）、
    選んだ日の使った額の合計と記録（返事の行 `RecordedReplyRow` を記録の値の控え `DayRecord` で使い回す。押すと ⑥、長押しで直す・「毎月くり返す」・削除）。
    見通し（今日あと・固定費・ペース）・予算の日割りの印・くり返しの予定の印・凡例・予算のボタン・「この日に記録」は出さない（数字と印が
    多いと、いちばん知りたい使った額が埋もれるため。記録の入口は会話の入力欄の 1 つにする）。今月より先の月は出さない（⑦ の月送りと同じ）。アクセシビリティサイズの文字では日の一覧。
    `Views/Calendar/` の `MonthCalendarContent`（前の `LedgerCalendarView`）・`LedgerCalendarModel`（記録の保存先だけを受け取り、`MonthlyReportModel.days` として
    `follow(monthContaining:calendar:)` で ⑦ の月に付いていく）、数字はコアの `LedgerCalendarMonth`。撮影用のデモの画面
    `calendar` は ⑦ をカレンダーの見方で開く（ストアの画像にはまだ入れていない）。実機での VoiceOver の確認はまだ）。
    初回の案内（① ようこそ →「はじめる」でホーム。① はアイコン・「ひとことで家計簿」・一行の説明と、下にプライバシーの 1 行
    （記録はこの iPhone の中に置き、外へ送らない。iCloud の同期は設定でオンにしたときだけ）と「はじめる」だけ。入力の例は記録の無いホームの案内（`HomeExamples`）にだけ出す（2026-11-16。① にも並べると続けて同じ例を見せ、① の例は押せそうで押せなかったため）。AI が使えるかの案内と長いプライバシーの文は
    2026-11-15 にやめた（`OnboardingModel.aiStatus` も）。予算の画面は挟まない（予算は会話の「今月の予算を5万にして」か ⑧ で決める。
    記録の無いホームの案内にその例を出し、押すと入力欄に入る）。記録がある端末には出さない。`AppRootView` と `OnboardingModel`）。
    ⑧ 設定（ホームの帯の右上の歯車から横に進む。節は 4 つ（2026-11-15 に 3 つにし、2026-12-06 に「通知」を足した。「家計」の次に
    「通知」（「記録のリマインダー」と、オンの間だけ「時刻」。注記はいつも出す）。ほかは:「家計」（「月の予算」（② のシート）・「カテゴリ」（作ったカテゴリと、その画面の中の
    覚えたカテゴリ）・「カード」・「くり返しの記録」）、「データ」（「iCloud で同期」・アプリのロック・「CSV ファイルを書き出す」
    （CSV。1 行のメニューで今月・先月・今年・すべてを選んだらすぐ書き出す。中身はコアの `LedgerCSVWriter`、ファイルは `LedgerExporter` が
    メインスレッドの外で作り、共有の画面を閉じたら消す。書き出しとアカウントの確かめは設定を閉じたときだけやめる）・「CSV から読み込む」
    （このアプリが書き出した形の CSV だけを読み、使った日時（分まで）・金額・種類・カテゴリ・品目が同じ記録は飛ばし、
    件数を確かめてから入れる。読み取りはコアの `LedgerCSVReader`・`LedgerCSVImport`、保存はアプリの `LedgerImporter`、入力元は
    `EntrySource.imported`。ファイルは残さない））、「このアプリについて」
    （ヘルプ・お問い合わせ・プライバシーポリシー・バージョン）。行ごとの説明の注記はやめ、「データ」の注記は要るときだけ（iCloud で同期がオンの間は
    サインアウトの前にオフにすること、ロックをオンにできない端末ではパスコードの案内）。週の始まりの設定（端末の暦のまま）とライセンスの行はやめた。
    `SettingsView` と `SettingsModel`。行の頭に色の付いた印（`SettingsRowIcon`））。
    プレミアム（StoreKit の買い切りと 14 日間の体験）・無料の回数の制限（家計への質問とレシートの読み取り）・体験が終わった後の案内は
    やめ、すべての機能を無料で使える（2026-11-13。中身が薄く、当時の無料の AI の一言と紛らわしく、仕組みが重いため。0.1.0 はすべて無料・広告なし・
    データを集めない。将来の候補は任意の応援（チップ）だけ。App Store Connect の古い課金アイテムは審査に出さない。
    `docs/design.md` §6）。配色は白 × 墨（モノクロ。地はライトが白に近い灰色・ダークが黒、
    操作の色は墨と白で外観で入れ替わる。色はカテゴリ・収入・注意と、設定の行の印と、アプリの返事の吹き出しの空色（`Theme.replyBubble`。2026-11-16）だけ。トグルはシステムの緑のまま（主の塗りの tint を
    掛けない）。`Theme`・`Palette`、`docs/design.md` §7）。
    家計への質問（ひとこと入力と同じ入力欄。記録か質問かはコアの `InputIntentClassifier` が決め、誤って記録しないことを優先し、
    決められない文は記録せずに書き直しを案内する。端末内 AI は `SaifuLog/AI/FoundationModelsQuestionAnswerer` のツール呼び出しで期間・知りたいこと・
    カテゴリを選択肢から選び、質問に書かれた品目や店の名前を抜き出すだけで、数字はコアの `LedgerQuestionAnswerer` が計算する。
    品目や店の名前で聞かれたら、その名前を品目に書いた記録だけを数える（2026-11-18。`LedgerQuestion.keyword`。辞書の品目の語（「スタバ」）は
    コードが読み、辞書に無い名前（「Amazon」）は AI が抜き出す。AI の名前は辞書で読めなかった残りの文にそのまま書かれ、文にカテゴリが無いとき
    だけ。どちらも、その名前の記録が読み込んだ記録の中にあるときだけ使い、無ければカテゴリか全体で答える。`QuestionReading.keyword(choosing:in:)`。
    探すのは品目と、レシートの記録の店名の入った元の文（`LedgerRecordValue.searchText`・`Entry.questionSearchText`）。見出しは「「スタバ」の支出」）。モデルがツールの後に書く文は使わない（回答カードの数字を
    言い直すだけだったので、答えの AI の一言と、その照合のコアの `AnswerSentenceCheck`・`QuestionRemark` は 2026-11-15 にやめた）。
    AI が使えないときはコアの `QuestionParser`。答えはホームのタイムラインの回答カード（`SaifuLog/Views/Question/`）で、保存しない。
    金額と件数の答えには前の期間との比べ（途中の期間は前の期間の同じところまで。コアの `LedgerComparison`。ツールの結果の文にも書く）、今月・先月の
    金額には 6 か月の推移（`LedgerTrend`、`AnswerTrendChart`）、いちばん新しい答えには続けて聞ける質問のボタン（`QuestionFollowUp`。質問の読み取りが
    同じ質問に読める日本語の文を送る。`HomeModel.askFollowUp`）。回数の制限は無い。
    答えのカードに、元になった記録の件数と定型の注記は出さない。文に読み残しの語が無ければモデルの選んだカテゴリと期間を使わず
    （「今月いくら使った?」に食費を選んで食費の額を答えたため）、文にカテゴリがあればカテゴリを落とす指標の選択はそのカテゴリの支出にし、
    予算の指標は文に期間が無ければ今月にする（`QuestionReading.resolved(with:)`・`hasUnreadWords`）。ツールを呼んだ後の続きの生成が
    失敗しても、ツールの答えを出す。2026-11-15 に
    Mac の本物のモデルで確かめた（`make test-ai`）。実機でのモデルの答え方の確認はまだ）。
    レシートの読み取り（④⑤。入力欄の左のカメラのボタン →「撮る」（VisionKit の書類カメラ）か「写真から選ぶ」（PhotosPicker）→ ⑤ の読み取り結果の
    シート。文字は `SaifuLog/Receipt/ReceiptTextRecognizer` が Vision で端末内で読み（iOS 26 の `RecognizeDocumentsRequest`、日本語に対応しないか読めなければ
    `VNRecognizeTextRequest`）、店名・日付・品目・値引き・税・合計などの見分けはコアの `ReceiptLineScanner`、照合と記録の下書きは `ReceiptReconciler`
    （外税は「税・その他」の 1 行。合わなければ ⑤ で確かめてから記録）。AI は品名とカテゴリだけを整え（iOS 27 で画像に対応したモデルは画像も、iOS 26 は
    文字だけ。`SaifuLog/AI/FoundationModelsReceiptItemRefiner`）、AI の金額は使わない（コアの `ReceiptItemRefinement`）。画像も OCR の全文も保存せず、
    記録の元の文は「レシート: 店名 合計 ¥…」の要約（`ReceiptSummary`。店名の「TEL」「電話」は後ろに番号が続くときだけ切る）。回数の制限は無い。
    ⑤ はナビゲーションバーの副題に記録する件数と合計（「7件・¥1,766」。金額の空の行があれば「金額が入っていない行があります」）を出し、
    右上の ✓ で記録する（下の「記録する」はやめた。読めなかったときは ✓ を出さず、写真から選んだときは撮り方でなく画像の選び方を案内する）。品目の行に「軽減税率」は出さない。
    ⑤ で直した内容があれば閉じる前に確かめ（⑥ と同じ）、書類カメラは 4 ページまで読んで、超えたら ⑤ に知らせる。
    状態は `SaifuLog/Views/Receipt/ReceiptResultModel`、出し入れと記録は `HomeModel`。実機でのカメラ・実際のレシートの読み取りの
    精度・モデルの整え方の確認はまだ）。
    iCloud 同期（⑧ の「iCloud で同期」。既定はオフ。自分の iCloud の私用データベース `iCloud.com.iam74k4.SaifuLog` で、同じ Apple
    アカウントの端末どうしの記録と予算をそろえる。ほかの人との共有はしない）。設定はアプリのロックと同じ専用のファイル（`LaunchSettingsStore`。
    UserDefaults ではない）に置き、`StoreHost` が最初に開く直前に読んで `ModelContainerFactory.CloudKitDatabase`（`.none` / `.private`。
    `.automatic` は置いていない）を決める。
    オンとオフで同じファイル（default.store）を開き、`cloudKitDatabase` だけを替える。切り替えは `StoreHost.setICloudSyncEnabled`
    （設定に書いて `reopen`。前の保存先の画面が消え（`StoreRootView` の onDisappear）、書き込み中の処理が終わるのを待ってから開き、
    設定の画面を開いた状態のホームに戻す。ホームのモデルは `AppRootView` が 1 回だけ作り、`HomeModel.restoreSettingsAfterStoreSwitch`
    で設定を開く）。iCloud と同期する保存先だけを開けなければ（同じファイルを `.none` でなら開けたときだけ）`.none` に戻して設定もオフに
    し、アラートで知らせる（原因に近いエラーのドメインと番号（`ICloudSyncFailure`）はアラートに出さず、ログに残す。設定を書けなければ
    それも知らせる。`.none` でも開けなければ戻さず、設定も変えずに
    再試行の画面。SwiftData は CloudKit の制約違反を中身の分からない `loadIssueModelContainer` で投げるので、エラーの種類では見分けない）。オンにする前に `CKContainer.accountStatus`（`ICloudAccountStatus`）を確かめ、
    使えなければ案内だけ。設定の状態と操作は `SettingsModel`（アカウントの問い合わせは差し替えられる。テストのプロセスは iCloud の
    entitlement を持たないので `CKContainer` を作らない）。最後に同期した時刻は出さない。ほかの端末の変更は `StoreChanges.remote`
    （`NSPersistentStoreRemoteChange`）で、月のまとめ・設定の予算を読み直す。エンタイトルメントに iCloud（CloudKit・
    コンテナ）と `aps-environment`、`SaifuLog/Info.plist` に `UIBackgroundModes` の remote-notification を足し、`make export-ipa` が値
    （`aps-environment` が production など。`release.mk` の `RELEASE_ENTITLEMENT_VALUES`）も照合する。モデルが CloudKit の制約を
    満たすことは `ModelContainerFactoryTests` で確かめている（制約のためにモデルを変えることは無かった）。記録と予算の項目はすべて CloudKit の
    暗号化フィールド（`@Attribute(.allowsCloudEncryption)`。高度なデータ保護をオンにした利用者ではエンドツーエンド）で、すべての項目に付いて
    いること（外したモデルを見逃さないことも）と、付ける前のモデルで作った保存先が移行なしで開けて記録と予算が残ることも
    `ModelContainerFactoryTests` で確かめている。項目を足すときも最初から付ける（CloudKit は後から暗号化フィールドに変えられない）。
    診断画面にアカウントの状態・いまの保存先の同期・設定の値。CloudKit のスキーマを Production に出すこと（所有者の作業。その前に
    CloudKit Console で項目の型が Encrypted になっているかを確かめる）と、実機 2 台での同期の確認はまだ（`docs/design.md` §5-3・§15、
    `docs/release-flow.md` の「Capability（iCloud など）を足すとき」の「CloudKit のスキーマ」）。
    App Store の掲載情報の下書き（`docs/app-store/`。日本語と英語の名前・サブタイトル・説明・キーワードと文字数、審査メモ、App のプライバシー
    （データの収集なし）と年齢制限（4+）の回答。App Store Connect への入力は所有者が確かめてから）と、サポート URL のページ（`docs/support.md`）。
    スクリーンショットは撮影用のデモ（`SaifuLog/ScreenshotDemo/`。**DEBUG のビルドだけ**で、`#if DEBUG` の中。起動引数
    `-SaifuLogScreenshotDemo <画面>` で、メモリの上の架空の記録・専用の UserDefaults の領域・
    キーワード辞書で読む質問・決まったレシートで撮る画面を開き、初回の案内と診断のボタンを出さない）を
    `scripts/app-store-screenshots.sh` が 6.9 インチのシミュレータで日本語と英語で撮る（`docs/app-store/screenshots/`。やめた機能が写った
    古い画像は消したので、提出の前に撮り直す。透過の層は `scripts/screenshot-image.swift` で外す）。Release のアーカイブに入っていないことは `make archive` が印 `SaifuLog-ScreenshotDemo-v1`
    （`release.mk` の `RELEASE_SCREENSHOT_DEMO_MARKER`）で確かめる。組み立ては `ScreenshotDemoTests`。
    カテゴリの振り分け・聞き返し・修正の記憶（ひとこと入力の記録だけ。読み取った後、コアの `CategoryResolver` が次の順で決める:
    品目に作ったカテゴリの名前 → 品目に組み込みのカテゴリの名前があれば読み取ったまま → 覚えたカテゴリ（`CategoryMemory`）→ 過去の記録の
    いつものカテゴリ（コアの `CategoryHistory`。同じ品目の記録が 2 件以上で、半分を超えるカテゴリ。「その他」と聞き返し中の記録は数えない。
    読むのは新しい支出 1000 件まで、`Entry.categoryHistoryDescriptor`）→ 読み取ったカテゴリ（区間の言葉がキーワード辞書に当たれば辞書、当たらなければ AI。コアの
    `ExtractedEntry.category(against:groundedItem:)`。2026-11-18。前は AI の答えが辞書より先で、実機で「ドラッグ」を娯楽・「家賃」を光熱・通信に
    した。レシートの品目も同じ（`ReceiptItemRefinement`））→ 店の名前の辞書
    （レシートと同じ `ReceiptStoreDictionary`）→ 「その他」。AI が使える端末では、決まらない品目と、作ったカテゴリがあるときは読み取りや
    店の名前の辞書で決めた品目も、品目だけを端末内 AI に渡し、組み込みの表示名と作ったカテゴリの名前から選ばせる（決まらない品目を先に聞く。
    読み取りで決めた品目には作ったカテゴリの答えだけを使う。`AI/CategoryRefiner`・`FoundationModelsCategoryClassifier`（選択肢は
    `DynamicGenerationSchema`）、決め事はコアの `CategoryRefinement`。上限は全体で 3 秒。答えは覚えない）。それでも「その他」で、品目が辞書の
    「その他」の語にも当たらない支出だけ、直前の返事の行の下にカテゴリのボタン（`CategoryQuestionView`）を出して聞き返す（`Entry.needsCategoryReview` に持ち、
    開き直しても `HomeModel.refreshCategoryQuestions` で読み直す。確認待ちの一覧はやめた）。記録は止めない。直前の記録はチャットの文
    （「それ日用品」「さっきのは交際費にして」。コアの `CategoryCorrection`。数字の無い文で、カテゴリの名前のほかは前の記録を指す語・直す語・
    語尾だけ）でも直せ、`HomeModel.submit` が記録か質問かを見分ける前に読み、直前の送信の支出が 1 件か聞き返し中が 1 件のときだけ直して、
    返事のカード（`QuestionExchange.State.recategorized`）を出す（「取り消す」は残す）。返事・チャットで選んだカテゴリと ⑥ で変えたカテゴリを
    品目の言葉とともに覚える（AI への手がかりには渡さない）。保存は `LearnedCategory`（暗号化フィールド）と `LearnedCategoryStore`、状態は
    `HomeModel.categoryQuestionIDs`・`chooseCategory`。⑧ の「カテゴリ」の画面の「覚えたカテゴリ」（`LearnedCategoriesView`・
    `LearnedCategoriesModel`）で一覧・変える・忘れる（忘れても過去の記録のいつものカテゴリは使う）。2026-11-15 に Mac の本物のモデルで
    確かめた（`make test-ai`）。実機でのモデルの選び方の確認はまだ）。
    チャットで頼む操作（記録にも質問にもしない文。コアの `ChatCommand`・`ChatCommandReader`。`HomeModel.submit` が記録か質問かを
    見分ける前に読む。誤って記録を書き換えないことを優先し、読めなければふつうの送信として読む。相手は文を送った時点の直前の送信の
    記録（`HomeModel.commandTargets`。くり返しの記録は相手にしない）で、カテゴリと金額を直すのはそのうちの支出が 1 件のときか、
    聞き返し中が 1 件のときだけ（収入は直さない）。消すときは直前の送信の記録をすべて消す。相手が無ければ（質問の後・取り消した後・
    くり返しの記録の後）「直せる直前の記録がありません」と案内して文を入力欄に戻す）。決まりで読むのは、カテゴリを変える
    （`CategoryCorrection`）・消す（数字の無い文で、消す語（「消して」「削除」「取り消して」「なかったことに」「キャンセル」など）のほかは
    前の記録を指す語・語尾だけ。「なし」「いらない」「やめて」は前の記録を指す語があるときだけで、「カテゴリなし」では消さない。
    「取り消す」と同じだが、文は入力欄に戻さない）・月の全体の予算を決める（「予算」と金額がちょうど 1 つ、カテゴリの名前が無く、
    ほかの期間（「来月」「年間」「週」「日」「12月」）や残り・超えた額の語（「残り」「超え」「オーバー」）が無く、残りが「今月」「にして」
    「に設定」などだけ。`BudgetStore.setAmount(.total)`）・金額を直す（`InputIntentClassifier` の直す語があり、直した先の金額（値引き・
    合計・おつり・ポイントは数えない）がちょうど 1 つで、金額のほかは前の記録を指す語・直す語・語尾だけ。「名前の変更 2500」
    「前のタイヤ変えて 20000」のように品目や店の名前が残る文は記録にする。「AじゃなくてB」は後ろの金額で、A が金額か前の記録を指す語
    だけのときに限る（「スタバじゃなくてドトール 400」は記録）。メモは品目だけにし（割り勘の説明は前の金額のため）、カテゴリの聞き返しと
    チャットの相手は残し、「取り消す」だけを引っ込める（⑥ と同じ理由）。割り勘の記録は 1 人分の額を記録しているので、書いた金額が
    1 人分か合計か決められず、直さずに ⑥ で直すよう案内する）。決まりで読んだ操作はすぐ行う（直前の送信の記録を 2 件以上か、レシートの記録を
    消すときだけは確かめる。`HomeModel.needsConfirmation`。Siri の「ひとことで記録」で頼まれた操作も確かめる。カテゴリの名前だけの文（「交通」）は
    直すが覚えない（`CategoryCorrection.isNameOnly`）。消す語と打ち消し（「削除はいらない」「消さないで」）が一緒の文、ほかの月の予算の文
    （「前の月の予算」）、ポイント・おつり・値引き・合計の言い直しは操作にしない）。
    決まりで読めず、記録か質問か決められない文・前の記録を直そうとする文・金額の無い記録の文になったときだけ、AI が使える端末では
    文だけを端末内 AI に渡して操作の種類（文から操作を組み立てられる種類（`ChatCommandReader.candidates`）と「どれでもない」から 1 つ。
    組み立てられる種類が無い文は AI に聞かない。5 つの選択肢をいつも並べていたときは、ほとんどの文で最初の選択肢を選んだため。
    いちばん確かな選択肢を毎回選ぶ）を選ばせ（`AI/ChatCommandInterpreter`・`FoundationModelsChatCommandInterpreter`（選択肢は
    `DynamicGenerationSchema`）。上限は `AITimeouts.chatCommand` の 3 秒、失敗と時間切れは `AIFallbackLog` の
    `chatCommand`）、値は `ChatCommandReader.command(kind:in:…)` が文から読む（文に無い値と、種類に合う語の無い文では行わない。
    金額を直すには前の記録を指す語・言い直しの語・「に直して」・「金額」のどれかが要り、「名前の変更 2500」「前のタイヤ変えて 20000」の
    ような直したり変えたりした費用の記録は候補にしない）。
    AI が選んだ操作は、どれも確認のアラート（`HomeModel.pendingCommand`。返事のカードは `.commandAsked`）で選んでもらってから行い、
    キャンセルなら何も変えずに文を入力欄に戻す（`.commandCancelled`。確認の間に相手が消えていれば行わない。AI の答えを待つ間にほかの画面や
    確認を開いていれば、確認を出さずにやめて文を戻す）。返事はタイムラインの案内の
    カード（`QuestionExchange.State` の `.recategorized`・`.amountChanged`・`.removed`・`.budgetSet`・`.noTarget`・`.splitNotChanged`）、
    書き込めなければ文を入力欄に戻して `StoreFailure`（`.amountChange`・`.budgetChange` で見出しを分ける）。読めなければこれまでどおりの
    案内（書き直し・直し方・金額が見つからない）。金額の無い文などで何も記録しなかったときは、直前の送信の「取り消す」と聞き返しを
    戻す。2026-11-15 に Mac の本物のモデルで確かめた（`make test-ai`）。実機でのモデルの選び方の確認はまだ）。
    AI の一言（記録の返事・⑦ 月のまとめ・質問の答えに、端末内 AI が数字の文から書いた一文を添えていた）は 2026-11-15 にすべてやめた
    （画面にある数字を言い直すだけだったため）。外したもの: コアの `RecordFacts`・`RecapFacts`・`AnswerSentenceCheck`、アプリの `RecapRemarkModel`・
    `RecapRemarkView`・`RecapRemarkWriting`（と作り方）・`FoundationModelsRecapRemarkWriter`・`FoundationModelsRecordRemarkWriter`・`RemarkGeneration`・
    `QuestionRemark`・`HomeModel.replyRemark` まわり・`VoiceOver.announceAside`・`AITimeouts.recapRemark`・`recordRemark`・`AIFallbackLog` の `recap`・`recordRemark`。
    記録の返事は、どの端末でもコードが数えたカテゴリの件数と今月の状況の一行（上のタイムライン）。端末内 AI を使うのは、ひとこと入力の読み取り・
    カテゴリの聞き直し・チャットの操作の種類・質問の読み取り（ツール呼び出し）・レシートの品名とカテゴリの整えだけ。
    作ったカテゴリ（利用者が 20 個まで作る。記録は ID だけを持つ `EntryCategory.custom`（rawValue は「custom:」と ID）で、名前・記号・色・
    並びは `CustomCategory`（暗号化フィールド）と `CustomCategoryStore`。一覧はコアの `CategoryCatalog` で、ホームが `CategoryCatalogModel` を
    1 つ持ち、画面へは環境の `categoryCatalog` で渡す（名前・色・記号は `CategoryCatalog` の拡張から引き、`EntryCategory.displayName` を
    直接出さない）。作ったカテゴリは文の中の名前（「衣服 3000」）・覚えたカテゴリ・過去の記録・AI の聞き直し（選択肢に作ったカテゴリの
    名前を入れる）・返事の聞き返しの「カテゴリを作る」・チャットの直し・⑥・⑤ で付く（ひとこと入力の読み取りの選択肢は組み込みの 10 種のまま。住居と衣服・美容は 2026-11-14 に足した。家賃・洋服・美容院が「その他」になり聞き返されたため）。削除すると記録は「その他」にし、覚えたカテゴリからも外す。⑧ の「カテゴリ」（`Views/Categories/` の `CategoryListView`・`CategoryListModel`、作る・直すシートは
    `CategoryEditorSheet`・`CategoryEditorModel`。一覧は作ったカテゴリと「覚えたカテゴリ」の行だけで、注記は 1 行。押しても何もできない
    はじめからあるカテゴリの一覧はやめた（2026-11-15））。`docs/design.md` §8）。
    クレジットカード（2026-11-15。⑧ の「家計」の「カード」で、名前・締め日・引き落とし日（翌月か翌々月）・いつものカードを 10 枚まで
    登録。カード番号は扱わない。保存は `CreditCard`（暗号化フィールド）と `CreditCardStore`、一覧はホームが 1 つ持つ `CardCatalogModel`（環境の
    `paymentCards` で画面へ）。記録は `Entry.cardID`（空は現金・その他。くり返しの記録も `RecurringEntry.cardID`）。カードの支出は使った日の
    支出として数え、締めと引き落としは見通しだけ（コアの `PaymentCard`・`CardStatement`・`CardStatementSummary`）。読み取りの後に
    コアの `PaymentLinker` が、文の払い方（登録したカードの名前・「カードで」はいつものカード・「現金で」「PayPayで」はカードなし）から
    カードを付け、品目から払い方の言葉を除く（`HomeModel.record`。カテゴリを決める前）。返事の行・カレンダーの行の種類の文にカード名を添える（「食費・楽天カード」）。カードを登録したら、カードなしで記録した支出のうち送った文がそのカードを指すもの（`PaymentLinker.cardID(forText:)`）を数え、まとめてそのカードの記録にするかを聞く（`CardListModel.pendingLink`。登録シートを閉じた後）。⑥・⑤・くり返しの記録のシートで「支払い」を
    選べる（`CardPickerMenu`。カードが無ければ出さない。⑤ は支払いの行から決めておく）。「クレカ引き落とし 50000」のような引き落としの文は、
    記録する前に確かめる（`PaymentLinker.isCardBill`・`HomeModel.pendingCardBill`。既定は「記録しない」で、返事は
    `QuestionExchange.State.cardBillNotRecorded`。記録しなければ文は入力欄に戻さない）。⑧ のカードの一覧は今の締めの利用額と次の引き落とし、行から締めの記録の一覧
    （`Views/Cards/`。一覧の注記は 1 行。締めの記録の一覧の前の締め・次の締めは下に浮くバー。登録シートの締め日・引き落とす月・引き落とし日は
    名前つきの行（前は名前の無い値だけが並んでいた））。⑦ にカードの記録がある月だけ「支払い方法」の内訳（`PaymentBreakdown`）。「楽天カードの利用額は？」「次の引き落としは
    いくら？」は決まりで読んで答える（コアの `CardQuestion`・`CardAnswer`。AI の質問の選択肢には入れない）。CSV は最後の列「支払い」
    （読み込みは列の無い前の版も読む）。`docs/design.md` §8-2。実機での確認はまだ）。
    くり返しの記録（家賃・サブスク・給料のように毎月同じ記録。決めた日（1〜31。無い日は月末）を過ぎて最初に開いたとき（ホームが出た・前面に戻った・
    日付が変わった・足したり直したりした）に `HomeModel.recordDueRecurringEntries` が記録し、返事のカード（「くり返しの記録」。自分の吹き出しは出さない。
    元の文は空・入力元 `.recurring`）と「取り消す」で知らせる。開かなかった月も 12 か月までさかのぼる。記録した月は決まりに覚え（取り消した月も）、
    記録には印 `Entry.recurrenceKey`（「決まりの ID/202610」）を付けて、iCloud で 2 台が同じ月を記録したら記録した日時の古い 1 件を残す
    （`RecurringDuplicates`。ほかの端末の変更が届いたときと記録する前）。決まりは `RecurringEntry`（暗号化フィールド）と `RecurringEntryStore`、日付は
    コアの `RecurringSchedule`・`RecurringMonth`（西暦で数える）。⑧ の「家計」の「くり返しの記録」（`Views/Recurring/` の `RecurringListView`・
    `RecurringListModel`、足す・直すシートは `RecurringEditorSheet`・`RecurringEditorModel`）と、返事の行の長押しの「毎月くり返す」（その記録の月の次の
    月から）。自分の記録だけ。無料。`docs/design.md` §9）。
    Siri・ショートカット（`SaifuLog/Intents/`。App Intents の 2 つの操作（ひとことで記録・家計に質問。レシート・声・入力欄を開く操作は
    やめた）と App Shortcuts（言い方の英語は `Resources/AppShortcuts.xcstrings`）。どれもアプリを開いてから行う（`openAppWhenRun`）。頼みは
    `QuickActionInbox` に置き、ホームが出たら `HomeModel.performPendingQuickAction` が行う（読み取りの間・ロック中は待つ）。
    署名の無いビルドではショートカットから実行できないので、シミュレータでは ad hoc 署名で確かめる。操作の題名と説明に「Apple」の語を
    書かない（「Apple Pay」も。App Store Connect が ITMS-90626 でアップロードを弾く。`AppIntentMetadataTests`）。コントロールセンターの
    操作（ControlWidget）は作らない）。
    ウィジェット（2026-11-14。拡張は `SaifuLogWidgets/`（WidgetKit）。ホーム画面の小とロック画面の長方形・丸・1 行。出すのはホームの帯と
    同じ今月使った額と、予算を決めていれば「あと ¥…」か「¥… オーバー」とバーだけ。拡張は保存先を開かず、アプリの帯
    （`MonthSummaryHeader`）が数字の変わるたびに、月・使った額・予算だけ（コアの `WidgetSnapshot`）を App Group の共有の領域の JSON の
    ファイルに書く（`SaifuLog/Widgets/` の `WidgetSnapshotFile`（拡張にも入れる）・`WidgetPublisher`。前と同じなら書かない。保護は最初の
    ロック解除の後は読める。UserDefaults の共有の領域は使わない）。グループの ID は Info.plist の `SaifuLogAppGroup`（`APP_GROUP_ID`）。
    月が替わると、開かなくても使った額は 0 から（予定に次の月の始まりの分を並べる）。ロック画面の金額は `privacySensitive` で端末の
    ロック中に隠し、アプリのロックがオンの間は数字を渡さず「ロック中」だけ。押すと「saifulog://record」（`WidgetLink`）で Siri の頼みと
    同じ受け箱に入力欄を開く頼みを置く。撮影用のデモと UI テストでは数字を渡さない。文字列は拡張の `SaifuLogWidgets/Localizable.xcstrings`
    （`make check-strings` が両方を確かめる）。`make archive` が拡張が入っているか・版がアプリと同じかを確かめる（`RELEASE_WIDGET_CHECK`）。
    拡張の App ID と App Group の登録（所有者の作業）と、実機での確認はまだ。`docs/design.md` §9 のウィジェットの決め事）。
    記録のリマインダー（2026-12-06。⑧ の「通知」の「記録のリマインダー」。既定はオフ。その日にまだ記録していないときだけ、決めた時刻
    （既定は 21:00）に 1 回、端末の中の通知（ローカル通知）を出す。サーバーもプッシュ通知も使わず、通知の文に家計の中身を入れない。
    毎日くり返す通知ではなく、これからの 7 日分を 1 日ずつ予約し（コアの `ReminderSchedule`・`ReminderTime`）、ホームが出た・前面に
    戻った・日付が変わった・記録を書き込んだ・ほかの端末の変更が届いたときに予約し直して（`HomeView.refreshReminder`）、今日もう
    記録していれば今日の分を外す。7 日開かなければ予約が尽きて止まる。「今日もう記録した」は、自分で入れた記録の記録した日時で数え、
    くり返しの記録と CSV から読み込んだ記録は数えない（`Entry.latestTypedDescriptor`・`EntryStore.lastTypedAt`）。状態と予約は
    `SaifuLog/App/DailyReminder.swift`（アプリで 1 つ。`SaifuLogApp` が環境で渡す。予約先は `ReminderNotificationScheduling` で
    差し替えられ、UI テストは端末の通知に触れない `InertReminderCenter`、撮影用のデモでは作らない）。通知の許可はオンにするときに
    初めて求め、断られたらオフのまま案内し、後から iPhone の設定でオフにされたらオフに戻す。設定は UserDefaults（`AppSettings`）で、
    App を作る時点では読まず、ホームか設定の画面が出てから読む（`DailyReminder.load`）。気づいてもらうため、直し方のヒントを
    出し終えた次の記録の返事に 1 回だけ案内を出す（`ReplyHints.Hint.reminder`）。実機で通知が出ることの確認はまだ。
    `docs/design.md` §9 の記録のリマインダーの決め事）。
    アプリのロック（⑧ の「データ」の「Face ID でロック」。既定はオフ。起動と裏から戻ったときに `deviceOwnerAuthentication` を求め、
    前面を離れたら隠す。オンにするときもオフにするときも認証する。状態は `AppLock`（`SaifuLogApp` で 1 つ、環境で設定へ渡す）、ロックの画面は
    シートやアラートより上の別の窓（`AppLockOverlay` の `AppLockWindow`。VoiceOver もその窓の中だけにとどめる）。設定は UserDefaults では
    なく専用のファイル（`LaunchSettingsStore`。最初のロック解除の後は読める保護。ロック中に裏で起こされると UserDefaults は空の内容を
    覚えてしまうため）。起動したときに読めなければ、読めるまで画面を隠す。家計の画面を隠している間は、くり返しの記録・
    Siri の頼みを待たせる（`HomeView`）。Face ID の利用目的は project.yml と InfoPlist.xcstrings。実機の Face ID と VoiceOver の
    確認はまだ）。⑧ に「ヘルプ・お問い合わせ」（`docs/support.md`）。
    保存先を開けないときは落とさず、ロック中なら解除を待って開き直し、それ以外は再試行の画面を出す（`StoreHost`）。
    保存先のデータ保護は NSFileProtectionComplete（ロック中は読めないようにする。SwiftData は SQLite のファイルに自分で保護を付け
    （既定は最初のロック解除の後は読める）、エンタイトルメントの既定は効かないので、開いた直後に本体と -wal とフォルダへ Complete を
    当てる（`StoreFileProtection`。-shm は記録の中身を含まず、落ちるおそれがあるので当てない）。実機での確認はまだ。
    release.yml は開発用の証明書で署名したアーカイブから提出物を作るようにしたが、証明書の Secrets の登録と、
    main で `mode=export` の照合が通るかの確認はまだ。`docs/design.md` §5-4）。
  - **未実装:** ほかのアプリの CSV（PayPay など）の読み込み。
  - **やめたもの（2026-11-13）:** Apple Pay の支払いの自動記録・買う前チェック・家族との家計の共有（試作）・確認待ちの一覧・
    よく使うひとこと・独自の声の入力（キーボードの音声入力で足りる）・週のふりかえり・カテゴリ別の予算・プレミアムと課金と無料の回数の制限（すべて無料にした）・週の始まりの設定・
    ライセンスの行・初回の案内の予算の画面・月のまとめの 1 日あたりの平均と今日までの目安。Siri の操作は 2 つにした
    （チャットと端末内 AI に絞るため。`docs/design.md` §15）。
  - **やめたもの（2026-11-15）:** AI の一言（記録の返事・月のまとめ・質問の答え）・ホームを左へスワイプしたカレンダーのページ
    （⑦ の「カレンダー」の見方にした）・カレンダーのヒント・① の AI が使えるかの案内・設定の行ごとの説明・カテゴリの画面のはじめからあるカテゴリの一覧・
    シートの下の大きな「保存」「記録する」（右上の ✓ にした）・⑤ の品目の行の「軽減税率」（`docs/design.md` §15）。
  - 実機での確認の手段: release.yml の手動実行 `mode=testflight` で、develop のビルドを診断画面入りで TestFlight の
    社内テスト専用に送れるようにした（審査には出ない。Environment `release` で許すブランチは `main` と `develop`）。
    実際に TestFlight で入れての確認はまだ（`docs/release-flow.md` の「TestFlight で実機に入れる（社内テスト）」）。
  - 本物の端末内 AI の答え方のテスト（`make test-ai`。`SaifuLogTests/AIEvaluation/`）を足した。Apple Intelligence をオンにした Mac の
    シミュレータで、読み取り・カテゴリ・チャットの操作・質問を本物のモデルに頼んで確かめる（CI では動かさない）。2026-11-15 に
    初めて動かした（作者の Mac ではシミュレータの中の AI がすべて失敗したので、My Mac（Designed for iPad）を宛先にした。手順は
    `docs/design.md` §5-1）。初回はチャットの操作・質問・一言の表が割合の下限を下回り、指示文と答えの扱いを直して 6 表とも通した
    （3 回動かした。割合の下限は変えていない）。その後 AI の一言をやめたので、一言の表（記録の返事・月のまとめ・質問の一言）と
    一言の割合の下限（6 割）を外し、表は読み取り・カテゴリ・チャットの操作・質問の 4 つになった（2026-11-15）。実機（とくに対応機種のうち古いもの）での時間の確認は別にまだ。
- プロダクトの決定事項と未決事項は `docs/design.md` にある。仕様に迷ったらまずそこを見る。
- README などに、実装していない機能を「できる」と書かない。予定は「予定」と書く。
  逆に、機能を足したら README・`docs/features.md`・`docs/design.md`・`PRIVACY.md` の「予定」も外す。

## Git 運用ルール（統一）

### ブランチ戦略（リポジトリ共通ルール）
- **`main`**: 審査に出す安定版のみ。
- **`develop`**: 統合ブランチ。すべての作業の統合先（GitFlow）。**develop へ直接コミットしない。**
- **作業ブランチ**: **必ず `develop` から切る**。完了後に `develop` へマージ（PR）する。
  - 命名例: `feature/<概要>`, `fix/<概要>`, `docs/<概要>`, `chore/<概要>`
  - 例: `git checkout develop && git pull && git checkout -b feature/one-line-input`
  - 例外は、審査でリジェクトされた版の直しだけ。main から切り、main へ PR を出す（`docs/release-flow.md` の「リジェクトされたら」）

**develop → main のマージがリリースになる。** `auto-release.yml` がタグ `v<MARKETING_VERSION>` を打ち、App Store Connect への
アップロードと審査への提出が自動で走り、配信が始まると GitHub Release が自動で作られる（`docs/release-flow.md`）。
**main へのマージと `make tag` は所有者がする。頼まれていないのにしない**（審査に出て、取り消せないため）。
初回リリースの準備が済むまでは、`scripts/version.conf` の `AUTO_RELEASE=no` でタグを打たないようにしてある。
タグは連番（`v1.2.3` の次は `v1.2.4`・`v1.3.0`・`v2.0.0` のどれか）で、付け替えない。
ただし、GitHub Release を作る tag-release.yml は最初のリリースまで Actions で無効にしてある（2026-09-30、所有者の判断）。初回
リリースのときに有効に戻す（`docs/release-flow.md` の「既定のブランチ」と「初回リリース（0.1.0）の進め方」の 7）。
CI の `build` は PR でだけ走る（マージの後の push では走らない）。
既定のブランチは `develop`（手動実行の workflow_dispatch に、既定のブランチにワークフローがあることが要るため）。
リリースするつもりのない変更を main へ入れない。main へ入れる前に実機で確かめるときは、release.yml を
develop から `mode=testflight` で手動実行する（TestFlight の社内テスト専用。審査には出ない）。

**develop → main は merge commit でだけマージする**（main の Ruleset は merge しか許さない）。
squash や rebase で入れると main にだけあるコミットができ、次のリリースから毎回
`Config/Base.xcconfig` と `CHANGELOG.md` で衝突するため。作業ブランチ → develop は squash でよい。

### コミットメッセージ（Conventional Commits で統一）
`<type>: <要約>` 形式で書く。type は以下を用いる:

| type | 用途 |
|------|------|
| `feat` | 新機能 |
| `fix` | バグ修正 |
| `docs` | ドキュメントのみの変更 |
| `chore` | ビルド・設定・雑務など（プロダクトコード非変更） |
| `refactor` | 挙動を変えないリファクタリング |
| `test` | テストの追加・修正 |
| `perf` | パフォーマンス改善 |
| `style` | フォーマット等（挙動非変更） |

例:
```
feat: parse amount from one-line input
chore: set up XcodeGen project and CI
docs: add privacy policy
```

## 開発の前提

### ビルド
- プロジェクトは `project.yml` から XcodeGen で生成する。`SaifuLog.xcodeproj` は生成物で
  `.gitignore` 済み。**設定の変更は xcodeproj ではなく `project.yml` と `Config/Base.xcconfig` に行う。**
  xcodeproj を直接いじっても、次の `make generate` で消える。
- `make generate` — `project.yml` から `SaifuLog.xcodeproj` を生成する
- `make build` — 生成してから `xcodebuild build -scheme SaifuLog`（汎用 iOS シミュレータ向け、
  署名なし、`SIM_ARCHS`（既定 arm64）だけ）。CI の最初のステップと同じ経路
- `make test` — `swift test --package-path Packages/SaifuLogCore`（コアのテスト）
- `make build-tests` — アプリ側のテスト（`SaifuLogTests/`、Swift Testing）と UI テスト（`SaifuLogUITests/`）を
  `xcodebuild build-for-testing` でビルドする（汎用のシミュレータ向け、署名なし）。`make build` はスキームの build アクション
  （SaifuLog だけ）なので、テストのターゲットが壊れても `make build` だけでは気づけない
- `make test-app` — アプリ側のテストとウィジェットのテストをシミュレータで動かす（`build-tests` の後に `test-without-building`、
  `-only-testing:SaifuLogTests` と `-only-testing:SaifuLogWidgetsTests`。ウィジェットのテスト（`SaifuLogWidgetsTests/`）は、拡張は
  @testable import できないので、拡張のソース（入口の `@main` を除く）と String Catalog をテストのバンドルにそのまま入れ、出す文と数字
  （`MonthSpendPresentation`。英語の訳も）・予定の並び（`MonthSpendProvider`）・大きさ × 状態 × 文字の大きさで描けるかを見る。本物の端末内 AI の答え方のテスト `AIEvaluationTests` は `-skip-testing` で外す）。
  SwiftData の保存・読み込みの条件や保存の失敗の扱い、保存先の開き方、
  画面のモデル（`HomeModel`）の操作など、コアに置けない部分。
  機種は `scripts/pick-simulator.sh` が、いちばん新しい iOS の iPhone を選ぶ（`TEST_DESTINATION=…` で上書きできる）
- `make test-app-ios26` — アプリ側のテストを iOS 26 の版（`IOS26_TEST_OS`、いまは iOS 26.2）のシミュレータで動かす（iOS 26 での
  SwiftData などの動作の違いを確かめる）。その版のシミュレータが無ければ止まる（`./scripts/prepare-simulator.sh 26.2` で入れる。
  ランタイムは数 GB。CI は build.yml が `scripts/prepare-simulator.sh` で入れる）
- `make test-ui` — 画面を操作する UI テスト（`SaifuLogUITests/`、XCTest の XCUITest）をシミュレータで動かす（`build-tests` の後に
  `test-without-building`、`-only-testing:SaifuLogUITests`。宛先は `make test-app` と同じ）。アプリを起動引数 `-SaifuLogUITest YES` で
  開き（`SaifuLog/UITestMode/`。**DEBUG のビルドだけ**で `#if DEBUG` の中。メモリの上の保存先（`-SaifuLogUITestSeed demo` なら撮影用の
  デモと同じ記録）・専用の UserDefaults の領域・キーワード辞書（端末内 AI は使わない）・「いま」はその月の 15 日の 20:30・ロックと
  iCloud 同期はオフ・診断のボタンなし。`-SaifuLogUITestFirstRun YES` で初回の案内から、`-SaifuLogUITestReceipt YES` で決まった
  レシートの ⑤ を開く）、初回の案内・記録と取り消し・カテゴリの聞き返し・チャットの操作・質問・直す・削除・
  月のまとめ（内訳とカレンダー）・設定とその先・CSV の書き出し・レシート・アクセシビリティの検査（`performAccessibilityAudit`。要素の説明と押せる
  範囲）・いちばん大きな文字・ウィジェットを押したときの URL（`XCUIApplication.open`）・英語とダークの外観（`AppLaunch.language`・
  `XCUIDevice.shared.appearance`。終わったらライトに戻す）を押して確かめる。要素は表示の文ではなく名前（`SaifuLog/App/AccessibilityID.swift`。UI テストの
  ターゲットにも同じファイルを入れる）で探す。画面に要素を足したり作り替えたりしたら、名前を付け直して UI テストも直す。
  待つときは決まった時間眠らず、要素の状態を待つ。CI のシミュレータは遅く揺れるので、入力欄はフォーカスが入るまで押し直してから
  打ち（`focusField`）、落ちたテストは xcodebuild が 1 回だけ動かし直す（`-retry-tests-on-failure -test-iterations 2`）。CI で
  歯車を押したのに月のまとめが開いたことがあった（帯の数字の的が歯車の真下まで広がっていたため。帯を左右の列に分けて直し、
  `openSettings` は月のまとめが開いたら失敗にする）
- `make test-ai` — 本物の端末内 AI（Foundation Models）の答え方のテスト（`SaifuLogTests/AIEvaluation/` の `AIEvaluationTests`）
  だけを動かす（`scripts/test-ai.sh`。`build-tests` の後に `-only-testing:SaifuLogTests/AIEvaluationTests`、宛先は `make test-app` と同じ）。
  ひとこと入力の読み取り・カテゴリの聞き直し・チャットの操作の種類・家計への質問を本物のモデルに
  頼み、答えの合い方（表ごとの割合。どの表も 8 割）と上限の時間（`AITimeouts`）を見る。揺れてはいけないこと
  （入力に無い金額を作らない・カテゴリが選択肢の外にならない・記録や質問の文をチャットの操作として行わない・質問の答えの数字が
  コードの計算と同じ）は 1 件でも外れたら落ちる。シミュレータの端末内 AI は Mac の Apple Intelligence を使うので、Apple シリコンの
  Mac（macOS 26 以降）で Apple Intelligence をオンにし、モデルを入れ終えてから動かす。使えなければ飛ばさずに失敗する
  （`REQUIRE_AI_EVALUATION=1`）。CI のランナーでは Apple Intelligence を使えず、モデルの答えは揺れるので、`make ci` と build.yml には
  入れない。指示文・`@Guide`・AI に渡すもの・`AITimeouts` を変えたときと、リリースの前に通す（件ごとの答えと時間はログの表に出る）
- `make coverage-report` — テストのカバレッジの表（コアのテスト・アプリのテストとウィジェットのテスト・UI テストの、行の割合と
  置き場所ごとの割合と割合の低いファイル）を Markdown で出す（`scripts/coverage-report.py`）。先に `make core-coverage`（コア。時間を
  測るテストは外す。計測で遅くなって決めた時間を超えるため）と、`COVERAGE=YES` でのアプリのテストと UI テスト（`make build-tests
  COVERAGE=YES`・`make test-app COVERAGE=YES`・`make test-ui COVERAGE=YES`。結果は `build/TestResults/`）を動かす。CI は実行の
  まとめ（Summary）に書く。合否には使わない（テストの無いところを見つけるための数字）
- `make check-strings` — `make build` が書き出した Debug の .stringsdata と `Localizable.xcstrings` を突き合わせ、
  足りないキー・使われていないキー・en の無いキー・ja と en の書式指定子の不一致があれば止まる（`scripts/check-strings.py`）
- `make ci` — 必須チェック `build`（build.yml）と同じ 9 種類（`make build`・`make check-strings`・`make test`・`make build-tests`・
  `make test-app`・`make test-ui`・`make test-app-ios26`・`make check-version`・`make archive ARCHIVE_SIGNING=NO BUILD_NUMBER=99999`）を
  順に通す（アプリのテストと UI テストは `COVERAGE=YES` で動かし、UI テストの後に `make core-coverage` と `make coverage-report` で
  表を出す）。
  アプリ側のテストは最新 iOS と iOS 26.2 の両方で動かす（SwiftData などの動作の違いも確かめる）。
  **`make build` が通るだけでは CI が通るとは限らない。** PR の前はこれを通す
- `make clean` / `make open` — 生成物の削除 / Xcode で開く
- `release.mk`（Makefile の末尾で読み込む）:
  - `make version` — いまの `MARKETING_VERSION` を表示する
  - `make check-version` — `MARKETING_VERSION` と CHANGELOG 先頭の見出しの一致を確かめる
  - `make check-tag` — main の先頭にリリースのタグを打てるか（連番・版・CHANGELOG）を確かめるだけ。何も打たない
  - `make tag` — main の先頭に `v<MARKETING_VERSION>` を打って push する。**App Store の審査に出る**。develop を通さずに main へ入れた直しを出すときに使う
  - `make archive` — Release の .xcarchive を `build/` に作る。`BUILD_NUMBER=…` でビルド番号を上書きできる。
    既定は署名あり。`ARCHIVE_SIGNING=NO` で署名なし（build.yml と `make ci`）、`ARCHIVE_KEYCHAIN=…` で署名に使う
    キーチェーンを指定する（release.yml が、証明書を取り込んだ使い捨てのキーチェーンを渡す）。
    `INTERNAL_BUILD=YES` で社内テスト用（診断画面入り。release.yml の `mode=testflight` だけが渡す。既定は `NO`）。
    できたアプリの Info.plist にバージョン・ビルド番号・アイコンが入っているかと、診断画面が
    `INTERNAL_BUILD` のとおりに入っているか（`NO` なら入っていないか）、
    `UIBackgroundModes` に remote-notification があるか、撮影用のデモが入っていないかも確かめる（CI の build でも走る）
  - `make export-ipa` — アーカイブから .ipa を書き出すだけ（送信しない）。署名とエンタイトルメントを表示し、
    エンタイトルメントのファイル（`SaifuLog/SaifuLog.entitlements`）のキーが載っていないか、値が `release.mk` の
    `RELEASE_ENTITLEMENT_VALUES`（`aps-environment` が production など）と食い違えば止まる
    （`RELEASE_ENTITLEMENTS_CHECK=warn` なら警告だけ）。release.yml はアップロードの前に必ずこれを通す。
    release.yml のアーカイブは署名あり（Apple Development の証明書を一時キーチェーンに取り込む）にしたが、
    その経路はまだ一度も通していないので、所有者が main で `mode=export` の照合が通るのを確かめるまでは `warn` を渡している
  - `make upload` — `Config/ExportOptions.plist` で App Store Connect へ送る。ビルド番号はアーカイブに
    焼かれた値で、`make upload BUILD_NUMBER=…` では変わらない（違う値を渡すと止まる）。番号を変えるときは
    `make archive BUILD_NUMBER=…` から。認証は App Store Connect API キー
    （環境変数 `ASC_API_KEY_ID` / `ASC_API_ISSUER_ID` / `ASC_API_KEY_PATH`）。社内テスト用のアーカイブは
    `INTERNAL_BUILD=YES` で送り、TestFlight の社内テスト専用（`testFlightInternalTestingOnly`）になる
    （`make export-ipa` も同じ。アーカイブの診断画面の有無と `INTERNAL_BUILD` が合わなければ止まる）
- 署名のチームは `Config/Base.xcconfig` の `DEVELOPMENT_TEAM`。手元で別のチームを使うときは
  `.gitignore` 済みの `Config/Secrets.xcconfig` で上書きする（Base.xcconfig が `#include?` で読む）。
  追跡しているファイルを書き換えると、うっかりコミットして全員の署名が変わるため。
  別のチームで実機に入れるなら `ORG_PREFIX`（Bundle ID の接頭辞）も上書きする。
  `com.iam74k4.SaifuLog` は作者のチームで登録済みで、チームだけ替えると自動署名が失敗する。
- エンタイトルメントは `project.yml` の `targets.SaifuLog.entitlements.properties` に書く。
  `SaifuLog/SaifuLog.entitlements` は `make generate` が書き出す生成物（直接書き換えても消える）だが、
  コミットはする。いまは次の 5 つ: データ保護（`com.apple.developer.default-data-protection = NSFileProtectionComplete`）、
  iCloud（`com.apple.developer.icloud-services = CloudKit` と `com.apple.developer.icloud-container-identifiers =
  $(ICLOUD_CONTAINER_ID)`。`Config/Base.xcconfig` で `iCloud.com.iam74k4.SaifuLog`）、`aps-environment = development`
  （App Store 向けの書き出しで production に替わる）、App Group（`com.apple.security.application-groups = $(APP_GROUP_ID)`。
  `group.com.iam74k4.SaifuLog`。ウィジェットに数字を渡す）。ウィジェットの拡張は `targets.SaifuLogWidgets.entitlements` に
  App Group だけ（`SaifuLogWidgets/SaifuLogWidgets.entitlements`。同じく生成物だがコミットする）。Info.plist の `UIBackgroundModes` の remote-notification は、ビルドの設定で
  書けないので `SaifuLog/Info.plist` に置く（どのビルドも同じファイル）。
  エンタイトルメントは署名ありのアーカイブにしか焼かれない。release.yml は開発用の証明書（Environment `release` の
  Secrets `APPLE_DEV_CERT_P12_BASE64` / `APPLE_DEV_CERT_P12_PASSWORD`）で署名してアーカイブする。build.yml と
  `make ci` のアーカイブは署名なしで、エンタイトルメントは焼かれない（組み立ての確認だけなので要らない）。
  仕組みと証明書の年に一度の更新は `docs/release-flow.md` の「署名ありのアーカイブ」、Capability を足したときに
  見ることは「Capability（iCloud など）を足すとき」。
- 対象: iPhone のみ（`TARGETED_DEVICE_FAMILY = 1`）、縦向きのみ（`project.yml` の
  `INFOPLIST_KEY_UISupportedInterfaceOrientations_iPhone`）、iOS 26.0 以上、Swift 6（strict concurrency complete）。
  ビルドは Xcode 27（iOS 27 SDK）。iOS 27 でしか使えない API は `if #available(iOS 27, *)` で囲い、
  iOS 26 でも動く道を残す。

### バージョン
- 正は `Config/Base.xcconfig` の `MARKETING_VERSION`（と `CURRENT_PROJECT_VERSION`）。ほかの場所に
  バージョンを書かない。二か所で別々に持つと食い違うため。
- `CHANGELOG.md` の先頭のバージョン見出し（`## [X.Y.Z]`）を `MARKETING_VERSION` と一致させる。
  CI の `make check-version` がずれを止める。
- 上げるのは審査に出す版を作るときだけ。TestFlight で試すだけなら版もタグも変えない（変わるのはビルド番号だけで、CI が付ける）。
  審査に出したら、配信を待たずに develop の版を次へ上げる。
- 版・タグ・ビルド番号の決まりは全リポジトリ共通で、`scripts/version.sh`（どこでも同じ中身。原本は Tool-AgentConfig の
  `templates/version.sh`）が守る。このリポジトリの設定は `scripts/version.conf`。
- CHANGELOG の各バージョンの節は、そのまま App Store の「このバージョンでの変更点」と
  GitHub Release の本文になる。App Store は Markdown を表示せず、改行もそのまま出すので、節の中には
  見出し（### 追加 など）を置かず、太字・リンク・バッククォートも使わず、`- ` で始まる 1 項目 1 行の平文で書く。
  利用者が画面で気づける変化だけを、ですます調で、大事な順に 3〜5 項目・全体で 400 字ほどにまとめる
  （内部の型名やファイル名、テストや CI のような開発の作業は書かない。最初の版には修正を書かない）。
  書いたら `./scripts/changelog-section.sh --plain <版>` で、App Store に出る文字そのものを見る。

### コードの置き場所
- `SaifuLog/` — アプリ本体。起動と保存先を開く部分・設定のキー（`App/`）、SwiftUI の画面と画面ごとの
  `@Observable` のモデル（`Views/`）、SwiftData のモデルと保存先の作り方（`Models/`）、
  Foundation Models を使う部分（`AI/`）、Siri とショートカット（`Intents/`）、レシートの文字認識（`Receipt/`）、
  `Resources/`（Assets、String Catalog など）、
  実機での確認に使う診断画面（`Diagnostics/`）、App Store のスクリーンショットの撮影用のデモ（`ScreenshotDemo/`。DEBUG だけ）、
  UI テストで起動したときの状態（`UITestMode/`。DEBUG だけ）、UI テストが要素を探す名前（`App/AccessibilityID.swift`）、
  ウィジェットに数字を渡す部分（`Widgets/`。`WidgetSnapshotFile.swift` と `WidgetLink.swift` は拡張にも入れる）。
- `SaifuLogWidgets/` — ウィジェットの拡張（WidgetKit）。保存先（SwiftData）を開かない。Info.plist（`NSExtension` と
  `SaifuLogAppGroup`）・String Catalog・プライバシーマニフェストを持つ。
- 診断画面（`SaifuLog/Diagnostics/`）は、社内テスト用のビルド（Swift の条件 `INTERNAL_DIAGNOSTICS`。
  `make archive INTERNAL_BUILD=YES`）と DEBUG のビルドにだけ入れる。コードは必ず `#if DEBUG || INTERNAL_DIAGNOSTICS` で
  囲い（入口のボタンや `HomeView` のシートも）、App Store へ出すビルドに入れない（`make archive` がアプリの中の印
  `DiagnosticsReport.buildMarker` を探し、入っていれば止まる）。コピーする文に家計の中身（金額・メモ・入力した文・
  予算の額）や端末の名前を入れない（テストで確かめている）。プライバシーマニフェストで理由の申告が要る API
  （ファイルの日時・空き容量・起動からの時間など）は使わない（社内テスト用のビルドもアップロードで検査される）。
  DEBUG のビルド（Xcode の Run の既定）でもホームの帯に診断のボタンが出るので、App Store 用のスクリーンショットは
  診断のボタンを出さない撮影用のデモ（`SaifuLog/ScreenshotDemo/`）で `./scripts/app-store-screenshots.sh` が撮る
  （`docs/app-store/README.md`、`docs/release-flow.md` の「一度だけの準備」の 5）。
- `Packages/SaifuLogCore/` — 純粋なロジック（金額・日付の読み取り、キーワード辞書による解析、
  割り勘や合計・残りの計算など）とそのテスト。**FoundationModels / SwiftData / SwiftUI を入れない。**
  CI の macOS ランナー上で `swift test` を回すため、platforms は `.iOS(.v26), .macOS(.v14)` に保つ。
- 集計はコアの `LedgerSummary`（期間の支出・収入・差額・支出のカテゴリ別の合計）に、期間の区切りは `ReportPeriod`
  （区切りは渡された暦のまま、週の始まりはその `firstWeekday`。西暦で読むのは `month(year:month:)` の年月だけ）に
  集める。ホームの「今月」（`MonthlySummary`・`Entry.monthDescriptor`）も `ReportPeriod.thisMonth` で区切る。
  画面ごとに合計や期間を計算し直さない（画面の数字と AI に渡す数字が食い違うため）。
- 文字列は String Catalog（`.xcstrings`）で、開発言語 ja に en を足す。開発言語を ja にしているのは
  意図どおり（日本語と英語のどちらも優先言語に無い端末では日本語で出る。理由は `docs/design.md` §10）。
  ホーム画面の表示名は
  `SaifuLog/Resources/InfoPlist.xcstrings` の `CFBundleDisplayName`（ja「サイフログ」/ en「SaifuLog」）。
- アプリアイコンは `Resources/Assets.xcassets/AppIcon.appiconset/` の 3 枚（1024 × 1024・透過なし）。
  `AppIcon.png`（ライト: 真っ白の地に黒い財布）、`AppIcon-Dark.png`（ダーク: 真っ黒の地に白い財布（ライトの反転））、`AppIcon-Tinted.png`（色付き）。
  元の SVG は `design/icon/`。**AppIcon を空にしない。** 空でもビルドは通るが、App Store Connect が
  アップロードを弾く（`make archive` の検査で止まる）。

### 保存先・設定・テストの作り方
- **保存先（`ModelContainer`）は `SaifuLog/Models/ModelContainerFactory.swift` でだけ作る。** アプリは
  `makeContainer(cloudKitDatabase:)`、テストとプレビューは `makeInMemoryContainer()`。`.modelContainer(for:inMemory:)` や
  `ModelConfiguration(isStoredInMemoryOnly:)` を直接使わない（iCloud が既定の `.automatic` になり、iCloud の
  entitlement を足した時点でテストやプレビューまで同期しようとするため）。保存先の場所（`storeURL`、
  Application Support/default.store）は変えない（変えるとそれまでの記録が読めなくなる。テストで確かめている）。
  モデルを足すときは `ModelContainerFactory.modelTypes` に並べる。
- アプリの保存先は `SaifuLog/App/StoreHost.swift` が開く（最初の画面が出るとき）。fatalError で止めない。
  ロック中は解除を待って開き直し、それ以外の失敗は再試行の画面（`StoreRootView`）を出す（再試行でもまた開けなければ、
  回数を出して VoiceOver にも読み上げる）。iCloud の切り替えなどで開き直すときは `reopen(cloudKitDatabase:)`
  （画面のツリーを畳み、書き込み中の処理が終わるのを待ってから開く）を使う。解析を待ってから記録するなど、
  あとで保存先に書き込む処理は、Task を作る前に `StoreHost.pendingWrites` の `begin()` を呼び、終えたら `end()` を呼ぶ
  （数えないと、開き直しが待たずに新しい保存先を開き、前の保存先へ書き込むことになる）。
- 画面の状態と操作は、画面ごとの `@Observable` のモデル（例: `SaifuLog/Views/HomeModel.swift`）に置き、View は
  表示と環境に合わせた出し方だけにする。解析器・時計・VoiceOver の読み上げはモデルの外から渡せるようにする。
- アプリのテストは、`SaifuLogTests/TestSupport.swift` の `makeContext()`（中身は `makeInMemoryContainer()`）で
  テストごとに新しい保存先を作り、固定の日時（`TestSupport.now`）と暦（`TestSupport.calendar`）を使う。
  解析器は `StubParser` か、固定の日時の `RuleBasedParser` を渡す。保存の失敗は `EntryStore.save` を差し替えて起こす。
  コアのテストは Swift Testing と `Fixture` の固定の日時で書く。
- UserDefaults（`@AppStorage`）のキーと既定値は `SaifuLog/App/AppSettings.swift` にだけ書く
  （`@AppStorage(AppSettings.hasCompletedOnboarding)`）。置き場所は `UserDefaults.standard` だけ
  （`PrivacyInfo.xcprivacy` の CA92.1 と合わせる。App Group の共有の領域に置くなら、先にマニフェストへ 1C8F.1 を足し、
  `PRIVACY.md` も直す）。家計の記録そのものは UserDefaults に置かない。
- **ロック中に裏で起こされうる経路（App を作る時点・App Intents・サイレントプッシュ）から UserDefaults を読まない。** 読めずに空の
  内容が覚えられ、ロックを解いた後も同じプロセスでは空のまま返るため。そうした経路で頼る設定（アプリのロック・iCloud 同期）は
  `LaunchSettingsStore`（保護を決めた専用のファイル）に置く。

### AI の扱い
- AI はすべて端末内（Foundation Models）。クラウドの API は使わない。サーバーも持たない。
- **生成は毎回いちばん確かな答えにする**（`AI/AIGeneration.deterministic`。貪欲法）。AI にさせるのは値の抜き出しと選択肢から選ぶことだけで、
  言い回しの幅は要らないため（同じ文で読み取りが揺れないように）。AI を呼ぶところを足したら、これを渡す。
- **数字は AI に計算させない。** AI には文章から値（金額と日付の表記・カテゴリ・品目・収入か）を
  取り出させ、換算・割り勘の割り算・日付の計算・合計・平均・残りはコード（SaifuLogCore）で行う。
  端末内モデルは小さく、計算を誤るため。割り勘の人数もモデルに尋ねず、入力からコードが決める。
- **件の分け方はコードで決める。** 一行を `EntryInput` で 1 件ずつの区間に分け、モデルには区間ごとに
  1 件だけ生成させる（`SaifuLog/AI/SegmentedExtraction.swift`）。記録の配列を返させると、1 件の入力にも
  余分な要素や同じ記録の繰り返しが返るため。
- **AI の結果は入力と突き合わせてから使う**（`ExtractedEntry.resolveAll`）。件数が区間の数と合わないか、
  金額がその区間に書かれていなければ AI の結果を捨て、ルールベースで読み直す。日付・収入・品目は入力の側で
  正す（入力の指す日と合わない日付は使わない、打ち消しの語があれば収入にしない、区間に書かれていない品目は
  ルールベースのメモに置き換える）。照合はコアに置き、`swift test` で確かめる。
- 指示文と `@Guide` には具体的な数字や単位の例を書かない。モデルが入力に無くても写して返すため。
- Apple Intelligence が使えない端末（非対応機種・オフ・モデル準備中）や、生成が失敗したとき・上限の時間までに
  返らない（時間切れ）ときは、キーワード辞書によるルールベース解析に切り替える。**AI が無くても記録できるアプリであること。**
  上限は `SaifuLog/AI/AITimeouts` の 1 か所に書き、AI を待つときはコアの `withDeadline` を通す（止まったモデルを待たない。
  取り消しは時間切れにしない）。
- 本物のモデルの答え方は `make test-ai`（`SaifuLogTests/AIEvaluation/`）で確かめる。指示文・`@Guide`・AI に渡すもの・`AITimeouts`
  を変えたら、Apple Intelligence をオンにした Mac で通す（CI では動かない）。AI を使う機能を足したら、ここにも表を足す。
- 記録の直後に必ずアプリの返事で記録した内容と「取り消す」を出し、返事の行からすぐ直せるようにする。記録は長押しでいつでも
  削除できるようにする（確認つき。VoiceOver の操作からも）。

### プライバシーと秘密情報
- 解析・広告・トラッキングの SDK を入れない。1 つでも入れると、`PRIVACY.md` と App Store の
  プライバシー表示（データの収集なし）の両方が崩れる。データの扱いを変えるときは `PRIVACY.md` を先に直す。
- **リポジトリは公開。** 証明書、.p8 などの鍵、個人情報をコミットしない。CI の鍵と署名用の証明書（.p12）は
  GitHub の Environment Secrets に置く（`docs/release-flow.md`）。Actions のログも誰でも読めるので、
  ワークフローで証明書の名前や Secrets の中身を出さない。
- ワークフローの `uses:` はコミットの SHA で固定し、版をコメントに書く（`@<SHA> # v7.0.1`）。
  Dependabot が組で書き換える。`scripts/asc.py` の依存は `scripts/requirements.in` を直し、
  `pip-compile --generate-hashes` で `scripts/requirements.txt`（生成物）を作り直す（手順はファイルの先頭）。
- 脆弱性の報告は非公開の窓口（GitHub の Private vulnerability reporting。`SECURITY.md`）で受ける。

### コードの書き方
- コメントは「なぜそうするか」を日本語で書く。何をしているかはコードで分かるようにする。

## ドキュメント
- `docs/design.md` — プロダクトの設計と決定事項（入力と AI、収益化、画面、未決事項）
- `docs/release-flow.md` — リリースフロー（main に打つタグで App Store Connect へ自動アップロードして審査へ。develop のビルドを
  TestFlight の社内テストで試す `mode=testflight` も）
- `docs/app-store/` — App Store の掲載情報・審査メモ・App のプライバシーと年齢制限の回答の下書きとスクリーンショット、
  App Store Connect で所有者がすることの一覧（`docs/app-store/README.md`）
- `docs/support.md` — サポート URL のページ（問い合わせ先とよくある質問）
- `PRIVACY.md` — プライバシーポリシー（草案。初回リリースの手順で草案の注記を外し、施行日を入れて
  main へ入れてから審査に出す。`docs/release-flow.md` の「初回リリース（0.1.0）の進め方」）
- `SECURITY.md` — 脆弱性・プライバシーの問題の非公開の報告窓口
- `CHANGELOG.md` — 変更履歴（先頭の見出しがバージョンの検査とリリースノートに使われる）
- `LICENSE` — 権利留保。個人が自分の端末で試すための clone・ビルドだけを許可（再配布・公開・商用は不可）
