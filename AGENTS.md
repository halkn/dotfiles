# Repository Guidelines

個人用 dotfiles。ディレクトリ構成とセットアップは `README.md` にある。

## Verification

- 変更後は `mise run fmt` → `mise run lint`。`lint` は整形チェック・各言語の検査・テストを全て含む。ツールが無ければ、先にユーザーに `mise install` を頼む
- CI は ubuntu の `lint` だけを走らせる。クラウドのセッションで直した変更は macOS で確かめていないので、PR 本文の「範囲外 / 既知の問題」にそう書く

## Conventions

- ユーザーに表示される文字列（hook の拒否メッセージ、lint のメッセージ、mise の task description）は日本語で書く
- sandbox の `denyWrite` で塞いだパス（`.claude/settings.json` の `denyWrite`）は、Bash から書けない。Edit / Write tool で変える。`mise run fmt` がこれらへの書込で失敗したら、`mise run fmt-check` の差分を Edit で当てる
- 塞いだパスを書き換える git の操作のうち、hook が見ない形（`reset --hard`・`rebase`・`stash pop`・`cherry-pick`・alias・引用符や変数を含む引数）は、sandbox 内で途中まで進んで失敗し作業ツリーが新旧混在になるので、ユーザーに `!` で頼む。マージ直後の main への移動は、tree が同じなら `git update-ref refs/heads/main origin/main` の後に `git switch main` で書込なしに行える。tree が違うときは `! git sm` を頼む
- `claude/hooks/` の新しい hook は、Write tool では実行ビットが付かない。chmod をユーザーに `!` で頼み、付いてから `settings.json` で参照する。先に参照すると、hook の欠落チェックで全ての Bash が止まり、`lint` も走らせられない
- commit: 小文字の conventional prefix（`fix:` `add:` `feat:` `refactor:` `docs:`）と短い英語の要約。1 コミットに 1 ツール・1 テーマ
- PR: `gh pr create --body` はテンプレートを適用しないので、本文を書く前に `.github/pull_request_template.md` を読み、その節構成に沿って書く
