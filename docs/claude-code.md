# Claude Code 設定の設計

`claude/settings.json`（全リポジトリ共通）と `.claude/settings.json`（このリポジトリ専用）は JSON でコメントを書けないため、設定の理由はこの doc が持つ。hook も同じで、選んだ理由は「hook の基準」に置き、何を拒否するかの正本は `test/claude/` のテストケースにする。hook のコメントには、ツールの挙動に強いられた点だけを書く。

`claude/` の中身は `~/.claude/` にリンクされ、全てのプロジェクトの Claude Code に効く。この dotfiles は複数の PC で共用し、PC ごとに別の claude.ai アカウントでサインインする。作業の規範は、アカウントから同期する plugin が持つ。`claude/CLAUDE.md` には、ユーザーについての事実と、この dotfiles の端末に限る指示を書く（「CLAUDE.md の基準」）。このリポジトリ専用の指示は `AGENTS.md` に書く。

好みの設定（表示・言語・エディタ操作・output style・statusline・プラグインの選択）は対象外。既定値と同じ値は書かない。前提は macOS（Seatbelt）で、WSL（bubblewrap）には当てはめない。例外として、認証情報のファイル名を閉じる `Read` deny は WSL でも効く形で書く（「sandbox の基準」）。

## 使い方の原則

- 作業の起点は、Claude Code を起動したリポジトリ。読取は `permissions.blockReadsOutsideWorkingDirectories` でそのリポジトリに限る。ファイルツールはその外を読まず、sandbox もホームを閉じてそのリポジトリを開け直すので、リポジトリごとに `allowRead: ["./"]` を書かない。セッション中に作業ディレクトリを動かさないため、`CLAUDE_BASH_MAINTAIN_PROJECT_WORKING_DIR` で Bash コマンドごとに起点へ戻す。git のリモートを作業ディレクトリから解決する hook も、この前提に立つ
- ガードは、失敗やモードの切替で黙って外れないようにする。sandbox を起動できないときの素通り（`sandbox.failIfUnavailable`）、sandbox の外での再実行（`sandbox.allowUnsandboxedCommands`）、ask を飛ばすモード（`permissions.disableBypassPermissionsMode`）、hook スクリプトの欠落と異常終了（「hook の基準」）を閉じる
- セッションと外をつなぐ経路は、このリポジトリで管理しているものだけにする。外からセッションを操作・指示できる入口（Remote Control、claude.ai から同期される skill、Artifact へのコメント）と、セッションの内容を外へ出す経路（claude.ai の connector）は開けない。Anthropic のサーバーを経由して送り先を人が選ぶ経路（他のマシンや cloud のセッションへの `SendMessage`、Artifact）は、開けても人の承認を挟む（`isolatePeerMachines`、`permissions.ask` の `Artifact*`）。例外は claude.ai から同期する plugin で、指示（skill・rules）と実行（hook・MCP）の両方を持ち込む入口を開ける（`syncClaudeAiPlugins` を既定のままにする）。共用の `settings.json` で plugin を有効にすると、あるアカウントの plugin が別のアカウントの PC にも入るため。境界は、アカウントで有効にした plugin の一覧になる。この一覧はリポジトリの外にあるので、ユーザー自身が main に merge するリポジトリと公式以外の plugin が入っていないかを、`scripts/lint/claude` が端末の同期先で検査する。それ以外の plugin は、中身を確かめたものを `scripts/lint/claude` の許可リストに足して使う。組織が配る plugin は組織の管理に任せる。plugin が持ち込む MCP サーバーも、connector と同じく外へ出す経路になるので、許可するときに確かめる
- CLI の認証（`gh auth login`・`az login`）は、Claude Code の外のターミナルで行う。Claude Code は、認証済みのトークンキャッシュを使うだけにする
- Claude Code 本体の更新は `mise run update` に一本化し、自動更新は止める。プラグインの更新は Claude Code に任せる。その代わり、skill を読み込むだけでコマンドが実行される inline shell（`` !`cmd` ``）は止める（`disableSkillShellExecution`）。更新で中身が変わっても、人の目を通らずに実行されるものが増えないようにする。同期した plugin は起動のたびに更新され、hook も更新後のセッションで確認なしに動く。自作の skill も inline shell を使わず、要る情報は skill の手順で Bash から取らせる
- Claude Code が作った commit・PR もユーザーの成果物として扱い、Claude Code の署名とセッションへのリンク（`attribution`）を付けない

## 層の使い分け

既定の permission mode は auto にする（`permissions.defaultMode`）。人の確認は ask に明示した操作だけにし、残りは classifier に任せる。

