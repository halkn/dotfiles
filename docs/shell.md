# shell・コマンド・herdr の設計

対象は zsh の設定（`.zshenv`・`.config/zsh/`）、bash の設定（`.config/bash/`）、独立したコマンド（`bin/`）、herdr のキーから実行する script（`.config/herdr/`）、それらのテスト（`test/`）。

## 原則

shell（zsh・bash）の設定は、どのツールが欠けたマシンでもエラーなく起動する形に保つ。tool の初期化と plugin の読込は、それぞれの存在を確かめてから行う。herdr は手で起動する。`.zshrc` から自動で起動しない。起動してよい端末の判定（端末の種類・`:terminal`・入れ子）は端末ごとに外れ、外れた端末で挙動が変わるため。

bash は zsh から移している段階にあり、login shell は bash にしている。zsh は herdr の script（`herdr-*.zsh`）と bootstrap の hook が使うので残す。bash の設定は、bash の既定と各ツールの標準の初期化だけで組み、zsh の補完・履歴・widget を再現しない。例外は、flyline のキーを readline の emacs の既定に揃える設定だけにする（「決定と理由」）。zsh と同じ使い心地より、設定の単純さを優先する。試用中は環境変数を `.config/bash/bash_profile.bash` に複製し、`.config/zsh/.zshenv` と同時に直す。追跡外の `.zshenv.local` / `.zshrc.local` に当たるものは bash に置かず、試用中はマシン固有の値が bash に届かない。両方の shell から読む共通のファイルは作らない。最後にどちらかを消す前提で、共通化の手間がそれまでしか役に立たないため。

独自の機能はコマンドのサブコマンドとして作り、shell が要らないものは shell の外に置く。

自作は git・gh・az・herdr の薄いラッパーに留める。判断（マージ済みか、変更を捨ててよいか）は各ツールに任せ、自作が持つのは置き場所の規約・引数の組み立て・ツール同士のつなぎだけにする。

tool の cache・state・data は XDG の各ディレクトリに置く。消えてはいけない作業物（worktree）は data の下に、特定の tool が所有するディレクトリの外に置く。例外として、linter・formatter のキャッシュはプロジェクトの中に置き、各ツールの既定に任せる。既定が共有のもの（shuck）だけ環境変数の相対パスで向け（ルートから実行する前提）、`.config/git/ignore` に足す。依存の解析結果を共有する staticcheck は例外に含めない。環境変数で全ツールの置き場所を揃えない。他のリポジトリの `cache-dir` の設定を上書きするため。

## どの層に置くか

| 層 | 持つもの | 持たないもの |
| --- | --- | --- |
| `.config/zsh/.zshenv` | 非対話のプロセス（`bin/`・herdr の script・agent の Bash）も読む環境変数と、`path` に足すディレクトリ（`dotfiles_path`。`path` に無いものだけを足す） | interactive でしか使わない設定、`path` の並べ替え |
| `.config/zsh/.zprofile` | login zsh で `dotfiles_path` を `path` の先頭に移すことだけ | 環境変数の値 |
| `.config/zsh/.zshrc` | interactive zsh の基盤（history・options・completion・keybind・alias）と、tool の初期化。fzf 節の `hw` の補完 | 独自の関数 |
| `.config/bash/bash_profile.bash`（`~/.bash_profile`） | login bash の環境変数と PATH（`.config/zsh/.zshenv` と同じ値。既にあるディレクトリも先頭に移す）。最後に `bashrc.bash` を読む | interactive でしか使わない設定 |
| `.config/bash/bashrc.bash`（`~/.bashrc`） | interactive bash の history の置き場所と、tool の標準の初期化・alias。bash-completion の読込 | 独自の関数・補完の定義・keybind（readline の emacs の既定に揃える flyline のものを除く） |
| `.config/bash/completions/<コマンド名>.bash` | ツールが出力する補完を読む 1 行。bash-completion がそのコマンドで初めて Tab を押したときに読む | 自分で書いた補完関数・`complete` の定義。OS のパッケージが補完を入れるツール（git） |
| `bin/repo` | clone の置き場所、list / get、create / setup（GitHub 側の設定） | herdr の知識 |
| `bin/hw` | herdr の操作の全て（workspace を開く・移動する・閉じる、worktree の作成・削除）と、picker・補完に渡す行データ。herdr を呼ぶのはこのコマンドだけ | picker・確認プロンプト |
| `.config/herdr/herdr-*.zsh` | herdr のショートカット 1 つにつき 1 本。focused な checkout に入る、`hw` から行を受け取る、fzf を開く、選んだ行のキーを `hw` に渡す、失敗したら止めて見せる、確認を 1 回出す | 分岐する判断、行の組み立て、`herdr` の呼び出し |
| `.config/herdr/ui.zsh` | herdr の script 同士で共有する表示の部品（fzf の見た目・プレビュー・`_ui_die`・`_ui_confirm`） | herdr への問い合わせ、他のファイルの source |

