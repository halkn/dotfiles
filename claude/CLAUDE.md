# Global Instructions

## ユーザーと作業環境

どの環境でも成り立つ、ユーザーについての事実。作業の規範はアカウントから同期する plugin が持つ。

- 作業環境は WSL と macOS（Homebrew・BSD 系のコマンド）の両方がある
- 慣れている領域では基礎説明を省き、設計判断とトレードオフを中心に答える: シェル・dotfiles・Neovim (Lua)・mise・CI / Azure DevOps・Snowflake・dbt・Azure Data Factory・SQL・データ基盤・Python (uv)
- 見落としを厚めに指摘してほしい領域: フロントエンド・UI/UX 設計 / セキュリティ・権限設計 / インフラ・分散システム設計。ここでは指示に無い前提・選択肢・トレードオフを実装前に提示する
- github.com/halkn には試作のまま使っていないリポジトリもあるので、リポジトリがあることを使っている根拠にしない

## ローカルの端末

macOS / WSL の端末で、この dotfiles の sandbox・hook・ツールが効くセッションだけに適用する。クラウドのセッションには適用しない。

- 検索は `rg`。値の確認は `jq` / `yq`、YAML 構文は `ryl`
- `allowedDomains` にある docs は `curl` で取得して `rg` で原文を確かめる。それ以外は WebFetch
  - Bash に `allowed_domains` を付けない（`strictAllowlist` で拒否される）
- Bash は作業ディレクトリの中で動かす。作業ディレクトリの外のパスを書いた Bash と、sandbox の外で動くコマンドの追えない展開は、auto モードでも `blockReadsOutsideWorkingDirectories` の確認になる
  - Bash で読み書きする一時ファイルは、ハーネスが勧める scratchpad・`$TMPDIR` でなく `.scratch/<テーマ>/` に置く。scratchpad は作業ディレクトリの外なので hook が拒否する
  - `~/.claude` の skills・plugins・agents・commands・rules は Read tool で読む。Bash で読むと確認になる
  - 他のリポジトリでは `~/.claude/CLAUDE.md`・`settings.json` を Read でも読めない。CLAUDE.md は会話に読み込まれた本文を使い、settings.json が要るなら halkn/dotfiles のセッションに引き継ぐ
  - 上流のソースは `gh api -H 'Accept: application/vnd.github.raw' 'repos/<o>/<r>/contents/<path>?ref=<版>'` で読む
    - 大きなファイルの中を探すときは raw を使わず、`gh api 'repos/<o>/<r>/contents/<path>?ref=<版>' --jq '.content | @base64d | split("\n") | to_entries[] | select(.value | test("<re>")) | "\(.key+1): \(.value)"'` で行番号付きに絞る。raw の大きな出力は tool-results に退避され、Bash から読めない
  - 手元にある他のリポジトリの clone（`~/repos` の下）は、読む前に `/add-dir` を頼む。`~/.local/share` のインストール先は Bash で読み、確認を受け入れる
- `gh` と、リモートに触る `git`（`push`・`fetch`・`clone`・`ls-remote`）は、1 回の Bash に 1 つだけ裸で書く。`;`・`&&`・パイプ・ループ・リダイレクトを付けると sandbox の除外が外れるので hook が拒否する
  - `--jq` で複数の値を出すときは、配列を組まず文字列補間（`"\(.a) \(.b)"`）で並べる
- macOS で HTML を作るか直したら、`playwright-cli -s=<作業ディレクトリ名> open "file://$PWD/<相対パス>"` で開き、既定の幅と `resize 390 844` の幅で撮った PNG を Read で見て、`console` で例外が無いことも確かめてから完了と言う。終わったら `close` する
  - 長いページは全体を 1 枚に撮ると縮小されて読めない。`mousewheel 0 <高さ>` で送りながら分けて撮る
  - 通信は閉じている。CDN の読込は失敗し、その分は見た目に反映されない。localhost の開発サーバーも開けない
- sandbox・`blockReadsOutsideWorkingDirectories` の拒否、allowlist に無いホストへの通信、依存の取得（`mise install`・`go get`・`go mod tidy`・`uv add`・`pnpm add` など）は、`/add-dir` か `!` での実行をユーザーに頼む
  - 依存の取得は、sandbox からパッケージのレジストリに届かないので、中で試さずに最初から頼む
  - `!` は、そのまま貼れる `! <command>` の 1 行で示す
  - PATH に載るバイナリやプラグインを置く data ディレクトリ（`~/.local/share` など）は `/add-dir` に出さない（sandbox の書込まで開く）
- hook・`pre-push` の拒否は、メッセージに従って自分で直す