| 層 | 性質 | 置くもの |
| --- | --- | --- |
| CLAUDE.md / AGENTS.md | 強制力の無い context | 規約・判断基準 |
| `permissions` / hook | コマンド文字列の照合なので、書き方を変えればすり抜けられる。ask は auto モードでも classifier より先に効く | sandbox で表せないもの（取り返しのつかない外向きの操作の確認）と、二次防御 |
| auto モードの classifier（`autoMode`） | 文脈で判断するが、確実ではない | コマンド文字列で表せない境界（SQL の中身、どのリポジトリの文脈か） |
| `sandbox` | OS が強制する唯一の境界。ただし効くのは Bash だけ | 能力の制限（ファイルの読み書き・送信先） |
| git の `pre-push` hook | 実際に更新される ref を見るので、コマンドの書き方に左右されない | リモートの ref を消す・書き換える push の拒否 |
| GitHub の ruleset | サーバーが強制する | main の最終保証 |

- 確実に止めたい読取・書込は、Bash（sandbox）と Read / Edit / Write tool（`permissions`）の両方の経路を塞ぐ。`Read` deny と `Edit` deny は sandbox の読取・書込の制限にも合流するので、両方に効く 1 箇所に書き、`denyRead` / `denyWrite` に重ねない。ホームの下のどこに置かれても閉じたい認証情報のファイル名（`.env`・鍵）は `Read` deny に、ホーム全体は `blockReadsOutsideWorkingDirectories` に、鍵の置き場所（`~/.ssh`・`~/.gnupg`）と `.config/gh` は `Edit` deny に置く
- `autoMode` に足すルールは、ユーザーが対象を名指しして指示すれば通してよいもの（Snowflake の破壊的 DDL）を `soft_deny` に、指示があっても越えない境界（個人と仕事の間の転送）を `hard_deny` に置く。既定ルールが日常の作業まで止めるものは、範囲を絞った例外を `allow` に置く。PR のコメントは、既定が許す「作業を頼まれた PR か自分で開いた PR への新しいコメントとタイトル・本文の編集」に加えて、同じ PR での返信・`COMMENT` のレビュー・自分が書いたコメントの編集と削除・対応したスレッドの resolve を許す。判定付きのレビュー（approve・request changes）、他人のコメントの編集、他の PR や issue への書き込みは既定のまま止める。Azure DevOps の PR コメントは `az repos` にコマンドが無く、書き込みの API を `az devops invoke` の deny で止めているので、この例外は届かない。既定ルール（`claude auto-mode defaults`）が既に覆う範囲は書かず、差分だけを書く。`environment` には環境の事実だけを書き、ルールと同じ禁止を繰り返さない
- auto モードでは、全ての shell コマンドを classifier に通す（`autoMode.classifyAllShell`）。allow のパターンは、想定していない引数や script のパスまで通すため。`permissions.allow` の Bash ルールは他のモードに切り替えたときの予備になるので、確認なしで通っても安全な read-only の形だけを、サブコマンドまで明示して書く。例外は、このリポジトリの整形と検査の入口（`scripts/check`・`scripts/fmt`）で、変更のたびに打つので引数まで固定した完全一致で allow に置く。書くのは作業ディレクトリの中の整形とキャッシュだけで、sandbox の中で動く。組込みの read-only コマンドは全モードで確認なしに通るので、allow に書かない

## CLAUDE.md の基準

`claude/CLAUDE.md` は全セッションで読まれ、行が増えるほど個々の規則が守られにくくなる。そのため、迷ったときに結論を変える判断基準だけを置く。

- 置くもの: この dotfiles の sandbox・hook・ツールを前提にする規則のうち、ガードが事前に教えない環境の罠と、ハーネスの既定（システムプロンプト・ツールの説明）から意図して外れる点。外れる点は、外れることと理由を書く。書かないと既定が採られるか、どちらが採られるか不定になる
- 置かないもの: システムプロンプトやツールの説明が既に言うこと、hook・`pre-push` が拒否のメッセージで教えること（拒否は実行前に起き、次の呼び出しで直る）、手順（skill へ）、理由（この doc へ）、実測（commit へ）
- 強調（太字・IMPORTANT）は使わない。規則には、例外を判断できる短い理由を添える
- どの環境でも成り立つ規範（ユーザーの好みを含む）は、アカウントから同期する plugin に置き、ここに写さない。写すと同じ規範が 2 回読まれ、片方だけ直したときに食い違う。Git の安全の規則も例外にしない。plugin が読み込まれないセッション（サインインの前・オフライン・その規則を持たない組織の plugin）では外れるが、手元の端末では `pre-push` と permissions が push・merge・ガードの変更の主な守りになる
- ユーザーについての事実（作業環境・慣れている領域・厚めに指摘してほしい領域）は、plugin でなくここに置く。どの PC・アカウントでも同じ事実で、個人のアカウントにしか無い plugin に置くと、別のアカウントの PC で読まれない
- claude.ai の個人設定には、このファイルから「ローカルの端末」の節を除いたものをそのまま貼る。個人設定は同期されないので、ここを直したら貼り直す
- 見直すのは、モデルや Claude Code を更新したとき（`/doctor prompt-audit`）と、同じ失敗が繰り返されたとき。足すのは、繰り返された失敗に対する 1 行と、思想ごと取り込むと決めた原則集（cursor/plugins の pstack）の原則だけにする。原則は手順を除いた判断基準の形にし、既存の行に重なるならその行への補足にする。消した規則は、transcript で同じ失敗が増えていないかを確かめる

