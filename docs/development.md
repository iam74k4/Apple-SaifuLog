# 開発

## ソースからビルドする

ビルドには **Xcode 27 以降**と、プロジェクトを生成する
[XcodeGen](https://github.com/yonaskolb/XcodeGen) が必要です。

```bash
brew install xcodegen
git clone https://github.com/iam74k4/Apple-SaifuLog.git
cd Apple-SaifuLog
make generate
make open
```

`make generate` が `project.yml` から `SaifuLog.xcodeproj` を作り、`make open` が
Xcode で開きます。スキーム **SaifuLog** とシミュレータを選んで実行してください。
`SaifuLog.xcodeproj` は生成物なので、コミットしません。設定を変えるときは
`project.yml` と `Config/Base.xcconfig` を編集し、`make generate` で作り直します。

| コマンド | 内容 |
|---|---|
| `make generate` | `project.yml` から `SaifuLog.xcodeproj` を生成する |
| `make open` | 生成したプロジェクトを Xcode で開く |
| `make build` | 生成してから、シミュレータ向けに署名なしでビルドする（Apple シリコンの Mac 向けに arm64 だけ。Intel の Mac では `make build SIM_ARCHS=x86_64`） |
| `make test` | 計算や解析を受け持つ `Packages/SaifuLogCore` のテストを実行する |
| `make build-tests` | アプリ側（`SaifuLog/`）のテスト（`SaifuLogTests`）と UI テスト（`SaifuLogUITests`）をビルドする（動かさない） |
| `make test-app` | アプリ側のテストをシミュレータで動かす（保存と読み込みの条件など） |
| `make test-app-ios26` | アプリ側のテストを iOS 26 の版（`IOS26_TEST_OS`、いまは 26.2）のシミュレータでも動かす（無ければ入れ方を示して止まる） |
| `make test-ui` | 画面を操作する UI テスト（`SaifuLogUITests`）をシミュレータで動かす（初回の案内・記録と取り消し・カテゴリ・チャットの操作・質問・直す・削除・月のまとめ（内訳とカレンダー）・設定・書き出し・レシート・アクセシビリティの検査・大きな文字） |
| `make test-ai` | 本物の端末内 AI（Apple Intelligence）の答え方のテストを動かす（読み取り・カテゴリ・チャットの操作・質問。Apple Intelligence をオンにした Mac で。使えなければ失敗する。CI には入れない） |
| `make check-version` | アプリのバージョンと `CHANGELOG.md` の先頭の見出しが一致しているか確かめる |
| `make check-strings` | 画面の文字列の一覧（String Catalog）とコードの文字列が食い違っていないか（足りない・使っていない・英語の訳が無い・`%@` などの数や種類が違う）を確かめる（`make build` の後に） |
| `make ci` | CI（`build`）と同じ 9 種類（`make build`・`make check-strings`・`make test`・`make build-tests`・`make test-app`・`make test-ui`・`make test-app-ios26`・`make check-version`・署名なしの `make archive`）を順に通す |
| `make clean` | ビルドの生成物を消す |

`make test-app` は、入っているシミュレータのうち、いちばん新しい iOS の iPhone を選んで動かします。
機種を決めたいときは `make test-app TEST_DESTINATION='platform=iOS Simulator,name=iPhone 17 Pro'`
のように渡します。Xcode でスキーム **SaifuLog** の Test を実行しても動かせます。
CI と `make ci` は、最新の iOS に加え、iOS 26.2 でもアプリのテストをすべて実行します（`make test-app-ios26`）。
最新の iOS だけでは見つからない SwiftData などの動作の違いも確かめるためです。
`make test-ui` も同じシミュレータを選びます。UI テストはアプリを UI テスト用の状態（メモリの上の記録・キーワード辞書・
決まった日付。Debug のビルドだけ）で開くので、手元の記録や設定には触れません。

iOS 26.2 のシミュレータが無ければ、`./scripts/prepare-simulator.sh 26.2` で入れられます（ランタイムは数 GB）。

シミュレータで AI の機能を試すには、Mac 側でも Apple Intelligence が有効になっている
必要があります。`make test-app` はアプリのテストのうち本物の AI を呼ぶもの（`SaifuLogTests/AIEvaluation/`）を外して動かします。
それは `make test-ai` で、Apple Intelligence をオンにし、モデルを入れ終えた Mac（Apple シリコン、macOS 26 以降）で動かします
（モデルの答えは版や端末で揺れるので、表ごとの割合で確かめます）。

実機で動かすときは、署名のチーム（`DEVELOPMENT_TEAM`）と Bundle ID の接頭辞（`ORG_PREFIX`）を
ご自身のものに置き換えてください。Bundle ID（`com.iam74k4.SaifuLog`）は作者のチームで
登録済みなので、チームだけを替えても自動署名が失敗します。`Config/Secrets.xcconfig` を作って
次の 2 行を書けば、追跡しているファイルを変えずに上書きできます（このファイルは
`.gitignore` 済みです）。

```
DEVELOPMENT_TEAM = <ご自身のチーム ID>
ORG_PREFIX = com.example
```

`ORG_PREFIX` はご自身の逆ドメインなど、ほかと重ならない値にします（Bundle ID は
`<ORG_PREFIX>.SaifuLog` になります）。

アプリは iCloud（CloudKit）とプッシュ通知のエンタイトルメントを持ちます（iCloud で同期のため）。実機に入れるときは、
Xcode の自動署名が、ご自身のチームにその Bundle ID の App ID と CloudKit のコンテナ（`iCloud.<ORG_PREFIX>.SaifuLog`）を
用意します（用意できないときは、Apple Developer の Identifiers で iCloud と Push Notifications をオンにし、コンテナを割り当ててください）。
シミュレータで動かすだけなら要りません。

## ブランチ運用とリリース

- **`main`** は審査に出す版だけ、**`develop`** は統合用です。作業は `develop` から
  ブランチを切り、PR でマージします。コミットは Conventional Commits で書きます
  （詳しくは [`CLAUDE.md`](../CLAUDE.md)）
- PR では CI（`build`）が `make build`・`make check-strings`（String Catalog の整合）・`make test`・`make build-tests`・
  `make test-app`（アプリのテスト）・`make test-ui`（画面を操作する UI テスト）・`make test-app-ios26`（iOS 26 でのアプリのテスト）・
  `make check-version` と、署名なしの `make archive`（提出物と同じ組み立て）を通します。手元では `make ci` で同じ 9 種類を通せます
- `develop` → `main` の PR は **merge commit でマージします**（`main` は merge しか受け付けない
  設定です）。squash すると `develop` と履歴が分かれ、次のリリースから毎回衝突するためです
- **`main` に打つタグ `v<バージョン>` がリリースの合図です。** `make tag` で打つと、App Store Connect への
  アップロードと審査への提出が自動で進み、配信が始まると GitHub Release が自動で作られます（GitHub Release を
  作る定期実行は最初のリリースまで止めていて、最初のタグを打つときに有効に戻します）。
  `main` へのマージだけでは何も走りません
- `main` へ入れる前のビルドは、Actions の release を `develop` から `mode=testflight` で手動実行すると、
  TestFlight の社内テスト専用（審査には出ません）で実機に入れられます。このビルド（と手元の DEBUG のビルド）にだけ、実機での確認に使う
  診断画面が入ります（作者向け。GitHub の Environment の設定が要ります）
- バージョンの正は `Config/Base.xcconfig` の `MARKETING_VERSION` です。`CHANGELOG.md` の
  各バージョンの節は、そのまま App Store のリリースノートになります

手順と一度だけの準備は [`docs/release-flow.md`](release-flow.md) にまとめています。

## App Store の掲載情報

App Store に出す前の掲載情報とスクリーンショットの下書きを [`docs/app-store/`](app-store/README.md) に置いています
（App Store Connect への入力は、作者が中身を確かめてから行います）。

| ファイル | 中身 |
|---|---|
| [`metadata.ja.md`](app-store/metadata.ja.md)・[`metadata.en.md`](app-store/metadata.en.md) | 名前・サブタイトル・プロモーション用テキスト・説明・キーワード・カテゴリ・著作権・URL（日本語と英語。文字数つき） |
| [`review-notes.md`](app-store/review-notes.md) | 審査メモ |
| [`privacy-answers.md`](app-store/privacy-answers.md) | App のプライバシーの回答（データの収集なし）と、機能ごとの根拠 |
| [`age-rating.md`](app-store/age-rating.md) | 年齢制限の回答（4+） |
| `screenshots/ja/`・`screenshots/en/` | 6.9 インチ（1320 × 2868）のスクリーンショットを置く場所。前の画像は、やめた機能が写っていたので消しました。審査に出す前に下のコマンドで撮ります |

サポートのページ（問い合わせ先とよくある質問）は [`docs/support.md`](support.md) です。

スクリーンショットは次のコマンドで撮り直せます。Debug のビルドを撮影用の iPhone 17 Pro Max のシミュレータ（無ければ作ります）に入れ、
状態バーを 9:41 にそろえ、日本語と英語の画面ごとに `docs/app-store/screenshots/<言語>/` へ保存します。

```bash
./scripts/app-store-screenshots.sh
```

画面は、DEBUG のビルドだけに入る撮影用のデモ（`SaifuLog/ScreenshotDemo/`）が、起動引数 `-SaifuLogScreenshotDemo <画面>` を受けて、
メモリの上の架空の記録で開きます（手元の記録には触れず、診断画面のボタンなど開発用の表示も出しません）。App Store へ出すビルドには
入っていないことを `make archive` が確かめます。撮った画像は 1 枚ずつ目で確かめてからコミットします（詳しくは
[`docs/app-store/README.md`](app-store/README.md)）。
