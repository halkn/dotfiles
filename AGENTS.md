# Repository Guidelines

個人用 dotfiles。ディレクトリ構成とセットアップは `README.md`、設計方針は `docs/` にある。

## Design docs

最初の Edit の前に、触る対象の doc を読む。issue から始めた作業や小さな修正でも省かない。

| 触る対象 | doc |
| --- | --- |
| `mise.toml`・`mise-tasks/`・`scripts/`・`.config/mise/`、ツールの追加 | `docs/mise.md` |
| `.zshenv`・`.config/zsh/`・`.config/bash/`・`.config/herdr/`・`test/` | `docs/shell.md` |
| `.config/nvim/` | `docs/neovim.md` |
| `claude/`・`.claude/` | `docs/claude-code.md` |
| 上記以外（`.config/git/`・その他の `.config/*`・`.github/`） | 専用の doc は無い。選んだ理由を残すときは、該当する doc の節に足すか doc を作る（`docs/README.md` の「何をどこに書くか」）。git の `pre-push` hook と `.config/git` は `docs/claude-code.md` の「git / gh の基準」と「sandbox の基準」も読む |

## Verification

- 変更後は `scripts/fmt` → `scripts/check`。`check` は整形チェック・各言語の検査・テスト・`docs/` の機械的に判定できる規則を全て含む。ツールが無ければ、先にユーザーに `mise install` を頼む
- CI は ubuntu で `scripts/check` だけを走らせる。クラウドのセッションで直した変更は macOS で確かめていないので、PR 本文の「範囲外 / 既知の問題」にそう書く
- クラウドのセッションでは、終える前に Stop hook が `scripts/check` を回し、検査の入口と設定（`scripts/check`・`scripts/test`・`scripts/lint/`・`.claude/`・`.github/`）の編集を hook が拒否する。検査が誤っている・必要なものに届かないときは、Bash で書き換えるなどして回避せず、止まった理由を報告する。合否を決めるファイルを回避して変えると、PR の検査が意味を失うため

## Conventions

- 設計判断を足したり変えたりしたら、同じ変更で `docs/` を直す。何をどこに書くかは `docs/README.md` に従う
- ユーザーに表示される文字列（hook の拒否メッセージ、lint のメッセージ、mise の task description）は日本語で書く
- sandbox の `denyWrite` で塞いだパス（`.claude/settings.json` の `denyWrite`）は、Bash から書けない。Edit / Write tool で変える。`scripts/fmt` がこれらへの書込で失敗したら、`scripts/fmt --check` の差分を Edit で当てる
- 塞いだパスを書き換える git の操作のうち、hook が見ない形（`reset --hard`・`rebase`・`stash pop`・`cherry-pick`・alias・引用符や変数を含む引数）は、sandbox 内で途中まで進んで失敗し作業ツリーが新旧混在になるので、ユーザーに `!` で頼む。マージ直後の main への移動は、tree が同じなら `git update-ref refs/heads/main origin/main` の後に `git switch main` で書込なしに行える。tree が違うときは `! git sm` を頼む
- `claude/hooks/` の新しい hook は、Write tool では実行ビットが付かない。chmod をユーザーに `!` で頼み、付いてから `settings.json` で参照する。先に参照すると、hook の欠落チェックで全ての Bash が止まり、`scripts/check` も走らせられない
- commit: 小文字の conventional prefix（`fix:` `add:` `feat:` `refactor:` `docs:`）と短い英語の要約。1 コミットに 1 ツール・1 テーマ
- PR: `gh pr create --body` はテンプレートを適用しないので、本文を書く前に `.github/pull_request_template.md` を読み、その節構成に沿って書く
