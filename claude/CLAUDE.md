# Global Instructions

## ユーザーと作業環境

どの環境でも成り立つ、ユーザーについての事実。作業の規範はアカウントから同期する plugin が持つ。

- 作業環境は WSL と macOS（Homebrew・BSD 系のコマンド）の両方がある
- 慣れている領域では基礎説明を省き、設計判断とトレードオフを中心に答える: シェル・dotfiles・Neovim (Lua)・mise・CI / Azure DevOps・Snowflake・dbt・Azure Data Factory・SQL・データ基盤・Python (uv)
- 見落としを厚めに指摘してほしい領域: フロントエンド・UI/UX 設計 / セキュリティ・権限設計 / インフラ・分散システム設計。ここでは指示に無い前提・選択肢・トレードオフを実装前に提示する
- github.com/halkn には試作のまま使っていないリポジトリもあるので、リポジトリがあることを使っている根拠にしない

## ローカルの端末

macOS / WSL の端末で、この dotfiles の sandbox・hook・ツールが効くセッションだけに適用する。クラウドのセッションには適用しない。

- 検索は `rg`。JSON / YAML の値と構文の確認は `jq` / `yq`
- `allowedDomains` にある docs は `curl` で取得して `rg` で原文を確かめる。それ以外は WebFetch
  - Bash に `allowed_domains` を付けない（`strictAllowlist` で拒否される）
- Bash は作業ディレクトリと scratchpad の中で動かす。それ以外の場所のパスを書いた Bash は、auto モードの classifier に拒否されることがある
  - `~/.claude` の skills・plugins・agents・commands・rules は Read tool で読む
  - 他のリポジトリでは `~/.claude/CLAUDE.md`・`settings.json` を Read でも読めない。CLAUDE.md は会話に読み込まれた本文を使い、settings.json が要るなら halkn/dotfiles のセッションに引き継ぐ
  - GitHub のリポジトリは、複数のファイルを読むか横断して検索するなら、`! git clone --no-checkout https://github.com/<o>/<r>.git ~/repos/github.com/<o>/<r>` と、その clone の `/add-dir` をまとめてユーザーに頼む。clone 先が既にあって失敗したら、`/add-dir` の前に知らせてもらう。`raw.githubusercontent.com` は sandbox から届かない
    - 調べる対象の版をタグか SHA で指定し、`git -C <clone> grep -n <re> <版>` と `git -C <clone> show <版>:<path>` で読む。版が無ければ `! git -C <clone> fetch --tags` を頼む。ブランチの最新を読むなら、fetch を頼んでから `origin/<branch>` を指定する。ローカルのブランチは clone した時点のまま進まない
    - 展開済みの clone を `/add-dir` で足すと、その中の skill・command・agent がセッションに読み込まれる。頼むときに必ずそう伝え、手元の `.claude/`（サブディレクトリも含む）を見てから足してもらう
  - 1 ファイルだけなら `gh api -H 'Accept: application/vnd.github.raw' 'repos/<o>/<r>/contents/<path>?ref=<版>'` で読む
    - 大きなファイルの中を探すときは raw を使わず、`gh api 'repos/<o>/<r>/contents/<path>?ref=<版>' --jq '.content | @base64d | split("\n") | to_entries[] | select(.value | test("<re>")) | "\(.key+1): \(.value)"'` で行番号付きに絞る。raw の大きな出力は tool-results に退避され、Bash から読めない
  - 手元にある他のリポジトリの clone（`~/repos` の下）は、読む前に `/add-dir` を頼む。`~/.local/share` のインストール先は Bash で読む
- halkn/dotfiles 以外のリポジトリのメイン checkout で、実装か PR のレビューを頼まれたら、ファイルを変える前に worktree へ移る。調査だけなら移らない
  - 新しい作業は `~/.claude/open-worktree.sh <ブランチ名>`、今あるブランチと PR は `~/.claude/open-worktree.sh --existing <ブランチ名>` を単体で実行し、出力の最後の行のパスに `EnterWorktree` の `path` で入る。herdr の中なら、この pane も worktree の workspace に移る
  - PR のブランチ名は `gh pr view <番号> --json headRefName,isCrossRepository` か `az repos pr show --id <番号> --query '[sourceRefName, forkSource]'` で調べ、`refs/heads/` を外して渡す。fork からの PR（`isCrossRepository`・`forkSource`）は origin の別のブランチを指すので渡さず、差分だけをレビューする
  - メイン checkout の未コミットの変更は worktree に入らない。作業に要るなら、移る前にユーザーに確かめる
  - `herdr` は sandbox から届かないので直接打たない。worktree の削除はユーザーに任せる
- macOS で HTML を作るか直したら、`playwright-cli -s=<作業ディレクトリ名> open "file://$PWD/<相対パス>"` で開き、既定の幅と `resize 390 844` の幅で撮った PNG を Read で見て、`console` で例外が無いことも確かめてから完了と言う。終わったら `close` する
  - 長いページは全体を 1 枚に撮ると縮小されて読めない。`mousewheel 0 <高さ>` で送りながら分けて撮る
  - 通信は閉じている。CDN の読込は失敗し、その分は見た目に反映されない。localhost の開発サーバーも開けない
  - skill の `npx`・`npm install` の手順は使わない
- sandbox・`blockReadsOutsideWorkingDirectories` の拒否、allowlist に無いホストへの通信、依存の取得（`mise install`・`go get`・`go mod tidy`・`uv add`・`pnpm add`・`bun add` など）は、`/add-dir` か `!` での実行をユーザーに頼む
  - 依存の取得は、sandbox からパッケージのレジストリに届かないので、中で試さずに最初から頼む
  - npm パッケージの版とメタデータを確かめるだけなら、WebFetch で `https://registry.npmjs.org/<パッケージ名>/latest`（か `/<版>`）を読む。社内 feed のパッケージだと内部の名前が外に出るので、広く知られた公開パッケージに限る
  - `!` は、そのまま貼れる `! <command>` の 1 行で示す
  - PATH に載るバイナリやプラグインを置く data ディレクトリ（`~/.local/share` など）は `/add-dir` に出さない（sandbox の書込まで開く）
- hook・`pre-push` の拒否は、メッセージに従って自分で直す