## ガードを足す・消すときの基準

- sandbox・`permissions`・auto モードの classifier という標準機能で代わりが効かないことを、先に示す
- 防ぐ対象は、道具（インタプリタ名・読取コマンド名）ではなく、守る資産（認証情報のパス・環境変数名・push 先ブランチ）の側で列挙する。道具は代わりがいくらでもあるが、資産の集合は閉じている
- deny に置くのは、取り返しがつかず、正当な用途もほぼ無いものだけ（権限の昇格、ローカルの復旧手段を消す操作、専用のサブコマンドを迂回する汎用の書込口、proxy を通らない生のソケット、ガードを飛ばす口、トークンの表示）。破壊的でも正当な用途がある操作は ask に置く。引数の書き方が開いていてパターンで捉えきれない操作（`git push` のオプション）は、作用を見る層（`pre-push`）で拒否し、必要なら人が Claude Code の外で行う
- ガードの照合そのものを外せる操作（`git config *alias.*`・`gh alias set`）は ask に置く。alias を作ると、以降のコマンドが permissions のパターンにも hook の照合にも当たらなくなる
- classifier の既定ルールが名指ししている操作は、原則として permissions に重ねない。重ねると、ユーザーが明示的に指示した操作にまで確認が出る。指示した後でも人が毎回確かめたい操作（未コミットの変更を捨てる・worktree の削除・ツールの uninstall・PR の merge とリポジトリのガードの変更）だけは、あえて ask に重ねる。ローカルのブランチの削除（`git branch -D`）は重ねない。消したブランチのコミットは HEAD の reflog から戻せ、reflog を消す操作（`git reflog expire`・`git gc --prune`）は deny にある。worktree の削除は、別のセッションの未 push の作業を消しうるので残す
- sandbox が制御している書込先・送信先と、git で戻せる変更（lockfile・依存）は deny に置かない
- 入口が閉じている操作（`mise run sync|update`）は完全一致で ask に列挙する。引数の形が開いている操作（`mise bootstrap`）は両端だけを固定し（他ホストへの作用は deny、`--force-dotfiles`・`--yes` を先頭に置いた形は ask、`status`・`plan`・`--dry-run` は allow）、残りは classifier に任せる
- パターンは、実際に打たれる形を確かめてから書く。オプションは `--opt=value` の形も併記する
- subagent に委譲するかどうかはハーネスの既定に任せ、CLAUDE.md にも設定の上限（同時実行数・入れ子の深さ）にも置かない
- model を指定せずに起動した subagent は sonnet で動かす（`CLAUDE_CODE_SUBAGENT_MODEL`）。下請けに親と同じ上位の model は要らない。呼び出し側や agent 定義が model を指定したときはそちらが優先されるので、上位の model が要る subagent はそこで指定する。組込みの Explore と Plan はこの変数の対象外で、親の model のまま使う。全てに強制する `CLAUDE_CODE_SUBAGENT_MODEL_FORCE` は個別の指定も無視するので使わず、Explore を同名の agent 定義で置き換えることも、組込みの prompt と tools を自分で保守することになるのでしない

## sandbox の基準

- 読取は既定で閉じ、ツールが必要とする場所だけを開ける（`blockReadsOutsideWorkingDirectories` と `allowRead`）。丸ごと開けて例外を列挙する形は取らない。列挙から漏れたものが開いたままになる
- 書込を開けるのは、ツールが自分の状態を書く場所だけ。他のプロセスが後で読み込んで実行する場所には開けない（`~/.azure` の拡張と設定は `denyWrite` で塞ぐ、`~/.cache` はツール単位で開ける）。skill の出力は作業ディレクトリ（一時的なものは scratchpad）に置き、ホームに出力先を開けない。書込を開けた場所は `allowRead` にも書く（block の下では `allowWrite` は読取を開けない）
- Claude Code が読み込む・実行するファイル（`claude/` 全体）は、組込みの保護に頼らず `denyWrite` と `Edit` の ask で塞ぐ。組込みの保護が覆う範囲は版で変わり、symlink の先まで届くとは限らない。リポジトリ側の `.claude/settings*.json` も同じく ask に入れる。ask は classifier より先に効くので、自己改変の拒否ではなく人の確認になる
- 各ツールの設定を守る主な境界は、他のリポジトリのセッションから書けないこと。このリポジトリでの編集は意図したもので `git status` に出るので、`.config/` の下と、sandbox の外のシェルや mise が実行するもの（`.zshenv`・`mise.toml`・`mise-tasks/`）は確認なしで書かせる
- その例外として、次のものは `denyWrite` と `Edit` の ask で塞ぐ。塞ぐ単位はディレクトリにし、後から足されたファイルも覆う
  - Claude 自身の次のコマンドが、人の操作を待たずに sandbox の外で実行するもの: `core.hooksPath` の hook と git の config を持つ `.config/git`。書き換えた直後の `git push` で実行され、人がレビューする間が無い
  - gitignore されていて、書き換えても `git status` に出ないもの: herdr のプラグインのインストール先 `.config/herdr/plugins/github-installations` と、その build の入力 `.config/herdr/plugins/github`。追跡しているプラグインの設定 `.config/herdr/plugins/config` は塞がない
  - 人の worktree（hw の `.wt`）。中の `.claude/settings.json` と hook は、人がその worktree で Claude を起動したときに読み込まれ、hook は sandbox の外で動く。gitignore されていて `git status` にも出ない。hw は人が sandbox の外で動かすので影響を受けない
  - 認証情報を持つ `.config/gh` は、塞ぐのではなく `Read` / `Edit` deny にする
