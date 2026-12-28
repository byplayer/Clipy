# Clipy fork 本家追従プラン

- 作成日: 2026-12-10
- 対象: byplayer/Clipy（fork）を Clipy/Clipy（本家）`develop` に追従させる
- 現在のブランチ方針と取り込み手順は、リポジトリ直下の `CLAUDE.md` を正とする。このドキュメントは設計の経緯を残すもの

## 進捗

| ステップ                                                      | 状態                                                                                                                                                                        |
| ------------------------------------------------------------- | --------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| 1. 準備（本家の状態でビルドとテストを確認、旧 `main` を保存） | ✅ 完了（2026-12-10）                                                                                                                                                       |
| 2. `fork/customizations`                                      | ✅ 完了（2026-12-10）。Release ワークフローは無効化済み、CI はそのまま                                                                                                      |
| 3. `feature/history-export-import`                            | ✅ 完了（2026-12-10）。実機で旧 fork の履歴 998 件の import を確認。本家にマージされたためブランチは削除済み（2026-12-27）                                                  |
| 4. `feature/search-window`                                    | ✅ 完了（2026-12-10）。4 コミット。実機での確認は未実施                                                                                                                     |
| 5. `main` の作り直し                                          | ✅ 完了（2026-12-10）。`origin/main` を置き換え、ローカルのディレクトリ構成も変更（6.1）                                                                                    |
| 6. 旧データの移行（export/import で行う）                     | ✅ 完了（2026-12-10）。旧データは `~/clipy-legacy-backup-20261210/` に退避                                                                                                  |
| 7. 本家への PR                                                | 進行中。export/import は [#825](https://github.com/Clipy/Clipy/pull/825) で提出し（2026-12-10）、マージ済み。検索ウィンドウの提案は保留（下書きは `doc/pr-drafts/` に残す） |
| 8. 検索ウィンドウから本家のメニュー検索へ切り替え             | ✅ 完了（2026-12-28）。`main` から `feature/search-window` を外し、`feature/fuzzy-menu-search` と `feature/history-removal` に置き換えた（5.4）                             |

## 1. 背景と方針

- fork: `origin` = byplayer/Clipy（`main`）
- 本家: `clipy` = Clipy/Clipy（デフォルトブランチ `develop`。`main` は存在しない）
- 分岐点: `40445fd`（2021-04-10）
  - 調査時点で、`clipy/develop` のみにあるコミットが 161、fork `main` のみにあるコミットが 48
  - 試しにマージした結果（`git merge-tree`）、**79 ファイルでコンフリクト**

両者は同じ近代化作業を別々に実装している。

| 項目            | fork（旧 2.x）                 | 本家 develop                                                    |
| --------------- | ------------------------------ | --------------------------------------------------------------- |
| 依存管理        | CocoaPods → SPM（独自に移行）  | CocoaPods → SPM（#597〜#606）                                   |
| DB              | realm-swift v20                | **Realm を廃止して SQLiteData/GRDB へ移行**（#609, #615, #620） |
| Ruby / fastlane | 削除                           | fastlane match・署名済み DMG の作成で使用                       |
| 設定画面        | 既存の xib を改修              | xib を廃止して SwiftUI で作り直し                               |
| ローカライズ    | Localizable.strings + SwiftGen | String Catalog                                                  |
| テスト          | Quick/Nimble                   | Swift Testing                                                   |

**方針: 本家 `develop` をベースにして、fork 独自機能を機能単位で載せ直す。**
（マージすると衝突解消の作業量が移植とほぼ同じになり、履歴も複雑になるため）

旧 fork は `legacy-main` ブランチと `legacy-main-2026-12-10` タグで origin に保存済み。

## 2. fork 独自機能の一覧（移植対象）

### 機能 1. 検索ウィンドウ（インクリメンタルサーチ UI）

| #   | 機能                                | 内容                                                             | 本家の状況                                  |
| --- | ----------------------------------- | ---------------------------------------------------------------- | ------------------------------------------- |
| 1-1 | 専用ホットキー                      | ショートカット設定で登録し、画面上部中央にパネルを表示           | なし（メニューに検索バーを付ける方式）      |
| 1-2 | インクリメンタルサーチ              | 入力ごとに 50ms デバウンスで再検索。クエリが空なら最新履歴を表示 | メニュー内の検索としてはあり                |
| 1-3 | 履歴とスニペットの横断検索          | 1 つのリストに混ぜてスコア順に表示                               | あり（ただし表示は別セクション）            |
| 1-4 | fzf FuzzyMatchV2 方式のあいまい一致 | 単語境界・連続一致にボーナスを付けるスコアリング                 | **なし**（FTS5 trigram による部分一致のみ） |
| 1-5 | 複数単語クエリ                      | スペース区切りの全語を満たすものだけ残す（AND）                  | あり（部分一致の AND）                      |
| 1-6 | 最大 100 件表示                     |                                                                  | 件数は設定値で制限                          |

旧 fork の関連コミット: a9c7e09, e8b922a, 325fa02, 8eecb5c, e04b929, 137f38d
旧 fork の関連ファイル: `Clipy/Sources/Search/*`, `LICENSE_FZF`, `ClipyTests/{FuzzyMatch,FuzzyMatchScoring,SearchService}Spec.swift`

### 機能 2. 検索結果のプレビュー

- 選択中の項目の全文を、メインパネルの右側に別パネルで表示する（画像・PDF・ファイル名・空のときは出さない）
- 本家の状況: なし
- 旧 fork の関連コミット: 325fa02

### 機能 3. キーボードとマウス操作

| 操作                                               | 動作                                      |
| -------------------------------------------------- | ----------------------------------------- |
| ↑ / ↓（検索欄にカーソルがある状態）                | 結果の選択を移動                          |
| Enter / テンキーの Enter（検索欄でもリストでも可） | 直前に使っていたアプリに戻って貼り付け    |
| シングルクリック / ダブルクリック                  | 貼り付け                                  |
| Tab                                                | 検索欄 ⇔ 結果リストのフォーカスを切り替え |
| Esc / パネル外をクリック                           | 閉じる                                    |

- 本家の状況: メニュー検索に矢印・Enter 操作はあるが、Tab でのフォーカス移動やウィンドウ形式の UI はない
- 旧 fork の関連コミット: bceae2a, acfbff5

### 機能 4. 貼り付け時の履歴並べ替え

- 「貼り付けた履歴を先頭に移動」の設定が ON のとき、検索ウィンドウから貼り付けた項目も先頭へ移動する
- 移植するときは、本家メニューの同じ設定と同じ挙動にそろえる
- 旧 fork の関連コミット: ff989b8

### 機能 5. 検索ウィンドウからの履歴削除

- 結果リストで Delete / Forward Delete を押すと、その履歴を削除する
- 削除後は次の行を選択し、プレビューも更新する
- スニペットは削除対象外（押すとビープ音）
- 本家の状況: なし（メニューから履歴を個別に消す機能も見当たらない）
- 旧 fork の関連コミット: fda74bb

### 機能 6. クリップボード履歴の export/import

- 一般設定のボタンから、履歴を XML（AEXML）で書き出し・読み込みする（本家 PR #200 を移植したもの）
- スニペットのインポート後にも「インポート完了」アラートを表示する
- 本家の状況: #825 で取り込み済み（調査時点ではスニペットの export/import のみ）
- 旧 fork の関連コミット: c62f9ac, 54bdce6
- **旧 fork の XML 形式との互換は必須**: 旧データの移行は export/import で行う（7 章）。新しい import は、旧 fork（2.x）が書き出した XML をそのまま読めること。旧 fork の export 出力をテスト用のフィクスチャとして保存し、テストで確認する

### 機能 7. install.sh

- ローカルで Release ビルドして `/Applications` にインストールする
- アクセシビリティ権限を維持するため、ad-hoc の再署名はしない
- ✅ `fork/customizations` に移植済み

## 3. 移植不要（本家で解決済み）

| 旧 fork のコミット                                                 | 本家の対応                                                                |
| ------------------------------------------------------------------ | ------------------------------------------------------------------------- |
| fbb6f60, a34b41b, 851de1d, 650b795, 1765e3f（SPM 移行・Realm v20） | 本家も SPM に移行済み。Realm 自体を廃止                                   |
| 790f310（非推奨 API の修正）                                       | 本家は大部分を書き直し済み                                                |
| 78632b2（ステータスバーの `variableLength`）                       | 本家も `variableLength`                                                   |
| 6a97a9c（アイドル時 CPU の削減。750µs → 250ms）                    | 本家は 500ms 間隔の Task に変更済み。貼り付け中はポーリングを停止（#810） |
| 495ac6a, 7ce7413, 7cba910（テスト時のスキップ処理）                | `isTesting` ガードで起動処理全体をスキップ                                |
| 2ec3c18, e0925fc, 6684502（CI 修正）                               | 本家は CI を全面的に作り直し済み                                          |

## 4. 運用まわりの決定事項（`fork/customizations`）

| 項目                                     | 決定                                                          | 実装                                                                               |
| ---------------------------------------- | ------------------------------------------------------------- | ---------------------------------------------------------------------------------- |
| fastlane / fastlane match                | fastlane のファイルは**残す**（ローカルビルドには影響しない） | `release.yml` は GitHub の Actions 設定で無効化する（4.2）                         |
| 署名                                     | ad-hoc 署名でビルドする                                       | `Fork.xcconfig` で上書きする（4.2）                                                |
| Sparkle の自動更新                       | **無効化**                                                    | コンパイル条件 `CLIPY_FORK` で no-op の実装に差し替える（4.3）                     |
| バージョン体系                           | **本家の番号 + fork の番号**（例: `1.4.1+fork.1`）            | 本家のバージョン行は触らず、fork の番号は xcconfig で持つ（4.4）                   |
| CHANGELOG                                | 本家とは別に **fork 専用の CHANGELOG** を持つ                 | `CHANGELOG.fork.md`（4.5）                                                         |
| Firebase（クラッシュレポートと利用ログ） | **無効化**                                                    | コンパイル条件 `CLIPY_FORK` で no-op の実装に差し替え、設定の「診断」を隠す（4.6） |

### 4.1 共通方針: 本家ファイルへの変更を最小にする

本家を今後マージするときにコンフリクトしないよう、次のルールで実装する。

1. fork 専用の設定やドキュメントは、本家に存在しない新規ファイルに置く（`Configurations/Fork.xcconfig`、`CHANGELOG.fork.md`、`install.sh`、`doc/`）
2. 本家ファイルを変更するときは、数行の「フック」だけにする。触った場所は 4.7 の一覧で管理する
3. 切り替えはコンパイル条件 **`CLIPY_FORK`** で行い、`#if CLIPY_FORK` で囲む
4. `project.pbxproj` は触らない。`Clipy/Sources` は Xcode の同期フォルダではなく、新規の Swift ファイルを置くと pbxproj の変更が必要になる。そのため、fork 用の Swift コードは既存ファイルの**末尾**に `#if CLIPY_FORK` ブロックとして追記する

### 4.2 署名と workflow

本家の `Configurations/CodeSigning.xcconfig` は、本家メンテナーの Team ID と fastlane match のプロファイルを指定している。そのままではビルドが署名で失敗する。

- `Configurations/Clipy.xcconfig` の末尾に `#include? "Configurations/Fork.xcconfig"` を追加した（`#include?` はファイルがなくてもエラーにならない書き方）
- `Configurations/Fork.xcconfig` の中身:
  - `#include "Configurations/CodeSigning-AdHoc.xcconfig"`
  - `SWIFT_ACTIVE_COMPILATION_CONDITIONS = $(inherited) CLIPY_FORK`
  - `CLIPY_FORK_VERSION = fork.1`
- **fastlane match とは**: 署名用の証明書とプロビジョニングプロファイルを暗号化して Git リポジトリなどに保管し、チームや CI で共有するツール。本家はこれで Developer ID 署名・公証済みの DMG を作っている。本家メンテナーの証明書が前提なので、fork では使えない
- **workflow は削除しない**。不要なものは GitHub の Actions 設定で無効化する（ファイルを触らないので、本家とのコンフリクトが起きない）
  - `Release`（`release.yml`）: タグ `[0-9]+.[0-9]+.[0-9]+` の push で動き、secrets がないので失敗する。fork のタグは `1.4.1+fork.1` 形式なので一致しないが、念のため無効化する
  - `CI`（`CI.yml`）: すべての pull_request で `runs-on: xcode-27`（本家専用のランナー）を使う。fork 内で PR を作るとジョブが待ち状態のまま進まなくなるが、fork 内では PR を作らないので**無効化しない**（下の決定を参照）
  - 手順: GitHub のリポジトリの Actions → 対象のワークフロー → 「Disable workflow」
- 本家の `CI` はそのまま残す（2026-12-10 決定）。`runs-on: xcode-27` は本家専用のランナーで、push の対象も `develop` / `master` だけなので、fork の `main` では動かない。fork 用の CI（`fork-ci.yml`）も作らず、テストは `install.sh` で手元で回す
- 本家の `Release` はタグの push で動き、本家の secrets が必要なので fork では不要。2026-12-10 に `gh workflow disable` で無効にした
- ad-hoc 署名だと、macOS はアプリをビルドの中身のハッシュ（cdhash）で見分けるので、ビルドし直すたびにアクセシビリティの許可が外れる。設定画面のスイッチを ON にしても古いビルドの項目なので効かず、項目を削除して追加し直す必要がある
  - 対策として、git 管理外の `Configurations/Fork.local.xcconfig` に自分の証明書を指定できるようにした（2026-12-10）。`Fork.xcconfig` の末尾で `#include?` しているので、ファイルがなければ ad-hoc のまま
  - 書き方は `Configurations/Fork.local.xcconfig.example` を参照。Apple Development 証明書（無料の Apple ID でも作れる）と、証明書の OU にあるチーム ID を書く
  - 証明書で署名すると、macOS は証明書とアプリの ID で見分けるので、ビルドし直しても許可が引き継がれる

### 4.3 Sparkle の無効化

**Sparkle とは**: macOS アプリでよく使われる自動アップデート用のライブラリ。`Info.plist` の `SUFeedURL`（更新フィード = appcast.xml）を定期的に読み、新しいバージョンがあれば DMG をダウンロードしてアプリ自身を置き換える。本家のフィードを見たままだと、本家が新しいバージョンを出したときに **fork 独自機能のない本家版に置き換わってしまう**。

本家の `Clipy/Sources/Dependencies/Sparkle.swift` は、swift-dependencies の `@DependencyClient` で作られている。そのため `liveValue` を差し替えるだけで、`AppDelegate` や設定画面を触らずに無効化できる。

- `liveValue` を `#if CLIPY_FORK return .forkDisabled #else ...（本家のコード）... #endif` の形にした（先頭 3 行 + 末尾 1 行のフック。`return` の後のコードが到達不能だという警告を避けるため `#else` を使う）
- ファイル末尾に `#if CLIPY_FORK` ブロックで `Sparkle.forkDisabled`（すべて no-op、`canCheckForUpdates = false`）を追加した
- `SPUStandardUpdaterController` を生成しないので、更新フィードには一切アクセスしない
- `Info.plist` の `SUFeedURL` / `SUPublicEDKey` は触らない
- 設定画面の「アップデート」ペインは残るが、「今すぐ確認」ボタンは無効になる。ペインごと隠したい場合は、`SettingsPane.swift` に `#if CLIPY_FORK` のフィルタを足す（任意）

### 4.4 バージョン体系

- 形式: **`<本家のバージョン>+fork.<連番>`**（例: `1.4.1+fork.1`）
  - SemVer の「ビルドメタデータ」の書き方。本家のバージョンが上がったら連番を 1 に戻す
- `CFBundleShortVersionString` / `CFBundleVersion` は本家の値のまま変更しない（本家がリリースのたびに書き換える行なので、触ると毎回コンフリクトする）
- fork の番号は `Fork.xcconfig` の `CLIPY_FORK_VERSION` で管理し、`Info.plist` の末尾に追加した `ClipyForkVersion = $(CLIPY_FORK_VERSION)` で展開する
- `Bundle.appVersion` が `#if CLIPY_FORK` で `Bundle.forkAppVersion`（`1.4.1+fork.1`）を返すようにした。設定画面のアップデートペインに `v1.4.1+fork.1` と表示される
- git のタグも同じ形式にする（`1.4.1+fork.1`）
- Sparkle は無効化しているので、バージョンの大小比較は気にしなくてよい

### 4.5 CHANGELOG

- 本家には CHANGELOG ファイルがない（GitHub Releases で管理している）。fork 専用の `CHANGELOG.fork.md` を作成した
- 各エントリに「ベースにした本家のバージョンとコミット」を書く
- 旧 fork の `CHANGELOG.md`（2.x 系の履歴）は、`CHANGELOG.fork.md` の末尾に「Legacy」として移した

### 4.6 Firebase の無効化

- 本家の `Firebase.configure()` は、`GoogleService-Info.plist` がなければ何もしない（`Clipy/GoogleService/` に置く想定で、`.gitignore` 済み）。Crashlytics のアップロードも、ビルドスクリプト内でこのファイルがなければスキップされる
- それに加えて、**クラッシュレポートと利用ログを確実に送らないよう、Sparkle と同じ方式で無効化する**（2026-12-10 に追加）
  - `Firebase.swift` の `liveValue` を `#if CLIPY_FORK` で `forkDisabled`（何もしない実装）に差し替える。`GoogleService-Info.plist` が紛れ込んでも送信しない
  - 設定の一般タブにある「診断」（クラッシュレポートと利用ログの送信スイッチ）は、効果がないので fork では表示しない

### 4.7 本家ファイルへのフック一覧

本家をマージしてコンフリクトしたときは、この一覧のフックだけを入れ直せばよい。

| ファイル                                           | 変更内容                                                                                                                                    | 目的                                           |
| -------------------------------------------------- | ------------------------------------------------------------------------------------------------------------------------------------------- | ---------------------------------------------- |
| `Configurations/Clipy.xcconfig`                    | 末尾に `#include? "Configurations/Fork.xcconfig"`                                                                                           | fork の設定を読み込む                          |
| `.gitignore`                                       | 末尾に `Configurations/Fork.local.xcconfig`                                                                                                 | 手元だけの署名設定をコミットしない             |
| `Clipy/Sources/Dependencies/Sparkle.swift`         | `liveValue` を `#if CLIPY_FORK` で切り替え + 末尾に `forkDisabled`                                                                          | 自動更新を無効化する                           |
| `Clipy/Supporting Files/Info.plist`                | 末尾に `ClipyForkVersion` キー                                                                                                              | fork のバージョンを持たせる                    |
| `Clipy/Sources/Extensions/BundleExtensions.swift`  | `appVersion` を `#if CLIPY_FORK` で切り替え + 末尾に `forkAppVersion`                                                                       | バージョンを表示する                           |
| `Clipy/Sources/Dependencies/Firebase.swift`        | `liveValue` を `#if CLIPY_FORK` で切り替え + 末尾に `forkDisabled`                                                                          | クラッシュレポートと利用ログの送信を無効化する |
| `Clipy/Sources/Settings/GeneralSettingsView.swift` | 「診断」セクションを `#if !CLIPY_FORK` で囲む、直前のセクションの `bottomDivider` を `Self.showsDiagnostics` に + 末尾に `showsDiagnostics` | 効果のない送信スイッチを隠す                   |

（任意で追加するもの: `SettingsPane.swift` でアップデートペインを隠す）

## 5. ブランチ構成

> この章は当初の計画。検索ウィンドウは 2026-12-28 に `main` から外した（5.4）。現在の構成は `CLAUDE.md` を参照。

**ユーザーから見て 1 つの機能になる単位でブランチを作り、それぞれ単独で本家に PR を送れるようにする。** fork 専用のカスタマイズは、それらとは別のブランチに分ける。

```text
clipy/develop ─┬─ feature/search-window … 機能 1〜5（検索ウィンドウ一式。1 本の PR）
               └─ fork/customizations   … fork 専用（4 章の内容 + install.sh）。PR しない

main = clipy/develop + 上のすべてのブランチを merge した統合ブランチ（普段使うビルドはここから作る）
```

| ブランチ                | ベース          | 中身                                                                                                                                                                   | PR                |
| ----------------------- | --------------- | ---------------------------------------------------------------------------------------------------------------------------------------------------------------------- | ----------------- |
| `feature/search-window` | `clipy/develop` | 検索ウィンドウ一式: 専用ホットキーと設定、インクリメンタルサーチ、fzf 方式のあいまい一致、プレビュー、キーボードとマウス操作、貼り付け時の並べ替え、結果からの履歴削除 | 本家に PR（1 本） |
| `fork/customizations`   | `clipy/develop` | 4 章の内容、`install.sh`、このドキュメント                                                                                                                             | PR しない         |
| `main`                  | —               | 上のすべてを merge した統合ブランチ                                                                                                                                    | —                 |

機能 6 の `feature/history-export-import` は、本家に #825 としてマージされたので削除した（2026-12-27）。

- 検索ウィンドウは、ユーザー体験としては 1 つの機能なので **1 ブランチ・1 PR** にする
  - 規模の見込みは 2,000 行前後（テスト込み）。本家の #796（+1,795）や #785（+1,387）と同程度なので、大きすぎることはない
- ただし、**コミットは機能ごとに分ける**。レビューしやすくするためと、本家に分割を求められたときに `cherry-pick` で切り出せるようにするため:
  1. 検索ウィンドウ本体（ホットキーと設定、インクリメンタルサーチ、横断表示、キーボードとマウス操作、貼り付け時の並べ替え）
  2. プレビューパネル
  3. fzf FuzzyMatchV2 方式のあいまい一致とスコア順の並び（`LICENSE_FZF` を含む）
  4. 検索結果からの履歴削除
  - 各コミットの時点でビルドとテストが通るようにする

### 5.1 ルール

- **feature ブランチは `fork/customizations` に依存させない**
  - `CLIPY_FORK`、`CHANGELOG.fork.md`、fork のバージョン表記を feature ブランチに入れない
  - 本家の README の手順（`CodeSigning.xcconfig` の ad-hoc 用 include のコメントを外す）でローカルビルドする。この変更はコミットしない
- feature ブランチは**本家の規約に合わせる**
  - `AGENTS.md`、`PRIVACY.md`、インターフェース・プライバシーのガイドライン（#818）を読んでから実装する
    - 標準の macOS コントロールと操作を優先する
    - クリップボードやスニペットの内容を analytics やクラッシュレポートに含めない
  - Swift Testing、String Catalog（`.xcstrings`）、SwiftLint、swift-dependencies の `@DependencyClient` パターンに従う
  - コミットメッセージは本家の形式（英語、`Add ...` / `Fix ...`）に合わせる。gitmoji は使わない
  - 本家がサポートしている全言語の文言を用意する（翻訳できない言語は英語のままでよいか、本家の方針を確認する）
- fzf のアルゴリズムを移植した部分は MIT ライセンスなので、`LICENSE_FZF` を同梱し、該当ファイルの冒頭にも出典を明記する
- `main` へは **merge** で取り込む
- 各ブランチは、単独でビルド・テスト・SwiftLint が通る状態を保つ

### 5.2 本家の更新を取り込む手順

`CLAUDE.md` の「本家の更新を取り込む手順」に従う。当初は各ブランチを rebase する計画だったが、merge で取り込む運用に変えた。

### 5.3 検索 UI の実装方式: 独立した検索ウィンドウ（決定）

本家の `AlternativeMenu` 検索（#796）を拡張する案は、メニューの制約でプレビュー・Tab 操作・削除が作りにくいため採用しない。**旧 fork と同じく、専用ホットキーで開く独立した検索ウィンドウとして実装する。**

- 本家のメニュー検索と機能が重なるので、PR の説明では違いをはっきり書く
  - 独立ウィンドウなのでプレビューを出せる
  - fzf 方式のあいまい一致とスコア順の並び
  - キーボードだけで完結する操作（Tab、Enter、Delete）
  - 結果からそのまま履歴を削除できる
- 本家に受け入れてもらいやすくするための工夫:
  - **デフォルトは無効**にする（ホットキー未設定なら何も起きない）。既存ユーザーの挙動を変えない
  - 検索ロジックは本家の `PasteboardHistoryRepository` / `SnippetRepository` を使い、独自のデータアクセスを持ち込まない
  - UI は本家の新しいコードに合わせる（SwiftUI か AppKit かは、本家の設定画面やメニューの実装方針を見て決める）
- PR は 1 本で出す。事前に本家へ issue（または Discussion）で提案し、方向性と「1 本でよいか、分けたほうがよいか」を確認する。分割を求められたら 5 章のコミット単位で切り出す
- 本家に受け入れられなかった場合でも、ブランチは fork の `main` にマージして使い続ける

### 5.4 本家のメニュー検索への切り替え（2026-12-28 決定）

5.3 の決定を変更し、独自の検索ウィンドウをやめて、本家のメニュー検索を拡張する。独自の UI を持たないほうが、本家との差分が小さく、追従しやすいため。

| ブランチ                    | 内容                                                                                                                                                                                                 |
| --------------------------- | ---------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| `feature/fuzzy-menu-search` | 検索処理だけを差し替える。`FuzzyMatch` を検索ウィンドウから移し、履歴とスニペットを合わせたスコア上位 15 件を選ぶ。あいまい一致で拾えないもの（1000 文字より後ろの一致など）は、本家の全文検索で補う |
| `feature/history-removal`   | 選択中の履歴を「修飾キー + Delete」で削除する。既定は ⌘ で、ベータ設定で変更できる。検索欄に常にフォーカスがあるため、単独の Delete は文字の削除に使う                                               |

- なくなった機能: プレビュー、専用ホットキー、最大 100 件の表示、履歴とスニペットを混ぜた並び
- 削除が使えるのは検索欄付きのメニューだけ。メニューバーのアイコンから開くメニューは `NSMenu` なので対象外
- `feature/search-window` のブランチと worktree は、新しい検索で足りると分かるまで残す。その間は更新しない。消した後も、コミットは `main` の履歴に残る（最終コミットは `e99cc51`）

## 6. 作業ステップ

1. ✅ **準備**
   1. `git fetch clipy`（`develop` @ `c4b13a7`）
   2. 本家の状態で、ad-hoc 署名に切り替えてビルドとテストが通ることを確認した（Xcode 27.2）
   3. 旧 `main` を `legacy-main` ブランチと `legacy-main-2026-12-10` タグとして origin に push した
2. ✅ **`fork/customizations`**（`clipy/develop` から作成）
   1. `Fork.xcconfig` とフックを追加（4.2）
   2. Sparkle を無効化（4.3）
   3. fork のバージョンを追加（4.4）
   4. `CHANGELOG.fork.md` を作成（4.5）
   5. Firebase（クラッシュレポートと利用ログ）を `CLIPY_FORK` で無効化し、設定の「診断」を隠す（4.6）
   6. `install.sh` を移植
   7. `CI` はそのまま残し、`fork-ci.yml` も作らないことにした（4.2）。`Release`（Build DMG and Create Draft Release）は `gh workflow disable` で無効にした（2026-12-10）
   8. 未実施: `install.sh` でインストールし、アップデートペインの表示（`v1.4.1+fork.1`、「今すぐ確認」が無効）を実機で確認する
3. ✅ **`feature/history-export-import`**（`clipy/develop` から作成）
   1. 本家の SQLiteData の履歴モデルで export/import を実装する（データ層に慣れる目的も兼ねる）
   2. 旧 fork（2.x）の export 出力をテスト用フィクスチャにして、読み込めることをテストする
   3. 新しい設定画面に組み込み、文言を String Catalog に追加する
4. ✅ **`feature/search-window`**（`clipy/develop` から作成。コミットは 5 章の 4 単位に分ける）
   1. （任意）本家に issue で「独立した検索ウィンドウ」を提案し、反応と PR の分け方を確認する
   2. コミット 1（本体）: `SearchService` を本家の `PasteboardHistoryRepository` / `SnippetRepository` で実装し、検索ウィンドウ・キーボードとマウス操作・貼り付け時の並べ替えを作る。ホットキー設定を本家の新しい設定画面に追加する（デフォルトは未設定）。文言を String Catalog に追加する
   3. コミット 2（プレビュー）: プレビューパネル
   4. コミット 3（あいまい一致）: `FuzzyMatch.swift` とテストを Swift Testing へ移し、検索結果の並び替えに使う。`LICENSE_FZF` を追加する
   5. コミット 4（削除）: 検索結果からの履歴削除と、そのテスト
5. ✅ **`main` の作り直し**: `clipy/develop` を起点にして 2〜4 のブランチをすべてマージし、`origin/main` を置き換えた（`ab1127e` → force push）
   - マージ時の衝突は `project.pbxproj` だけ（両ブランチのファイル追加のみなので両方を残した）
   - `install.sh` の lint を「本家から変えた Swift ファイルだけを `--strict` で検査」に変更した。本家の既存コードに SwiftLint の違反があり、全体を検査すると必ず失敗するため
6. ✅ **旧データの移行（export/import で行う）**
   1. 旧 fork（2.x）で、クリップボード履歴とスニペットを export する
   2. 旧 fork の Realm データを退避する（`~/Library/Application Support/com.clipy-app.Clipy/` 配下）。本家の自動移行処理が Realm v20 のファイルを読もうとして失敗したり、中途半端に取り込んだりしないようにするため
   3. 新しい `main` のビルドを起動し、空の状態から履歴とスニペットを import する
   - 実施時に、約 1,000 件の import でアプリが固まる問題が見つかった。1 件ずつ保存していたため、変更通知のたびにメニューを作り直していた。1 回の書き込みでまとめて保存するように直した（`feature/history-export-import`）
7. **本家への PR**（いずれも本家の `develop` 向け。互いに独立しているので順番は自由）
   1. ✅ `feature/history-export-import`（#825 でマージ済み）
   2. `feature/search-window`（保留。5.4 を参照）

### 6.1 ローカルのディレクトリ構成

ほかのリポジトリと同じく、`~/projects/private/mine/clipy` はソースを置かないフォルダにして、worktree を並べる。

```text
~/projects/private/mine/clipy/
├── clipy-main/                [main]（.git 本体）
├── clipy-upstream/            [fork/customizations]
├── clipy-fuzzy-menu-search/   [feature/fuzzy-menu-search]
├── clipy-history-removal/     [feature/history-removal]
└── clipy-search-window/       [feature/search-window]（保管用）
```

- worktree を追加するときは `git -C clipy-main worktree add ../clipy-<name> <branch>` とする
- フォルダを動かしたときは `git -C clipy-main worktree repair <各 worktree のパス>` でつながりを直す

## 7. 注意点

- **旧データの移行は考慮しない（export/import で対応する）**: 本家の Realm → SQLiteData 自動移行処理（realm-swift 10.7.2 で読む）は、旧 fork の Realm v20 のファイルを読めない可能性が高い。ただし対応はしない。手順 6 のとおり、旧 fork で export → Realm データを退避 → 新しいビルドで import する
  - 前提として、機能 6 の import が旧 fork の XML を読めること。スニペットは本家の既存のスニペット import で読めることを確認する
  - 退避し忘れて本家の自動移行処理が失敗しても、アプリが起動できることだけは確認しておく（起動しない場合は手順 6-2 を必須の手順として README に書く）
- ローカライズは String Catalog（`.xcstrings`）に統一されているので、旧 fork で追加した文言（ja を含む 5 言語）を移し替える
- 本家の追従を続けるなら、今後は `clipy/develop` を定期的に取り込む（5.2）
