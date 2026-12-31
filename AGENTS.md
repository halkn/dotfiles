# Repository Guidelines

個人用 dotfiles。ディレクトリ構成とセットアップは `README.md`、設計方針は `docs/` にある。

## Design docs

編集する前に、触る対象の doc のうち、原則の節と、変える設定に関わる節を読む。設定ファイルを読むだけでは、意図して外した選択肢が分からないため。

| 触る対象 | doc |
| --- | --- |
| `mise.toml`・`mise.workstation.toml`・`.miserc.toml`・`mise-tasks/`・`scripts/`・`package.json`・`pyproject.toml`・`.config/mise/`、ツールの追加 | [docs/mise.md](docs/mise.md) |
| `.zshenv`・`.config/zsh/`・`.config/bash/`・`.config/herdr/`・`test/` | [docs/shell.md](docs/shell.md) |
| `.config/nvim/` | [docs/neovim.md](docs/neovim.md) |
| `claude/`・`.claude/` | [docs/claude-code.md](docs/claude-code.md) |
| `.config/git/` と `pre-push` hook | [git / gh の基準](docs/claude-code.md#git--gh-の基準) と [sandbox の基準](docs/claude-code.md#sandbox-の基準) |
| その他の `.config/*`・`.github/` | 専用の doc は無い。選んだ理由を残すときは、該当する doc の節に足すか doc を作る |

設計判断を足したり変えたりしたら、同じ変更で `docs/` を直す。何をどこに書くかは [docs/README.md](docs/README.md) に従う。

## Verification

- 変更したら `scripts/fmt`、`scripts/check` の順に実行する。手元の端末では、続けて `scripts/fmt --machine`、`scripts/check --machine` も実行する
- `node_modules` が無いか古いときは、手元の端末ではユーザーに `! pnpm install --frozen-lockfile` を頼む。クラウドのセッションでは自分で実行する
- `.venv` が無いか古いときは `uv sync --locked --offline` を実行する。手元の端末でキャッシュに無くて失敗したら、ユーザーに `! uv sync --locked` を頼む。クラウドのセッションでは `--offline` を外す
- 他のツールが無いとき、手元の端末ではユーザーに `mise bootstrap` を頼む。クラウドのセッションでは `--machine` を使わず、mise と Neovim の設定の検査は PR の CI の結果で確かめる
- クラウドのセッションで直した変更は macOS で確かめていないので、PR 本文の「範囲外 / 既知の問題」にそう書く

## Conventions

- commit: 小文字の conventional prefix（`fix:` `add:` `feat:` `refactor:` `docs:`）と短い英語の要約。1 コミットに 1 ツール・1 テーマ
- PR: `gh pr create --body` はテンプレートを適用しないので、`.github/pull_request_template.md` を読み、その節構成に沿って書く

## Sandbox

この節は手元の端末の Claude Code だけに当てはまる。`.claude/settings.json` の `denyWrite` に書いたパスは Bash から書けない。

- `denyWrite` のファイルは Edit / Write tool で編集する。`scripts/fmt` が書込で失敗したら、`scripts/fmt --check` の差分を Edit で当てる
- `denyWrite` のパスを変える git の操作のうち、hook が実行前に止めない形（`reset --hard`・`rebase`・`stash pop`・`cherry-pick`・alias・引用符や変数を含む引数）は、途中で失敗して作業ツリーが新旧混在になる。Bash で実行せず、ユーザーに `!` で頼む
- `.config/zsh/.zshrc` は `denyWrite` に無いが、sandbox が同じく Bash から書かせない。このファイルを変える git の操作は `git switch` も含めて hook が止めないので、ユーザーに `!` で頼む
- マージ直後に main へ移るときは、tree が同じなら `git update-ref refs/heads/main origin/main` の後に `git switch main` を実行する。tree が違うなら、ユーザーに `! git sm` を頼む
- `claude/hooks/` に hook を足すときは、chmod をユーザーに `!` で頼み、実行ビットが付いてから `settings.json` で参照する。先に参照すると、hook の欠落チェックで全ての Bash が止まる