- 副作用として、塞いだパスを変える `git switch` / `git merge` は sandbox 内で途中まで進んで失敗し、作業ツリーが新旧混在になる。そのため `block-prompting-shapes.sh` が、移動先・merge 先・戻す元との差分が作業中のリポジトリの `.claude/settings.json` の `denyWrite` に当たる `git switch` / `checkout` / `merge` / `restore` を実行前に止め、ユーザーに `!` で頼む 1 行を示す。塞ぐパスはリポジトリごとに違うので、見るのはリポジトリが宣言した `denyWrite` だけにし（組込みの保護とユーザー設定の分は見ない）、無いリポジトリでは何もしない。判定できない形（引用符や展開を含む引数、解決できない ref）は通して sandbox の失敗に任せる。formatter も塞いだパスを書き換えられないので、`scripts/fmt` は差分のあるときだけ書く形にする
- ツールの data / state ディレクトリ（`~/.local/share`・`~/.local/state` の下）は読取だけを開ける。PATH に載るバイナリと mise の trust があり、書ければ外のシェルが、コマンド名を打つだけ・ディレクトリに入るだけで差し替えたものを実行する。副作用として、インストール系の操作と `mise trust` は sandbox 内で失敗するので、ユーザーに `!` で頼む
  - mise の `run`・`exec`・`install` は、trust の記録が無い設定（新しい worktree の checkout）で trust を記録しようとして sandbox 内で失敗する。記録済みのメイン checkout では書き直さずに通る（mise 2026.12 で確認）。このリポジトリのセッションでは、`.claude/settings.json` の `env` の `MISE_PARANOID=config` で暗黙の trust を止め、このリポジトリのメイン checkout を `MISE_TRUSTED_CONFIG_PATHS` でパスにより trust する。mise はその下の設定も trust するので、hw の worktree（`.wt/`）と `.claude/worktrees/` も含まれる。Claude が mise を使うのはこのリポジトリだけ、という前提に立ち、他のリポジトリのセッションでは `mise run` が失敗するままにする。他のリポジトリで Claude に mise を使わせるようになったら、mise の `env` ごと `claude/settings.json` に移すかを見直す
  - 採らないもの: mise の内部向けの `__MISE_REQUIRE_EXPLICIT_TRUST`（docs に無く、予告なく変わる）。`CI`（全ての設定を trust 済みとして扱う）。`MISE_SAFE`（task を実行できない）。`mise run` の `excludedCommands` と `mise mcp`（task が sandbox の外で動く）。state ディレクトリへの書込や `MISE_STATE_DIR` の分離（sandbox の中から trust を作れる）
