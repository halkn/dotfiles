# Neovim の設計

対象は `.config/nvim/`。

## 原則

- 標準機能を軸にし、足りない部分だけを小さく補う
- 書く設定は、Neovim と plugin の既定値から変えたものだけにする。既定値と同じでも、起動する環境で値が変わるもの（TUI が端末に問い合わせる `background` など）は明示する
- 初期化の順序が読んで分かることを、起動の速さより優先する
- マシン固有の設定は、追跡外の `lua/local.lua` に置く（`init.lua` が最後に読む）

## plugin

- plugin manager は標準の `vim.pack` を使い、lazy load はしない
- 標準の plugin・provider は、使わないものを無効にする。treesitter の parser は、同梱のものと標準の syntax では足りない言語だけを足す
- markdown のコードフェンスに書く言語は、標準の syntax で足りても parser を足す。treesitter で描画しているバッファに埋め込まれた言語は、parser が無いと標準の syntax に戻らず素のテキストになる。フェンスに書かず標準の syntax で足りる言語（zsh・SQL など）は足さない
- plugin と treesitter の parser は Neovim 自身が導入・更新し、`nvim-pack-lock.json` で固定する。[mise.md](mise.md) の「インストールの入口は `mise bootstrap` だけ」の例外
- どの plugin を使うか、何を自作するか（statusline・[kago.nvim](https://github.com/halkn/kago.nvim)）は好みで決め、この doc の対象外

## keymap

- `<Leader>` にはエディタ全体の操作を、`<LocalLeader>` には今のバッファの言語に関わる操作（LSP・diagnostic）を置く

## LSP

- server の設定は `lsp/<name>.lua` に 1 server 1 ファイルで完結させ（数行の重複は共通化しない）、有効にするものを `lua/vimrc/lsp.lua` の `servers` で選ぶ（両者の一致は `lint:layout` が検査する）。server 本体をどこで導入するかは [mise.md](mise.md) に従う
- server ごとに決まる調整は、その server の `lsp/<name>.lua` に置く。`lua/vimrc/lsp.lua` は server 名で分岐しない
  - capability の変更は `on_init` に置き、attach の順序に依存させない。例外は全 server に共通する補完の trigger character で、`lua/vimrc/lsp.lua` の LspAttach で足す
- 同じ検査を 2 つの server が報告するときは、言語の toolchain に近い側（Go は gopls）に寄せ、もう片方で外す。プロジェクトが設定を置いて選ぶ linter（golangci-lint）は、その設定があるリポジトリでだけ起動する
- gopls の analyzer の集合は、golangci-lint の `govet`・`staticcheck`・`modernize` が実行できるものに合わせる。エディタで出る指摘と CI で落ちる指摘を一致させるため。golangci-lint に無い gopls 独自の analyzer は残す（コンパイルエラーの quick fix と、CI で代わりを持てない検査）

## 検査とテスト

- エディタ上の診断・整形と食い違ったら、`lint` が走らせる `stylua --check` と `emmylua_check --warnings-as-errors` の結果に合わせる
- `.emmyrc.json` で規則ごと外すのは、Neovim の設定の書き方と構造的に合わない規則だけにする
- テストは `.config/nvim/test/` に置く。ここが持つのは、設定のつなぎ込みと、組み合わせた状態での代表的な操作だけ。モジュール単体の回帰テストは `kago.nvim` 側に置く

## 決定と理由

- `.emmyrc.json` では `lua/` を `workspace.library` ではなく `workspaceRoots` に置く。library に入れると自分の設定が外部ライブラリ扱いになり、型エラーを入れても `emmylua_check` が「No issues found」を返す
