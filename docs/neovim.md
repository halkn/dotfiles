# Neovim の設計

対象は `.config/nvim/`。エディタの機能は [kago.nvim](https://github.com/halkn/kago.nvim) の `kago.distro` に置き、ここには好みの設定、環境の設定、その起動だけを置く。どちらに置くかの基準と、LSP・plugin・テストの方針は [kago.distro の設計](https://github.com/halkn/kago.nvim/blob/main/docs/distro.md)、設定を上書きする方法は [kago.nvim の README](https://github.com/halkn/kago.nvim#distribution) に従う。

## plugin

- 標準の plugin・provider は使わないものを無効にする
- plugin と parser は Neovim 自身が導入・更新し、`nvim-pack-lock.json` で固定する。これは「インストールの入口は `mise bootstrap` だけ」（[mise.md](mise.md#原則)）の例外になる

## 検査とテスト

- エディタ上の整形が `scripts/check` の結果と食い違ったら、`scripts/check` に合わせる。型の診断は `emmylua_ls` がエディタに出すだけにし、検査では落とさない。設定の大半は kago.nvim にあり、ここで型を調べる対象が少ないため
- `.emmyrc.json` で規則ごと外すのは、Neovim の設定の書き方と構造的に合わない規則だけにする
- 既定で hint になる規則のうち、残すと害があるもの（未使用・非推奨など）は warning に上げる。hint のままでは見落としやすい
- テストコードはここに置かず、導入済みの kago.nvim のテストをこの設定で走らせる。lock の版の組み合わせと好みの設定が起こす不具合は、kago.nvim の CI では分からないため