- キャッシュは、sandbox の中のツールが自分で中身を作るものだけ書込を開ける。linter・formatter のキャッシュは作業ディレクトリに置き（`docs/shell.md`）、`~/.cache` に開けない。外で埋めた中身を読むだけのもの（GOMODCACHE）は読取だけにする。module proxy への通信も開けず、依存の取得（`go get`・`go mod tidy`）は CLAUDE.md で最初から `!` を頼ませる。GOMODCACHE を書けると、外の `go` が exec する toolchain を sandbox から差し替えられる。指示が守られず中で試す失敗が続いたら、hook で先に拒否する。PATH に直接効くキャッシュ（mise の `bin_paths`）は、`.claude/settings.json` の `env` の `MISE_CACHE_DIR` を相対パス `.mise_cache` にして、作業ディレクトリの中（gitignore 済み）に置く。外のシェルとも、他のリポジトリのセッションとも分けるため。`~/.cache` の下の共通のディレクトリに置くと、どのリポジトリのセッションの sandbox からも書けるので、このリポジトリのセッションが `mise run` で動かすものを他のセッションから差し替えられる。worktree ごとにキャッシュが分かれ、mise はルートから実行する前提になる（サブディレクトリで打つと、そこにもう 1 つ作られる）。Claude の Bash はスナップショットの PATH からツールを直接起動し、mise を呼ぶのはこのリポジトリで明示的に打つときだけなので、他のリポジトリのセッションには置かない（打っても `~/.cache/mise` への書込は sandbox が拒否する）。分けられない共有キャッシュ（GOCACHE・uv・pnpm）は外で実行されうる経路として受け入れ、それ以上隔離するなら Claude Code をコンテナなどで動かす
- sandbox の中から書けない場所に出すログは、書込を開けずに捨てる。nvim のログ（`$XDG_STATE_HOME/nvim/logs`）は `claude/settings.json` の `env` の `NVIM_LOG_FILE` で `/dev/null` に向ける（`scripts/lint/nvim` と同じ）。書けないと nvim は作業ディレクトリに `nvim.log` を作り、リポジトリに未追跡のファイルが残る。Claude の中で動いた nvim の失敗はログで追えなくなるが、受け入れる
- deny と `allowRead` は symlink を解決した実体パスで書く。sandbox は実体パスで判定する。そのため `~/.config` は実ディレクトリにし、中身をエントリごとに symlink にする（`mise.toml` の `[dotfiles]`）。symlink 側のパスの rule は足さない
- 追跡されている公開設定は閉じない（`~/.config` は丸ごと開ける）。閉じるのは追跡外で認証情報を持つものだけで、`sandbox.credentials` に宣言する
- 認証情報の閉じ方は、それを使うツールが sandbox のどちら側で動くかで決まる。外で動くツール（`gh`）の認証情報は `sandbox.credentials` で閉じる。pnpm は中でも動く（`~/.cache/pnpm` を開ける）が、レジストリの認証を使うのは依存の取得だけで、それは CLAUDE.md で最初から `!` を頼ませるので、外で動くツールとして扱う。トークンを置きうる `~/.npmrc`・`~/.config/pnpm/auth.ini` と `NPM_TOKEN`・`NODE_AUTH_TOKEN` を閉じる。中で動くツール（`az`）の認証情報は、閉じるとツール自身も読めないので開け、コマンドからの参照を `block-secret-read.sh` の列挙に足して塞ぐ。このリポジトリにある実体（`.config/gh`）は作業ディレクトリの中なので、`Read` / `Edit` の deny で閉じる。Read tool には `sandbox.credentials` が効かないので、リポジトリの外にある認証情報のファイル（pnpm のもの）にも `Read` deny を足し、Bash からの参照は `block-secret-read.sh` でも止める。認証情報を渡す環境変数は `credentials.envVars` で閉じ、中のツールはトークンキャッシュで認証させる
- 認証情報のファイル名の `Read` deny は `~/**/` を起点に書く（`scripts/lint/claude` が `//**/` を拒む）。`*.pem` は、全体にすると OS の CA バンドルも塞ぎ、sandbox 内の TLS 接続が全て失敗するので、どのみち `~/` の下に限る
  - ホームの外（`/tmp`、macOS の外部ボリューム、WSL の `/mnt`）は覆わない。プロジェクトはホームの下でだけ開く。Linux / WSL の sandbox は glob を Bash コマンドごとにファイルシステムを走査して展開するので、起点はホームより広げない
  - Linux / WSL の Bash では、展開はコマンドの開始時なので、同じコマンドの中で現れたファイル（`git checkout <branch> && cat .env`、展開・コピーした直後の読取）も塞がない。このファイル名の deny を、Linux / WSL の Bash に対する完全な境界として扱わない
  - 採らないもの: 作業ディレクトリからの相対パス（`Read(**/.env)`）。走査は作業ディレクトリだけになるが、sandbox への渡り方が docs に無く、`/add-dir` で足したディレクトリと `allowRead` の下を覆わない。ホームの外を最上位のディレクトリごとに足す形（`//tmp/**/.env`）。`/mnt` の走査は Windows 側のドライブ全体に及ぶ。`//**/` を `~/**/` と併記する形。Read tool と macOS の sandbox ではホームの外も覆うが、ホームの外でプロジェクトを開かないので得るものが少なく、Linux / WSL では効かない entry として警告に並ぶ。ホームの外のプロジェクトを開くようになったら見直す
  - `/doctor` の「Glob patterns in sandbox settings are not fully supported on Linux and WSL」は、Linux で効く `~/**/` の形も含め、wildcard を含む `Read` / `Edit` rule を全て数える。この警告の件数を、効いていない rule の数として扱わない
