# Neovim の設計

対象は `.config/nvim/`。

## 原則

- 標準機能を軸にし、足りない部分だけを小さく補う
- 書く設定は、Neovim と plugin の既定値から変えたものだけにする。既定値と同じでも、起動する環境で値が変わるもの（TUI が端末に問い合わせる `background` など）は明示する
- 初期化の順序が読んで分かることを、起動の速さより優先する
- マシン固有の設定は、追跡外の `lua/local.lua` に置く（`init.lua` が最後に読む）

## 構成

- エディタ全体の設定は `lua/config/<関心>.lua`、plugin ごとの設定は `lua/plugins/<name>.lua` に置く。広く使われている starter の配置に合わせ、個人の名前空間を挟まない
- 起動時の設定を `plugin/` に置かない。自動で読まれる順序がファイル名で決まり、`init.lua` の後になるので、読む順序を `init.lua` に書けず、`lua/local.lua` を最後に読めない

## plugin

- plugin の設定は `lua/plugins/<name>.lua` に 1 plugin 1 ファイルで完結させ、読み込むものと順序を `lua/config/pack.lua` の `names` で選ぶ（両者の一致は `scripts/lint/layout` が検査する）
- plugin manager は標準の `vim.pack` を使い、lazy load はしない
- 標準の plugin・provider は、使わないものを無効にする。treesitter の parser は、同梱のものと標準の syntax では足りない言語だけを足す
- markdown のコードフェンスに書く言語は、標準の syntax で足りても parser を足す。treesitter で描画しているバッファに埋め込まれた言語は、parser が無いと標準の syntax に戻らず素のテキストになる。フェンスに書かず標準の syntax で足りる言語（zsh・SQL など）は足さない
- plugin と treesitter の parser は Neovim 自身が導入・更新し、`nvim-pack-lock.json` で固定する。[mise.md](mise.md) の「インストールの入口は `mise bootstrap` だけ」の例外
- どの plugin を使うか、何を自作するか（statusline・[kago.nvim](https://github.com/halkn/kago.nvim)）は好みで決め、この doc の対象外

## keymap

- `<Leader>` にはエディタ全体の操作を、`<LocalLeader>` には今のバッファの言語に関わる操作（LSP・diagnostic）を置く

## LSP

- server の設定は `lsp/<name>.lua` に 1 server 1 ファイルで完結させ（数行の重複は共通化しない）、有効にするものを `lua/config/lsp.lua` の `servers` で選ぶ（両者の一致は `scripts/lint/layout` が検査する）。server 本体をどこで導入するかは [mise.md](mise.md) に従う
- server ごとに決まる調整は、その server の `lsp/<name>.lua` に置く。`lua/config/lsp.lua` は server 名で分岐しない
  - capability の変更は `on_init` に置き、attach の順序に依存させない。例外は全 server に共通する補完の trigger character で、`lua/config/lsp.lua` の LspAttach で足す
- lint と format の正が CLI（プロジェクトの設定を読み、CI でも走るもの）にある言語では、LSP の診断と整形をその代わりにしない。Go は golangci-lint が正で、gopls は補完と定義ジャンプのために使い、staticcheck と保存時の整形を切る

## 検査とテスト

- エディタ上の診断・整形と食い違ったら、`scripts/check` が走らせる `stylua --check` と `emmylua_check --warnings-as-errors` の結果に合わせる
- `.emmyrc.json` で規則ごと外すのは、Neovim の設定の書き方と構造的に合わない規則だけにする
- 既定で hint になる規則のうち、残すと害があるもの（未使用・非推奨など）は `.emmyrc.json` の `severity` で warning に上げる。hint は `--warnings-as-errors` でも検査を落とさない
- テストは `.config/nvim/tests/test_<領域>.lua` に置く。ここが持つのは、設定のつなぎ込みと、組み合わせた状態での代表的な操作だけ。モジュール単体の回帰テストは `kago.nvim` 側に置く

## 決定と理由

- insert mode の `<C-b>` / `<C-f>` / `<C-e>` は `<C-\><C-o>` 経由で動かす。ins-repeat はカーソルキーも再生するので、`<Left>` などを直接 map すると `.` が移動後の入力だけを繰り返さなくなる
- option の値は `vim.o` / `vim.bo` / `vim.wo` で代入し、`vim.opt` は `:append` などの list・map の操作だけに使う。`vim.opt` への代入は Neovim の型注釈と合わず、`emmylua_check` が警告で落ちる
- `.emmyrc.json` では `lua/` を `workspace.library` ではなく `workspaceRoots` に置く。library に入れると自分の設定が外部ライブラリ扱いになり、型エラーを入れても `emmylua_check` が「No issues found」を返す
- `.emmyrc.json` では `strict.requirePath` を有効にし、`moduleMap` で `lua/` より上のパスを落とす。既定の解決は末尾の一致で足りるので、`require('atlas')` が `lua/plugins/atlas.lua` に当たる
- テストの実行には mini.test を使う。busted は luarocks と Lua の環境を別に要し、plenary.nvim は保守が終わっている。入れるのは `tests/run.lua` で、`lua/plugins/` には置かない。版は `nvim-pack-lock.json` で他の plugin と同じに固定する
- テストは mini.test の child process に分けず、設定を読んだ Neovim の中で動かす。確かめるのは組み合わせた状態なので、case ごとに起動し直しても得るものが無い
