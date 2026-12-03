# Repository Guidelines

個人用 dotfiles。ディレクトリ構成とセットアップは `README.md`、設計方針は `docs/` にある。

## Design docs

最初の Edit の前に、触る対象の doc を読む。issue から始めた作業や小さな修正でも省かない。

| 触る対象 | doc |
| --- | --- |
| `mise.toml`・`mise-tasks/`・`.config/mise/`、ツールの追加 | `docs/mise.md` |
| `.zshenv`・`.config/zsh/`・`.config/bash/`・`bin/`・`.config/herdr/`・`test/` | `docs/shell.md` |
| `.config/nvim/` | `docs/neovim.md` |
| `claude/`・`.claude/` | `docs/claude-code.md` |
| 上記以外（`.config/git/`・その他の `.config/*`・`.github/`） | 専用の doc は無い。ファイルにコメントがあればそれに従う。git の `pre-push` hook と `.config/git` は `docs/claude-code.md` の「git / gh の基準」と「sandbox の基準」も読む |

## Verification

- 変更後は `mise run fmt` → `mise run lint`。`lint` は整形チェック・各言語の検査・テストを全て含む
- PR では GitHub Actions が同じ `mise run lint` を ubuntu で走らせる（job `lint`。ruleset `ci` の必須チェック）。macOS は CI で走らせず、Mac の手元の `lint` で確かめる。このリポジトリは主に Mac で直すので、macOS の runner を待つ分に見合わない。クラウドのセッションで直した変更は macOS で確かめていないので、PR 本文の「範囲外 / 既知の問題」にそう書く。job 名を変えるときは `ci` の `context` も同時に直す（古い名前のチェックは pending のまま残り、マージできなくなる）。手元の `lint` は省かない
- CI は lint が使うツールだけを入れる（`.github/workflows/lint.yml` の `LINT_TOOLS`）。`lint` の task が新しいツールを呼ぶようにしたら、同じ変更で `LINT_TOOLS` にも足す
- ツールが無ければ、先にユーザーに `mise install` を頼む
- `mise run sync` / `update` と `mise bootstrap` はユーザーが手で実行する

## Conventions

- 設計判断を足したり変えたりしたら、同じ変更で `docs/` を直す。何をどこに書くかは `docs/README.md` に従う
- コードコメントは英語で書く。識別子やコマンド名と同じ語彙で書けるため。ユーザーに表示される文字列（hook の拒否メッセージ、mise の task description）は日本語で書く
- sandbox の `denyWrite` で塞いだパス（`claude/`・`.config/git` など。一覧は `docs/claude-code.md` の「sandbox の基準」）は、Bash から書けない。Edit / Write tool で変える。`mise run fmt` がこれらへの書込で失敗したら、`mise run fmt-check` の差分を Edit で当てる
- 塞いだパスを書き換える `git switch` / `checkout` / `merge` / `restore` は hook が止め、`!` で頼む 1 行を示す。hook が見ない形（`reset --hard`・`rebase`・`stash pop`・`cherry-pick`・alias・引用符や変数を含む引数）で塞いだパスを書き換えるときも、sandbox 内で途中まで進んで失敗し作業ツリーが新旧混在になるので、ユーザーに `!` で頼む。マージ直後の main への移動は、tree が同じなら `git update-ref refs/heads/main origin/main` の後に `git switch main` で書込なしに行える。tree が違うときは `! git sm`（既定ブランチへの switch・pull・マージ済みブランチの削除）を頼む
- `claude/hooks/` の新しい hook は、Write tool では実行ビットが付かない。chmod をユーザーに `!` で頼み、付いてから `settings.json` で参照する。先に参照すると、hook の欠落チェックで全ての Bash が止まり、`lint` も走らせられない
- macOS には GNU `timeout` が無い。timeout が要る script は `timeout` → `gtimeout` → 直接実行の順にフォールバックする
- commit: 小文字の conventional prefix（`fix:` `add:` `feat:` `refactor:` `docs:`）と短い英語の要約。1 コミットに 1 ツール・1 テーマ（例: `fix: python lsp settings.`）
- PR: 本文は `.github/pull_request_template.md` の節構成に沿って書く。`gh pr create --body` はテンプレートを適用しないので、本文を書く前にテンプレートを読む
- このリポジトリに `CLAUDE.md` / `.claude/CLAUDE.md` / `CLAUDE.local.md` を置かない。どれか 1 つでもあると、Claude Code はこの `AGENTS.md` を読まなくなる