- `excludedCommands` のコマンドは sandbox の外で動き、読取制限も `credentials` も効かない。除外は sandbox 内で動かないもの（`gh`）と、git のネットワークや認証を使うサブコマンドだけを足す。送信先の制限を迂回する経路になるもの（`az *`）と、作業ツリーを書き換えるもの（`pull`・`submodule`）は除外しない。git を丸ごと除外しないのは、`-c`・alias・hook で任意のコマンドを外で動かせるため。除外は裸のコマンド（と `2>&1`）でだけ保たれる前提に立ち、それ以外の形は `block-piped-excluded.sh` が拒否する。除外を変えたら、その列挙も合わせる
- `allowRead` には、ツールが Bash から読む場所を足す（`[dotfiles]` の配置先、nvim のプラグインの置き場所）。リポジトリ側の `additionalDirectories` は block の下で効かないので、ユーザー設定に置く。減らしたら `scripts/check` を通す。設定を読めなくなったツールは、エラーを出さずに既定値で動くことが多い
- `~/.claude` は `allowRead` で開けない。Bash に要る部分は block が開け直すので、開け直されないものだけを足す。残りにはセッションの transcript が含まれ、要るときは `/add-dir` で足す
- 自作の skill は claude.ai のアカウントから同期する plugin で入れ、`~/.claude/skills/` に同じ skill を置かない。plugin の skill は `<plugin>:<name>` の名前で入るので、同じ skill が別名で 2 つ候補に並び、`~/.claude/skills/` の側は更新されない。plugin へ移した skill の古い実体は `scripts/lint/claude` が見つける
- plugin に無い skill を `~/.claude/skills/` に置くときは、別のリポジトリへの symlink にせず、`gh skill install --agent claude-code --scope user` で実体を置く。symlink の先は作業ディレクトリの外として扱われ、読むたびに確認になる
  - mise で入れるツールが配布物に skill を同梱しているなら、`gh skill install` でなく、そのツールの `postinstall` で複製する（`npm:likec4` の `likec4-dsl`）。CLI と skill の版が揃い、`minimum_release_age` も効く。更新で変わった指示は人の目を通らずに入るので、足す前に中身を読み、信頼できる発行元のものだけにする
  - `mise skills sync` は使わない。同梱の skill を拾うのは `packslip:` で入れたツールだけで、置くのも symlink になる
- 送信先（`network.allowedDomains`）は、sandbox の中で動くツールが通信する相手（`az` の Azure DevOps と Entra ID）と、仕様を原文で確かめる頻度が高い公式 docs だけを許可する。docs でも、誰でも読める投稿を匿名で作れる API を同じホストに持つものは足さない。`excludedCommands` のコマンドの通信先は足さない
- `sandbox.network.strictAllowlist` を、情報流出を防ぐ仕組みとしては数えない。制御するのは送信先だけで、許可した送信先の中にも流出の経路が残る

## hook の基準

- hook は、`permissions` のパターンが取りこぼす形を拾うためにある。もう 1 つの用途は、安全チェックの確認や sandbox 内の失敗になると分かっている形を、代わりの形を添えて先に拒否すること（`block-prompting-shapes.sh`、`block-piped-excluded.sh`）。拒否のメッセージが代わりを教えるので、その形は CLAUDE.md に書かない。拒否するのは、機械で判定でき、代わりの形が決まるものだけにする。確認を避けるための拒否は、確認になることが多い形に限る。確認になる割合の低い形（gh の `--jq` のスライスや `select`）まで拒否すると、確認の出ない呼び出しまで止まって再試行が増えるので、出たときの承認に任せる。正当な用途と区別できない形（`~/.claude` の下の読取など）まで拒否すると、承認で通す道が無くなるので、CLAUDE.md に置く
- 引数の一部だけが確認になる形は、その引数を特定して判定する。sed の `/re/` アドレスは、スクリプトに当たる引数（`-e` / `--expression` の値。それと `-f` / `--file` が無ければ最初のオペランド）の先頭だけを見る。`/` で始まる他の引数はファイルのパスなので拒否しない。判定できない形は拒否より確認を選ぶ。確認は 1 回で済むが、誤った拒否は打ち直しになる
- hook の登録の形（`matcher`・欠落時の `exit 2`・`onFailure: "block"`）は `scripts/lint/claude` が検査する。`onFailure: "block"` の下では判定できない入力も拒否になるので、判定が通すべき入力は `exit 0` まで届くようにする

## git / gh の基準

