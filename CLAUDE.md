# byplayer/Clipy fork のブランチ方針

@AGENTS.md

このファイルは fork 専用。`fork/customizations` で管理し、本家への PR には含めない。
設計の経緯は `doc/upstream-sync-plan.md` にある。ブランチ運用の記述が食い違うときは、このファイルを優先する。

## リモート

- `clipy`: 本家 Clipy/Clipy。基準ブランチは `clipy/develop`（`master` は使わない）
- `origin`: fork の byplayer/Clipy

## ブランチ

| ブランチ                     | worktree                   | 役割                                                                         |
| ---------------------------- | -------------------------- | ---------------------------------------------------------------------------- |
| `main`                       | `clipy-main`               | 普段使うビルド用の統合ブランチ。直接開発しない                               |
| `feature/fuzzy-menu-search`  | `clipy-fuzzy-menu-search`  | 本家のメニュー検索を fzf 方式のあいまい一致とスコア順にする                  |
| `feature/history-removal`    | `clipy-history-removal`    | メニューで選択中の履歴を「修飾キー + Delete」で削除する                      |
| `feature/wait-until-timeout` | `clipy-wait-until-timeout` | テストの `waitUntil` に 30 秒の制限時間を付ける（本家 PR #868、issue #867）  |
| `fork/customizations`        | `clipy-customizations`     | fork 専用の変更（`CLIPY_FORK`、署名、`install.sh`、このファイル）。PR しない |
| `feature/search-window`      | なし（削除済み）           | **保管用**。旧検索ウィンドウ一式。`main` にマージしない                      |

- `main` = `clipy/develop` + `fork/customizations` + 各 `feature/*`（保管用の `feature/search-window` を除く。以下の「各 `feature/*`」も同じ）
- `feature/search-window` は 2026-12-28 に `main` から外した。新しいメニュー検索で足りると分かるまで残す。その間は更新せず、`clipy/develop` も取り込まない。worktree は削除済みで、必要なら `git worktree add ../clipy-search-window feature/search-window` で作り直す
- 新しい機能は `clipy/develop` から `feature/<name>` を作る。1 機能 = 1 ブランチ = 1 PR とする
- `feature/*` に fork 専用の変更を入れない。`fork/customizations` にも依存させない
- 修正は、その変更を持つブランチにコミットしてから `main` にマージする。`main` だけに修正を残さない
- worktree とブランチの名前に `-delete` を含めない。ビルド中の `lsregister` がセキュリティツールに誤検知され、プロセスを止められたことがある
- 旧 fork はタグ `legacy-main-2026-12-10` として `origin` に保存している。消さない（`legacy-main` ブランチは 2026-12-28 に削除）

## 本家の更新を取り込む手順

rebase ではなく merge で取り込む。

1. `git fetch --all --prune`
2. `fork/customizations` と各 `feature/*` に、それぞれの worktree で `clipy/develop` をマージする
3. 本家のバージョンが上がっていたら、`fork/customizations` で `CLIPY_FORK_VERSION` を `fork.1` に戻し、`CHANGELOG.fork.md` を更新する
4. `main` に `fork/customizations`、各 `feature/*` の順でマージする。`clipy/develop` は `main` に直接マージしない
5. `main` に余分な差分がないか確認する。次のコマンドの出力が `project.pbxproj` だけになる（2 本の feature の追加行がぶつかり、コンフリクトの印が残るため）

   ```bash
   tree=$(git merge-tree --write-tree fork/customizations feature/fuzzy-menu-search | head -1)
   base=$(git commit-tree "$tree" -p fork/customizations -p feature/fuzzy-menu-search -m check)
   tree=$(git merge-tree --write-tree "$base" feature/history-removal | head -1)
   base=$(git commit-tree "$tree" -p "$base" -p feature/history-removal -m check)
   git diff --stat "$(git merge-tree --write-tree "$base" feature/wait-until-timeout | head -1)" main
   ```

6. `main` で `./install.sh` を実行する（lint、テスト、Release ビルド、インストール）
   - 2026-12-28 の時点では、本家のままでも `performRecognizesTextInImage()` と `followsSystemCollationForFullWidthLatinTitles()` が手元で失敗し、`install.sh` が止まる。失敗がこの 2 件だけなら `--skip-test` を付けて実行する
7. 成功したら `main` と取り込み先のブランチを `origin` に push し、`build/`（数 GB）を削除する

コンフリクトの注意点:

- `fork/customizations` のコンフリクトは、`doc/upstream-sync-plan.md` 4.7 のフック一覧を見ながら入れ直す
- `project.pbxproj` は隣り合う行の追加がぶつかるだけのことが多い。その場合は両方残す
- コンフリクトが出なくても、同じコードが二重に入ることがある。手順 5 で見つける

## 本家にマージされたブランチの片付け

1. PR の最終コミットと本家の squash コミットの差分が空で、未 push のコミットもないことを確認する
2. `clipy/develop` を取り込み、`main` では本家側のコードを採用する
3. worktree、ローカルブランチ、`origin` のブランチを削除し、上の表からも消す

片付け済み: `feature/history-export-import`（本家 #825、2026-12-27）
