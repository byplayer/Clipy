# byplayer/Clipy fork のブランチ方針

@AGENTS.md

このファイルは fork 専用。`fork/customizations` で管理し、本家への PR には含めない。
設計の経緯は `doc/upstream-sync-plan.md` にある。ブランチ運用の記述が食い違うときは、このファイルを優先する。

## リモート

- `clipy`: 本家 Clipy/Clipy。基準ブランチは `clipy/develop`（`master` は使わない）
- `origin`: fork の byplayer/Clipy

## ブランチ

| ブランチ                | worktree              | 役割                                                                         |
| ----------------------- | --------------------- | ---------------------------------------------------------------------------- |
| `main`                  | `clipy-main`          | 普段使うビルド用の統合ブランチ。直接開発しない                               |
| `feature/search-window` | `clipy-search-window` | 検索ウィンドウ一式。本家に PR できる状態を保つ                               |
| `fork/customizations`   | `clipy-upstream`      | fork 専用の変更（`CLIPY_FORK`、署名、`install.sh`、このファイル）。PR しない |

- `main` = `clipy/develop` + `fork/customizations` + 各 `feature/*`
- 新しい機能は `clipy/develop` から `feature/<name>` を作る。1 機能 = 1 ブランチ = 1 PR とする
- `feature/*` に fork 専用の変更を入れない。`fork/customizations` にも依存させない
- 修正は、その変更を持つブランチにコミットしてから `main` にマージする。`main` だけに修正を残さない
- `origin/legacy-main` は旧 fork の保存用。更新しない

## 本家の更新を取り込む手順

rebase ではなく merge で取り込む。

1. `git fetch --all --prune`
2. `fork/customizations` と各 `feature/*` に、それぞれの worktree で `clipy/develop` をマージする
3. 本家のバージョンが上がっていたら、`fork/customizations` で `CLIPY_FORK_VERSION` を `fork.1` に戻し、`CHANGELOG.fork.md` を更新する
4. `main` に `fork/customizations`、各 `feature/*` の順でマージする。`clipy/develop` は `main` に直接マージしない
5. `main` に余分な差分がないか確認する。feature が 1 本なら、次のコマンドの出力が空になる

   ```bash
   git diff --stat "$(git merge-tree --write-tree fork/customizations feature/search-window)" main
   ```

6. `main` で `./install.sh` を実行する（lint、テスト、Release ビルド、インストール）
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
