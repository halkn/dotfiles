# mise の設計

対象は `mise.toml`・`mise.workstation.toml`・`.miserc.toml`・`.config/mise/`・`mise-tasks/`・`scripts/`・`tools.json`。

## 原則

- マシンの状態（symlink・ツール・OS パッケージ・ログインシェル）は全て mise の設定に宣言し、`mise bootstrap` で収束させる。同じ状態を手順書やスクリプトに二重に書かない
- 端末のインストールの入口は `mise bootstrap` だけにする。開発リポジトリ（この dotfiles 以外）が宣言するツールだけは、そのリポジトリで `mise install` を実行して入れる
- このリポジトリの検査のツールは mise で入れず、版を固定する。端末一式を入れない環境でも検査でき、端末の更新で検査の結果が変わらないようにするため。PyPI にあるものは `uv.lock`、無いものは `tools.json` に宣言する
- 端末のツールのバージョンを動かす入口は `mise run update` だけにする。`mise run sync` は、マシンを pull した宣言に収束させるだけにする
- OS 固有の処理は必要な箇所に閉じ込め、macOS / WSL の分岐を設定全体に持ち込まない
- mise の役目は、マシンを同じ状態に揃えることと、言語の標準（uv・pnpm・go）で入れられないツールを開発リポジトリごとに入れて検査に使うことの 2 つにする
- mise の新しい機能はマシンを宣言に収束させるのに使うものだけを採る。日々の操作を mise に依存させる機能（自動更新・`[doctor.checks]`・dotfiles の履歴の追跡・lockfile）は採らない。宣言の検査と補完（`mise config explain`・`mise lsp`）は、作用する対象が mise の設定ファイルだけなので採る

## 環境

- 環境の違いは、マシンの状態（リンク・OS パッケージ・ログインシェル・Claude Code 本体）まで管理するかの 1 点だけにする
- 環境ごとに変えるのは `MISE_ENV` の値だけにし、入口のコマンドは揃える。環境の名前で分岐するスクリプトを書かない
- 既定は `workstation` にし、マシンの状態を変えずに mise のツールだけを入れる環境では `MISE_ENV=headless` で外す。逆にすると、手元のマシンで指定を忘れたときに、リンクやパッケージがエラーも出ずに古いまま残る
- 既定の環境はリポジトリ直下の `.miserc.toml` で選ぶ。`.config/mise/` に置くと、`~/.config/mise` のリンクが無いマシンで `mise bootstrap` が何もせずに成功し、リンクを直せない
- `workstation` の構築の検査に macOS の runner は使わない。待ち時間が長く、普段の Mac で同じ宣言を適用しているため
- macOS と WSL は別の環境にしない。違うのはパッケージの名前などの実現の仕方だけなので、項目ごとの `os` で分ける

## ツールの宣言先

