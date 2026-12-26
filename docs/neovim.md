# Neovim の設計

対象は `.config/nvim/`。

## 原則

- 標準機能を軸にし、足りない部分だけを小さく補う
- 書く設定は Neovim と plugin の既定値から変えたものだけにする。既定値と同じでも、起動する環境で値が変わるもの（TUI が端末に問い合わせる `background` など）は明示する
- 初期化の順序が読んで分かることを、起動の速さより優先する
- マシン固有の設定は追跡外の `lua/local.lua` に置く（`init.lua` が最後に読む）

## 構成

- エディタ全体の設定は `lua/config/<関心>.lua`、plugin ごとの設定は `lua/plugins/<name>.lua` に置く。広く使われている starter の配置に合わせ、個人の名前空間を挟まない
- 起動時の設定を `plugin/` に置かない。`plugin/` のファイルは読まれる順序がファイル名で決まり、その順序を `init.lua` に書けなくなるため

## plugin

- plugin の設定は 1 plugin 1 ファイルで完結させ、読み込むものと順序を `lua/config/pack.lua` の `names` で選ぶ
- plugin manager は標準の `vim.pack` を使い、lazy load はしない
- 標準の plugin・provider は使わないものを無効にする
- treesitter の parser は、同梱のものと標準の syntax では足りない言語と、markdown のコードフェンスに書く言語だけを足す。フェンスの中のコードは、parser が無いと標準の syntax に戻らず素のテキストになる
- plugin と parser は Neovim 自身が導入・更新し、`nvim-pack-lock.json` で固定する。これは「インストールの入口は `mise bootstrap` だけ」（[mise.md](mise.md#原則)）の例外になる
- どの plugin を使うか、何を自作するか（statusline・[kago.nvim](https://github.com/halkn/kago.nvim)）は好みで決め、この doc の対象外にする

## keymap

- `<Leader>` にはエディタ全体の操作を、`<LocalLeader>` には今のバッファの言語に関わる操作（LSP・diagnostic）を置く

## LSP

- server の設定は 1 server 1 ファイル（`lsp/<name>.lua`）で完結させ、数行の重複は共通化しない。有効にする server は `lua/config/lsp.lua` の `servers` で選び、server 名での分岐はそこに書かない。server 本体の導入先は [mise.md](mise.md#ツールの宣言先) に従う
- capability の変更は `on_init` に置き、attach の順序に依存させない。例外は全 server に共通する補完の trigger character で、`lua/config/lsp.lua` の LspAttach で足す
- lint と format の基準が CLI（プロジェクトの設定を読み、CI でも走るもの）にある言語では、LSP の診断と整形をその代わりにしない。Go の基準は golangci-lint なので、gopls は補完と定義ジャンプのために使い、gopls の staticcheck と保存時の整形を切る

## 検査とテスト

- エディタ上の診断・整形が `scripts/check` の結果と食い違ったら、`scripts/check` に合わせる
- `.emmyrc.json` で規則ごと外すのは、Neovim の設定の書き方と構造的に合わない規則だけにする
- 既定で hint になる規則のうち、残すと害があるもの（未使用・非推奨など）は warning に上げる。hint のままでは検査が落ちない
- テストは `.config/nvim/tests/test_<領域>.lua` に置く。確かめるのは、設定のつなぎ込みと、組み合わせた状態での代表的な操作だけにする。モジュール単体の回帰テストは `kago.nvim` 側に置く

## 決定と理由

- option の値は `vim.o` / `vim.bo` / `vim.wo` で代入し、`vim.opt` は `:append` などの list・map の操作だけに使う。`vim.opt` への代入は型注釈と合わず、`emmylua_check` が落ちる
- `.emmyrc.json` では `lua/` を `workspace.library` ではなく `workspaceRoots` に置く。`library` に入れると自分の設定が外部ライブラリとして扱われ、型エラーを見逃す
- `.emmyrc.json` では `strict.requirePath` と `moduleMap` で、require の解決を `lua/` からのパスに限る。既定ではパスの末尾が一致すれば解決されるので、`require('atlas')` が `lua/plugins/atlas.lua` に当たる
- テストの実行には mini.test を使う。busted は luarocks と Lua の環境を別に要し、plenary.nvim は保守が終わっている。mini.test はエディタでは使わないので、`lua/plugins/` ではなく `tests/run.lua` で入れる
- テストは child process に分けず、設定を読んだ Neovim の中で動かす。確かめるのは組み合わせた状態なので、case ごとに起動し直しても得るものが無い
