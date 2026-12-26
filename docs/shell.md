# shell・herdr の設計

対象は bash の設定（`.config/bash/`）、zsh の設定（`.zshenv`・`.config/zsh/`）、herdr の設定（`.config/herdr/`）、hook のテスト（`test/`）。

## 原則

- shell の設定は、どのツールが欠けたマシンでもエラーなく起動する形に保つ。tool の初期化と plugin の読込はそれぞれの存在を確かめてから行う
- 使い心地より、設定の単純さを優先する。bash の設定は bash の既定と各ツールの標準の初期化だけで組み、zsh の補完・履歴・widget を再現しない
- login shell は bash にする。zsh には zsh の組込み機能だけで書いた最小の対話用の設定だけを残す。残すのは、zsh を対話で起動したときも、history の置き場所と基本の alias を変えないため。script は zsh で書かない
- 環境変数と PATH は `.config/bash/bash_profile.bash` の 1 か所に置き、他のプロセスは親から受け継ぐ。マシン固有の上書きファイル（`*.local`）は bash に置かない
- herdr は手で起動する。自動で起動してよい端末の判定（端末の種類・`:terminal`・入れ子）は端末によって外れ、外れた端末で挙動が変わるため
- 独自の機能は別のリポジトリの Go の CLI として作り、mise の `github:` backend で入れる。dotfiles にはコマンドを置かない
- 自作の CLI は git・gh・az・herdr の薄いラッパーに留める。自作の CLI が持つのは置き場所の規約・引数の組み立て・ツール同士のつなぎ・picker だけにし、判断（マージ済みか、変更を捨ててよいか）は各ツールに任せる
- tool の cache・state・data は XDG の各ディレクトリに置く。例外として、linter・formatter のキャッシュはプロジェクトの中に置き、各ツールの既定に任せる
  - 既定の置き場所が共有のツール（shuck）だけは、環境変数に相対パスを設定してプロジェクトの中に向け、`.config/git/ignore` に足す。相対パスなので、ツールはルートから実行する
  - 依存の解析結果を共有する staticcheck・golangci-lint は例外に含めない
  - 全ツールの置き場所を環境変数で揃えない。他のリポジトリの `cache-dir` の設定を上書きするため

## どの層に置くか

