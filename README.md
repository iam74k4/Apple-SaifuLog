<img src="docs/images/icon.png" width="96" alt="">

# SaifuLog

**「ランチ 850」と一行送ると記録する、iPhone の家計簿アプリ。**

![platform: iOS 26+](https://img.shields.io/badge/platform-iOS%2026%2B-222226?style=flat-square&logo=apple&logoColor=white)
![language: Swift](https://img.shields.io/badge/language-Swift-F05138?style=flat-square&logo=swift&logoColor=white)
![license: All Rights Reserved](https://img.shields.io/badge/license-All%20Rights%20Reserved-555555?style=flat-square)

![SaifuLog の3つの画面。記録の会話、家計への質問の答え、月のまとめ。中身は架空の記録](docs/images/screen.png)

開発中。App Store では公開していない。

## 機能

- **ひとこと入力**: 送った一行を、金額・日付・カテゴリ・割り勘の負担額に分けて記録する。端末内の AI が読み、使えない iPhone ではキーワード辞書で読む
- **会話で直す**: 「それ日用品」「さっきのを900に直して」「さっきの消して」。直したカテゴリは次から使う
- **家計に質問**: 「今月カフェいくら?」に、アプリが記録から計算した数字で答える
- **レシートの読み取り**: 撮るか写真から選ぶと、品目ごとに仕分ける
- **月の予算と月のまとめ**: 残り、カテゴリ別の内訳、日ごとのカレンダー
- **くり返しの記録とクレジットカード**: 毎月の記録、カードごとの利用額と引き落とし
- **ウィジェット、Siri・ショートカット、リマインダー、アプリのロック**
- **iCloud で同期**（既定はオフ）、**CSV の書き出しと読み込み**

どれも試作の段階で、実機で確かめていないものがある。機能ごとの詳しい動きと状態は [docs/features.md](docs/features.md)。

## 動作要件

- iOS 26 以降の iPhone。iPad では iPhone 版が拡大して動く
- AI による文章の理解は、Apple Intelligence に対応した iPhone（iPhone 15 Pro 以降など）で、設定をオンにしてモデルのダウンロードが済んでいるとき
- レシートを撮るには、カメラへのアクセスの許可

## インストール

App Store で公開予定。それまでは[ソースからビルド](#開発)する（[`LICENSE`](LICENSE) が認める範囲で。再配布や公開は不可）。

## 価格

無料。広告もアプリ内課金も、回数の制限もない。アカウントの登録も要らない。

## プライバシー

- 記録は iPhone の中に保存する。開発者のサーバーはなく、開発者や第三者へは送らない
- 文章やレシートの画像の解析も端末内で行う。レシートの画像は保存しない
- 「iCloud で同期」をオンにしたときだけ、記録と予算を自分の iCloud に保存する。中身は iPhone の中で暗号化してから保存し、Apple の「高度なデータ保護」がオンならエンドツーエンドで暗号化される
- 広告・解析ツール・トラッキングはない

詳しくは [`PRIVACY.md`](PRIVACY.md)。

## 既知の制約

- 画面は縦向きだけ。金額は日本円が前提
- 端末内の AI は読み違えることがある。計算はアプリのコードで行い、記録の直後に取り消せる
- 区切りを入れずに続けて書いた複数件は、分けられないことがある（「ランチ850 弁当500」のように空白か「、」を入れる）
- iCloud の同期はバックアップではない。記録を消すと、同期しているほかの端末からも消える

一覧は [docs/known-limitations.md](docs/known-limitations.md)。

## 開発

Xcode 27 以降と [XcodeGen](https://github.com/yonaskolb/XcodeGen) が必要。

```bash
brew install xcodegen
git clone https://github.com/iam74k4/Apple-SaifuLog.git
cd Apple-SaifuLog
make open    # プロジェクトを生成して Xcode で開く
make ci      # CI と同じ確認を通す
```

コマンドの一覧、実機で動かすときの署名、ブランチの運用は [docs/development.md](docs/development.md)。

## ドキュメント

| 文書 | 中身 |
|---|---|
| [docs/features.md](docs/features.md) | 機能ごとの動きと状態 |
| [docs/how-it-works.md](docs/how-it-works.md) | 読み取りと質問の仕組み、読める書き方 |
| [docs/known-limitations.md](docs/known-limitations.md) | 既知の制約 |
| [docs/development.md](docs/development.md) | ビルド、コマンド、ブランチ運用、App Store の掲載情報 |
| [docs/design.md](docs/design.md) | 設計 |
| [docs/release-flow.md](docs/release-flow.md) | リリースの手順 |
| [docs/support.md](docs/support.md) | サポート（問い合わせ先とよくある質問） |
| [CHANGELOG.md](CHANGELOG.md) | 変更の記録 |

## ライセンス

Copyright © 2026 iam74k4. All Rights Reserved.

App Store で入手した公式ビルド（配信開始後）は、Apple の [Licensed Application End User License Agreement](https://www.apple.com/legal/internet-services/itunes/dev/stdeula/) に従う。ソースコードは参照のために公開している。個人が自分の端末で試すために clone してビルドすることは許可し、再配布・公開・商用での利用は許諾しない。詳細は [`LICENSE`](LICENSE)。

脆弱性やプライバシーに関わる問題は、Issues ではなく非公開の窓口へ（[`SECURITY.md`](SECURITY.md)）。