- Claude が確認なしで進める範囲は、作業ブランチの作成から、そのブランチへの commit・push と PR の作成まで。classifier の既定ルールが通すので、allow も ask も足さない
- plugin の規範の Git の規則（自分の作業ブランチだけに push する・merge やガードの変更は名指しで指示されたときだけ）は、classifier の既定ルールと重なっても残す。既定ルールは、どのブランチへの push も、人の承認後の merge も、Azure DevOps の操作も止めない
- リモートを壊さないことは、コマンドの書き方に左右されない層で守る: GitHub の ruleset（`rpo setup` が入れる）と、git の `pre-push` hook。`permissions` のパターンは git のオプションの省略形や結合を拾えないので、push の判定には使わない
- `pre-push` が Claude の push で拒否するものの正本は、`test/git/pre-push_test.sh` のテストケースにする。ruleset の無いリポジトリでは唯一の歯止めになる。Claude の push には解除の手段を持たせず、必要なら人が Claude Code の外のターミナルで行う
- Claude の git には、`env` の `GIT_CONFIG_*` で `core.hooksPath` を全体の hook の置き場所に固定する。リポジトリ側が hook を作業ツリー内に向けていても全体の `pre-push` が走り、sandbox 内から書き換えられる hook が外で実行されることもない。副作用として、リポジトリ固有の hook は Claude の git では走らない
- `pre-push` を外す経路を残さない。`--no-verify` は省略形も拾うよう deny する。git / gh の前に何かを置いた形と `&` で後ろに続けた形は、`block-piped-excluded.sh` が拒否する。除外が読み飛ばす wrapper は版で変わるので列挙せず、行頭が git / gh でない形を全て拒否する。引数に改行かバッククォートを含む形も除外から外れるので拒否し、本文はファイルで渡させる
- gh の書込のうち、main / master を変える操作（`gh pr merge`）とリポジトリのガードの変更（`gh repo edit|rename|archive|unarchive|sync`）は、素直な形に限り `permissions.ask` で確認する。ruleset は承認を求めないので、PR を作れる Claude は merge もできる。別の形（サブコマンドの前のフラグ、`gh api`）で同じことをする経路は classifier に任せ、hook で重ねない。Claude が素直な形を避けて打つのは意図的な回り込みに限られるので許容する
- rpo の `setup`（ruleset を変える）と `create`（リポジトリを作る）は Claude にやらせず、人が Claude Code の外のターミナルで打つ。止めているのは sandbox で、rpo は `excludedCommands` に入れず、`network.allowedDomains` に GitHub が無いので、Claude が打つ rpo は GitHub API に届かない。rpo は gh を通さずに GitHub API へ書くので gh のパターンに掛からない。素直な形を `permissions.deny` に置き、rpo を sandbox の外に出したときの二重目の守りにする。ask にしないのは、承認すれば通ってしまうため。読取だけの `rpo setup --dry-run`・`--print-ruleset` も同じパターンで止まるので、これらも外のターミナルで打つ
- トークンの表示と認証の変更（`gh auth`）、リポジトリの削除、`gh api` での ref の直接操作、拡張の導入は、素直な形を deny に置く。gh は sandbox の外で動き、`sandbox.credentials` が効かないため。すり抜ける形は classifier に任せる
- gh のガードは、Claude 専用のトークンではなく `permissions` と classifier で持つ。merge と ref の更新は push と同じ権限で動き、トークンでは分けられない。他人が書いた内容（公開リポジトリの issue や PR）を auto モードで扱う場面が増えたら、トークンで Administration を外すことを見直す
- Azure DevOps（`az repos`）の merge は、gh と同じく素直な形（`az repos pr update` の `--status completed` と、`pr update` / `pr create` の `--auto-complete true`）を `permissions.ask` で確認する。auto-complete はポリシーを満たした時点で merge されるので merge と同じに扱う。plugin の規範が読み込まれないセッションでも merge を止めるため。ブランチポリシーの変更は plugin の規範の Git の規則だけで守り、問題が出たら素直な形を ask に足す
- 人の gh のトークンにも、Claude の作業に要らない scope（`admin:public_key`・`workflow`）は付けない。git の通信は SSH で、gh のトークンを使わない
- git / gh を単体のコマンドとして打つことと、他のリポジトリの GitHub 操作を `gh -R` で行うことは、CLAUDE.md に置かず `block-piped-excluded.sh` の拒否のメッセージに任せる。CLAUDE.md に置いても拒否は減らなかった。hook が教えない `git pull` の分け方だけを CLAUDE.md に置く。他のリポジトリへの push は、そのリポジトリで起動したセッションから行う

## worktree の基準

- worktree で走る subagent は、親の作業中の状態から始める（`worktree.baseRef: "head"`）
- agent の checkout に見える範囲を広げない。gitignore されたファイルを複製する `.worktreeinclude` は使わない
- worktree で走る agent に settings・hook を変える作業を任せない。`denyWrite` が指すのは本体の `claude/` だけで、worktree 内の複製は守られない
- worktree は Claude Code 自身の機能で作る。sandbox は作業ディレクトリの下の `.zshrc` への書込を拒否するので、Bash から作ると追跡している `.config/zsh/.zshrc` の checkout で失敗する
- 人の worktree（hw の `.wt/`）はメイン checkout の中に置き（[shell.md](shell.md) の「決定と理由」）、メイン checkout のセッションからは書かせない（「sandbox の基準」）。メイン checkout の Claude に人の worktree を編集させない

## 一時ファイルと確認

- auto モードで ask 以外に出る確認のほとんどは、`blockReadsOutsideWorkingDirectories` の安全チェック（作業ディレクトリの外のパスを書いた Bash と、sandbox の外で動く Bash のうち shell parser が追えないもの）で、allow でも hook の `allow` でも外せない。避け方は、判定できる形を `block-prompting-shapes.sh` で先に拒否し、判定できない形を CLAUDE.md に置く
- どの形が確認になるかは、transcript の `permissionDecision`（`reasonCode: safetyCheck`）とコマンドを突き合わせて決める
- 一時ファイルはハーネスの指示どおり scratchpad に置き、ファイルツールで扱う。scratchpad と `$TMPDIR` は作業ディレクトリの外なので、Bash のコマンドにそのパスを書くと確認になる。Bash の出力はファイルに書かずパイプで絞る。例外は `gh` の `--body-file`・`-F` で、sandbox の外で読むので `$TMPDIR` ではなく scratchpad の絶対パスを渡す
- scratchpad が無いセッション（API キー・Bedrock など）では、作業ディレクトリの `.scratch/<テーマ>/` に置いて相対パスで渡す。並行するセッションと共有されるのでテーマで分け、使い終えたら消し、commit に含めない。自前の ignore しか読まないツールを使うリポジトリでは、その ignore に `.scratch/` を足す
- temp のルートを `additionalDirectories` に足す案は採らない。パスが OS と uid に依存し、全セッションの temp をファイルツールに開く

