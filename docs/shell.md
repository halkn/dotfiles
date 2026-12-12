# shell・コマンド・herdr の設計

対象は bash の設定（`.config/bash/`）、zsh の設定（`.zshenv`・`.config/zsh/`）、独立したコマンド（`bin/`）、herdr のキーから実行する script（`.config/herdr/`）、それらのテスト（`test/`）。

## 原則

shell（bash・zsh）の設定は、どのツールが欠けたマシンでもエラーなく起動する形に保つ。tool の初期化と plugin の読込は、それぞれの存在を確かめてから行う。herdr は手で起動する。shell の設定から自動で起動しない。起動してよい端末の判定（端末の種類・`:terminal`・入れ子）は端末ごとに外れ、外れた端末で挙動が変わるため。

login shell は bash で、shell の設定は bash に置く。zsh は `bin/`・herdr・`test/` の script の言語として残し、対話用の設定は zsh の組込み機能だけで書いた最小のもの（history の置き場所・options・keybind・補完の設定・tool に依存しない alias）に限る。tool の初期化・plugin・環境変数は zsh に置かない。bash の設定は、bash の既定と各ツールの標準の初期化だけで組み、zsh の補完・履歴・widget を再現しない。例外は、flyline のキーを readline の emacs の既定に揃える設定と、flyline が端末に誤って解釈される出力を止める設定だけにする（「決定と理由」）。使い心地より、設定の単純さを優先する。環境変数と PATH は `.config/bash/bash_profile.bash` の 1 か所に置き、zsh の script を含む他のプロセスは親から受け継ぐ。マシン固有の上書きファイル（追跡外の `*.local`）は bash に置かない。

独自の機能はコマンドのサブコマンドとして作り、shell が要らないものは shell の外に置く。

自作は git・gh・az・herdr の薄いラッパーに留める。判断（マージ済みか、変更を捨ててよいか）は各ツールに任せ、自作が持つのは置き場所の規約・引数の組み立て・ツール同士のつなぎだけにする。

tool の cache・state・data は XDG の各ディレクトリに置く。消えてはいけない作業物（worktree）は data の下に、特定の tool が所有するディレクトリの外に置く。例外として、linter・formatter のキャッシュはプロジェクトの中に置き、各ツールの既定に任せる。既定が共有のもの（shuck）だけ環境変数の相対パスで向け（ルートから実行する前提）、`.config/git/ignore` に足す。依存の解析結果を共有する staticcheck・golangci-lint は例外に含めない。環境変数で全ツールの置き場所を揃えない。他のリポジトリの `cache-dir` の設定を上書きするため。

## どの層に置くか

| 層 | 持つもの | 持たないもの |
| --- | --- | --- |
| `.zshenv`（`~/.zshenv`） | `ZDOTDIR` を `.config/zsh` に向けることと、zsh 自身の起動を制御するシェル変数（`skip_global_compinit`）だけ。非対話の zsh script も読む | 環境変数・PATH |
| `.config/zsh/.zshrc` | interactive zsh の最小の設定（history の置き場所・options・keybind・補完の設定・tool に依存しない alias） | tool の初期化・plugin・独自の関数・環境変数 |
| `.config/bash/bash_profile.bash`（`~/.bash_profile`） | 非対話のプロセス（`bin/`・herdr の script・agent の Bash）も受け継ぐ環境変数と PATH（既にあるディレクトリも先頭に移す）。最後に `bashrc.bash` を読む | interactive でしか使わない設定 |
| `.config/bash/bashrc.bash`（`~/.bashrc`） | interactive bash の history の置き場所と、tool の標準の初期化・alias。bash-completion の読込 | 独自の関数・補完の定義・keybind（readline の emacs の既定に揃える flyline のものを除く） |
| `.config/bash/completions/<コマンド名>.bash` | ツールが出力する補完を読む 1 行。bash-completion がそのコマンドで初めて Tab を押したときに読む | 自分で書いた補完関数・`complete` の定義。OS のパッケージが補完を入れるツール（git） |
| `bin/hw` | herdr の操作の全て（workspace を開く・移動する・閉じる、worktree の作成・削除）と、picker・補完に渡す行データ。herdr を呼ぶのはこのコマンドだけ | picker・確認プロンプト |
| `.config/herdr/herdr-*.zsh` | herdr のショートカット 1 つにつき 1 本。focused な checkout に入る、`hw` から行を受け取る、fzf を開く、選んだ行のキーを `hw` に渡す、失敗したら止めて見せる、確認を 1 回出す | 分岐する判断、行の組み立て、`herdr` の呼び出し |
| `.config/herdr/ui.zsh` | herdr の script 同士で共有する表示の部品（fzf の見た目・プレビュー・`_ui_die`・`_ui_confirm`） | herdr への問い合わせ、他のファイルの source |