| 層 | 持つもの | 持たないもの |
| --- | --- | --- |
| `.zshenv`（`~/.zshenv`） | `ZDOTDIR` と、zsh 自身の起動を制御するシェル変数だけ。非対話の zsh も読む | 環境変数・PATH |
| `.config/zsh/.zshrc` | history の置き場所・options・keybind・補完の設定・tool に依存しない alias | tool の初期化・plugin・独自の関数・環境変数 |
| `.config/bash/bash_profile.bash`（`~/.bash_profile`） | 非対話のプロセス（herdr が起動する CLI・agent の Bash）も受け継ぐ環境変数と PATH | interactive でしか使わない設定 |
| `.config/bash/bashrc.bash`（`~/.bashrc`） | history の置き場所・tool の標準の初期化・alias・bash-completion の読込 | 独自の関数・補完の定義・keybind（[flyline](#bash) のものを除く） |
| `.config/bash/completions/<コマンド名>.bash` | ツールが出力する補完を読む 1 行 | OS のパッケージが補完を入れるツール（git） |
| `.config/herdr/config.toml` | herdr の設定。workspace と worktree を扱うキーは `hw` を popup で呼ぶ。herdr の CLI をつなぐだけの数行は command に直接書く | script のファイル・`hw` が持つ振る舞い |

新しい操作をどこに置くかは次の順に決める。

1. 既存の外部ツール（git の操作なら git のコマンドとその補完）で足りるなら、何も作らない
1. 引数を選んで 1 つのコマンドを打つだけなら、関数を作らず、ツールが出力する補完に寄せる。`hw` は補完を出さず、引数は picker で選ぶ
1. clone の置き場所・一覧・作成と GitHub 側の設定なら、[rpo](https://github.com/halkn/rpo) に足す
1. herdr の workspace と worktree なら、picker も含めて [hw](https://github.com/halkn/hw) に足す。dotfiles には `config.toml` のキーだけを足す
1. それ以外で stdout と終了コードで表せるか、全画面の picker が要るなら、Go の CLI として別のリポジトリに作る

どれにも当たらない対話的なヘルパーは作らない。外部ツールが名前で呼ぶフック関数は、独自の関数に当たらない。

rpo と hw は shell の設定ファイルを読まない。shell と共有するのは `$REPO_ROOT` とその下のレイアウトだけにし、rpo と hw の振る舞いの基準はそれぞれのリポジトリの docs に置く。

## herdr の設定

`.config/herdr/` は herdr の runtime state と同居するので、`.gitignore` で追跡するファイルだけを許可している。ファイルを足すときは `.gitignore` に `!` の行を足す。足さないと、そのファイルは気づかないうちに git からも `scripts/check` からも漏れる。

## script の書き方

- 書き方の規則は `scripts/lint/layout` が検査する。claude の hook と `pre-push` だけは判定できないときに拒否へ倒すため `set -e` を使う
- shell のファイルは、shuck が拡張子か shebang から方言を判定できる形にする。判定できないファイルは気づかないうちに `scripts/check` の検査から外れる。bash が決まった名前で読む設定は `.bash` の本体を置き、その名前からリンクする

## worktree と workspace の境界

worktree の実体は git が持ち、表示は herdr が持つ。hw は両者をつなぐ CLI で、git の層と herdr の層の間で受け渡すのは worktree のパスだけにする。

| | git | herdr | hw |
| --- | --- | --- | --- |
| 持つ情報 | worktree の集合（パス・ブランチ・未コミットの変更）と、ブランチがマージ済みか | workspace・tab・pane・agent と、worktree の workspace を clone の workspace の下にまとめる表示 | 置き場所の規約（`<clone>/.wt/<branch>`）だけ。picker の行は git・herdr・gh・az から開くたびに取る |
| 判断すること | 変更のある worktree を消してよいか、ブランチを消してよいか | pane を閉じてよいか | 前面で shell 以外を実行している pane があれば拒否する |
| 知らないもの | herdr | worktree の作り方・置き場所・ブランチ | マージの判定 |

herdr には worktree を作らせず、消させない。squash merge したブランチは git から見て未マージなので `hw -d` が残し、人が `hw -D` か `git branch -D` で消す。

人の worktree と Claude Code の worktree は分ける。Claude Code 側の設定は [worktree の基準](claude-code.md#worktree-の基準) にある。

| | hw | Claude Code |
| --- | --- | --- |
| 用途 | 人が戻ってくる作業場（herdr の workspace） | セッションや subagent の一時的な隔離 |
| 場所 | `<clone>/.wt/<branch>` | `<clone>/.claude/worktrees/` |
| 作る・消すのは | 人 | Claude Code |

## テスト

hook の判定を足したり振る舞いを変えたりしたら、bash のテストを足す。Neovim のテストは [neovim.md](neovim.md#検査とテスト) を参照。

次のものは lint でもテストでも確かめられない。実端末で新しいシェルを開いて確認する。

- fzf の widget と補完
- herdr の keybinding と、そこから開く `hw` の picker
- bash の環境変数。既存の shell から起動した bash は親の環境を引き継ぎ、設定の漏れが隠れるので、`env -i HOME="$HOME" TERM="$TERM" <bash> -l` で確かめる
- bash での flyline の読込・キー・履歴

## 決定と理由

### worktree と herdr

- worktree の操作は hw に置く。worktree の作成から herdr で開くまでを 1 キーで済ませ、入れるツールを 1 つに保つため
  - hw は k1LoW/git-wt の考え方を取り込むが、git-wt に依存はしない。git-wt を入れて hw をつなぎだけにする形は採らない。ツールが 2 つになり、git-wt が持つファイルのコピー・symlink・hook は今の使い方では要らないため。git の管理外のファイル（`.env` など）を worktree に複製する必要が出たら見直す
  - herdr の組込みのキーと shell の操作に分ける形は採らない。作成と開く操作が 2 段階になり、pane が実行中なら拒否するガードが無くなるため
- worktree の置き場所は `<clone>/.wt/<branch>` にする。owner と repo は clone の位置で決まり、clone を消せば worktree も消えるため。git-wt の既定と同じ配置なので、git-wt に移るときも worktree を動かさずに済む。`$WT_ROOT/<owner>/<repo>/<branch>` は、clone を消しても worktree が残るので採らない
  - 代わりに、Claude Code と mise が親を辿ってメイン checkout の AGENTS.md・設定・task も読むことを受け入れる
- herdr の `worktree create` と `remove_worktree` は使わない。置き場所を clone ごとに決められないため。また、origin にしか無いブランチを選ぶと、同じ名前の別のブランチが、気づかないうちに HEAD から作られる
- squash merge したブランチの削除は自動にしない。forge に問い合わせる判定や tree の比較を hw に持たせると、hw がマージの判断を持つことになる
- PR のレビューも PR を作る前の差分も Neovim の Atlas で見る。レビュー用の herdr プラグインは入れない。キーと配色を Neovim と二重に設定することになり、herdr のプラグインは宣言で導入できないため
- herdr の Claude Code integration は入れない。書込先の `~/.claude/` は `claude/` へのリンクなので、追跡している設定が書き換えられる

### bash

- flyline で readline を置き換え、履歴は flyline の JSONL に置く。キーは readline の emacs の既定（`bind -p` で確かめる）と同じ操作にするものだけを足し、flyline に対応する action が無い操作は割り当てない
- fzf の init は flyline を読み込めなかった bash でだけ行う。fzf のキーと補完を flyline に付け替えると、keybind と独自の関数を `bashrc.bash` に持ち込むことになるので、flyline の履歴検索と Tab の補完で代える
- flyline の出力で端末の表示が崩れるときは、その端末の中でだけ、該当する出力を flyline の設定で止める。flyline か端末の側で直ったら、その設定を外す
- `bashrc.bash` は、mise の installs の下にある flyline の `latest` のリンクを直接読む。起動のたびに `mise where` を呼ぶと、offline と未 trust の設定への回避が要るため
  - mise の更新で flyline が読み込まれなくなったら（fzf の init に落ちる）、まずインストール先のディレクトリ名とリンクを確かめる
  - flyline を mise 以外で入れる形は採らない。Homebrew は WSL で入れ方が分かれ、上流の `install.sh` は `~/.bashrc` に追記するため
- `rpo cd` の移動は、`rpo init bash` が出す関数を起動時に読んで行う。子プロセスは shell のディレクトリを変えられず、関数は最初の `rpo cd` より前に要るため。関数の中身は rpo が持ち、dotfiles には書かない
- 補完は bash-completion の遅延読込に任せる。起動時に何も実行せず、読むたびにツールの今のバージョンの補完が出る。起動のたびに `eval` する形と、補完をキャッシュへ書き出す形は採らない

### 環境変数と PATH

- PATH の並べ替えは login shell の層で行う。macOS の `/etc/profile`（`path_helper`）が、受け取った PATH を `/etc/paths` の後ろに回すため。login ではない shell と script は親の PATH を受け継ぎ、呼び出し側（`mise exec`・venv・テストの stub）が決めた並びを崩さない。`/etc` のファイルは書き換えない
- macOS の git は Homebrew のものを使い、`/opt/homebrew/bin` を `/usr/bin` より前に置く。Homebrew の git は補完を bash-completion の探索先に置く。対象は Apple Silicon だけにし、Intel の Homebrew の `/usr/local` は扱わない
- Homebrew の prefix を使う箇所が増えたら、env の層にまとめる。変数の名前は `HOMEBREW_PREFIX` 以外にする
- zsh の設定は、tool に依存するものまで揃えない。二重の保守を避けるため
