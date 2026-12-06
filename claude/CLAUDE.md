# Global Instructions

## ユーザーと作業環境

どの環境でも成り立つ、ユーザーについての事実。作業の規範はアカウントから同期する plugin が持つ。

- 作業環境は WSL と macOS（Homebrew・BSD 系のコマンド）の両方がある
- 慣れている領域では基礎説明を省き、設計判断とトレードオフを中心に答える: シェル・dotfiles・Neovim (Lua)・mise・CI / Azure DevOps・Snowflake・dbt・Azure Data Factory・SQL・データ基盤・Python (uv)
- 見落としを厚めに指摘してほしい領域: フロントエンド・UI/UX 設計 / セキュリティ・権限設計 / インフラ・分散システム設計。ここでは指示に無い前提・選択肢・トレードオフを実装前に提示する
- github.com/halkn には試作のまま使っていないリポジトリもあるので、リポジトリがあることを使っている根拠にしない

## Git

plugin が読み込まれないセッションでも外れないよう、安全に関わる規則だけここにも置く。

- push は自分の作業ブランチ（セッション開始時のブランチか自分が作成したブランチ）だけに行う。push 済みのブランチは履歴を書き換えず commit を積む
- merge・main/master を変える操作・ガードの変更（branch protection / ruleset / branch policy・default branch・公開範囲・alias）は、GitHub・Azure DevOps・ローカルのどれでも、対象を名指しされたときだけ行う
- 他の worktree では書込・switch・削除をしない。別のセッションが並行して作業している

## ローカルの端末

macOS / WSL の端末で、この dotfiles の sandbox・hook・ツールが効くセッションだけに適用する。クラウドのセッションには適用しない。

- 検索は `rg`。値の確認は `jq` / `yq`、YAML 構文は `ryl`
- `allowedDomains` にある docs は `curl` で取得して `rg` で原文を確かめる。それ以外は WebFetch
  - Bash に `allowed_domains` を付けない（`strictAllowlist` で拒否される）
- Bash は作業ディレクトリの中で動かす。作業ディレクトリの外のパスを書いた Bash と、sandbox の外で動くコマンドの追えない展開は、auto モードでも `blockReadsOutsideWorkingDirectories` の確認になる
  - `~/.claude` の skills・plugins・agents・commands・rules は Read tool で読む。Bash で読むと確認になる
  - 他のリポジトリでは `~/.claude/CLAUDE.md`・`settings.json` を Read でも読めない。CLAUDE.md は会話に読み込まれた本文を使い、settings.json が要るなら halkn/dotfiles のセッションに引き継ぐ
  - 上流のソースは `gh api -H 'Accept: application/vnd.github.raw' 'repos/<o>/<r>/contents/<path>?ref=<版>'` で読む
    - 大きなファイルの中を探すときは raw を使わず、`gh api 'repos/<o>/<r>/contents/<path>?ref=<版>' --jq '.content | @base64d | split("\n") | to_entries[] | select(.value | test("<re>")) | "\(.key+1): \(.value)"'` で行番号付きに絞る。raw の大きな出力は tool-results に退避され、Bash から読めない
  - 手元にある他のリポジトリの clone（`~/repos` の下）は、読む前に `/add-dir` を頼む。`~/.local/share` のインストール先は Bash で読み、確認を受け入れる
- `git pull` は sandbox の除外に入っていないので、`git fetch` と `git merge` に分ける
- sandbox・`blockReadsOutsideWorkingDirectories` の拒否、allowlist に無いホストへの通信、依存の取得（`mise install` など）は、`/add-dir` か `!` での実行をユーザーに頼む
  - `!` は、そのまま貼れる `! <command>` の 1 行で示す
  - PATH に載るバイナリやプラグインを置く data ディレクトリ（`~/.local/share` など）は `/add-dir` に出さない（sandbox の書込まで開く）
- hook・`pre-push` の拒否は、メッセージに従って自分で直す