新しい操作をどこに置くかは、次の順に決める。

1. 既存の外部ツール（git の操作なら git-fz）で足りるなら、何も作らない
1. 選んで 1 つのコマンドを打つだけなら、関数を作らない。`.zshrc` の fzf 節にある `<command> **<TAB>` の補完に寄せる
1. stdout と終了コードで表せるなら、`bin/` のコマンドにする。clone なら `repo`、herdr の workspace と worktree なら `hw` のサブコマンドとして足す
1. 全画面の picker が要るなら、herdr の script にする。行は `hw` から受け取り、選んだ後の処理は `hw` を呼ぶ

どれにも当たらない対話的なヘルパーは作らない。外部ツールが名前で呼ぶフック関数（fzf の `_fzf_comprun`・`_fzf_complete_hw` など）は、独自の関数に当たらない。

`bin/` のコマンドは zsh の設定ファイルを source しない。shell と共有するのは `$REPO_ROOT`・`$WT_ROOT` とその下のレイアウトだけにする。どのサブコマンドも引数を渡せば対話せずに動き、終了コードは git・gh・az・herdr が返したものをそのまま返す。独自の終了コードで呼び出し側に確認を求めない。

## herdr の script の制約

- `ui.zsh` は、単独で source されても全ての関数を定義する形を保つ。冒頭の guard で `return` せず、依存の判定は各 script が `_ui_require` で行う
- picker は操作ごとに 1 本持つ。同じ行に対する別の操作だけは、別のキーで同じ picker に載せてよい
- picker の行はタブ区切りの `<表示>\t<キー>...` にし、表示列だけを見せる。script は表示用の文字列を解析しない
- 行は picker を開く前に取得し、失敗したら popup が閉じる前に止める（`_ui_die`）。キャンセルは成功（exit 0）として扱う
- script はリンク先のパス（`~/.config/herdr/...`）で `.config/herdr/config.toml` から呼ばれる。移動・改名するときは、`config.toml` の参照も同時に直す
- `.config/herdr/` は herdr の runtime state と同居するので、`.gitignore` で追跡するファイルだけを許可している。`config.toml`・直下の `*.zsh`・plugin の `config.toml` 以外のファイルを足すときは、`.gitignore` に `!` の行を足す。足さないと git にも `mise run lint` にも黙って含まれない

## script の書き方

- `set -e` は使わず、`set -uo pipefail` で書く。失敗するコマンドは、その場で扱い方を決める（`|| exit 1`・`|| _ui_die`・`|| rc=1`）
- 中身が zsh の script の拡張子は `.zsh` にする。`.sh` は bash / sh の script に使う
- shell のファイルは、shuck が拡張子か shebang から方言を判定できる形にする。判定できないファイルは `mise run lint` の検査から黙って外れ、方言の組込み変数も未使用と誤検知される。bash が決まった名前で読む設定は、`.bash` の本体を置き、その名前からリンクする

