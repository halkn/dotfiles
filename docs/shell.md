# shell・herdr の設計

対象は bash の設定（`.config/bash/`）、zsh の設定（`.zshenv`・`.config/zsh/`）、herdr の設定（`.config/herdr/`）、hook のテスト（`test/`）。

## 原則

shell（bash・zsh）の設定は、どのツールが欠けたマシンでもエラーなく起動する形に保つ。tool の初期化と plugin の読込は、それぞれの存在を確かめてから行う。herdr は手で起動する。shell の設定から自動で起動しない。起動してよい端末の判定（端末の種類・`:terminal`・入れ子）は端末ごとに外れ、外れた端末で挙動が変わるため。

login shell は bash で、shell の設定は bash に置く。zsh は対話用の設定だけを残し、 zsh の組込み機能だけで書いた最小のもの（history の置き場所・options・keybind・補完の設定・tool に依存しない alias）に限る。script は zsh で書かない。tool の初期化・plugin・環境変数は zsh に置かない。bash の設定は、bash の既定と各ツールの標準の初期化だけで組み、zsh の補完・履歴・widget を再現しない。例外は、flyline のキーを readline の emacs の既定に揃える設定と、flyline が端末に誤って解釈される出力を止める設定だけにする（「決定と理由」）。使い心地より、設定の単純さを優先する。環境変数と PATH は `.config/bash/bash_profile.bash` の 1 か所に置き、他のプロセスは親から受け継ぐ。マシン固有の上書きファイル（追跡外の `*.local`）は bash に置かない。

独自の機能は別のリポジトリの Go の CLI のサブコマンドとして作り、mise の `github:` backend で入れる。dotfiles にはコマンドを置かない。

自作は git・gh・az・herdr の薄いラッパーに留める。判断（マージ済みか、変更を捨ててよいか）は各ツールに任せ、自作が持つのは置き場所の規約・引数の組み立て・ツール同士のつなぎ・picker だけにする。

tool の cache・state・data は XDG の各ディレクトリに置く。worktree は clone の中（`<clone>/.wt`）に置く（「worktree と workspace の境界」）。例外として、linter・formatter のキャッシュはプロジェクトの中に置き、各ツールの既定に任せる。既定が共有のもの（shuck）だけ環境変数の相対パスで向け（ルートから実行する前提）、`.config/git/ignore` に足す。依存の解析結果を共有する staticcheck・golangci-lint は例外に含めない。環境変数で全ツールの置き場所を揃えない。他のリポジトリの `cache-dir` の設定を上書きするため。

## どの層に置くか

| 層 | 持つもの | 持たないもの |
| --- | --- | --- |
| `.zshenv`（`~/.zshenv`） | `ZDOTDIR` を `.config/zsh` に向けることと、zsh 自身の起動を制御するシェル変数（`skip_global_compinit`）だけ。非対話の zsh も読む | 環境変数・PATH |
| `.config/zsh/.zshrc` | interactive zsh の最小の設定（history の置き場所・options・keybind・補完の設定・tool に依存しない alias） | tool の初期化・plugin・独自の関数・環境変数 |
| `.config/bash/bash_profile.bash`（`~/.bash_profile`） | 非対話のプロセス（herdr が起動する CLI・agent の Bash）も受け継ぐ環境変数と PATH（既にあるディレクトリも先頭に移す）。最後に `bashrc.bash` を読む | interactive でしか使わない設定 |
| `.config/bash/bashrc.bash`（`~/.bashrc`） | interactive bash の history の置き場所と、tool の標準の初期化・alias。bash-completion の読込 | 独自の関数・補完の定義・keybind（readline の emacs の既定に揃える flyline のものを除く） |
| `.config/bash/completions/<コマンド名>.bash` | ツールが出力する補完を読む 1 行。bash-completion がそのコマンドで初めて Tab を押したときに読む | 自分で書いた補完関数・`complete` の定義。OS のパッケージが補完を入れるツール（git） |
| `.config/herdr/config.toml` | herdr の設定。workspace と worktree を扱うキーは `hw` を popup で呼ぶ | script・`hw` が持つ振る舞い |

