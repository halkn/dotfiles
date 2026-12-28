# mise の設計

対象は `mise.toml`・`.config/mise/`・`mise-tasks/`・`scripts/`。

## 原則

- マシンの状態（symlink・ツール・OS パッケージ・ログインシェル）は全て mise の設定に宣言し、`mise bootstrap` で収束させる。同じ状態を手順書やスクリプトに二重に書かない
- インストールの入口は `mise bootstrap` だけにする
  - 例外はクラウドのセッションで、`scripts/cloud-setup` で入れる（[クラウドの環境](#クラウドの環境)）
- バージョンを動かす入口は `mise run update` だけにする。`mise run sync` は、マシンを pull した宣言に収束させるだけにする
- OS 固有の処理は必要な箇所に閉じ込め、macOS / WSL の分岐を設定全体に持ち込まない
- mise の役目はマシン全体を同じ状態に揃えることだけにする。開発リポジトリには mise の設定を置かず、そのバージョンの固定は言語の標準（uv・pnpm・go）に任せる
- mise の新しい機能はマシンを宣言に収束させるのに使うものだけを採る。日々の操作や開発リポジトリを mise に依存させる機能（自動更新・`[doctor.checks]`・dotfiles の履歴の追跡・lockfile）は採らない。宣言の検査と補完（`mise config explain`・`mise lsp`）は、作用する対象が mise の設定ファイルだけなので採る

## ツールの宣言先

- ツールのバージョンを固定しないことで起きる次の 2 つは許容する
  - `scripts/check` が使うツールのバージョンがマシン間・CI と手元の間でずれ、検査の結果が変わる
  - lockfile の checksum が無いので、既存のリリースの asset が差し替えられると、差し替え後の asset が `minimum_release_age` を通り抜けて入る
- ツールは、できるだけ他の依存が無い形で入れる。その上で registry の短縮名を優先し、registry に無いものや依存が増えるものだけ backend を明示する
- npm の配布物は、`npm:@playwright/cli` だけを例外として入れる。同梱の skill が案内する CLI が npm でしか配布されない。ブラウザも `postinstall` で取得し、CLI とバージョンを揃える。macOS に限る理由は [playwright-cli](claude-code.md#playwright-cli) にある
  - `pnpm add -g` はグローバルな node が要り、宣言も残らないので採らない。`pnpm dlx` は実行時に取得するので採らない
- LSP・formatter・linter はその言語の toolchain と同じ場所に置く。Go の toolchain はグローバルなので、`gopls`・`golangci-lint` も mise に置く
- shell の alias・関数と環境変数は bash の設定に置く。mise の `[env]` に置くのは、このリポジトリの task が使うものだけにする
- マシン固有のツールは `mise run update` の対象に入るよう `.config/mise/config.local.toml` に置く
- 新しい CLI が設定ディレクトリや認証情報を読むなら、Claude Code の [sandbox](claude-code.md#sandbox-の基準) の設定も足す

## task と検査の入口

- 1 行のコマンドで済む検査は `scripts/lint/` にファイルを足さず、`scripts/check` に直接書く
- `scripts/check` の検査は、待ち時間を減らすため全て同時に走らせる。互いの結果を変えないよう、リポジトリに書き込む検査や、他の検査の後に走る前提の検査は足さない

## クラウドの環境

Claude Code のクラウドのセッションには、`scripts/cloud-setup` を環境の setup script として渡す。

- mise は使わない。接続していないリポジトリへの GitHub API が拒否され、`latest` を解決できる保証が無いため
- イメージにあるツールはそのまま使う。手元との版の差は許容する。`yq` は手元と別の実装なので、検査では使わない
- 足すのは、agent が整形と検査に使い、PyPI か Go のレジストリから入るものだけにする。対話用のツールと、GitHub のリリースからしか入らないもの（neovim・herdr・emmylua・stylua など）は入れない。それらや mise を使う整形と検査はクラウドでは失敗するので、CI に任せる
- Go のレジストリから入れるものには `minimum_release_age` に当たる待ちが無い。`go install` に指定する手段が無く、公開直後の版が入ることを許容する
- 手元で整形・検査のツールを足す・外すときは、`scripts/cloud-setup` も同じ変更で直す