## worktree

| | `hw` / herdr | Claude Code |
| --- | --- | --- |
| 用途 | 人が戻ってくる作業場（herdr の workspace） | セッションや subagent の一時的な隔離 |
| 場所 | `$WT_ROOT/<owner>/<repo>/<branch の / を - にしたもの>` | `<repo>/.claude/worktrees/` |
| 作るのは | 人（alt+g の `hw branch`・alt+p の `hw pr`） | Claude Code |
| 消すのは | 人（alt+x・`hw rm`） | Claude Code |

両者を同じ場所に集約しない。Claude Code 側の設定は [claude-code.md](claude-code.md) にある。`hw rm` が消すのは `$WT_ROOT` の下のレイアウトに合う worktree だけで、メイン checkout と `.claude/worktrees/` は対象外にする。

worktree は git で作り、`herdr worktree open --cwd <メイン checkout> --path <path>` で開く。herdr 標準の `new_worktree` はキーを外す（`config.toml`）。

`$WT_ROOT` の場所を変えるときは、次の箇所を揃える。

- `.config/zsh/.zshenv` と `.config/bash/bash_profile.bash` の `$WT_ROOT`
- `.config/herdr/config.toml` の `[worktrees] directory`
- `bin/hw` の既定値（`$WT_ROOT` が未設定のときに使われる）
- `.claude/settings.json` の `MISE_TRUSTED_CONFIG_PATHS`（`$WT_ROOT` の既定値の下の、このリポジトリの worktree を書いている）

## テスト

- `bin/` のコマンドや `ui.zsh` の関数を足したり振る舞いを変えたりしたら、テストを足す。テストは直下の `test/` に置き、対象の置き場所に合わせて分ける（`bin/` → `test/bin/`、`.config/herdr/` → `test/herdr/`、`claude/hooks/` → `test/claude/`、`.config/git/hooks/` → `test/git/`）。`bin/` の中身は全て PATH に載るので、テストを `bin/` に入れない。Neovim のテストは [neovim.md](neovim.md) を参照
- テストは `*_test.sh` / `*_test.zsh` の名前にし、実行ビットを付けない。`test:scripts` が拡張子でインタプリタを選んで渡すので、Write tool で書いたテストも chmod 無しで走る。`lint:exec` は、他のファイルには `#!` と実行ビットの一致を、この名前のファイルには `#!` の有無によらず実行ビットが無いことを求める
- `hw` のテストは、`herdr`・`gh`・`az` を PATH 上のスタブに置き換え、呼ばれた引数をログで照合する。git は一時リポジトリで実際に動かす
- picker を開く処理そのものは検査できない。行データと判断を `hw` に寄せて、そちらを検査する

次のものは lint でもテストでも確かめられない。実端末で新しいシェルを開いて確認する。

- fzf の widget と補完
- herdr の keybinding と `herdr-*.zsh`
- 追跡外の `.zshenv.local` / `.zshrc.local`
- bash の環境変数。zsh から起動した bash は zsh の環境を引き継いで漏れを隠すので、`env -i HOME="$HOME" TERM="$TERM" <bash> -l` で確かめる
- bash での flyline の読込・キー・履歴

## 決定と理由

