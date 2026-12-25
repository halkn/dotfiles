# mise の設計

対象は `mise.toml`・`.config/mise/`・`mise-tasks/`・`scripts/`。

## 原則

- マシンの状態（symlink の配置・ツール・OS パッケージ・clone するリポジトリ・ログインシェル）は、全て mise の設定（ツールは `.config/mise/config.toml`、それ以外は `mise.toml`）に宣言し、`mise bootstrap` で収束させる。同じ状態を手順書やスクリプトに二重に書かない。インストールの入口も `mise bootstrap` だけにし、task・`mise exec`・未インストールのコマンドの実行時に自動で入れない
- バージョンを動かす入口は `mise run update` だけにする。`mise run sync` は、pull した宣言に収束させるだけで、バージョンを動かさない
- OS 固有の処理は必要な箇所に閉じ込め、macOS / WSL の分岐を設定全体に持ち込まない
- mise の役目は、macOS / WSL のマシン全体を同じ状態に揃えることだけにする。開発リポジトリには mise の設定を置かず、その版の固定は言語の標準（uv・pnpm・go）に任せる。mise の新しい機能は、上の宣言を収束させるのに使うものだけを採る。日々の操作や開発リポジトリを mise に依存させる機能（自動更新・`[doctor.checks]`・dotfiles の履歴の追跡・lockfile）は採らない。例外として、宣言を書くときの検査と補完（`mise config explain`・`mise lsp`）は採る。作用する対象が mise の設定ファイルだけで、他のリポジトリを mise に依存させないため

## ツールの宣言先

- mise で入れるツールは、全て `.config/mise/config.toml`（全プロジェクトに効く）に宣言し、版を固定しない。`mise.toml` には `[tools]` を置かず、このリポジトリでしか使わないツール（Lua の `stylua`・`emmylua_ls`・`emmylua_check`）もグローバルに置く
- 固定しないことで起きる次の 2 つは許容する
  - `scripts/check` が使うツールの版がマシン間・CI と手元の間でずれ、検査の結果が変わる
  - lockfile の checksum が無いので、既存のリリースの asset が差し替えられると、`minimum_release_age` を通り抜けてそのまま入る
- ツールは、できるだけ他の依存が無い形で入れる（npm・pipx・pypi・node・bun は `scripts/lint/layout` が拒む）。その上で registry の短縮名を優先し、registry に無いものや依存が増えるものだけ backend を明示する
- 例外は次の 2 つだけにする
  - `pypi:playwright`: `html-shot` が使う。単体のバイナリの配布が無く、Python 版は driver と node を同梱するので、node を別に入れずに済む。`npm:likec4` と同じ形（専用の node を付けた `npm:playwright`）には揃えない。driver は同じものでブラウザの取得も別に要るので得るものが無く、`html-shot` のスクリプトを JavaScript に書き直し、そのテストのために CI と手元の PATH に node が要るようになる。hook から `uv tool` で入れると、依存は同じまま、ツールの宣言先と `minimum_release_age` から外れる。ブラウザは mise の対象外なので bootstrap hook と `mise run update` で取得し、Playwright のインストール先に収める
  - `npm:likec4`: npm でしか配布されず、node を使わないプロジェクトの図にも使うので、プロジェクトの依存にせずグローバルに置く。node は mise の `node` オプションで likec4 専用に付け、PATH に出さない。`pnpm add -g` はグローバルな node が要り、宣言も残らない。`pnpm dlx` は実行時に取得するので採らない
- JavaScript は mise で pnpm だけを入れる。node はグローバルに置かず、プロジェクトの `devEngines.runtime` に従って pnpm が入れる。JavaScript / TypeScript はほとんど書かないので、Neovim にその LSP・treesitter の parser を置かない
- LSP・formatter・linter は、その言語の toolchain と同じ場所に置く。Go はグローバルなので `gopls`・`golangci-lint` も `.config/mise/config.toml` に、Python はプロジェクトの環境で固定するので `pyright`・`ruff` は mise で宣言せずそのプロジェクトの環境から起動する
- shell の alias・関数と環境変数は bash の設定に置く。mise の `[env]` は、このリポジトリの task が使うものだけを `mise.toml` に置く。マシン固有の値は追跡外の `*.local` に置き、マシン固有のツールは `mise run update` の対象に入るよう `.config/mise/config.local.toml` に置く
- 新しい CLI が設定ディレクトリや認証情報を読む場合は、Claude Code の sandbox 側の設定も要る（[claude-code.md](claude-code.md)）

## task と検査の入口

- mise の task は、人が sandbox の外で打つマシンの操作（`sync`・`update`）だけにする。リポジトリの整形と検査は `scripts/` に置き（`scripts/fmt`・`scripts/check`）、mise を経由せずに呼ぶ。CI・Claude Code・hook が同じ入口を、mise の trust に頼らずに呼べるようにするため。Claude Code の sandbox で `mise run` が通るのは、このリポジトリの `.claude/settings.json` の env で trust を与えているからで（[claude-code.md](claude-code.md) の「sandbox の基準」）、検査の入口をその回避に依存させない
- `scripts/check` を全ての検査の入口にする。`scripts/lint/` の下のファイルは置くだけで加わり、1 行のコマンドで済む検査は `scripts/check` に直接書く
- `scripts/` の中では、mise をツールとしてだけ呼ぶ（`mise fmt`・`mise config explain`）。task を読み込む操作（`mise run`・`mise tasks validate`）は trust を要するので使わない
- 1 行のコマンドを並べるだけの task は `mise.toml` に書く。分岐・ループ・変数が要るロジックは `mise-tasks/` のファイル task にする