- mise で入れるツールはバージョンを固定しない。lockfile の checksum が無いので、既存のリリースの asset が差し替えられると、差し替え後の asset が `minimum_release_age` を通り抜けて入ることは許容する
- ツールは、できるだけ他の依存が無い形で入れる。その上で registry の短縮名を優先し、registry に無いものや依存が増えるものだけ backend を明示する
- mise の宣言は `bootstrap.yml` で確かめ、必須の `lint` は mise に依存させない。端末のツールの取得の失敗で、関係の無い変更まで merge できなくなるのを防ぐため
- npm の配布物は、`npm:@playwright/cli` だけを例外として入れる。同梱の skill が案内する CLI が npm でしか配布されない。ブラウザも `postinstall` で取得し、CLI とバージョンを揃える。macOS に限る理由は [playwright-cli](claude-code.md#playwright-cli) にある
  - `pnpm add -g` はグローバルな node が要り、宣言も残らないので採らない。`pnpm dlx` は実行時に取得するので採らない
- `.config/mise/config.toml` には、どのディレクトリでも使うものと、Go の開発セット（`go`・`gopls`・`golangci-lint`）を置く
  - Go の開発ツールは tool ディレクティブ（`tools.mod`）で管理するのを基本にする。`gopls` と `golangci-lint` は公式が別途インストールするよう勧めているので、`go` 本体とセットで扱う
  - Go の開発セットは macOS に限る。Go の開発を macOS でだけ行うため
- JavaScript の runtime は `bun` だけをグローバルに置く。どのリポジトリからも使う自作の skill が Bun で動くため。`node` は置かず、要るプロジェクトの `devEngines.runtime` から pnpm に入れさせる
  - パッケージは `bun add -g` で入れない。宣言が残らず、`mise bootstrap` で揃わないため
  - Bun の版に依存するリポジトリは、自分の `mise.toml` で版を固定する
- それ以外の formatter・linter と、その結果を決める LSP は、検査に使うリポジトリが宣言する
  - 宣言の無いリポジトリや単独のファイルを開いたときと、リポジトリの外で起動したエディタで開いたときに、診断と整形が効かないことは受け入れる。グローバルに置くと、整形の基準を持たないリポジトリのファイルまで保存時に書き換えるため
  - このリポジトリの `rumdl`・`ryl`・`shuck`・`stylua` は、検査用の宣言のほかに、エディタ用として `mise.toml` にも置く。Neovim が PATH から起動するため。エディタの診断と整形が検査とずれうることは受け入れる。LSP の 3 つは、kago.nvim が `.venv` から起動するようになったら `mise.toml` から消す
  - `rumdl`・`ryl` の設定だけは 2 か所に置く。`.config/` は端末ごとに個別に入れた場合の汎用の既定、直下はこのリポジトリの検査用で、変える理由が違うので、リンクせず、内容も揃えない
- 開発リポジトリ（この dotfiles 以外）のツールは次の順に宣言先を選ぶ
  1. 言語の標準で入れられるなら従う。Python は `pyproject.toml`、TypeScript は `package.json`、Go は `tools.mod`
  1. 言語の標準で入れられないものは `mise.toml` に、版を固定して置く
- 開発リポジトリの `mise.toml` は、できるだけ版の文字列だけで書く。オプションを書くと trust が要り、trust した `mise.toml` に sandbox の中から足された hook は、次に `cd` したときに sandbox の外で動く
- `mise.toml` でツールを宣言する開発リポジトリは、検査も mise の task にしてよい。PATH のツールを直接呼ぶと、mise を activate していないシェルで宣言と違う版が動くため。mise を使わない貢献者が同じコマンドで検査できないことは受け入れる
- shell の alias・関数と環境変数は bash の設定に置く。mise の `[env]` に置くのは、このリポジトリの task が使うものだけにする
- マシン固有のツールは `mise run update` の対象に入るよう `.config/mise/config.local.toml` に置く
- 新しい CLI が設定ディレクトリや認証情報を読むなら、Claude Code の [sandbox](claude-code.md#sandbox-の基準) の設定も足す

## task と検査の入口

- 検査は、必要な依存で 3 つに分ける。検査を動かすためだけに端末一式を入れずに済ませるため
  - 基本検査（引数なし）: 端末の構築も、エディタや herdr の本体も要らないもの。迷ったらここに置く。置き場所を間違えると、依存が無い環境で失敗して気づける
  - 拡張検査（`--all` で基本検査に加わる）: Neovim や herdr など、設定を読む本体を動かすもの
  - 端末構築の検査（`--machine` で選ぶ）: mise を使って mise の宣言を調べるもの
- 分類は `scripts/lint/` の中のディレクトリで表し、一覧をスクリプトに書かない。書き漏れた検査が、走らないまま成功に見えるのを防ぐため
- 検査のツールは `.venv/bin` か `scripts/tools path` のパスで呼ぶ。PATH から探すと、固定した版が無いときに端末の別の版で動いてしまう
- 検査はツールも plugin も取得しない。宣言と揃っていなければ、準備のコマンドを示して落とす。通信できない環境でも結果が変わらないようにするため
- `scripts/tools` は GitHub のリリースにある少数の検査用ツールだけを扱う。複数の版の切り替えや汎用の宣言は足さず、端末の CLI も入れない。それが要るなら mise を使う
- 1 行のコマンドで済む検査は `scripts/lint/` にファイルを足さず、`scripts/check` に直接書く
- `scripts/check` の検査は、待ち時間を減らすため全て同時に走らせる。互いの結果を変えないよう、リポジトリに書き込む検査や、他の検査の後に走る前提の検査は足さない