新しい操作をどこに置くかは、次の順に決める。

1. 既存の外部ツール（git の操作なら git のコマンドとその補完）で足りるなら、何も作らない
1. 選んで 1 つのコマンドを打つだけなら、関数を作らない。bash ではツールが出力する補完（`.config/bash/completions/` の 1 行）に寄せる。`hw` は補完を出さず、引数は herdr のキーから開く `hw` の picker で選ぶ
1. clone の置き場所・一覧・作成と GitHub 側の設定なら、外部の CLI の [rpo](https://github.com/halkn/rpo) に足す。dotfiles には置かない
1. herdr の workspace と worktree なら、外部の CLI の [hw](https://github.com/halkn/hw) に足す。picker も hw が持つ。dotfiles には `config.toml` のキーだけを足す
1. それ以外で stdout と終了コードで表せるか、全画面の picker が要るなら、Go の CLI として別のリポジトリに作る

どれにも当たらない対話的なヘルパーは作らない。外部ツールが名前で呼ぶフック関数は、独自の関数に当たらない。

rpo と hw は shell の設定ファイルを読まない。shell と共有するのは `$REPO_ROOT` とその下のレイアウトだけにする。振る舞いの基準は、それぞれのリポジトリの docs に置く。

## herdr の設定

- `.config/herdr/` は herdr の runtime state と同居するので、`.gitignore` で追跡するファイルだけを許可している。`config.toml` 以外のファイルを足すときは、`.gitignore` に `!` の行を足す。足さないと git にも `scripts/check` にも黙って含まれない

## script の書き方

- `set -e`・拡張子と shebang の一致・`timeout` のフォールバックは `scripts/lint/layout` が検査する。claude の hook と `pre-push` は、判定できないときに拒否へ倒すため `set -e` を使う（対象外）
- shell のファイルは、shuck が拡張子か shebang から方言を判定できる形にする。判定できないファイルは `scripts/check` の検査から黙って外れ、方言の組込み変数も未使用と誤検知される。bash が決まった名前で読む設定は、`.bash` の本体を置き、その名前からリンクする

## worktree と workspace の境界

worktree の実体は git が持ち、表示は herdr が持つ。hw は両者をつなぐ 1 つの CLI で、git の層と herdr の層を分け、層の間で受け渡すのは worktree のパスだけにする。

| | git | herdr | hw |
| --- | --- | --- | --- |
| 持つ情報 | worktree の集合（パス・ブランチ・未コミットの変更）と、ブランチがマージ済みか | workspace・tab・pane・agent と、worktree の workspace を clone の workspace の下にまとめる表示 | 置き場所の規約（`<clone>/.wt/<branch>`）だけ。picker の行は git・herdr・gh・az から開くたびに取る |
| 判断すること | 変更のある worktree を消してよいか（`worktree remove`）、ブランチを消してよいか（`branch -d`） | pane を閉じてよいか（`confirm_close`） | 前面で shell 以外を実行している pane があれば拒否する |
| 知らないもの | herdr | worktree の作り方・置き場所・ブランチ | マージの判定（git に任せる） |

dotfiles から使う hw の形は次のとおり。振る舞いの基準は hw の `docs/design.md` に置く。

| キー | コマンド | 動き |
| --- | --- | --- |
| alt+g | `hw` | ブランチを選び、worktree があれば開き、無ければ作って開く |
| alt+p | `hw --pr` | pull request を選び、head のブランチで `hw` と同じ動きをする |
| alt+x | `hw -d` | worktree を選び、worktree を消してから（git が拒否したら何も閉じない）workspace を閉じ、マージ済みのブランチを消す |
| alt+n | `hw --repo` | clone を選び、workspace を開く |

- herdr は worktree を作らず、消さない。`new_worktree` のキーを外し、`remove_worktree` は既定の未設定のままにし、`[worktrees]` を置かない
- squash merge したブランチは、git から見て未マージなので `hw -d` が残す。人が `hw -D` か `git branch -D` で消す
- dotfiles に置く lint は、置き場所を書く箇所（herdr の `[worktrees]`・`$WT_ROOT`）が無いことだけを検査する（`scripts/lint/layout`）

人の worktree と Claude Code の worktree は分ける。Claude Code 側の設定は [claude-code.md](claude-code.md) にある。

| | hw | Claude Code |
| --- | --- | --- |
| 用途 | 人が戻ってくる作業場（herdr の workspace） | セッションや subagent の一時的な隔離 |
| 場所 | `<clone>/.wt/<branch>` | `<clone>/.claude/worktrees/` |
| 作るのは | 人（alt+g・alt+p） | Claude Code |
| 消すのは | 人（alt+x） | Claude Code |

## テスト

- hook の判定を足したり振る舞いを変えたりしたら、テストを足す。テストは bash で書く。置き場所・名前・実行ビットは `scripts/lint/layout` と `scripts/lint/exec` が検査する。Neovim のテストは [neovim.md](neovim.md) を参照

次のものは lint でもテストでも確かめられない。実端末で新しいシェルを開いて確認する。

- fzf の widget と補完
- herdr の keybinding と、そこから開く `hw` の picker
- bash の環境変数。既存の shell から起動した bash は親の環境を引き継いで漏れを隠すので、`env -i HOME="$HOME" TERM="$TERM" <bash> -l` で確かめる
- bash での flyline の読込・キー・履歴

## 決定と理由

- herdr の workspace と worktree の操作は外部の Go の CLI の hw に置き、dotfiles には herdr のキー設定と mise への登録だけを残す。hw は k1LoW/git-wt の考え方（サブコマンドを持たず対象を渡せば開く・作る、安全な `-d` と強制の `-D`、`<clone>/.wt/<branch>` の置き場所、stdout の最終行がパス）を取り込み、git-wt には依存しない。作成から herdr で開くまでを 1 キーで済ませ、入れるツールを 1 つに保つため。git-wt を入れて hw をつなぎだけにする形は採らない。ツールが 2 つになり、git-wt が持つファイルのコピー・symlink・hook は今の使い方では要らないため。git の管理外のファイル（`.env` など）を worktree に複製する必要が出たら、この形を見直す。hw を使わず herdr の組込みのキーと shell の操作に分ける形も採らない。作成と開く操作が 2 段階になり、pane が実行中なら拒否するガードが無くなるため
- worktree の置き場所は `<clone>/.wt/<branch>` にする。owner と repo は clone の位置で決まり、clone を消せば worktree も消えるため。git-wt の既定と同じ配置で、git-wt に移るときも worktree を動かさずに済む。代わりに、Claude Code が親を辿ってメイン checkout の AGENTS.md も読むことと、mise が親を辿ってメイン checkout の設定と task も読む（ブランチで消した task も見え続ける）ことを受け入れる（`.claude/worktrees/` と同じ形）。メイン checkout のセッションの sandbox からは `.wt` に書かせない（[claude-code.md](claude-code.md) の「sandbox の基準」）。`$WT_ROOT/<owner>/<repo>/<branch>` は採らない。owner と repo を置き場所の規約で表すことになり、clone を消しても worktree が残るため
- herdr の `worktree create` と `remove_worktree` は使わない。置き場所が `[worktrees] directory` の 1 か所で clone ごとに決められず、docs ではローカルに無いブランチを HEAD から作るため。origin にしか無いブランチを選ぶと、同じ名前の別のブランチが黙って作られる
- PR のレビューは Neovim の Atlas に寄せ、herdr のキー（alt+r）は現在のブランチの PR を新しいタブで開くだけにする。レビュー用の herdr プラグインは入れない。キーと配色を Neovim と二重に設定することになり、herdr のプラグインは宣言で導入できないため。PR を作る前の差分も Neovim の Atlas で見る。`type = "pane"` で開いてからタブに移す形は採らない。その pane は zoom されていて、herdr が移動を拒否する
- squash merge したブランチの削除は自動にしない。git の `branch -d` は squash merge を未マージとみなして残す。forge に問い合わせる判定や tree の比較を hw に持たせると、hw がマージの判断を持つことになるため
- bash では flyline で readline を置き換え、履歴は flyline の JSONL に置く。fzf の init は flyline を読み込めなかった bash でだけ行い、fzf のキーと補完は flyline に付け替えない。付け替えは `bashrc.bash` に keybind と独自の関数を持ち込むので、flyline の履歴検索と Tab の補完で代える。flyline のキーは、readline の emacs の既定と同じ操作にする `key bind` / `key remap` だけを `bashrc.bash` に置く。readline の既定は `bind -p` で確かめ、flyline に対応する action が無い操作は割り当てない
- flyline の出力を端末が誤って解釈して表示が崩れるときは、その端末の中でだけ該当する出力を flyline の設定で止め、flyline 自体は読み込む。止める範囲は端末を判定できる環境変数（Neovim の `:terminal` なら `NVIM`）で限る。flyline か端末の側で直ったら、その設定を外す
- flyline は mise で入れ、`bashrc.bash` は mise の installs の下にある `latest` のリンクを直接読む。起動のたびに `mise where` を呼ぶと、offline にする・起動ディレクトリの未 trust の設定を避けるといった回避が要るため。mise はパスを組み立てずに `mise where` を使うよう勧めているので、mise の更新で flyline が読み込まれなくなったら（fzf の init に落ちる）、まずインストール先のディレクトリ名とリンクを確かめる。Homebrew は WSL で入れ方が分かれ、上流の `install.sh` は `~/.bashrc` に追記するので採らない
- bash の補完は bash-completion の遅延読込に任せ、ツールごとに `.config/bash/completions/` の 1 行のファイルを置く（`BASH_COMPLETION_USER_DIR` をその親に向ける）。起動時に何も実行せず、読むたびにツールが今の版の補完を出すため。`bashrc.bash` で起動のたびに `eval` する形（ツールが増えるほど起動が遅くなる）と、補完をキャッシュへ書き出す形（版が変わったときに書き直す処理が要る）は採らない
- PATH の並べ替えは login shell の層（`.config/bash/bash_profile.bash`）で行う。macOS の `/etc/profile` が実行する `path_helper` は、`/etc/paths` のディレクトリを前に置き、受け取った PATH のディレクトリを後ろに回すため。login ではない shell と script は、並べ替えを済ませた親の PATH を受け継ぎ、呼び出し側（`mise exec`・venv・テストの stub）が決めた並びを崩さない。`/etc` のファイルを書き換える形は採らない
- zsh は環境変数を親（login bash とその子）から受け継ぎ、`.zshenv` は `ZDOTDIR` と zsh の起動を制御するシェル変数だけを設定する。`.zshenv` に環境変数を置く形は採らない。定義が bash と二重になるため。対話用の zsh の設定を残すのは、zsh を対話で起動したときも、tool の有無に関わらず history の置き場所と基本の alias を変えないため。tool に依存する設定まで揃える形は採らない。bash と二重に保守することになるため
- macOS の git は Homebrew のものを使い、`/opt/homebrew/bin` を `/usr/bin` より前に置く（ディレクトリがあるときだけ）。`mise bootstrap` は `brew shellenv` を設定しないため。Homebrew の git は補完を bash-completion の探索先に置くので、Apple の git の補完ファイルを名指しせずに済む。macOS は Apple Silicon だけを対象にし、Intel の Homebrew の prefix（`/usr/local`）は扱わない。`HOMEBREW_PREFIX` は設定しない。`brew` 本体が無いマシンで、`brew` があると誤認させるため。Homebrew の prefix を使う箇所が増えたら、env の層にまとめて設定する
- herdr の Claude Code integration（`herdr integration install claude`）は入れない。書込先の `~/.claude/` の下は `claude/` へのリンクなので、追跡している設定を herdr が書き換え、追跡しない script がリポジトリに置かれる
