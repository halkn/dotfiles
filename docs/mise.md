# mise の設計

対象は `mise.toml`・`.config/mise/`・`mise-tasks/`・`scripts/`。

## 原則

- マシンの状態（symlink・ツール・OS パッケージ・ログインシェル）は、全て mise の設定に宣言し、`mise bootstrap` で収束させる。同じ状態を手順書やスクリプトに二重に書かない
- インストールの入口は `mise bootstrap` だけにする。task・`mise exec`・未インストールのコマンドの実行時に自動で入れない
- バージョンを動かす入口は `mise run update` だけにする。`mise run sync` は、pull した宣言に収束させるだけにする
- OS 固有の処理は必要な箇所に閉じ込め、macOS / WSL の分岐を設定全体に持ち込まない
- mise の役目は、マシン全体を同じ状態に揃えることだけにする。開発リポジトリには mise の設定を置かず、版の固定は言語の標準（uv・pnpm・go）に任せる
- mise の新しい機能は、宣言を収束させるのに使うものだけを採る。日々の操作や開発リポジトリを mise に依存させる機能（自動更新・`[doctor.checks]`・dotfiles の履歴の追跡・lockfile）は採らない。宣言の検査と補完（`mise config explain`・`mise lsp`）は、作用が mise の設定ファイルに閉じるので採る

## ツールの宣言先

- mise で入れるツールは、このリポジトリでしか使わないものも含めて `.config/mise/config.toml` に宣言し、版を固定しない。次の 2 つは許容する
  - `scripts/check` が使うツールの版がマシン間・CI と手元の間でずれ、検査の結果が変わる
  - lockfile の checksum が無いので、既存のリリースの asset が差し替えられると、`minimum_release_age` を通り抜けて入る
- ツールは、できるだけ他の依存が無い形で入れる。その上で registry の短縮名を優先し、registry に無いものや依存が増えるものだけ backend を明示する
- npm の配布物は、次の 2 つだけを例外にする。node は mise の `node` オプションで専用に付け、PATH に出さない
  - `npm:likec4`: npm でしか配布されず、node を使わないプロジェクトの図にも使う。`pnpm add -g` はグローバルな node が要り、宣言も残らない。`pnpm dlx` は実行時に取得する
  - `npm:@playwright/cli`: 同梱の skill が案内する CLI が npm でしか配布されない。ブラウザも `postinstall` で取得して版を揃える。macOS に限る理由は [playwright-cli](claude-code.md#playwright-cli) にある
- JavaScript は pnpm だけを入れ、node はプロジェクトの `devEngines.runtime` に従って pnpm が入れる。ほとんど書かないので、Neovim にその LSP・treesitter の parser を置かない
- LSP・formatter・linter は、その言語の toolchain と同じ場所に置く。Go はグローバルなので `gopls`・`golangci-lint` も mise に、Python はプロジェクトの環境で固定するので `pyright`・`ruff` もその環境に置く
- shell の alias・関数と環境変数は bash の設定に置き、mise の `[env]` に置くのはこのリポジトリの task が使うものだけにする
- マシン固有の値は追跡外の `*.local` に置く。マシン固有のツールは、`mise run update` の対象に入るよう `.config/mise/config.local.toml` に置く
- 新しい CLI が設定ディレクトリや認証情報を読むなら、Claude Code の [sandbox](claude-code.md#sandbox-の基準) の設定も足す

## task と検査の入口

- mise の task は、人が sandbox の外で打つマシンの操作（`sync`・`update`）だけにする
- リポジトリの整形と検査は `scripts/` に置き、CI・Claude Code・hook が mise の trust に頼らずに呼べるようにする。`scripts/` の中では mise をツールとしてだけ呼び（`mise fmt`・`mise config explain`）、trust を要する `mise run`・`mise tasks validate` は使わない
- `scripts/check` を全ての検査の入口にする。`scripts/lint/` の下のファイルは置くだけで加わり、1 行のコマンドで済む検査は `scripts/check` に直接書く
- 1 行のコマンドを並べるだけの task は `mise.toml` に、分岐・ループ・変数が要るものは `mise-tasks/` に書く