- `hw rm` は、ブランチがマージ済みかを自分で判定する（「原則」の例外）。origin の既定ブランチがブランチを含むか、既定ブランチへマージしても tree が変わらない（squash merge の後）ときに、`git branch -D` で消す。git の `branch -d` と `--merged` は squash merge を未マージとみなし、upstream の `[gone]` は閉じた未マージの pull request でも立つので、どちらも判定に使えない。`git pm`（`.config/git/config`）は `--merged` だけを見るので、squash merge したブランチは残る
- `hw` は mise の trust を扱わない。mise を使うリポジトリは少なく、使うリポジトリではメイン checkout で trust した設定ファイルが、worktree の同じパスでも trust される（`mise trust --help`）。trust は中身に結び付かないので、fork の pull request がその設定ファイルに足した設定も trust され、これはメイン checkout で `gh pr checkout` したときと変わらない。止めるときは、その worktree で `mise trust --ignore` を実行する
- bash では flyline で readline を置き換え、履歴は flyline の JSONL に置く。fzf の init は flyline を読み込めなかった bash でだけ行い、fzf のキーと補完は flyline に付け替えない。付け替えは `bashrc.bash` に keybind と独自の関数を持ち込むので、flyline の履歴検索と Tab の補完で代える。flyline のキーは、readline の emacs の既定と同じ操作にする `key bind` / `key remap` だけを `bashrc.bash` に置く。readline の既定は `bind -p` で確かめ、flyline に対応する action が無い操作は割り当てない
- flyline は mise で入れ、`bashrc.bash` は mise の installs の下にある `latest` のリンクを直接読む。起動のたびに `mise where` を呼ぶと、offline にする・起動ディレクトリの未 trust の設定を避けるといった回避が要るため。mise はパスを組み立てずに `mise where` を使うよう勧めているので、mise の更新で flyline が読み込まれなくなったら（fzf の init に落ちる）、まずインストール先のディレクトリ名とリンクを確かめる。Homebrew は WSL で入れ方が分かれ、上流の `install.sh` は `~/.bashrc` に追記するので採らない
- bash の補完は bash-completion の遅延読込に任せ、ツールごとに `.config/bash/completions/` の 1 行のファイルを置く（`BASH_COMPLETION_USER_DIR` をその親に向ける）。起動時に何も実行せず、読むたびにツールが今の版の補完を出すため。`bashrc.bash` で起動のたびに `eval` する形（ツールが増えるほど起動が遅くなる）と、`.zshrc` の uv・bun のようにキャッシュへ書き出す形（版が変わったときに書き直す処理が要る）は採らない
- PATH の並べ替えは login shell の層（`.config/zsh/.zprofile`・`.config/bash/bash_profile.bash`）で行う。macOS の `/etc/zprofile`・`/etc/profile` が実行する `path_helper` は、`/etc/paths` のディレクトリを前に置き、受け取った PATH のディレクトリを後ろに回す。zsh ではこれが `.zshenv` の後に動くため。`.zshenv` は `path` に無いディレクトリを足すだけにし、呼び出し側（`mise exec`・venv・テストの stub）が決めた並びを崩さない。login ではない shell は並べ替えを済ませた親の PATH を受け継ぐ。`.zshrc` で `[[ -o login ]]` のときに並べ替える形は採らない。login かつ非対話の zsh（`zsh -l -c`）が `.zshrc` を読まず、並べ替えから外れるため。`GLOBAL_RCS` を外して `path_helper` を飛ばす形（`/etc/zshrc` と `/etc/paths.d` も飛ぶ）と、`/etc` のファイルを書き換える形は採らない
- macOS の git は Homebrew のものを使い、`/opt/homebrew/bin` を `/usr/bin` より前に置く（ディレクトリがあるときだけ）。`mise bootstrap` は `brew shellenv` を設定しないため。Homebrew の git は補完を bash-completion の探索先に置くので、Apple の git の補完ファイルを名指しせずに済む。macOS は Apple Silicon だけを対象にし、Intel の Homebrew の prefix（`/usr/local`）は扱わない。`HOMEBREW_PREFIX` は設定しない。`brew` 本体が無いマシンで、`brew` があると誤認させるため。Homebrew の prefix を使う箇所が増えたら、env の層にまとめて設定する
- herdr の Claude Code integration（`herdr integration install claude`）は入れない。書込先の `~/.claude/` の下は `claude/` へのリンクなので、追跡している設定を herdr が書き換え、追跡しない script がリポジトリに置かれる