新しい操作をどこに置くかは、次の順に決める。

1. 既存の外部ツール（git の操作なら git-fz）で足りるなら、何も作らない
1. 選んで 1 つのコマンドを打つだけなら、関数を作らない。bash ではツールが出力する補完（`.config/bash/completions/` の 1 行）に寄せる。`hw` は補完を出さず、引数は手順 5 の herdr の picker で選ぶ
1. clone の置き場所・一覧・作成と GitHub 側の設定なら、外部の CLI の [rpo](https://github.com/halkn/rpo) に足す。dotfiles には置かない
1. stdout と終了コードで表せるなら、`bin/` のコマンドにする。herdr の workspace と worktree なら `hw` のサブコマンドとして足す
1. 全画面の picker が要るなら、herdr の script にする。行は `hw` から受け取り、選んだ後の処理は `hw` を呼ぶ

どれにも当たらない対話的なヘルパーは作らない。外部ツールが名前で呼ぶフック関数は、独自の関数に当たらない。

`bin/` のコマンドは shell の設定ファイルを source しない。shell と共有するのは `$REPO_ROOT`・`$WT_ROOT` とその下のレイアウトだけにする。どのサブコマンドも引数を渡せば対話せずに動き、終了コードは git・gh・az・herdr が返したものをそのまま返す。独自の終了コードで呼び出し側に確認を求めない。

rpo も同じ契約に従い、`$REPO_ROOT` とその下のレイアウトを `bin/` と共有する。例外は引数なしの `rpo get` で、stdin と stderr が端末のときだけ未 clone のリポジトリを選ぶ画面を開き、stdout には選んだパスだけを出す。中止は fzf と同じ 130 を返す。clone 済みのものを選ぶ herdr の alt+n（`herdr-repo.zsh`）は、fzf の picker のまま残す。

## herdr の script の制約

- `ui.zsh` は、単独で source されても全ての関数を定義する形を保つ。冒頭の guard で `return` せず、依存の判定は各 script が `_ui_require` で行う
- picker は操作ごとに 1 本持つ。同じ行に対する別の操作だけは、別のキーで同じ picker に載せてよい
- picker の行はタブ区切りの `<表示>\t<キー>...` にし、表示列だけを見せる。script は表示用の文字列を解析しない
- 行は picker を開く前に取得し、失敗したら popup が閉じる前に止める（`_ui_die`）。キャンセルは成功（exit 0）として扱う
- `.config/herdr/` は herdr の runtime state と同居するので、`.gitignore` で追跡するファイルだけを許可している。`config.toml`・直下の `*.zsh`・plugin の `config.toml` 以外のファイルを足すときは、`.gitignore` に `!` の行を足す。足さないと git にも `mise run lint` にも黙って含まれない

## script の書き方

- `set -e`・拡張子と shebang の一致・`timeout` のフォールバックは `lint:layout` が検査する。claude の hook と `pre-push` は、判定できないときに拒否へ倒すため `set -e` を使う（対象外）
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

`$WT_ROOT` を書いた箇所が揃っていることは `lint:layout` が検査する。

## テスト

- `bin/` のコマンド、`ui.zsh` の関数、hook の判定を足したり振る舞いを変えたりしたら、テストを足す。置き場所・名前・実行ビットは `lint:layout` と `lint:exec` が検査する。Neovim のテストは [neovim.md](neovim.md) を参照
- `hw` のテストは、`herdr`・`gh`・`az` を PATH 上のスタブに置き換え、呼ばれた引数をログで照合する。git は一時リポジトリで実際に動かす
- picker を開く処理そのものは検査できない。行データと判断を `hw` に寄せて、そちらを検査する

次のものは lint でもテストでも確かめられない。実端末で新しいシェルを開いて確認する。

- fzf の widget と補完
- herdr の keybinding と `herdr-*.zsh`
- bash の環境変数。既存の shell から起動した bash は親の環境を引き継いで漏れを隠すので、`env -i HOME="$HOME" TERM="$TERM" <bash> -l` で確かめる
- bash での flyline の読込・キー・履歴

## 決定と理由

- `hw rm` は、ブランチがマージ済みかを自分で判定する（「原則」の例外）。origin の既定ブランチがブランチを含むか、既定ブランチへマージしても tree が変わらない（squash merge の後）ときに、`git branch -D` で消す。git の `branch -d` と `--merged` は squash merge を未マージとみなし、upstream の `[gone]` は閉じた未マージの pull request でも立つので、どちらも判定に使えない。`git sm`（`.config/git/config`）は `--merged` だけを見るので、squash merge したブランチは残る
- `hw` は mise の trust を扱わない。mise を使うリポジトリは少なく、使うリポジトリではメイン checkout で trust した設定ファイルが、worktree の同じパスでも trust される（`mise trust --help`）。trust は中身に結び付かないので、fork の pull request がその設定ファイルに足した設定も trust され、これはメイン checkout で `gh pr checkout` したときと変わらない。止めるときは、その worktree で `mise trust --ignore` を実行する
- bash では flyline で readline を置き換え、履歴は flyline の JSONL に置く。fzf の init は flyline を読み込めなかった bash でだけ行い、fzf のキーと補完は flyline に付け替えない。付け替えは `bashrc.bash` に keybind と独自の関数を持ち込むので、flyline の履歴検索と Tab の補完で代える。flyline のキーは、readline の emacs の既定と同じ操作にする `key bind` / `key remap` だけを `bashrc.bash` に置く。readline の既定は `bind -p` で確かめ、flyline に対応する action が無い操作は割り当てない
- flyline の出力を端末が誤って解釈して表示が崩れるときは、その端末の中でだけ該当する出力を flyline の設定で止め、flyline 自体は読み込む。止める範囲は端末を判定できる環境変数（Neovim の `:terminal` なら `NVIM`）で限る。flyline か端末の側で直ったら、その設定を外す
- flyline は mise で入れ、`bashrc.bash` は mise の installs の下にある `latest` のリンクを直接読む。起動のたびに `mise where` を呼ぶと、offline にする・起動ディレクトリの未 trust の設定を避けるといった回避が要るため。mise はパスを組み立てずに `mise where` を使うよう勧めているので、mise の更新で flyline が読み込まれなくなったら（fzf の init に落ちる）、まずインストール先のディレクトリ名とリンクを確かめる。Homebrew は WSL で入れ方が分かれ、上流の `install.sh` は `~/.bashrc` に追記するので採らない
- bash の補完は bash-completion の遅延読込に任せ、ツールごとに `.config/bash/completions/` の 1 行のファイルを置く（`BASH_COMPLETION_USER_DIR` をその親に向ける）。起動時に何も実行せず、読むたびにツールが今の版の補完を出すため。`bashrc.bash` で起動のたびに `eval` する形（ツールが増えるほど起動が遅くなる）と、補完をキャッシュへ書き出す形（版が変わったときに書き直す処理が要る）は採らない
- `hw` には補完を持たせない。`hw branch`・`hw pr` は herdr の中でしか動かず、herdr の中には同じ行を選ぶ picker があるため。picker を開かずに `hw` を手で打つ場面が増えたら、`hw` に補完を出すサブコマンドを足し、`.config/bash/completions/hw.bash` の 1 行で読む形にする
- PATH の並べ替えは login shell の層（`.config/bash/bash_profile.bash`）で行う。macOS の `/etc/profile` が実行する `path_helper` は、`/etc/paths` のディレクトリを前に置き、受け取った PATH のディレクトリを後ろに回すため。login ではない shell と script は、並べ替えを済ませた親の PATH を受け継ぎ、呼び出し側（`mise exec`・venv・テストの stub）が決めた並びを崩さない。`/etc` のファイルを書き換える形は採らない
- zsh は環境変数を親（login bash とその子）から受け継ぎ、`.zshenv` は `ZDOTDIR` と zsh の起動を制御するシェル変数だけを設定する。`.zshenv` に環境変数を置く形は採らない。定義が bash と二重になるため。対話用の zsh の設定を残すのは、zsh を対話で起動したときも、tool の有無に関わらず history の置き場所と基本の alias を変えないため。tool に依存する設定まで揃える形は採らない。bash と二重に保守することになるため
- macOS の git は Homebrew のものを使い、`/opt/homebrew/bin` を `/usr/bin` より前に置く（ディレクトリがあるときだけ）。`mise bootstrap` は `brew shellenv` を設定しないため。Homebrew の git は補完を bash-completion の探索先に置くので、Apple の git の補完ファイルを名指しせずに済む。macOS は Apple Silicon だけを対象にし、Intel の Homebrew の prefix（`/usr/local`）は扱わない。`HOMEBREW_PREFIX` は設定しない。`brew` 本体が無いマシンで、`brew` があると誤認させるため。Homebrew の prefix を使う箇所が増えたら、env の層にまとめて設定する
- herdr の Claude Code integration（`herdr integration install claude`）は入れない。書込先の `~/.claude/` の下は `claude/` へのリンクなので、追跡している設定を herdr が書き換え、追跡しない script がリポジトリに置かれる