## 置き場所

- 複数のリポジトリで打つコマンドの許可は `claude/settings.json` に、このリポジトリでしか打たないものは `.claude/settings.json` に置く。`env` も同じで、このリポジトリでしか動かさないツールの変数（mise）は `.claude/settings.json` に置く。sandbox の `allowRead` / `allowWrite` は、block の下ではリポジトリ側に書いても効かないので、このリポジトリでしか使わない場所も `claude/settings.json` に置く
- このリポジトリのファイルを塞ぐ `denyWrite` と `Edit` の ask は、`.claude/settings.json` に相対パスで書く。例外の `.config/gh` の `Read` / `Edit` deny は、他のリポジトリのセッションからも `allowRead` の `.config` で実体を開けるので `claude/settings.json` に置く
- `claude/settings.json` は public repo にある。仕事用のインフラ情報（組織名・内部ホスト名）は `autoMode.environment` に書かず、追跡外の managed settings に置く
- `claude/settings.json` は CLI の版が揃わない複数の端末で共有する。スキーマが拒む値を含む設定ファイルは丸ごと使われないので、新しい形が入っても、全端末の CLI が受け付ける形で書く（`attribution` は `false` ではなくオブジェクト形式）

## 決定と理由

- Artifact は `permissions.ask` で挟む。頼まれなくても公開され、ask だけが auto モードでも確認を出す。tool は版ごとに増えるので glob `Artifact*` で覆う。ask は tool 単位なので read・list・open にも確認が出る。公開するファイルに認証情報が含まれていないかは、この確認で人が見る
- Artifact へのコメントは `CLAUDE_CODE_ARTIFACT_COMMENTS=0` で止める。届いたコメントがセッションに渡り、外から指示できる入口になる
- 公開と同時にファイルを書き換える one-step update は `CLAUDE_CODE_ARTIFACT_PUBLISH_EDITS=0` で止める。Edit tool を通らず、`Edit` の ask と、塞いだパスを Edit / Write tool に寄せる規約を迂回する
- `herdr` は sandbox 内で動かないので、Claude Code の外のターミナルで実行する
- herdr のプラグインの checkout（`.config/herdr/plugins/github*`）の CLAUDE.md・rules は、`.claude/settings.json` の `claudeMdExcludes` で読み込ませない。サブディレクトリの CLAUDE.md はそこのファイルを扱った時点で context に入り、第三者が書いた指示がセッションに混ざる
- HTML の見た目は `playwright-cli` で撮った PNG を Claude が Read で見て確かめる。ブラウザは sandbox の中で動かす
  - Chromium は起動時に Mach service を登録し、それを許す設定が無いので、macOS の sandbox では `--single-process` を付けないと起動しない。上流が正式に支える構成ではないので、更新で起動しなくなったら、除外で直さず、使うのをやめるかを決め直す。登録を許す設定が入ったら外す
  - `~/.cache/ms-playwright` のうち、書込は常駐プロセスの状態（`daemon`・`b`・`s`）だけに開ける。ブラウザの実体には開けない。sandbox の外のプロセスが後で実行しうるため
  - 起動の設定は、`PWTEST_CLI_GLOBAL_CONFIG` でグローバル設定（`.config/playwright/.playwright/cli.config.json`）として読ませる。プロジェクトの `.playwright/cli.config.json` があっても下に重なって残り、Playwright MCP には届かない。`PLAYWRIGHT_MCP_CONFIG` はプロジェクトの設定に丸ごと置き換えられ、同じ shell から起動する MCP にも効く
  - `file://` は `playwright-cli` の設定で許し、読める範囲は sandbox に任せる。localhost の開発サーバーを見るための `allowLocalBinding` は開けない。localhost の全ポートに届き、認証の無いサービスを通して sandbox の外で動ける
  - `playwright-cli` を Claude の外で起動しない。socket を共有するので、sandbox の外のブラウザを Claude が操作できてしまう
  - WSL には入れない。Linux の sandbox は Unix socket をパス単位で許せず、`allowAllUnixSockets` が要る
- 採らないもの
  - `playwright-cli` の除外と Playwright MCP: どちらも sandbox の外で動き、`file://` の読取と任意の送信先への通信が開く
  - `.claude/rules/`: path-scoped rule はファイルツールで一致するファイルを扱ったときにしか読まれず、読まれなくてもエラーが出ない。1 つのリポジトリの方針はその設計ドキュメントに置き、skill は複数のリポジトリで繰り返す手順にだけ使う
  - 上流のリポジトリを作業木（`.scratch/`）に clone して読む: clone 先の CLAUDE.md・rules・`.claude/skills` は、そこのファイルを読んだ時点でセッションに読み込まれる。`claudeMdExcludes` は skill を外せない。上流は `gh api` の raw で読み、本文をデータとして扱う
