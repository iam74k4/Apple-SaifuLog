# リリースフロー

`develop` を `main` へマージしてから `make tag` でタグ `v<version>` を打つと、そこから先は自動で進む。
アーカイブ、署名、App Store Connect へのアップロード、審査への提出、配信後の GitHub Release まで、
人が押すボタンは無い。main へのマージだけでは何も走らない。

> **現状:** 仕組みは用意してあるが、まだ一度も通していない（最初のリリース前）。
> 初回は下の「[一度だけの準備](#一度だけの準備)」と「[初回リリース（0.1.0）の進め方](#初回リリース010の進め方)」から始める。
> 配信後に GitHub Release を作る tag-release.yml は、最初のリリースまで Actions で無効にしてある（2026-09-30 から）。
> 最初のタグを打つときに有効に戻す（「[既定のブランチ](#既定のブランチ)」と「初回リリース」の 7）。

---

## 全体像

```
作業ブランチ（feature/… など。develop から切る）
   │  PR（CI: build）
   ▼
develop で統合
   │  バージョンを上げ、CHANGELOG を整える
   ▼
PR: develop → main ─ マージ（ここでは何も走らない）
   │  make tag（main の先頭に v<version> を打って push する）
   ▼
タグ v<version> ─────────────▶ release.yml
                                  │
                                  ├─ upload（macOS: xcode-27）
                                  │    タグが連番で、版・CHANGELOG と合っているかを確かめ、
                                  │    承認済みの版でないかを App Store Connect で確かめ、
                                  │    開発用の証明書を使い捨てのキーチェーンに取り込み、
                                  │    make archive で署名ありの .xcarchive を作り、
                                  │    make export-ipa で送らずに書き出してエンタイトルメントを照合し
                                  │    （main で確かめるまでは、抜けていても警告だけ）、
                                  │    make upload でクラウド署名して App Store Connect へ送る
                                  │
                                  └─ submit（Linux）
                                       ビルドの処理を待ち、
                                       バージョンを用意し、
                                       CHANGELOG をリリースノートに入れ、
                                       審査に提出する
                                  ▼
                              Apple の審査
                                  │  通れば自動で配信開始（AFTER_APPROVAL）
                                  ▼
                            tag-release.yml（3 時間おき）
                               App Store Connect で配信中の版を見つけたら、
                               そのタグの GitHub Release を作る
```

| 誰が | 何を |
|---|---|
| 自動（build.yml） | PR のたびに（マージの後の push では走らない） `make build`・`make check-strings`（String Catalog とコードの文字列の整合）・`make test`（コアのテスト）・`make build-tests` と `make test-app`（アプリのテストのビルドと、シミュレータでの実行）・`make test-ui`（画面を操作する UI テスト。初回の案内・記録と取り消し・チャットの操作・カレンダー・月のまとめ・設定・レシート・アクセシビリティの検査・大きな文字などを、Debug のビルドの UI テスト用の状態で押して確かめる）・`make test-app-ios26`（アプリのテストを iOS 26.2 のシミュレータでも。iOS 26 の SwiftData などの動作の違いを確かめる。ランタイムが無ければ `scripts/prepare-simulator.sh` で入れる）・`make check-version` と、署名なしの `make archive`（提出物と同じ Release・実機向けの組み立てを、マージ前に一度通す。バージョン・ビルド番号・アイコンがアプリの Info.plist に入っているかと、社内テスト用の診断画面と撮影用のデモが入っていないかも見る） |
| 自動（release.yml / upload） | タグの確認（連番・版・CHANGELOG・main の履歴）、承認済みの版ならスキップ、アーカイブ（開発用の証明書で署名）、エンタイトルメントの照合（送らずに書き出す。いまは抜けていても警告だけ）、クラウド署名、App Store Connect へのアップロード |
| 自動（release.yml / submit） | 処理待ち、バージョンの用意、リリースノート、**審査への提出** |
| 自動（tag-release.yml） | 配信を検知し、その版のタグの GitHub Release を作成（最初のリリースまでは無効にしてあり、最初のタグを打つときに人が有効に戻す） |
| 人 | バージョンを上げる、CHANGELOG を書く、`make tag` でタグを打つ、App Store Connect の Web でしかできない設定、リジェクトの対応 |
| 人（リリースの前と、AI の指示文などを変えたとき）→ `make test-ai` | 本物の端末内 AI の答え方のテスト（読み取り・カテゴリ・チャットの操作・質問）を、Apple Intelligence をオンにした Mac のシミュレータで動かす。CI のランナーでは Apple Intelligence を使えないので、build.yml と `make ci` には入っていない |
| 人（任意）→ release.yml の `mode=testflight` | main へマージする前の develop のビルドを、診断画面入りで TestFlight の社内テスト専用に送る（審査には出ない。下の「[TestFlight で実機に入れる（社内テスト）](#testflight-で実機に入れる社内テスト)」） |

### 版・ビルド番号・タグの決まり

| もの | 例 | いつ変わるか | 誰が |
|---|---|---|---|
| 版（`MARKETING_VERSION`） | `1.2.0` | 審査に出すたび。修正だけなら `1.2.1`、機能を足したら `1.3.0`、大きな変更なら `2.0.0` | 人 |
| ビルド番号（`CFBundleVersion`） | `1201` | release.yml を走らせるたび（TestFlight も審査も）。版が変わっても戻さない | 自動 |
| タグ | `v1.2.0` | 審査に出すとき。版と同じ番号で 1 回だけ打ち、後から動かさない | 人（`make tag`） |
| GitHub Release | `v1.2.0` | 配信が始まったとき | 自動 |

- **タグは「審査に出した版」、GitHub Release は「世に出た版」の印。** リジェクトされて出なかった版は、タグだけが残る。
- **タグは連番。** 直前のタグが `v1.2.3` なら、次は `v1.2.4`・`v1.3.0`・`v2.0.0` のどれか。飛ばしたり戻したりすると、
  `make tag` も release.yml も止まる。
- **develop のテスト（TestFlight）では、版もタグも変えない。** 変わるのはビルド番号だけ。テスト用のタグ（`-beta.1` など）は作らない。
- **審査に出したら、配信を待たずに develop の版を次へ上げる。** 承認された版には、TestFlight 用のビルドも送れなくなるため。

### ブランチ運用

- **`main`** は審査に出す版だけ。**リリースの合図は、main に打つタグ `v<version>`。** main へのマージだけでは
  何も走らない。それでも、タグは main の先頭に打つので、リリースするつもりのない変更を main へ入れない。
- **`develop`** は統合ブランチ。直接コミットせず、作業ブランチからの PR でだけ変える。
- 作業ブランチは `develop` から切る（`feature/…`、`fix/…`、`docs/…`、`chore/…`）。
  コミットは Conventional Commits（`CLAUDE.md`）。
- **develop → main の PR は「Create a merge commit」でマージする。** Squash すると、
  main にだけ存在するコミットができて develop と履歴が分かれ、次の develop → main から毎回
  `Config/Base.xcconfig` と `CHANGELOG.md` で衝突する。main の Ruleset は merge しか許さない
  ようにしてある（下の「[6. ブランチと保護ルール](#6-ブランチと保護ルール)」）。作業ブランチ → develop は squash でよい。

### 二重に出さないための歯止め

- release.yml が自動で走るのは、`vX.Y.Z` の形のタグの push だけ。main や develop への push では走らない。
- `make tag` も release.yml も、同じ `scripts/release-tag.sh` で、タグが連番か、`MARKETING_VERSION` と CHANGELOG の先頭の
  見出しと合っているか、main の履歴にあるコミットかを確かめる。手で打ったタグも、アーカイブの前に止まる。
- 同じ版のタグが既にあれば、`make tag` は打たない。タグは打ち直さない（下の「[6. ブランチと保護ルール](#6-ブランチと保護ルール)」の
  Ruleset でも、タグの付け替えと削除を止める）。
- その版が App Store Connect で承認済み以降（配信待ち・配信中など）なら、release.yml はアップロードせずに notice を
  出して終わる（`asc.py state --require-open`）。承認のあとで同じタグの実行をやり直しても、赤で落ちない。
- 同じバージョンが App Store Connect で既に配信中なら、submit ジョブは
  「MARKETING_VERSION を上げてください」と言って止まる。
- 同じバージョンが審査待ち・審査中なら、submit ジョブはビルドを差し替えずに止まる
  （アップロードしたビルドは TestFlight に残るだけ）。
- 前の版が審査中・配信待ちのまま次の版のタグを打つと、submit ジョブは新しい版を作らずに、
  前の版が片づいてから再実行するよう案内して止まる（App Store Connect は進行中の版を 1 つしか
  持てない）。前の版の Release は、配信が始まれば tag-release.yml が作る。
- tag-release.yml は、main の版の GitHub Release が既にあれば即座に終わる。タグがあっても、App Store Connect で
  配信が始まるまでは Release を作らない（タグは審査に出した時点であるので）。
- release.yml は同時に 1 つしか走らない（`concurrency`）。続けて走らせても、前の
  アップロードを途中で打ち切らない。待っている実行が、後から来た実行（手動実行など）に
  置き換えられて取り消されることもない（`queue: max`）。
- 審査に出す（submit ジョブ）のは版のタグの実行だけ（job の `if` で `github.ref` が `refs/tags/v` で始まることを明示）。
  手動実行の `mode=submit` はタグから、`mode=upload`（審査に出せる形でアップロードだけする）は main からでなければ、
  upload ジョブの最初で止まる。
  develop から送れるのは `mode=testflight` の社内テスト専用のビルド（`testFlightInternalTestingOnly`）だけで、
  Apple が審査にも外部テストにも出させない。
- `mode=testflight` は同じ版で何度送ってもよい（ビルド番号は実行ごとに増える）。ただし、もう審査に出した版（タグあり）では、
  アーカイブの前に止まり、版を上げるよう案内する（承認された版には Apple が新しいビルドを受け付けず、承認はいつ来るか
  分からないため）。`mode=upload` も同じ。
- 診断画面（社内テスト用）は `INTERNAL_BUILD=YES` のアーカイブ（`mode=testflight`）にだけ入る。タグの push と
  `mode=submit` / `upload` / `export` は `INTERNAL_BUILD=NO` で作り、release.mk ができたアプリの中身を見て、
  診断画面が入っていれば止める（アーカイブの直後と、書き出し・アップロードの前）。
- App Store のスクリーンショットを撮るための撮影用のデモ（`SaifuLog/ScreenshotDemo/`）は DEBUG のビルドだけに入る。release.mk は、
  どのアーカイブ（`INTERNAL_BUILD` によらない）にも印の文字列 `RELEASE_SCREENSHOT_DEMO_MARKER` があれば止める。

---

## 一度だけの準備

### 1. Apple 側で用意するもの

配布用の証明書（Apple Distribution）やプロビジョニングプロファイルを手で作る必要は**無い**。
App Store 向けの署名は export の段階で Xcode が用意する（自動署名 + クラウド管理の配布証明書）。
手で用意する証明書は、アーカイブの署名に使う開発用の証明書（Apple Development）の .p12 だけ
（下の「[署名ありのアーカイブ](#署名ありのアーカイブ)」）。要るのは次のもの。

| もの | どこで | 補足 |
|---|---|---|
| Apple Developer Program | developer.apple.com | チーム ID は `NL9ZXK2SGR` |
| **Bundle ID の登録** | Certificates, Identifiers & Profiles → Identifiers → **+** → App IDs | `com.iam74k4.SaifuLog`（Explicit）。Capability の **Data Protection** をオンにして **Complete Protection** を選ぶ（エンタイトルメント `default-data-protection` と揃える）。**iCloud**（CloudKit。コンテナ `iCloud.com.iam74k4.SaifuLog` を割り当てる）と **Push Notifications** もオンにする（iCloud 同期。下の「[Capability（iCloud など）を足すとき](#capabilityicloud-などを足すとき)」）。済み。**App Groups** もオンにして `group.com.iam74k4.SaifuLog` を割り当てる（ウィジェットに数字を渡す。2026-11-14 に足した。**まだ**） |
| **ウィジェットの拡張の Bundle ID** | Identifiers → **+** → App IDs（グループは Identifiers → **+** → App Groups） | 先に App Group `group.com.iam74k4.SaifuLog` を登録し、`com.iam74k4.SaifuLog.Widgets`（Explicit）を作って **App Groups** をオンにし、同じグループを割り当てる。拡張は保存先を開かないので、Data Protection・iCloud・Push は要らない。**まだ** |
| **アプリレコード** | App Store Connect → アプリ → **+** → 新規 App | プラットフォーム iOS、プライマリ言語は日本語、Bundle ID は上のもの、SKU は任意（例 `saifulog-ios`） |
| **端末の登録（1 台以上）** | Certificates, Identifiers & Profiles → Devices | アーカイブは開発用のプロファイルで署名するので、チームに登録した端末が 1 台も無いとプロファイルを作れない。手元の Xcode でその iPhone に一度ビルドすれば自動で登録される |
| **開発用の証明書（.p12）** | Xcode → 設定 → Accounts → Manage Certificates… | アーカイブの署名に使う Apple Development の証明書。書き出し方と年に一度の更新は「[署名ありのアーカイブ](#署名ありのアーカイブ)」 |
| App Store Small Business Program | developer.apple.com/app-store/small-business-program | 加入すると手数料が 15% になる。いまはすべて無料で App 内課金が無いので要らない（`docs/design.md` §6） |

Bundle ID を先に登録するのは、CI の export が**自動署名でもアプリ ID は登録しない**ため
（`xcodebuild -help` の `signingStyle` の説明）。手元の Xcode で一度実機にビルドすれば
自動で登録されるが、CI だけで回すなら先に作っておく。Data Protection も同じ理由で、export は
アプリ ID の Capability を変えないので、先にオンにしておく（アプリは
`project.yml` のエンタイトルメントで保存先を NSFileProtectionComplete にしている。`docs/design.md` §5-4）。iCloud と
Push Notifications も同じ理由で先にオンにしておく（エンタイトルメントに iCloud のコンテナと `aps-environment` がある）。
ウィジェットの拡張（`SaifuLogWidgets`）の App ID と App Group も同じ理由で先に作る（アプリと拡張の両方のエンタイトルメントに
`com.apple.security.application-groups` がある）。作っていないと、release.yml のアーカイブか書き出しで、拡張のプロファイルを作れずに止まる。

### 2. App Store Connect API キーを作る

App Store Connect → **ユーザとアクセス** → **統合**（Integrations）→
**App Store Connect API** → チームキー → **+**。

- ロールは **Admin**。CI の export は、クラウド管理の配布証明書を API キーの権限で
  作る・使う。これには Admin が要り、App Manager や Developer だと
  「Cloud signing permission error」で止まる。Admin はアップロード、バージョンの作成、
  審査への提出の権限も含むので、キーは 1 本で足りる
- 作成すると **Issuer ID** と **キー ID** が表示され、**.p8 ファイルは一度しか
  ダウンロードできない**。安全な場所に保管する
- Admin のキーは強い。置き場所は次の Environment Secrets だけにし、漏れた疑いが
  あれば同じ画面ですぐに取り消す（取り消して作り直し、Secrets を差し替えるだけで済む）
- リポジトリは公開なので、.p8 をリポジトリに置かない（`.gitignore` で `*.p8` を除外済み）

### 3. Environment（`release`）の Secrets に入れる

リポジトリ Secrets ではなく **Environment Secrets** に置く。App Store へ提出できる
鍵なので、読める範囲を保護ルールの掛かったブランチ（main と develop）と版のタグ（`v*`）のコードだけに絞るため。

1. Settings → **Environments** → New environment → 名前は `release`
2. **Deployment branches and tags** を `Selected branches and tags` にし、ブランチの `main` と `develop`、
   タグの `v*` だけを許可する（Add deployment branch or tag rule で 1 つずつ足す。タグは Ref type を **Tag** にする）。
   これでほかのブランチやタグからは鍵が解決されず、workflow_dispatch でも走らせられない
   - `v*` のタグは、審査に出す実行（タグの push）のために足す。**足さないと、`make tag` を打っても Environment の保護ルールで
     ジョブが始まらない。** 先に下の「[版のタグの保護](#版のタグの保護)」を入れてから足す。タグは作業ブランチのコミットにも打てるので、
     `v*` を足すと、リポジトリに書き込める人は誰でも、保護ルールを通っていないコードで Admin の鍵を読めるようになるため
     （release.yml の「main の履歴にあるか」の確認は、そのタグのコミットにある release.yml が行うので、書き換えられる）
   - `develop` は、develop のビルドを TestFlight で試す `mode=testflight` のために足す（「[TestFlight で実機に入れる（社内テスト）](#testflight-で実機に入れる社内テスト)」）。
     足さなければ、develop からの手動実行は Environment の保護ルールで始まらない（タグでのリリースには影響しない）
   - 審査に出すのを版のタグに限っているのは Environment の設定ではなく、ワークフローの条件になる。
     submit ジョブは `github.ref` が版のタグのときしか走らず、App Store へ出せる形で送る `mode=submit` /
     `mode=upload` も、それぞれタグと main 以外からは upload ジョブの最初で止まる。develop から送れる社内テスト専用のビルドは、Apple が
     審査にも外部テストにも出させない
   - ただし、これらの条件は走らせるブランチ側の `release.yml` に書かれている。develop に入った PR でこの条件を外せば、
     develop から Admin の鍵で審査に出せる。それを防いでいるのは develop の Ruleset（直接 push できない、PR と `build` が必須）だけ。承認数は 0 なので
     （「6. ブランチと保護ルール」）、人の目を通ることまでは保証しない。`.github/workflows/` を変える PR は、develop へ
     マージする前に差分を自分で見る
   - 作業ブランチ（`feature/*` など）は足さない。保護ルールの無いブランチから Admin 権限の鍵を読めるようになるため。
     作業ブランチのビルドを試すときは、develop へマージしてから走らせる
3. **Environment secrets** → Add secret で下の表を登録する

**Required reviewers は付けないこと。** `tag-release.yml` は 3 時間おきの cron で
動き、その大半は「Release が既にある」で即座に終わる。承認を必須にすると、その
すべてが承認待ちで止まる。

| Secret 名 | 中身 |
|---|---|
| `ASC_API_KEY_ID` | API キーのキー ID（10 文字の英数字） |
| `ASC_API_ISSUER_ID` | Issuer ID（UUID 形式） |
| `ASC_API_KEY_P8` | .p8 ファイルの中身そのまま（`-----BEGIN PRIVATE KEY-----` から末尾まで） |
| `APPLE_DEV_CERT_P12_BASE64` | 開発用の証明書（Apple Development）の .p12 を base64 にしたもの（`base64 -i <ファイル>` の出力） |
| `APPLE_DEV_CERT_P12_PASSWORD` | その .p12 を書き出したときに付けたパスワード |

.p12 の書き出し方は下の「[署名ありのアーカイブ](#署名ありのアーカイブ)」。配布用の証明書（Apple Distribution）や
プロファイルの Secret は要らない。

### 4. 振る舞いを変えたいとき（Variables、任意）

こちらは秘密ではないので、**リポジトリの** Variables に置く
（Settings → Secrets and variables → Actions → Variables タブ）。既定のままで
よければ何もしなくてよい。

`ASC_AUTO_SUBMIT` は submit ジョブの job-level `if` で読んでおり、そこは
Environment が解決される前に評価される。Environment 側に置くと効かないため、
リポジトリ Variables に置く。

| 変数名 | 既定 | 効果 |
|---|---|---|
| `ASC_AUTO_SUBMIT` | （未設定 = 提出する） | `false` にすると、タグの push ではアップロードだけして審査に出さない。手動実行で、タグを選んで `mode=submit` を走らせたときは、この値に関係なく提出する |
| `ASC_RELEASE_TYPE` | `AFTER_APPROVAL` | `MANUAL` にすると、審査を通っても自分で配信開始を押すまで公開されない |
| `BUILD_NUMBER_OFFSET` | `0` | ビルド番号の底上げ。0 以上の整数で、先頭に 0 を付けない（`010` はシェルが 8 進数として読むので、release.yml が止める）。下の「[ビルド番号の決め方](#ビルド番号の決め方)」 |

`ASC_RELEASE_TYPE=MANUAL` にした場合、審査通過後に App Store Connect で
「このバージョンをリリース」を押すまで配信は始まらない。tag-release.yml は
配信が始まるまで GitHub Release を作らないので、押し忘れると Release もできない。

### 5. App Store Connect（Web）でしかできない初回設定

API では済ませられない、または一度だけなので Web で行うもの。ここが済んでいないと、
submit ジョブは提出の段階で止まる（アップロードまでは進む）。

| 項目 | 場所 | 内容 |
|---|---|---|
| アプリ情報 | アプリ → 一般 → App 情報 | 名前（日本語は「サイフログ」で登録済み。英語の名前の案は [`app-store/metadata.en.md`](app-store/metadata.en.md)）、サブタイトル、カテゴリ（プライマリはファイナンス。セカンダリの案も）、コンテンツ配信権。文は [`app-store/metadata.ja.md`](app-store/metadata.ja.md) と [`app-store/metadata.en.md`](app-store/metadata.en.md) |
| 年齢制限 | App 情報 → 年齢制限 | 質問への回答の案と結果（4+）は [`app-store/age-rating.md`](app-store/age-rating.md) |
| 価格と配信状況 | 価格および配信状況 | 無料（基準は日本）。配信する国と地域は**日本だけ**（2026-09-30 に決めた。入力の読み取りは日本語の文で、金額は円だけのため。英語の画面は日本で英語を優先する端末の人向け）。**Apple Silicon 搭載の Mac と Apple Vision Pro での配信をオフにする**（iPhone 向けのアプリは、既定のままだとこれらでも配信される。README の「Mac と Apple Vision Pro では配信しません」と揃えるため）。**iPad は外せない**（iPhone 専用のアプリも iPad の App Store で配信され、iPhone 版が拡大して動く） |
| App のプライバシー | App のプライバシー | プライバシーポリシーの URL（`https://github.com/iam74k4/Apple-SaifuLog/blob/main/PRIVACY.md`。草案の注記を外して main へ入れてから。下の「初回リリース」の 4）と、「データの収集なし」の回答。回答の案と機能ごとの根拠（レシート・iCloud なども）は [`app-store/privacy-answers.md`](app-store/privacy-answers.md)（方針は `docs/design.md` §11） |
| スクリーンショット | バージョン → iPhone | **6.9 インチ**（1320 × 2868）が必須。小さい画面の分は自動で縮小される。`./scripts/app-store-screenshots.sh` で、撮影用のデモ（DEBUG のビルドだけにある架空の記録。診断のボタンなど開発用の表示は出さない）を日本語と英語で撮り、`docs/app-store/screenshots/` に置いてある。ストアに使うのは `01`〜`04`（`05` のカレンダーはまだ入れていない）。前に撮った画像はやめた機能（プレミアムの値段・体験・声の入力など）が写っていたので消してあり、いまはフォルダが空。審査に出す前に撮り、1 枚ずつ確かめてから入れる。作り方と確かめることは [`app-store/README.md`](app-store/README.md) |
| 説明文など | バージョン | 説明、プロモーション用テキスト、キーワード、**サポート URL（必須）**、著作権。日本語と英語の文と文字数は [`app-store/metadata.ja.md`](app-store/metadata.ja.md)・[`app-store/metadata.en.md`](app-store/metadata.en.md)。サポート URL のページは [`support.md`](support.md)（main に入るのは初めてのリリースのとき） |
| App Review に関する情報 | バージョン → App Review に関する情報 | 連絡先（App Store Connect にだけ入れる）と審査メモ。審査メモの案（ログイン不要・すべて無料で App 内課金が無いこと・AI が Apple Intelligence 非対応の端末では辞書で動くこと・カメラと Face ID の用途・iCloud 同期は任意で既定オフ・データを開発者に送らないこと）は [`app-store/review-notes.md`](app-store/review-notes.md)。審査は iPad で行われることもあるので、提出の前に iPad のシミュレータ（iPhone 版の互換モード）でも一通り動くことを確かめる |
| 輸出コンプライアンス | （Info.plist で回答） | `project.yml` で `ITSAppUsesNonExemptEncryption = NO` を入れている。未回答のビルドだと `asc.py wait-build` が止まる |
| EU のトレーダー申告 | ビジネス | EU で配信するには、トレーダーかどうかの申告が要る。トレーダーの場合は住所などが EU のストアに表示される |
| 契約・税金・口座 | ビジネス | 無料アプリだけなので不要（App 内課金は無い。`docs/design.md` §6） |
| App 内課金 | 収益化 → App 内課金 | 前に登録したプレミアム（`com.iam74k4.SaifuLog.premium`）と 14 日間の体験（`com.iam74k4.SaifuLog.trial14`）は、アプリから外したので審査に出さない。バージョンの「App 内課金とサブスクリプション」で選ばない（2026-11-13。下の「[8. 前に登録した App 内課金](#8-前に登録した-app-内課金)」） |

### 6. ブランチと保護ルール

`develop` がまだ無ければ、`main` から作る。

```bash
git checkout main && git pull
git checkout -b develop
git push -u origin develop
```

#### 既定のブランチ

**既定のブランチは `develop` にする**（2026-09-29 に `main` から替えた）。GitHub は手動実行（workflow_dispatch）を、
既定ブランチにワークフローのファイルがあるときにしか受け付けない。`main` を既定にしたままだと、初めてのリリースで
`main` に入るまで release.yml が無く、develop からの `mode=testflight`（TestFlight の社内テスト）も
`mode=export`（署名つきアーカイブの確認）も走らせられない（`workflow release.yml not found on the default branch`）。

その代わりに受け入れていること:
- tag-release.yml の cron は既定ブランチにある定義で動くので、まだ main へ入れていない（リリースを通っていない）
  develop の tag-release.yml が、App Store Connect の鍵を持って 3 時間おきに動く（Environment `release` は
  develop からの実行も許す）。守りは develop の Ruleset（直接 push できず、PR と `build` が必須。承認は 0 人）だけに
  なるので、`.github/workflows/` を変える PR は中身を見てからマージする。判定に読むのは常に main の中身
  （`ref: main`）で、main にまだリリースの中身が無いうちは何もせずに終わる。
- PR の base は既定で develop になる。main へは release の PR（develop → main）だけを出す。

**tag-release は、最初のリリースまで止めてある。** 所有者の判断で、2026-09-30 に Actions → tag-release → 「…」→
**Disable workflow** で無効にした。main にまだリリースの中身が無いうちは、動いても何もせずに終わるだけで、止めても失うものが
無い。そこで、上のとおり develop の定義が App Store Connect の鍵を持って 3 時間おきに動くのを、最初のリリースまでは止めておく。無効の間は cron で
動かず、手動実行（Run workflow）もできない（GitHub は無効にしたワークフローを手動でも走らせない）。

- **最初のタグを打つときに有効に戻す**（Actions → tag-release → **Enable workflow**。「[初回リリース（0.1.0）の進め方](#初回リリース010の進め方)」の 7）。
  戻し忘れると、審査を通って配信が始まっても、GitHub Release が作られない
- 戻し忘れたまま配信が始まったときは、有効に戻してから Actions → tag-release → Run workflow で手動実行する
- 有効に戻したかは、Actions → tag-release を開いて Enable workflow のボタンが出ていないことで確かめる。`gh workflow list --all` でも、
  状態が `active`（無効なら `disabled_manually`）と出る

#### 保護ルール（Ruleset）

main と develop の保護は **Ruleset** で行う（Settings → Rules → Rulesets →
New ruleset → New branch ruleset）。**main 用と develop 用の 2 つに分ける。** 許すマージの方法
（Allowed merge methods）は Ruleset ごとの設定で、main だけを merge に絞るため。

| 設定 | `main` の Ruleset | `develop` の Ruleset | 理由 |
|---|---|---|---|
| Ruleset name | `main` | `develop` | |
| Enforcement status | Active | Active | |
| Target branches | Include by pattern → `main` | Include by pattern → `develop` | |
| Restrict deletions | オン | オン | develop → main をマージしたときの「ブランチの自動削除」や手違いで、統合ブランチが消えないように |
| Require a pull request before merging | オン（Required approvals は **0**） | オン（Required approvals は **0**） | 直接 push を止める。1 人で開発していると自分の PR は承認できないので、承認数は 0 にする |
| └ Allowed merge methods | **Merge だけ** | Merge と Squash | develop → main を squash や rebase で入れると、main にだけあるコミットができて develop と履歴が分かれ、次のリリースから毎回 `Config/Base.xcconfig` と `CHANGELOG.md` で衝突する。作業ブランチ → develop は squash でよい |
| Require status checks to pass | オン → Add checks → **`build`** | オン → Add checks → **`build`** | CI の通っていない変更を入れない。`build` は build.yml のジョブ名 |
| Block force pushes | オン | オン | 履歴の書き換えを止める |
| Bypass list | 空 | 空 | 抜け道を作らない（緊急時は一時的に Ruleset を Disabled にする） |

- `build` は、build.yml が一度でも走らないと候補に出てこない。先にこのブランチを push して
  PR を作り、build が走ってから Ruleset を作る。
- 「Require branches to be up to date before merging」は付けなくてよい。develop → main は
  もともと最新で、作業ブランチ → develop で毎回の取り込みを強いる手間の方が大きい。
- Settings → General → Pull Requests で **Allow merge commits**（develop → main に使う）と
  **Allow squash merging**（作業ブランチ → develop に使う）を有効にしておく。どちらかを切ると、
  Ruleset で許していても選べなくなる。

#### 版のタグの保護

版のタグ（`v*`）は、push すると審査まで自動で進み、Environment `release` の鍵も読める。ブランチと同じく Ruleset で守る
（New ruleset → **New tag ruleset**）。Bypass list は Ruleset ごとに効くので、**2 つに分ける。** 1 つにまとめると、
タグを打てる人は付け替えと削除もできてしまうため。

| 設定 | `version-tags` | `version-tags-create` | 理由 |
|---|---|---|---|
| Enforcement status | Active | Active | |
| Target tags | Include by pattern → `v*` | Include by pattern → `v*` | |
| Rules | **Restrict updates**・**Restrict deletions**・Block force pushes | **Restrict creations** | 出した版の印を後から動かさない／審査に出せるのを所有者だけにする |
| Bypass list | 空 | **Repository admin**（Always allow） | 付け替えと削除には抜け道を作らない／`make tag` は所有者の手元から打つ |

### 7. リポジトリのセキュリティの設定

| 設定 | 場所 | 理由 |
|---|---|---|
| Private vulnerability reporting を有効にする | Settings → Code security → Private vulnerability reporting | 脆弱性やプライバシーの問題を非公開で受け取る窓口（`SECURITY.md`、`PRIVACY.md` のお問い合わせ）。公開リポジトリで Admin 権限の鍵を CI に持たせているので、Issues に書かれる前に受け取れるようにする |
| actions の SHA での固定を必須にする | Settings → Actions → General → Actions permissions の **Require actions to be pinned to a full-length commit SHA** | ワークフローの `uses:` はすべてコミットの SHA で固定してある（版はコメント）。タグの付け替えで中身が差し替わっても、鍵を持つジョブで知らないコードが動かないようにする。設定で必須にすると、タグで書いた `uses:` が紛れ込んだときに止まる |
| 使える actions を GitHub 製に限る | 同じ画面で **Allow iam74k4, and select non-iam74k4, actions and reusable workflows** を選び、**Allow actions created by GitHub** だけにチェックを入れる | 使っているのは `actions/checkout` と `actions/setup-python` だけ。ほかを足すときは、ここと一緒に見直す |

### 8. 前に登録した App 内課金

プレミアム（買い切り）と 14 日間の体験の課金アイテム（`com.iam74k4.SaifuLog.premium`・`com.iam74k4.SaifuLog.trial14`）は
App Store Connect に登録してあるが、**すべての機能を無料にしてアプリから外した**（2026-11-13。`docs/design.md` §6）。
一度も審査に出していないので、買った人はいない。

- バージョンを審査に出すとき、「App 内課金とサブスクリプション」で選ばない（選ぶと、アプリに買う入口の無い課金アイテムを
  審査に出すことになる）。
- App Store Connect に残しておいても、審査に出さなければ配信されない。消すかどうかは所有者が決める（製品 ID は消すと同じ App では
  二度と使えない）。0.1.0 は「すべて無料・広告なし・データを集めない」で出し、将来の候補は任意の応援（チップ。消耗型）だけにした
  （2026-11-14。`docs/design.md` §6）。応援を足すときは、この 2 つとは別の ID で作るので、残しておく理由は無い。
- 有料 App 契約（Paid Apps）と口座・税の情報も、無料のままなら要らない。

---

## 毎回のリリース手順

人がやるのは 4 つ。

1. **develop で仕上げる**（作業ブランチ → PR で）
   - `Config/Base.xcconfig` の `MARKETING_VERSION` を上げる。
     ビルド番号（`CURRENT_PROJECT_VERSION`）は CI が付けるので触らない
   - `CHANGELOG.md` の「未リリース」の内容を新しいバージョン見出し
     （`## [X.Y.Z] - YYYY-MM-DD`）に移す。**この節がそのまま App Store の
     「このバージョンでの変更点」と GitHub Release の本文になる。** App Store は
     Markdown を表示せず、改行もそのまま出すので、見出し（### 追加 など）を置かず、
     太字・リンク・バッククォートも使わず、`- ` で始まる 1 項目 1 行の平文で書く。
     利用者が画面で気づける変化だけを、ですます調で、大事な順に 3〜5 項目・全体で
     400 字ほどにまとめる（細かな修正は「細かな不具合を修正しました。」の 1 行に）。
     `./scripts/changelog-section.sh --plain <版>` で、出る文字そのものを確かめる
   - `make check-version` で一致を確かめる（CI でも検査される）。PR の前に `make ci` を通すと、
     CI（`build`）と同じ 9 種類を手元で確かめられる
   - Apple Intelligence をオンにした Mac（Apple シリコン、macOS 26 以降。モデルを入れ終えておく）で `make test-ai` を通し、
     本物の端末内 AI の答え方が崩れていないかを確かめる（CI では動かない。落ちたら、ログの表でどの件がどう外れたかを見る）
   - 実機での確認は、手元の Xcode から入れるか、develop を `mode=testflight` で TestFlight の社内テストへ送って行う
     （下の「[TestFlight で実機に入れる（社内テスト）](#testflight-で実機に入れる社内テスト)」）
2. **PR: develop → main を作り、build が通ったら「Create a merge commit」でマージする**
   （main の Ruleset は merge しか許さないので、ほかの方法は選べない）。ここではまだ何も走らない
3. **`make tag` でタグを打つ。** main の先頭に `v<MARKETING_VERSION>` を打って push し、審査への提出まで進める。
   手元でどのブランチにいてもよい（見るのは origin の main）
   - 先に `make check-tag` で、打つタグとコミット、連番か、版と CHANGELOG が合っているかだけを確かめられる（何も打たない）
   - `make tag` は打つ前に、版を入力させて確かめる。タグは打ち直さないので、ここが最後の確認になる
   - 前の版が審査中・配信待ちのうちは打たない（App Store Connect は進行中の版を 1 つしか持てない）
4. **develop の版を次へ上げる。** 作業ブランチで `MARKETING_VERSION` を次の版にし、`CHANGELOG.md` に
   `## [X.Y.Z] - 未リリース` の見出しを足して develop へ入れる。配信を待たずにすぐ行う。次に何を出すか決まっていなければ
   `1.3.0` のようにマイナーを上げておき、修正だけになったら、出す前に `1.2.1` へ直せばよい

あとは待つ。目安は、アップロードまで 15〜30 分、App Store Connect の処理に 10 分〜1 時間、
審査は多くが 1 日以内（混んでいると数日）。審査に通れば配信が始まり、3 時間以内に tag-release.yml が
`v<version>` の GitHub Release を作る。

**タグの実行では、テストをやり直さない。** main へ入るものは PR の `build`（必須チェック）を通っていて、同じ中身の
テストに macOS ランナーをもう 1 時間使わないため。タグの実行が確かめるのは、タグと版の整合、アーカイブの中身、エンタイトルメント。

### 初回リリース（0.1.0）の進め方

初回だけは、署名の経路と Web の設定がまだ一度も通っていないので、段階を分ける。

1. 「一度だけの準備」の 1〜4、6、7 を済ませる。版のタグの Ruleset と、Environment `release` に許すタグ `v*` も
   ここで入れる
   - アプリアイコン（財布のライト・ダーク・色付きの 3 枚。1024 × 1024 の PNG）が
     `AppIcon.appiconset` に入っていることを確かめる。App Store Connect はアイコンの無いビルドを
     受け付けない。消えていれば build.yml の `make archive` が止める
     （下の「[アプリアイコン](#アプリアイコンappiconappiconset)」）
2. develop → main をマージし、Actions → release → **Run workflow** → Use workflow from: **main**、`mode=upload` で、
   アップロードだけを試す（審査には出ない）。release.yml の upload が走り、ビルドが App Store Connect に届く
   - アップロードの前の「送る前に書き出して確かめる（送信しない）」で、書き出したアプリに
     エンタイトルメント（データ保護の `default-data-protection`、iCloud のサービスとコンテナ、`aps-environment`）が
     載っているかと、値（`aps-environment` が `production` に替わっているかなど）を照合する。
     アーカイブは開発用の証明書で署名してあるので、合っていれば `OK: … のキーはすべて載っています` と
     `OK: エンタイトルメントの値はすべて期待どおりです。` が出る。
     ただしこの経路はまだ一度も通していないので、照合は警告（run の Annotations）を出すだけで、
     抜けていてもアップロードは続ける。警告が出たビルドは、保存先のデータ保護が既定のクラス
     （初回のロック解除後は常に復号）のままになる
   - 証明書の取り込み、アーカイブの署名、export（署名）のどこかで落ちたら、Actions → release →
     **Run workflow** → `mode=export` で、何も送らずに署名の経路とエンタイトルメントの照合だけを
     繰り返し試せる（こちらの照合は、抜けていれば止まる）
   - 照合の警告が出たビルドは審査に出さない。審査の前に、6 で照合が通ることを確かめる
3. TestFlight に処理済みのビルドが現れたら、内部テスターとして実機に入れて確かめる
4. **`PRIVACY.md` を確定させる。** 冒頭の「草案 / Draft」の注記を外し、施行日（Effective date）に
   日付を入れ、最終更新日も揃える。内容が実装と合っているかもここで見直す。作業ブランチ → develop →
   main とマージする（main へのマージだけでは何も走らない）。`CLAUDE.md` の「ドキュメント」にある `PRIVACY.md` の説明（草案）も一緒に直す。
   審査に出すポリシーの URL が「Draft」と書かれたページのままにならないようにするため
5. 「一度だけの準備」の 5（Web の設定）を済ませる（8 の前に登録した App 内課金は審査に出さない）。
   入れる文とスクリーンショットは [`app-store/`](app-store/README.md) にある（入れる前に、中身がいまの実装と合っているかを見直し、
   スクリーンショットは撮り直す）。プライバシーポリシーの URL には、4 で確定させた main の `PRIVACY.md` を、サポート URL には
   main の `docs/support.md` を入れる（どちらも main に入ってから開けることを確かめる）
   - **CloudKit のスキーマを Production に出す**（「[Capability（iCloud など）を足すとき](#capabilityicloud-などを足すとき)」の
     「CloudKit のスキーマ」）。出さないと、配信したアプリで iCloud 同期が働かない。出す前に、記録と予算の項目の型が暗号化
     （Encrypted …）になっているかを確かめる（同じ節の 2。`docs/design.md` §5-3。出した後は変えられない）
6. **審査に出す前に、エンタイトルメントの照合が通ることを確かめる。** アップロード前の照合はまだ警告だけで、
   データ保護が抜けていても送ってしまう。抜けたビルドを審査に出さないための関門なので、ここが済むまで 7 に進まない
   - main で Actions → release → Run workflow → `mode=export` を走らせ、「書き出すだけ（送信しない）」が緑で
     `OK: SaifuLog/SaifuLog.entitlements のキーはすべて載っています` と `OK: エンタイトルメントの値はすべて期待どおりです。` が
     出ることを確かめる（こちらの照合は、抜けていれば止まる）
   - 通ったら、「[照合を止める扱いに戻す](#照合を止める扱いに戻す所有者が確かめてから)」の 3 の PR
     （`RELEASE_ENTITLEMENTS_CHECK=warn` を外す）を develop → main とマージする。7 のタグの実行はアーカイブから
     やり直すので、こうしておけば、その実行で抜けたときにアップロードの前に止まる
   - エンタイトルメントの照合の警告（run の Annotations）が出たビルドは審査に出さない。原因を直して送り直し、
     照合が通ってから出す
7. **tag-release を有効に戻してから、`make tag` で `v0.1.0` を打って審査に出す。**
   - 先に Actions → tag-release → **Enable workflow** を押す（最初のリリースまで無効にしてある。「[既定のブランチ](#既定のブランチ)」）。
     **戻し忘れると、配信が始まっても GitHub Release が作られない。** 配信中の版が無いうちは何もせずに終わるので、
     先に戻してかまわない
   - `make check-tag` で `v0.1.0` と出ることを確かめてから、`make tag` を打つ。アーカイブからやり直し、新しいビルド番号で
     送って提出する。初回の版は App Store Connect が自動で作る「1.0（提出準備中）」で、submit ジョブがこれを
     `0.1.0`（`MARKETING_VERSION`）に書き換えて使う
   - App Store Connect の Web からは出さない。版番号が 1.0 のまま配信されると、タグ `v0.1.0` と食い違い、
     tag-release.yml が「配信中の版にタグが無い」で赤く止まる
8. develop の版を次へ上げる（「毎回のリリース手順」の 4）

提出の後、tag-release.yml は 3 時間おきに走る（7 で有効に戻したので）。App Store Connect に配信中の版がまだ無いうちは、
「配信中の版はまだありません」として何もせずに終わる（失敗にはならない）。審査を通って配信が始まったら、3 時間以内に
`v0.1.0` の GitHub Release ができていることを確かめる（できていなければ、tag-release が有効になっているかを見る）。

初回の版には「このバージョンでの変更点」の欄が無い。submit ジョブはリリースノートを
入れられずに警告を出すが、そのまま提出へ進む（失敗ではない）。

### リジェクトされたら

自動では何も起きない（`REJECTED` などの状態で止まる。タグ `v<version>` は残り、GitHub Release は作られない）。

- **アプリを直す必要があるとき:** パッチの版を上げて、新しいタグで出し直す（`v1.2.0` が通らなければ `v1.2.1`）。
  `v1.2.0` のタグは動かさない。
  1. **main から**作業ブランチを切る（`fix/…`）。develop にはもう次の版の変更が入っていることがあるので、このときだけは
     develop からではなく main から切る
  2. 直して、`MARKETING_VERSION` と CHANGELOG の先頭の見出しを `1.2.1` にし（`1.2.0` の節は世に出ていないので、見出しを書き換える）、
     main への PR を「Create a merge commit」でマージする
  3. `make tag` を打つ。submit ジョブは、リジェクトされた版の入れ物の番号を `1.2.1` に書き換えて使い回す
  4. main を develop へ取り込む PR を作る。版と CHANGELOG の衝突は、develop の次の版（`1.3.0`）を先頭に残して解く

  この経路はまだ一度も通していない。submit ジョブで失敗したら、App Store Connect の Web から、版番号を `1.2.1` にして提出する。
- **メタデータだけのとき、または返答で解決したとき:** App Store Connect の Web で直して出し直す。版もタグも変えない。
  配信が始まれば tag-release.yml が GitHub Release を作るので、こちらで何かする必要はない。

### うまくいかないとき

| 症状 | 原因と対処 |
|---|---|
| `DEVELOPER_DIR ... がありません` | ランナーのイメージで Xcode が入れ替わった。ログに並ぶ Xcode から選び、build.yml と release.yml の `DEVELOPER_DIR` を一緒に直す |
| XcodeGen の `shasum` が FAILED | 取ってきた zip が固定した版と違う。値を書き換えて通さず、XcodeGen の Release の digest を確かめる |
| `Environment「release」の Secrets ... が足りません` | 「一度だけの準備」の 3。証明書の 2 つ（`APPLE_DEV_CERT_P12_*`）なら「[署名ありのアーカイブ](#署名ありのアーカイブ)」 |
| `.p12 を取り込めません` | `APPLE_DEV_CERT_P12_PASSWORD` が書き出したときのパスワードと違う、または .p12 が macOS の読めない形式（openssl で作ったものなど）。キーチェーンアクセスか Xcode で書き出し直す |
| `.p12 に Apple Development の証明書と秘密鍵が入っていません` | 別の種類の証明書（Apple Distribution など）を書き出したか、秘密鍵を含めずに書き出した。「[署名ありのアーカイブ](#署名ありのアーカイブ)」の手順で書き出し直す |
| `証明書のチーム（…）が Config/Base.xcconfig の DEVELOPMENT_TEAM（…）と違います` | 別のチームの証明書を書き出した。`NL9ZXK2SGR` のチームの Apple Development の証明書にする |
| `Apple Development の証明書の期限が切れています`（30 日前からは期限が近いという警告） | 期限は 1 年。「[年に一度の更新](#年に一度の更新)」 |
| アーカイブで `Your team has no devices from which to generate a provisioning profile` | チームに端末が 1 台も登録されていない。開発用のプロファイルは登録端末が無いと作れない。「一度だけの準備」の 1 |
| ジョブが始まらずに Environment の保護ルールで止まる | Environment `release` で許したもの（`main`・`develop`・タグの `v*`）以外から走らせた（意図どおり）。`make tag` の後で止まるならタグの `v*` を、develop からの `mode=testflight` で止まるなら `develop` を足していない（「一度だけの準備」の 3）。足してから **Re-run all jobs** で走らせ直す（タグは打ち直さない） |
| `mode=submit は版のタグ（…）からだけ走らせられます` / `mode=upload は main からだけ走らせられます` | App Store へ出せる形で送る mode を、ほかの場所から選んだ。審査に出すなら `make tag`、develop のビルドを実機で試すなら `mode=testflight` にする |
| `v… は連番になっていません` | 直前のタグの次の番号になっていない。出てきた候補のどれかに `MARKETING_VERSION` と CHANGELOG の先頭の見出しを直し、main へ入れてから `make tag` を打つ |
| `v… は提出済み（タグあり）です` | 版を上げずに `make tag` を打った。提出の途中で落ちただけなら、タグは打ち直さず、release の実行を **Re-run failed jobs** で再実行する。中身を変えて出すなら、次の版に上げる |
| タグを打った後の release が、コードやワークフローを直さないと通らない形で落ちた | そのタグでは直しを届けられない（走るのはタグのコミットの中身）。直してパッチの版を上げ、新しいタグを打つ。設定（Secrets・Bundle ID など）だけの問題なら、直してから **Re-run failed jobs** で再実行する |
| `v<version> はもう審査に出した版（タグあり）です`（`mode=testflight` / `mode=upload`） | 審査に出した版では、もう試さない（承認されると、TestFlight 用のビルドも送れなくなる）。作業ブランチで `MARKETING_VERSION` と CHANGELOG の先頭の見出しを次の版に上げて develop へ入れてから、走らせ直す |
| `このアーカイブのアプリには診断画面（社内テスト用）が入っています` | `INTERNAL_BUILD=NO`（App Store へ出すビルド）のアーカイブに診断画面が入った。`INTERNAL_DIAGNOSTICS` を `project.yml` や `Config/*.xcconfig` で足していないか、診断画面のコードが `#if DEBUG \|\| INTERNAL_DIAGNOSTICS` の外に出ていないかを確かめる |
| `INTERNAL_BUILD=YES ですが、アーカイブのアプリに診断画面の印（…）が見つかりません` | `mode=testflight` のアーカイブに診断画面が入らなかった。`project.yml` の `SAIFULOG_INTERNAL_BUILD` から `SWIFT_ACTIVE_COMPILATION_CONDITIONS` への組み立てと、`SaifuLog/Diagnostics/DiagnosticsReport.swift` の `buildMarker` が `release.mk` の `RELEASE_INTERNAL_MARKER` と同じ値かを確かめる |
| `このアーカイブのアプリには撮影用のデモ（DEBUG のビルドだけの仕組み）が入っています` | Release のアーカイブに撮影用のデモが入った。`SaifuLog/ScreenshotDemo/` と、それを呼ぶ場所（`SaifuLogApp`・`AppRootView`・`HomeView`・`MonthlyReportView`）と、同じく DEBUG のビルドだけの UI テストの状態（`SaifuLog/UITestMode/`）が `#if DEBUG` の外に出ていないか、Release の構成に `DEBUG` の条件を足していないかを確かめる |
| `UIBackgroundModes に remote-notification がありません` | `SaifuLog/Info.plist` から消えた。iCloud 同期がほかの端末の変更の知らせ（サイレントプッシュ）を受け取るのに要るので戻す |
| 「依存を入れる」などの `pip install` が `--require-hashes` や `--only-binary` のエラーで止まる | `scripts/requirements.txt` のハッシュと合わない、またはランナーの Python の版に合う wheel が無い。手で書き換えず、`scripts/requirements.in` の先頭にある手順（`pip-compile --generate-hashes --strip-extras`）で作り直す。Python の版（`setup-python` の `3.12`）を変えたときも作り直す |
| export で `Cloud signing permission error` | API キーのロールが Admin でない |
| export でプロファイルが作れない（アプリ ID が無い） | Bundle ID `com.iam74k4.SaifuLog` が未登録。「一度だけの準備」の 1 |
| アーカイブか export で、プロファイルに `com.apple.developer.default-data-protection` が無いと言われる | Bundle ID の設定で Data Protection（Complete Protection）がオンになっていない。「一度だけの準備」の 1 |
| 「送る前に書き出して確かめる」に `書き出したアプリに、… のエンタイトルメントが載っていません` の警告が出る（`mode=export` の実行ではこのエラーで止まる） | アーカイブにエンタイトルメントが焼かれていない。署名なし（`ARCHIVE_SIGNING=NO`）のアーカイブだとこうなる。「アーカイブを作る」が `ARCHIVE_SIGNING=YES` で走ったか、ログの署名の行を確かめる（「[署名ありのアーカイブ](#署名ありのアーカイブ)」）。ふだんのリリースは照合が警告だけなので、そのまま送られ、そのビルドにはエンタイトルメントが載っていない |
| `v<version> は承認済み（…）です` の notice が出て、アップロードがスキップされる | 承認のあとで、同じ版の実行をやり直した。その版にはもうビルドを送れないので、何も送らずに終えている（失敗ではない）。変更を出すには、版を上げてタグを打つ |
| アップロードでビルド番号の重複を言われる | 手元から大きい番号で送った、または release.yml の名前を変えた。`BUILD_NUMBER_OFFSET` で底上げする |
| `BUILD_NUMBER_OFFSET は 0 以上の整数（先頭に 0 を付けない）にしてください` | リポジトリ変数 `BUILD_NUMBER_OFFSET` に `010` のような値が入っている。先頭の 0 を外す |
| `make upload は BUILD_NUMBER を読みません` | 手元で `make upload BUILD_NUMBER=…` とした。ビルド番号はアーカイブに焼かれている。`make archive BUILD_NUMBER=…` で作り直してから `make upload` する |
| `make archive` が `アプリにアイコンが入っていません` で止まる／アップロードでアイコンが無い（`CFBundleIconName` や `Missing required icon`）と言われる | `AppIcon.appiconset` に画像が無いか、`Contents.json` の `filename` で参照されていない。1024 × 1024 の PNG を置いて参照する（下の「[アプリアイコン](#アプリアイコンappiconappiconset)」） |
| アップロードで `Invalid large app icon`（透過・アルファチャンネル）と言われる | 1024 × 1024 の PNG に透過（アルファチャンネル）がある。透過なしで書き出し直す。`sips -g hasAlpha <PNG>` が `no` になればよい |
| `輸出コンプライアンス（暗号の使用）が未回答です` | Info.plist に `ITSAppUsesNonExemptEncryption` が入っていない。`project.yml` を直すか、TestFlight でそのビルドに回答してから submit ジョブを再実行する |
| `秒待ちましたが処理が終わりませんでした` | App Store Connect の処理が遅い。処理が終わったのを確かめてから、失敗した submit ジョブだけを **Re-run failed jobs** で再実行する（アップロードはやり直さない） |
| `... のため、ビルドを差し替えられません` | この版がもう審査待ち・審査中なのに、同じタグの実行をやり直した。差し替えたいなら Web で審査から取り下げてから再実行、不要ならそのままでよい |
| `前の版 X が … のため、Y の版を作れません` | 前の版の審査中（または配信待ちの間）に、次の版のタグを打った。App Store Connect は進行中の版を 1 つしか持てない。前の版の配信が始まるか、リジェクトされる（取り下げる）のを待ってから、失敗した submit ジョブだけを **Re-run failed jobs** で再実行する。アップロードはやり直さなくてよい。前の版の Release は tag-release が作る |
| 審査への追加で 409 が返り、Apple の理由（`errors[].detail` と `associatedErrors`）が並んで止まる | 提出に必要なものが足りない（スクリーンショット、説明文、サポート URL、年齢制限、App のプライバシーなど）。ログに並んだ理由を App Store Connect の Web で直してから、失敗した submit ジョブを **Re-run failed jobs** で再実行する。この版が既に入れ物に入っていただけのとき（前回の実行が提出の手前で落ちたなど）は、`asc.py` が入れ物の中身を確かめて先へ進むので、止まらない |
| `既に配信済み ... MARKETING_VERSION を上げてください` | バージョンの上げ忘れ |
| 配信が始まって 3 時間たっても、GitHub Release が無い（tag-release の実行も無い） | tag-release が無効のまま（最初のリリースまで無効にしてある）。Actions → tag-release → Enable workflow で有効に戻し、Run workflow で手動実行する（「[既定のブランチ](#既定のブランチ)」）。60 日間動きの無いリポジトリで GitHub が止めたときも同じ（「[cron の注意](#cron-の注意)」） |
| タグ `v<version>` はあるのに GitHub Release が無い | まだ配信が始まっていなければ、これがふつう（審査中か、リジェクトされた版）。配信が始まっていれば、次の tag-release の実行（3 時間以内。急ぐなら手動実行）で作られる |
| tag-release が `配信中の v… にタグがありません` で止まる | `make tag` を通さずに App Store Connect の Web から出したか、Web で版番号を変えて出した。配信されたビルドを作ったコミットを確かめ（ビルド番号から実行番号が分かる。「[ビルド番号の決め方](#ビルド番号の決め方)」）、手で `git tag -a v<version> <コミット>` を打って push する。タグの push で release.yml も走るが、その版は承認済みなので、何も送らずに終わる（版や連番が合わなければ、その前に赤で止まる。どちらも配信には影響しない）。次の tag-release で Release が作られる |

---

## TestFlight で実機に入れる（社内テスト）

main へマージする前の develop のビルドを、TestFlight で自分の iPhone に入れて確かめる。release.yml を `mode=testflight`
で手動実行すると、診断画面入りのビルドを TestFlight の**社内テスト専用**（`testFlightInternalTestingOnly`）で送る。
審査には出ない（submit ジョブは走らず、社内テスト専用のビルドは Apple が審査にも外部テストにも出させない）。

### 一度だけの準備（TestFlight）

1. 「[一度だけの準備](#一度だけの準備)」の 1〜3・6・7 を済ませる（Bundle ID とアプリレコード、API キー、証明書の Secrets、保護ルール）
2. **Environment `release` で許すブランチに `develop` を足す**（所有者の作業）。Settings → Environments → `release` →
   Deployment branches and tags → Add deployment branch or tag rule → `develop`。足したあと何で安全を保つか（と、その限界）は「一度だけの準備」の 3。
   済み（ブランチは `main` と `develop`。タグの `v*` は「一度だけの準備」の 3 で別に足す）
3. App Store Connect → アプリ → **TestFlight** → 内部テストの **+** でグループを作り（名前は任意。例: 「所有者」）、
   テスターに自分を足す
   - 内部テスターになれるのは、App Store Connect のチームのユーザ（最大 100 人）。Apple Developer Program の所有者は、そのまま足せる
   - グループの自動配信をオンにしておくと、処理が済んだビルドが自動でテスターに届く
4. iPhone に App Store から **TestFlight** アプリを入れ、App Store Connect と同じ Apple アカウントでサインインする

### 毎回の手順（TestFlight）

1. Actions → **release** → **Run workflow** → Use workflow from: **develop**、mode: **testflight** → Run workflow
2. アップロードまで 15〜30 分。run の Summary に版とビルド番号が出る。そのあと App Store Connect の処理に 10 分〜1 時間
   （輸出コンプライアンスの質問は、Info.plist の `ITSAppUsesNonExemptEncryption = NO` で答えてあるので出ない）
3. TestFlight アプリに届いたビルドを入れる。自動配信をオフにしたときは、App Store Connect の TestFlight → 内部テストの
   グループにビルドを足す
4. ホームの帯の右上の小さなアイコン（聴診器。VoiceOver では「診断」）で診断画面を開く。「まとめてコピー」で、記録の中身
   （金額・メモなど）を含まない文として写せる

### 診断画面で見るもの

| 項目 | 見ること |
|---|---|
| 保存先（`default.store`・`-wal`・`-shm`）の保護クラス | 3 つとも `NSFileProtectionComplete`（データ保護が効いている。`docs/design.md` §5-4）。`default.store` は保存先を開いた時点（ホームが出る前）に作られるので、これが `missing` なら異常（診断画面の見ている場所と実際の保存先が食い違っているなど。記録を入れても直らない）。`-wal` / `-shm` は保存先を開いている間はふつうある（SQLite の WAL）。`missing` なら記録を 1 件入れてから再読み込みし、それでも `missing` なら報告に添える |
| 保護されたデータを読めるか | 画面を見ている間は `true` |
| 端末内 AI（Foundation Models） | `available` か、使えない理由（`deviceNotEligible`・`appleIntelligenceNotEnabled`・`modelNotReady`）。日本語に対応しているか。iOS 27 なら画像を入力できるか。「生成を試す」を押すと、決まった短い文で 1 回だけ生成させた結果が「生成の試し」に出る（`ok (… ms)`・エラーの型とドメインと番号・`timeout (20000 ms)`）。`available` なのにエラーか時間切れなら、その値を報告に添える（AI は失敗しても利用者には辞書の結果だけを見せるので、画面では気づけない）。「AI の結果を使わなかった回数（起動から）」は、起動してから AI が失敗したか結果を返さずに辞書に切り替えた回数（`entry`・`question`・`receipt`・`category`・`chatCommand` ごと）、「最後のエラー」はその最後の失敗（と機能・日時）。1 回ずつは Console.app のサブシステム `com.iam74k4.SaifuLog`・カテゴリ `ai` で見られる（`docs/design.md` §4-2） |
| 版・ビルド番号・OS・機種 | 不具合を報告するときに添える |
| 記録の件数・予算の行数 | 中身ではなく数だけ |
| iCloud | アカウントの状態（`available` / `noAccount` / `restricted` / `temporarilyUnavailable` / `couldNotDetermine`。`checking` は問い合わせがまだ返っていないところ）、いま開いている保存先の同期（`none` か `private(iCloud.com.iam74k4.SaifuLog)`）、設定の「iCloud で同期」（`true` / `false`）。設定が `true` なのに `none` なら、iCloud と同期する保存先を開けずに端末の中だけへ戻したところ（そのときは理由のアラートが出ている）。同期を試すときの手順は `docs/design.md` §15 |

### 知っておくこと

- ビルド番号は、審査に出すビルドと同じ release.yml の実行番号から付く（「[ビルド番号の決め方](#ビルド番号の決め方)」）。
  testflight の実行の分だけ番号が飛ぶが、同じ版の中で重ならず、いつも前より大きい
- 同じ版で何度送ってもよい。版もタグも変えなくてよい。ただし、もう審査に出した版（タグ `v<version>` あり）では、
  アーカイブの前に止まる（承認された版には、Apple が TestFlight 用のビルドも受け付けない）。作業ブランチで
  `MARKETING_VERSION` と CHANGELOG の先頭の見出しを次の版に上げて develop へ入れてから走らせる
- 社内テスト専用のビルドは、あとから審査や外部テストに回せない。審査に出すビルドは、main に打つタグ（`make tag`）で作り直す
- TestFlight のビルドは 90 日で期限が切れる
- TestFlight のビルドの iCloud 同期は、CloudKit の Production の環境を使う。スキーマを Production に出す前は同期できない
  （「[CloudKit のスキーマ](#cloudkit-のスキーマ所有者の作業)」）
- 診断画面は、社内テスト用のビルドと DEBUG のビルド（手元の Xcode から入れたもの）にだけある。
  App Store へ出すビルドには入らず、入っていれば release.mk が止める（「[`release.mk`](#releasemk)」）。どちらのビルドでもホームの帯に診断のボタンが
  出るので、App Store 用のスクリーンショットはこれらのビルドの画面では撮らず、`./scripts/app-store-screenshots.sh`（撮影用のデモ。診断のボタンを出さない）で撮る（「一度だけの準備」の 5）
- アーカイブは main のリリースと同じく開発用の証明書で署名する（エンタイトルメントが載る）。エンタイトルメントの照合はまだ
  警告だけ（「[照合を止める扱いに戻す](#照合を止める扱いに戻す所有者が確かめてから)」）なので、警告が出たビルドでは保護クラスが
  Complete にならない。診断画面の保護クラスで、そのビルドに効いているかを確かめられる

---

## 中身

### `release.mk`

`Makefile` の末尾で読み込む、提出用のターゲット。手元でも CI でも同じものを使う。

| ターゲット | 何をするか |
|---|---|
| `make version` | いまの `MARKETING_VERSION` を表示する |
| `make check-version` | `MARKETING_VERSION` と CHANGELOG 先頭の見出しの一致を確かめる |
| `make archive` | Release の `.xcarchive` を `build/` に作る。`BUILD_NUMBER=…` でビルド番号を上書き。既定は署名ありで、`ARCHIVE_SIGNING=NO` で署名なし（build.yml と `make ci`）。`ARCHIVE_KEYCHAIN=…` で署名に使うキーチェーンを指定できる（release.yml が一時キーチェーンを渡す）。`INTERNAL_BUILD=YES` で社内テスト用（診断画面入り。release.yml の `mode=testflight` だけが渡す。既定は `NO`）。できたアプリの Info.plist にバージョン・ビルド番号・アイコンが入っているかと、診断画面が `INTERNAL_BUILD` のとおりに入っているか（入っていないか）と、`UIBackgroundModes` に remote-notification があるかと、撮影用のデモが入っていないかを確かめる。`BUILD_NUMBER` が `CURRENT_PROJECT_VERSION`（1）と同じ値だと、上書きが届いたかを確かめられないので警告を出す |
| `make export-ipa` | アーカイブから `.ipa` を書き出すだけ。**送信しない。** 署名とエンタイトルメントを表示し、エンタイトルメントのファイル（`RELEASE_ENTITLEMENTS`。いまは自動で見つかる `SaifuLog/SaifuLog.entitlements`）のキーがすべて載っているかと、`RELEASE_ENTITLEMENT_VALUES` の値（データ保護が `NSFileProtectionComplete`、`aps-environment` が `production`、iCloud のサービスが `CloudKit`、コンテナが `iCloud.<Bundle ID>`）になっているかを照合する。抜けや食い違いがあれば止まる（`RELEASE_ENTITLEMENTS_CHECK=warn` なら警告だけ出して続ける）。release.yml はアップロードの前に必ずこれを通す（いまは `warn`）。アーカイブの診断画面の有無が `INTERNAL_BUILD` と合わなければ止まる |
| `make upload` | `Config/ExportOptions.plist` で書き出し、そのまま App Store Connect へ送る。手元の端末では確認を挟む。ビルド番号はアーカイブに焼かれた値で、`BUILD_NUMBER` を渡しても変わらない（アーカイブと違う値なら止まる）。社内テスト用のアーカイブは `INTERNAL_BUILD=YES` で送り、`testFlightInternalTestingOnly` を true にした写し（`build/ExportOptions.upload.plist`）で TestFlight の社内テスト専用になる。アーカイブの診断画面の有無が `INTERNAL_BUILD` と合わなければ、送る前に止まる |

開発用の `make ci`（Makefile）は、build.yml と同じ 9 種類（`make build`・`make check-strings`・`make test`・
`make build-tests`・`make test-app`・`make test-ui`・`make test-app-ios26`・`make check-version`・
`make archive ARCHIVE_SIGNING=NO BUILD_NUMBER=99999`）を順に通す。アプリのテストは最新 iOS と iOS 26.2 の両方で実行し、
SwiftData などの動作の違いも確かめる。画面を操作する UI テスト（`make test-ui`）は最新 iOS だけで動かす。
アプリのテストのうち、本物の端末内 AI の答え方のテスト（`SaifuLogTests/AIEvaluation/`）は `make test-app` が外し、`make test-ai`
（`scripts/test-ai.sh`）で動かす。Apple Intelligence を使えない CI のランナーでは確かめられず、手元でもモデルの答えの揺れで
`make ci` の結果が変わらないようにするため。`make test-ai` は Apple Intelligence が使えなければ飛ばさずに失敗し、結果を
`build/AIEvaluation.xcresult` に残す。
`make check-strings` は、`make build` が書き出した Debug の .stringsdata と String Catalog
（`Localizable.xcstrings`）を突き合わせ、足りないキー・使われていないキー・en の無いキー・ja と en の書式指定子の
不一致があれば止まる（`scripts/check-strings.py`）。

認証は、環境変数 `ASC_API_KEY_ID` / `ASC_API_ISSUER_ID` / `ASC_API_KEY_PATH`（.p8 のパス）が
3 つとも揃っていれば API キー、無ければ Xcode にサインインしているアカウント。
どちらでも `-allowProvisioningUpdates` を付け、プロファイルの用意を Xcode に任せる。

診断画面が入っているかは、アーカイブのアプリの中に `RELEASE_INTERNAL_MARKER`（`SaifuLog/Diagnostics/DiagnosticsReport.swift` の
`buildMarker` と同じ文字列）があるかで見分ける。ビルドの設定だけを見ると、条件をほかの場所で足したときや、診断画面のコードが
`#if DEBUG || INTERNAL_DIAGNOSTICS` の外に出たときに気づけないため。社内テスト用のアーカイブで印が見つからないときも止める
（印を変えて release.mk を直し忘れたときに、「入っていない」の確かめが空振りしないように）。build.yml と `make ci` のアーカイブ
（`INTERNAL_BUILD=NO`）でも、診断画面が入っていないことを毎回確かめている。

アプリの Info.plist の `UIBackgroundModes` に remote-notification があるかも見る（iCloud 同期が、ほかの端末の変更の知らせ（サイレント
プッシュ）を受け取るため。ビルドの設定では書けず `SaifuLog/Info.plist` に置いているので、消えても組み立ては通ってしまう）。

App Store のスクリーンショットを撮るための撮影用のデモ（`SaifuLog/ScreenshotDemo/`。起動引数で架空の記録の画面を開く）も同じ仕組みで
確かめる（`RELEASE_SCREENSHOT_DEMO_CHECK`）。DEBUG のビルドだけのものなので、`INTERNAL_BUILD` によらず、アーカイブのアプリの中に
`RELEASE_SCREENSHOT_DEMO_MARKER`（`SaifuLog/ScreenshotDemo/ScreenshotDemo.swift` の `marker` と同じ文字列。撮る画面を開くときにログに
書くので、Debug のビルドでは消えない）があれば止める。印の値の食い違いで確かめが空振りしないよう、`scripts/app-store-screenshots.sh` が
Debug のアプリに同じ印があることを確かめてから撮る。

build.yml（と `make ci`）はアーカイブを**署名なし**（`ARCHIVE_SIGNING=NO`）で作る。PR ごとに走り、
Environment `release` の Secrets（証明書）を読めないため。組み立ての経路とアーカイブの検査を通すだけなら
署名は要らない。release.yml は**署名あり**で作る（下の「[署名ありのアーカイブ](#署名ありのアーカイブ)」）。
署名なしのアーカイブにはエンタイトルメントが焼かれず、App Store 向けの掛け直し（export の段階で、
クラウド管理の配布証明書で行う）もアーカイブにあるエンタイトルメントしか引き継がないため。
`make export-ipa` の照合で、提出物にエンタイトルメントが載っているかを確かめてから送る
（所有者が main で確かめるまでは、照合は警告だけ）。

### `Config/ExportOptions.plist`

| キー | 値 | 理由 |
|---|---|---|
| `method` | `app-store-connect` | App Store Connect 向け。旧名の `app-store` は非推奨 |
| `destination` | `upload` | 書き出したものをそのまま送る（既定は手元に書き出すだけ） |
| `teamID` | `NL9ZXK2SGR` | |
| `signingStyle` | `automatic` | プロファイルとクラウド管理の配布証明書を Xcode に用意させる |
| `manageAppVersionAndBuildNumber` | `false` | 既定は YES。Xcode がビルド番号を書き換えると、`asc.py wait-build` が番号でビルドを見つけられない |
| `uploadSymbols` | `true` | クラッシュレポートを読めるようにする |
| `testFlightInternalTestingOnly` | `false` | 審査に出すビルドなので、社内テスト専用にしない。`make upload INTERNAL_BUILD=YES`（`mode=testflight`）のときだけ、release.mk が `true` にした写しで送る（診断画面の入ったビルドを審査や外部テストに回さない） |

### 署名ありのアーカイブ

release.yml は、アーカイブを開発用の証明書（Apple Development）で署名して作る（`make archive ARCHIVE_SIGNING=YES`）。
署名なしのアーカイブにはエンタイトルメントが焼かれず、App Store 向けの掛け直し（export の段階のクラウド署名）も
アーカイブにあるエンタイトルメントしか引き継がないため。署名なしのままだと、データ保護
（`default-data-protection`）が提出物から抜ける。

証明書を Secrets に置いて毎回取り込むのは、使い捨てのランナーで自動署名に任せきりにすると、手元に使える
証明書が無いので、実行のたびに Xcode が API キーの権限で開発用の証明書を新しく作り、その秘密鍵がランナーと
一緒に消えるため（証明書が溜まり、次の実行で秘密鍵の無い証明書を掴んで落ちることがある）。

upload ジョブでの流れ:

| ステップ | すること |
|---|---|
| 署名の証明書を一時キーチェーンに取り込む | Secrets の .p12 を base64 から戻し、使い捨てのキーチェーン（`$RUNNER_TEMP/signing.keychain-db`。パスワードは実行ごとの乱数）に取り込んで、キーチェーンの検索リストに足す。取り込んだら .p12 はすぐ消す。Secrets が無い、.p12 を読めない、Apple Development の証明書と秘密鍵が入っていない、チームが `DEVELOPMENT_TEAM` と違う、期限が切れている、のどれかなら止める。期限が 30 日を切ると警告を出す |
| アーカイブを作る | `make archive ARCHIVE_SIGNING=YES ARCHIVE_KEYCHAIN=…`。証明書はそのキーチェーンから使い（codesign に `--keychain` で指定）、開発用のプロファイルは `-allowProvisioningUpdates` と API キーで Xcode が用意する（チームは `Config/Base.xcconfig` の `DEVELOPMENT_TEAM`、自動署名） |
| 送る前に書き出して確かめる／アップロード | これまでどおり。App Store 向けには、クラウド管理の配布証明書で署名し直す |
| 後片付け（鍵を残さない） | 成否や取り消しにかかわらず（`if: always()`）、キーチェーン（検索リストからも外れる）と一時ファイル（.p12・.pem・.p8）を消す |

**Secrets が無いときは止める。** 署名なしに切り替えて続けることはしない。アップロード前の照合がまだ警告だけ
なので、署名なしに落とすと、データ保護の抜けたビルドが警告 1 つで審査まで進むため。`mode=export` でも同じ
（署名ありのアーカイブで照合が通るかを確かめるための実行なので）。版が承認済みなどでアップロードを
スキップする実行では、証明書を取り込まないので止まらない。

公開リポジトリの Actions のログは誰でも読める。release.yml は証明書の名前（`Apple Development: 氏名 (…)`）を
自分では出さないが、xcodebuild はアーカイブのログの署名の行にその名前を出す。

#### 証明書（.p12）を用意する

1. チームに端末が 1 台以上登録されているかを確かめる（Certificates, Identifiers & Profiles → Devices）。
   開発用のプロファイルは、登録した端末が無いと作れない（アーカイブが `Your team has no devices from which to
   generate a provisioning profile` で止まる）。手元の Xcode でその iPhone に一度ビルドすれば自動で登録される
2. Mac の Xcode → 設定 → Accounts で、Apple アカウントとチーム（`NL9ZXK2SGR`）を選び、**Manage Certificates…** を開く。
   この Mac に秘密鍵のある Apple Development の証明書が無ければ、左下の **+** → **Apple Development** で作る
   - できれば CI 用の証明書を手元の開発用と分ける。漏れた疑いがあるときに、CI 用だけを失効させられる
3. 一覧の Apple Development の証明書を右クリック → **Export Certificate** で .p12 に書き出す。**パスワードを必ず付ける**
   （空のパスワードは Secret に登録できない）。キーチェーンアクセス（ログイン → 自分の証明書で、秘密鍵の付いた
   `Apple Development: …` を 1 つだけ選び、右クリック → 書き出す → 形式は .p12）で書き出してもよい
   - openssl で作った .p12 は、macOS の `security import` が読めない形式になることがある。Xcode かキーチェーンアクセスで書き出す
4. base64 にしてクリップボードへ写す: `base64 -i AppleDevelopment.p12 | pbcopy`
5. Environment `release` の Secrets に入れる。`APPLE_DEV_CERT_P12_BASE64` に 4 の中身、`APPLE_DEV_CERT_P12_PASSWORD` に 3 のパスワード
6. 手元の .p12 を消す（秘密鍵が入っている）。リポジトリの中には置かない（`.gitignore` で `*.p12` は除外済み）
7. main で Actions → release → Run workflow → `mode=export` を走らせ、取り込みから書き出しまで通ることを確かめる

#### 年に一度の更新

Apple Development の証明書の期限は 1 年。期限は「署名の証明書を一時キーチェーンに取り込む」のログ
（`署名の証明書を取り込みました（期限: …）`）に出る。30 日を切ると警告（run の Annotations）が出て、切れると
アーカイブの前に止まる。警告は release.yml が走ったときにしか出ないので、期限の日はカレンダーにも入れておく。

1. 上の「証明書（.p12）を用意する」の 2〜6 で新しい証明書を作って書き出し、Secrets の 2 つを差し替える
2. `mode=export` で、取り込みから書き出しまで通ることを確かめる
3. 古い証明書は、期限切れを待つか、Certificates, Identifiers & Profiles → Certificates で失効させる。開発用の証明書を
   失効させても、配信済みのアプリには影響しない（App Store のアプリは配布証明書で署名し直されている）

#### 照合を止める扱いに戻す（所有者が確かめてから）

アップロード前の照合（「送る前に書き出して確かめる」）は、まだ `RELEASE_ENTITLEMENTS_CHECK=warn` のまま。
署名ありのアーカイブの経路をまだ一度も通していないため（経路のどこかが食い違っていたときに、マージのたびに
リリースが止まらないように）。初回リリースでは、審査に出す前に済ませる（「[初回リリース（0.1.0）の進め方](#初回リリース010の進め方)」の 6）。

1. 証明書の Secrets を入れ、main で Actions → release → Run workflow → `mode=export` を走らせる
2. 「書き出すだけ（送信しない）」が緑で、`OK: SaifuLog/SaifuLog.entitlements のキーはすべて載っています` と出ることを確かめる
3. release.yml の「送る前に書き出して確かめる」から `RELEASE_ENTITLEMENTS_CHECK=warn` を外す PR を develop へ出す。
   あわせて release.mk と release.yml のコメント、この文書、`CLAUDE.md`、`docs/design.md`（§5-4・§14・§15）の
   「警告だけ」の記述も直す

### アプリアイコン（`AppIcon.appiconset`）

`SaifuLog/Resources/Assets.xcassets/AppIcon.appiconset` に 1024 × 1024 の PNG を置き（ライトは必須、
ダーク・色付きは任意。いまは 3 枚とも入っている）、`Contents.json` の `filename` で参照する。
ホーム画面などの小さい大きさは Xcode（actool）が作る。

- **アイコンが無いと、App Store Connect がアップロードを弾く。** AppIcon が空でもビルドと
  アーカイブは通ってしまうので、`make archive` の最後でアプリの Info.plist に `CFBundleIcons` が
  あるかを見て、無ければ止める。build.yml も `make archive` を通すので、main へのマージ前
  （PR の段階）で気づける
- 透過（アルファチャンネル）を入れない。透過があってもアップロードで弾かれる。角は丸めない
  （iOS が丸める）
- アイコンは「カードがのぞく財布」。ライト（真っ白の地に黒い財布）・ダーク（真っ黒の地に白い財布（ライトの反転））・
  色付き（tinted。黒地に白〜灰の財布で、iOS が色を付ける）の 3 枚を置き、iPhone の外観設定で
  自動的に切り替わる。元の SVG は `design/icon/` にあり、qlmanage で 1024px に書き出してから
  透過を落として（JPEG 経由で PNG に戻す）差し替える

### ビルド番号の決め方

`CFBundleVersion` は「同じ版の中で、前に送ったものより必ず大きい」ことが求められる。
release.yml は実行番号から機械的に付ける。

```
BUILD_NUMBER = BUILD_NUMBER_OFFSET + run_number × 100 + run_attempt
```

`run_number` は release.yml の実行ごとに増えて戻らず、失敗したジョブの再実行では
`run_attempt` だけが増える。これでリジェクト後の出し直しや再実行でも番号がぶつからない。
release.yml の名前を変える（`run_number` が 1 に戻る）か、手元から大きい番号で送ったときは、
リポジトリ変数 `BUILD_NUMBER_OFFSET` にそれより大きい値を入れる。

`mode=testflight` の実行も同じ式で番号を付ける。TestFlight 用に別のワークフローを作らないのは、社内テスト用の
ビルドも App Store へ出すビルドと同じ版の中で番号の重複を許されず、別のワークフローにすると `run_number` が 1 から
別々に数えられて番号がぶつかるため。同じ release.yml の実行番号を分け合えば、mode にかかわらず番号は実行ごとに
必ず増える。

版を上げても番号は戻さない。iOS では版が変われば同じ番号を使ってもよいが、戻さなければ、番号だけでどの実行（どの
コミット）のビルドかが分かる。

`Config/Base.xcconfig` の `CURRENT_PROJECT_VERSION`（1）は手元のビルド用で、CI では使わない。
手元から送るときは、`make archive BUILD_NUMBER=<CI より大きい番号>` でアーカイブを作り直してから
`make upload` する。`make upload` は `BUILD_NUMBER` を読まない（アーカイブに焼かれた番号で送る。
違う値を渡すと止まる）。手元から審査に出すときも、`make tag` でタグを打っておく（打たないと、配信が始まったときに
tag-release が「タグがありません」で止まる）。

### `tag-release.yml`

配信が始まった版の GitHub Release を作る。3 時間おきの cron と
手動実行（Actions → tag-release → Run workflow。入力は無い）で動く。

- **見るのは App Store Connect で配信中の版**（`asc.py version-info --live`）。main のバージョン
  ではない。前の版の審査中に次の版を main へ入れても、前の版が配信されればその版の Release ができる。
  main のバージョンの Release が既にあれば、App Store Connect を見ずに終わる。
- **タグの有無では、配信されたかどうかを決めない。** タグは審査に出した時点であるため。配信中と分かった版にだけ作る。
- **タグは打たない。** 配信中の版にタグが無ければ、赤で止まって人に任せる（Web から出したときなど。どのコミットかを
  機械では決められない）。
- ファイルの名前は、タグもここで打っていた頃のまま。変えると GitHub は別のワークフローとして扱い、Actions で
  無効にしてある状態（最初のリリースまで）が引き継がれないため。
- ジョブは 2 つに分けてある。鍵と書き込みの権限を同じジョブに置くと、そのジョブで動く依存の 1 つが
  乗っ取られただけで、両方を一度に取られるため。

| ジョブ | 持つもの | すること |
|---|---|---|
| `check` | Environment `release`（App Store Connect の鍵）、`contents: read` | 配信状況を調べ、Release を作る版を決める。依存（`scripts/requirements.txt`）はここでだけ入れる |
| `publish` | `contents: write` だけ（鍵も Environment も持たず、pip も実行しない） | GitHub Release の作成。本文はタグのコミットの `CHANGELOG.md` の節 |

### `scripts/release-tag.sh`

版のタグを打つ・確かめる。`make tag`・`make check-tag` と release.yml が、同じこのスクリプトを通る。

| 操作 | 何をするか |
|---|---|
| `push`（`make tag`） | origin の main の先頭に `v<MARKETING_VERSION>` を打って push する。打つ前に版を入力させる（`make tag YES=1` で省く） |
| `dry-run`（`make check-tag`） | 同じ確認だけをする。何も打たない |
| `check <タグ>`（release.yml） | push されたタグでリリースしてよいかを確かめる |

確かめるのは、タグが `vX.Y.Z` の形か、コミットが main の履歴にあるか、`MARKETING_VERSION` と CHANGELOG の先頭の見出しが
タグと同じか、直前のタグの次の番号か。直前のタグは、手元ではなく origin にあるもので決める。

### `scripts/asc.py`

App Store Connect API を叩く小さな道具。4 つの操作だけを持つ。

| 操作 | 何をするか |
|---|---|
| `wait-build` | アップロードしたビルドの処理（`processingState`）が `VALID` になるのを待つ。輸出コンプライアンスが未回答なら止まる |
| `submit` | バージョンを用意し（無ければ作る。編集中の版があれば番号を書き換えて使う。既にある版の `releaseType` が指定と違えば合わせる）、ビルドを紐づけ、リリースノートを入れ、審査に出す。前の版が審査中・配信待ちなら、新しい版を作らずに案内を出して止まる。審査への追加で 409 が返ったら、Apple の理由（`errors[].detail` と `associatedErrors`）をそのまま出し、この版が本当に提出の入れ物に入っているときだけ先へ進む |
| `state` | いまそのバージョンがどう扱われているかを表示する。`--require-open` は release.yml が使う（承認済み以降でもうビルドを送れなければ終了コード 2、版がまだ無ければ `NOT_FOUND` と出して 0）。`--require-live` は配信中なら 0、配信前なら 2（版がまだ無い提出前も 2。`NOT_FOUND` と表示する）で、配信を待つ判定に使える（いまのワークフローは使っていない） |
| `version-info` | `--live`（配信中の版）か `--version X` の版について、`version=`・`state=`・`build=`（紐づいたビルド番号）の行を出す。版が無ければ終了コード 2。tag-release.yml が、GitHub Release を作る版を決めるのに使う |

認証は API キーから作る ES256 の JWT（有効期限 15 分。時計のずれに備えて発行時刻を 60 秒前にする）。
GET が 401 で返ったら、トークンを作り直して 1 回だけやり直す（POST・PATCH はやり直さない）。
依存は PyJWT（と cryptography）だけで、HTTP は標準ライブラリ。.p8 は `ASC_API_KEY_P8`（中身）か
`ASC_API_KEY_PATH`（パス）で渡す。後者は release.mk と同じ環境変数なので、手元からも試せる。

依存は `scripts/requirements.txt` に、推移依存まで版とハッシュで固定してある。Admin 権限の鍵を
持つジョブで、PyPI のその日の最新をそのまま実行しないため。CI は
`pip install --require-hashes --only-binary=:all: -r scripts/requirements.txt` で入れる（ソースからの
ビルドも許さない）。手元で試すときも同じファイルから入れる。

```bash
python3 -m pip install --require-hashes -r scripts/requirements.txt
```

依存を変えるときは `scripts/requirements.in` を直し、ファイルの先頭にある手順（使い捨ての venv に
pip-tools を入れて `pip-compile --generate-hashes --strip-extras scripts/requirements.in`）で
`requirements.txt` を作り直す。手で書き換えない。版上げは Dependabot が `requirements.txt` ごと PR にする。

fastlane を持ち込むと metadata ディレクトリ一式をリポジトリで管理することになるため、
必要な部分だけを自前で持っている。

審査への提出は 3 手に分かれている（入れ物を作る → バージョンを入れる →
`submitted=true` にする）。最後の一手を忘れると「作ったのに出ていない」状態になるので、
手で API を叩くときは注意する。

リリースノートは ja と en の両方に同じもの（日本語）を入れる。アップデートの版では
全ロケールでこの欄が必須で、空だと提出で弾かれるため、空よりはよいと割り切っている。

### `scripts/changelog-section.sh`

`CHANGELOG.md` から `## [X.Y.Z]` の節だけを取り出す。App Store のリリースノート
（`--plain` で Markdown の記号を外す）と GitHub Release の本文の両方がこれを使う。
二か所で別々に書くと食い違うため。

### `scripts/check-version.sh`

`Config/Base.xcconfig` の `MARKETING_VERSION` を読み、CHANGELOG 先頭のバージョン見出しと
比べる。`--print` で版だけを出す。build.yml、release.yml、tag-release.yml、`make version`、`make tag` が
すべてこれを通るので、版の読み方は 1 か所しかない。ubuntu のランナーでも動くよう POSIX sh で書いている。

### ランナーと道具の版

| もの | 値 | 置き場所 |
|---|---|---|
| ランナー | `xcode-27`（パブリックプレビュー。Xcode 27.0 と iOS 27 SDK） | build.yml / release.yml の `runs-on` |
| Xcode | `/Applications/Xcode_27.0.app` | 同 `DEVELOPER_DIR` |
| XcodeGen | 2.46.0（公式 zip を SHA-256 で照合） | 同 `XCODEGEN_VERSION` / `XCODEGEN_SHA256` |
| Python | 3.12（`actions/setup-python`） | release.yml / tag-release.yml の `python-version` |
| actions | `actions/checkout`・`actions/setup-python` をコミットの SHA で固定（版はコメント） | 3 つのワークフローの `uses:` |
| `scripts/asc.py` の依存 | PyJWT と推移依存を版とハッシュで固定 | `scripts/requirements.txt`（`scripts/requirements.in` から生成） |

`macos-latest`（macos-26）の Xcode は 26.x 止まりで iOS 27 SDK が無い。iOS 27 の API を
使った時点で CI だけが落ちるので、Xcode 27 の入った `xcode-27` を使っている。
GA でラベルが変わったら、build.yml と release.yml を一緒に直す。ランナー・Xcode・XcodeGen は
Dependabot の対象外なので、上げるときは手で、意図的な PR で上げる。

actions と Python の依存は Dependabot が月に一度 develop 宛てに PR を立てる。actions は SHA と
版のコメントを組で書き換え、pip は `requirements.txt` をハッシュごと作り直す。`uses:` を足すときも
タグではなく SHA で書く（Settings で SHA での固定を必須にしている。「一度だけの準備」の 7）。

### cron の注意

`tag-release.yml` の `schedule` は、**このリポジトリの既定ブランチ（`develop`）に
あるファイル**で動く。ワークフローを直して develop へマージすると、次の cron からその定義で動く
（判定に読む中身は常に main。「既定のブランチ」を参照）。cron の時刻は UTC。

また GitHub は、60 日間まったく動きの無いリポジトリで scheduled workflow を
自動的に止める。長く触っていない状態でリリースしたときは、Actions タブで
有効になっているかを確認する（止まっている間は手動実行もできないので、Enable workflow で有効に戻してから走らせる）。

いまは、最初のリリースまで所有者が tag-release を手で無効にしてある（「[既定のブランチ](#既定のブランチ)」）。
最初のタグを打つときに有効に戻す（「[初回リリース（0.1.0）の進め方](#初回リリース010の進め方)」の 7）。

---

## この先やれること

| やれること | 手段 |
|---|---|
| 英語のリリースノートを分ける | CHANGELOG に英語の節を持たせ、`asc.py` の `set_whats_new` でロケールごとに入れ分ける |
| 審査結果を通知する | `scripts/asc.py state` を cron で回して通知する |
| 審査状態の変化を待たずに拾う | App Store Connect の Webhook（公開 URL の受け口が要る） |
| 説明文とスクリーンショットを App Store Connect へ自動で入れる | 下書きとスクリーンショットは `docs/app-store/` にある（入力はいまは手作業）。自動にするなら fastlane `deliver` に寄せるか、`asc.py` にローカライズとスクリーンショットの登録を足す |
| 段階的リリース（Phased Release） | `appStoreVersionPhasedReleases` を叩く |

### Capability（iCloud など）を足すとき

release.yml はアーカイブを開発用の証明書で署名して作る（上の「[署名ありのアーカイブ](#署名ありのアーカイブ)」）ので、
エンタイトルメントはアーカイブに焼かれ、App Store 向けの掛け直しでも引き継がれる。いまのアプリのエンタイトルメント
（`project.yml` の `entitlements.properties` から `make generate` が `SaifuLog/SaifuLog.entitlements` を書き出す）は次のとおり。

| キー | 値 | 何のため |
|---|---|---|
| `com.apple.developer.default-data-protection` | `NSFileProtectionComplete` | 保存先のデータ保護（`docs/design.md` §5-4） |
| `com.apple.developer.icloud-services` | `CloudKit` | iCloud 同期（`docs/design.md` §5-3） |
| `com.apple.developer.icloud-container-identifiers` | `$(ICLOUD_CONTAINER_ID)`（`Config/Base.xcconfig`。`iCloud.com.iam74k4.SaifuLog`） | 同期に使う CloudKit のコンテナ。署名のときに Xcode が値に置き換える |
| `aps-environment` | `development` | ほかの端末の変更の知らせ（CloudKit のサイレントプッシュ）。App Store 向けの書き出しで、配布用のプロファイルの `production` に替わる |
| `com.apple.security.application-groups` | `$(APP_GROUP_ID)`（`Config/Base.xcconfig`。`group.com.iam74k4.SaifuLog`） | ウィジェットに今月の数字を渡す共有の領域（`docs/design.md` §9 のウィジェットの決め事）。ウィジェットの拡張（`SaifuLogWidgets/SaifuLogWidgets.entitlements`）にも同じものを付ける |

あわせて Info.plist の `UIBackgroundModes` に `remote-notification`（`SaifuLog/Info.plist`。ビルドの設定で書けないキーだけを置く
ファイル）を入れている。アプリが裏にいる間も、知らせを受けて取り込むため。
ウィジェットの拡張はアプリの `PlugIns/SaifuLogWidgets.appex` に入る。`make archive` が、入っているか・WidgetKit の拡張か・版とビルド番号が
アプリと同じかを確かめる（`release.mk` の `RELEASE_WIDGET_CHECK`）。

iCloud（CloudKit）、App Groups、プッシュ通知などを足すときは、次の順で進める。

1. `project.yml` の `entitlements.properties` に足し、`make generate` で `SaifuLog/SaifuLog.entitlements` を書き出す。
   値も確かめたいもの（書き出しで替わるもの、ビルドの設定から入るもの）は、`release.mk` の `RELEASE_ENTITLEMENT_VALUES` にも足す
2. Bundle ID の設定（Identifiers）でその Capability を有効にする。export はアプリ ID の設定を変えないため
   （iCloud と Push Notifications は所有者がオンにし、コンテナ `iCloud.com.iam74k4.SaifuLog` を割り当て済み）
3. main へ入れたら `mode=export` で走らせ、照合が通る（`OK: …` の 2 行）ことを確かめる。main へ入れる前に、手元で
   `make archive` と `make export-ipa`（Xcode のアカウントで署名する）を通して確かめてもよい

署名なしのビルド（`make build`・`make build-tests`・build.yml と `make ci` の `make archive ARCHIVE_SIGNING=NO`）は、
エンタイトルメントを焼かないので、iCloud や Push のプロファイルが無くても通る。アプリのテストも署名なしで動かすので、
テストのプロセスには iCloud の entitlement が無い（`CKContainer` を作ると落ちるので、テストでは CloudKit に問い合わせない）。

release.yml はアップロードの前に `make export-ipa` で書き出したアプリをエンタイトルメントのファイルと照合する。
いまは `RELEASE_ENTITLEMENTS_CHECK=warn` で警告だけ（上の「[照合を止める扱いに戻す](#照合を止める扱いに戻す所有者が確かめてから)」）。
`mode=export` の照合は、抜けていれば止まる。

#### CloudKit のスキーマ（所有者の作業）

2026-10-05の配布前レビューで、対象コンテナのDevelopment/ProductionのRecord Typesは`Users`のみと確認した。
`CD_Entry`等は未作成で、TestFlightのアップロードだけでは同期できる状態にならない。下記の初期化・暗号化確認・Production反映と実機の同期確認が未完了。

iCloud 同期は、SwiftData が記録と予算を CloudKit のレコード（`CD_Entry`・`CD_Budget`）として置く。レコードの型と項目（スキーマ）は、
開発用の環境（Development）では、アプリが初めて書き込んだときに自動で作られる。Production の環境では自動では作られないので、
所有者が CloudKit Console で出す。TestFlight と App Store のビルドは Production の環境を使う（Xcode から入れた Debug のビルドは
Development）。

記録と予算の項目は、すべて CloudKit の暗号化フィールドにしている（SwiftData の `@Attribute(.allowsCloudEncryption)`。`docs/design.md` §5-3）。
CloudKit は、スキーマに載った項目を後から暗号化フィールドに変えられず、暗号化フィールドをふつうの項目に戻すこともできない。
**Production に出す前に、型が暗号化になっているかを必ず確かめる**（2）。

0. **開発用の環境に、暗号化にする前の形のスキーマが残っていないかを確かめる。** 暗号化フィールドにする前のビルド（iCloud 同期を
   入れてから、記録と予算の項目を暗号化フィールドにする変更が develop に入るまでのビルド）で同期を試したことがあると、Development に
   `CD_Entry`・`CD_Budget` が暗号化でない項目（型が `String`・`Int(64)`・`Date/Time` など）で作られている。そのままでは同じ名前の
   項目を暗号化フィールドにできないので、CloudKit Console → `iCloud.com.iam74k4.SaifuLog` → Development → Reset Environment で
   リセットしてから（開発用の記録とスキーマがすべて消える。Production には
   影響しない）1 に進む。試した実機のアプリは消して入れ直す（前のスキーマで同期した状態が端末の保存先に
   残っているため。消えるのは開発用の記録だけ）。`CD_Entry` が無ければ、そのまま 1 に進む
1. **開発用の環境にスキーマを作る。** 手元の Xcode から、iCloud にサインインした実機（登録済みの端末）へ Debug のビルドを入れ、
   設定の「iCloud で同期」をオンにして、記録を 1 件と月の予算を 1 つ入れる（どの項目にも既定値があるので、1 件で全部の項目が作られる）。
   数分待ってから [CloudKit Console](https://icloud.developer.apple.com/) → `iCloud.com.iam74k4.SaifuLog` → Development →
   Schema → Record Types に `CD_Entry` と `CD_Budget` があり、`CD_amount`・`CD_memo` などの項目が並んでいるかを確かめる
   - 項目の名前と型を間違えて作ったときは、Development の環境をリセットしてから（Console の Reset Environment。開発用の記録も消える）
     作り直す。Production に出した後はリセットできない
2. **暗号化フィールドになっているかを確かめる。** 同じ画面で、`CD_Entry` と `CD_Budget` のアプリの項目の型が、すべて「Encrypted」で
   始まっているかを見る（Console は暗号化フィールドの型を「Encrypted String」「Encrypted Double」「Encrypted Timestamp」のように
   表す。Apple の説明）。次の項目を含め、全モデルのアプリ由来の項目を確かめる（名前は Core Data が付ける `CD_` つき）
   - `CD_Entry`: `CD_amount`・`CD_isIncome`・`CD_categoryRawValue`・`CD_memo`・`CD_spentAt`・`CD_createdAt`・`CD_sourceRawValue`・`CD_originalText`・`CD_recurrenceKey`・`CD_needsCategoryReview`
   - `CD_Budget`: `CD_scopeRawValue`・`CD_amount`・`CD_updatedAt`
   - Core Data が足す管理用の項目（`CD_entityName` と、文字の項目ごとの `…_ckAsset`）と、CloudKit のシステムの項目（`recordName`・
     `createdTimestamp` など）は、アプリから暗号化を指定しないので、ここでは見ない（`…_ckAsset` はアセットで、アセットは CloudKit が
     いつも暗号化する）
   - 暗号化でない型の項目が 1 つでもあれば、Production に出さない。アプリのモデルで指定が外れていないか（`make test-app` の
     `ModelContainerFactoryTests` が止めるはず）と、0 のリセットを済ませたかを確かめてから、0 からやり直す
   - `CD_LearnedCategory`・`CD_CustomCategory`・`CD_RecurringEntry`も、開発用アプリでカテゴリの確定・独自カテゴリの作成・くり返しの設定を行って型を作り、モデルの全属性に対応する暗号化フィールドがあるか確かめる。記録と予算の2型だけでは、これらの設定を同期できない
3. **Production に出す。** CloudKit Console → Deploy Schema Changes で、Development のスキーマを Production に反映する。
   初回リリースの審査の前に済ませる（「[初回リリース（0.1.0）の進め方](#初回リリース010の進め方)」の 5）。TestFlight
   （`mode=testflight`）で同期を試すのも、これを済ませてから
4. モデルに項目を足したら（既定値つき・暗号化フィールド。`docs/design.md` §5-2）、1・2・3 をやり直す。Production のスキーマは足すことしか
   できないので、項目の名前や型の変更・削除はしない（アプリのテスト `ModelContainerFactoryTests` で、今の項目が残っていることと、すべての
   項目が暗号化フィールドであることを確かめている）。足した項目も、Production に出す前に 2 で型が暗号化になっているかを確かめる
5. **やめた家計の共有の型（`HouseholdEntry`）を出さない。** 家族との家計の共有（2026-11-13 にやめた）を試したことがあると、Development に
   `HouseholdEntry` の型が残っている。Deploy Schema Changes は Development の型をすべて Production に出し、Production の型は消せないので、
   Schema → Record Types に `HouseholdEntry` があれば、0 のリセットで消してから 1 からやり直す。
   同じく、`CD_Entry` に、やめた機能の項目（`CD_reviewID`・`CD_needsPaymentClassification`・`CD_paymentReviewJSON`。Apple Pay の支払いの
   自動記録と確認待ちの一覧のもの）が残っていれば、0 のリセットからやり直す（前のビルドで同期したことがあると、Development の型に残る。
   Production に出すと、使わない項目が消せないまま残るため）

### exportArchive の upload が失敗したら

`xcodebuild -exportArchive` の `destination=upload` が使えなくなったときの乗り換え先
（どれも同じ API キーで動く）。差し替えるのは release.yml の「App Store Connect へ
アップロード」ステップだけで、submit 以降はそのまま使える。

- `make export-ipa` で `.ipa` を書き出してから送る
  - **Transporter**（Mac App Store の Apple 製アプリ。手で送るときの逃げ道）
  - `xcrun altool --upload-package`（非推奨扱いが続いている）
  - **fastlane** `pilot upload`（`upload_to_testflight`）
- App Store Connect の Build Upload API（REST）を直接呼ぶ

---

## 関連ファイル

- `.github/workflows/release.yml` — 版のタグ（`v<version>`）の push でアップロードし、審査に出す（手動実行の `mode=testflight` で、develop のビルドを TestFlight の社内テスト専用に送る）
- `.github/workflows/tag-release.yml` — 配信を検知して GitHub Release を作る
- `.github/workflows/build.yml` — PR のビルド確認 CI（必須チェック `build`。マージの後の push では走らない）
- `.github/dependabot.yml` — GitHub Actions と `scripts/` の pip の版上げ PR（develop 宛て）
- `Makefile` — 開発用のターゲットと `make ci`（build.yml と同じ 9 種類）
- `scripts/check-strings.py` — String Catalog とコードの文字列の整合を確かめる（`make check-strings`）
- `scripts/pick-simulator.sh` — アプリのテストと UI テストを動かすシミュレータを選ぶ（`make test-app`・`make test-ui`。版を渡すと `make test-app-ios26`）
- `scripts/prepare-simulator.sh` — iOS 26 での互換性の確認に使う版のシミュレータを用意する（ランタイムが無ければ入れる。build.yml）
- `scripts/test-ai.sh` — 本物の端末内 AI の答え方のテストを動かし、飛ばされたら失敗にする（`make test-ai`。CI では動かさない）
- `scripts/release-tag.sh` — 版のタグを打つ・確かめる（`make tag` / `make check-tag`・release.yml）
- `release.mk` — `make version` / `check-version` / `check-tag` / `tag` / `archive` / `export-ipa` / `upload`
- `project.yml` — エンタイトルメント（データ保護・iCloud・aps-environment）の正。`SaifuLog/SaifuLog.entitlements` はここから生成する。
  ビルドの設定で書けない Info.plist のキー（`UIBackgroundModes`）は `SaifuLog/Info.plist`
- `Config/ExportOptions.plist` — 書き出しと送信の設定（`mode=testflight` のときは、release.mk が社内テスト専用にした写しを使う）
- `SaifuLog/Diagnostics/` — 社内テスト用のビルド（`mode=testflight`）と DEBUG のビルドにだけ入る診断画面
- `docs/app-store/` — App Store の掲載情報・審査メモ・App のプライバシーと年齢制限の回答の下書きと、スクリーンショット
- `docs/support.md` — サポート URL のページ（問い合わせ先とよくある質問）
- `scripts/app-store-screenshots.sh` — スクリーンショットを撮る（撮影用のデモを 6.9 インチのシミュレータで開いて撮る。透過の層は `scripts/screenshot-image.swift` で外す）
- `SaifuLog/ScreenshotDemo/` — DEBUG のビルドにだけ入る撮影用のデモ（架空の記録で撮る画面を開く）
- `Config/Base.xcconfig` — バージョンの正（`MARKETING_VERSION`）
- `scripts/asc.py` — App Store Connect API を叩く道具
- `scripts/requirements.in` / `scripts/requirements.txt` — `asc.py` の依存（txt は版とハッシュで固定した生成物）
- `scripts/changelog-section.sh` — CHANGELOG から該当バージョンの節を取り出す
- `scripts/check-version.sh` — バージョンを読み、CHANGELOG との一致を確かめる
- `CHANGELOG.md` — 変更履歴（各節がリリースノートになる）
