# Claude Code 設定の設計

対象は `claude/`（`~/.claude/` にリンクされ、全リポジトリの Claude Code に効く）と `.claude/`（このリポジトリ専用）。JSON にはコメントを書けないので、設定の理由はこの doc に書く。ただし、`scripts/lint/claude` が検査する設定の理由はその拒否メッセージに書く。hook が何を拒否するかは `test/claude/` のテストケースで定める。

前提は次の 3 つ。

- 複数の PC で共用し、PC ごとに別の claude.ai アカウントでサインインする
- sandbox の設計は macOS（Seatbelt）を前提にし、WSL（bubblewrap）には当てはめない。例外として、認証情報のファイル名を閉じる `Read` deny は WSL でも効く形で書く
- 好みの設定（表示・言語・エディタ操作・output style・statusline・プラグインの選択）はこの doc の対象外にする。既定値と同じ値は設定に書かない

## 使い方の原則

- 作業の起点は Claude Code を起動したリポジトリにする。読取は `blockReadsOutsideWorkingDirectories` でその中に限り、Bash の作業ディレクトリもコマンドごとに起点へ戻す。git のリモートを作業ディレクトリから解決する hook も、この前提に立つ
- ガードは失敗やモードの切替で、気づかないうちに外れることがない形にする
- セッションと外をつなぐ経路は、このリポジトリで管理しているものだけを開ける
  - 外からセッションに指示できる入口（Remote Control・claude.ai から同期される skill・Artifact へのコメント）と、セッションの内容を外へ出す経路（claude.ai の connector）は閉じる
  - Anthropic のサーバーを経由し、送り先を人が選ぶ経路（他のマシンや cloud のセッションへの `SendMessage`・Artifact）は、人の承認を挟む（`isolatePeerMachines`、`permissions.ask`）
  - 例外として、claude.ai から同期する plugin は開ける（`syncClaudeAiPlugins` を既定のままにする）。plugin を共用の `settings.json` で有効にすると、別のアカウントの PC にも入るため
- 同期する plugin の境界はアカウントで有効にした plugin の一覧になる。plugin は指示（skill・rules）と実行（hook・MCP）の両方を持ち込み、起動のたびに更新され、hook も更新後のセッションで確認なしに動く
  - ユーザー自身が merge するリポジトリの plugin と公式の plugin 以外は、中身と MCP の通信先を確かめてから `scripts/lint/claude` の `reviewed` に足す
  - 組織が配る plugin は組織の管理に任せる
- CLI の認証（`gh auth login`・`az login`）は、人が Claude Code の外のターミナルで行う
- Claude Code 本体の更新は `mise run update` に一本化し、プラグインの更新は Claude Code に任せる。更新された skill が人の目を通らずにコマンドを実行しないよう、skill の inline shell は止める。自作の skill も inline shell を使わず、要る情報は手順の中で Bash から取らせる
- Claude Code が作った commit・PR もユーザーの成果物として扱い、署名とセッションへのリンクを付けない

## 層の使い分け

既定の permission mode は auto にする。人の確認は ask に明示した操作だけにし、残りは classifier に任せる。

| 層 | 性質 | 置くもの |
| --- | --- | --- |
| CLAUDE.md / AGENTS.md | 強制力の無い context | 規約・判断基準 |
| `permissions` / hook | コマンド文字列の照合なので、書き方を変えればすり抜けられる。ask は auto モードでも classifier より先に効く | sandbox で表せないもの（取り返しのつかない外向きの操作の確認）と、二次防御 |
| auto モードの classifier（`autoMode`） | 文脈で判断するが、確実ではない | コマンド文字列で表せない境界（SQL の中身、どのリポジトリの文脈か） |
| `sandbox` | OS が強制する唯一の境界。ただし効くのは Bash だけ | 能力の制限（ファイルの読み書き・送信先） |
| git の `pre-push` hook | 実際に更新される ref を見るので、コマンドの書き方に左右されない | リモートの ref を消す・書き換える push の拒否 |
| GitHub の ruleset | サーバーが強制する | main の最終保証 |

- 確実に止めたい読取・書込は Bash とファイルツールの両方の経路を塞ぐ。`Read` deny と `Edit` deny は sandbox の制限にも合流するので、両方の経路に効くこの deny の 1 か所に書き、`denyRead` / `denyWrite` に重ねない
- auto モードでは全ての shell コマンドを classifier に通す（`classifyAllShell`）。allow のパターンは想定していない引数や script のパスまで許可してしまうため
- `permissions.allow` の Bash ルールは auto 以外のモードに切り替えたときの予備になる。そのため、確認なしで実行されても安全な read-only の形だけを、サブコマンドまで明示して書く。組込みの read-only コマンドは全モードで確認なしに実行されるので書かない。例外は `scripts/check`・`scripts/fmt` で、変更のたびに打つので完全一致で allow に置く。どちらも書き込むのは作業ディレクトリの中だけで、sandbox の中で動く

`autoMode` には既定ルール（`claude auto-mode defaults`）との差分だけを書く。

| 置き場所 | 置くもの |
| --- | --- |
| `soft_deny` | ユーザーが対象を名指しすれば実行してよいもの（Snowflake の破壊的 DDL） |
| `hard_deny` | 指示があっても越えない境界（個人と仕事の間の転送） |
| `allow` | 既定ルールが日常の作業まで止めるときの、範囲を絞った例外（頼まれた PR でのコメント） |
| `environment` | 環境の事実だけ。ルールと同じ禁止を繰り返さない |

Azure DevOps の PR コメントには `allow` の例外が届かない。書き込みの API を `az devops invoke` の deny で止めているため。

## CLAUDE.md の基準

`claude/CLAUDE.md` は全セッションで読まれ、行が増えるほど個々の規則が守られにくくなる。そのため、迷ったときに結論を変える判断基準だけを置く。

| 内容 | 置き場所 |
| --- | --- |
| ガードが事前に教えない環境の罠と、ハーネスの既定から意図して外れる点（理由を添える） | `claude/CLAUDE.md` の「ローカルの端末」 |
| ユーザーについての事実。どの PC・アカウントでも読まれるようにする | `claude/CLAUDE.md` の「ユーザーと作業環境」 |
| どの環境でも成り立つ規範（ユーザーの好み・Git の安全の規則を含む） | アカウントから同期する plugin。`claude/CLAUDE.md` に写すと 2 回読まれ、片方だけ直したときに食い違う |
| hook・`pre-push` が拒否のメッセージで教えること | そのメッセージ |
| 手順 | skill |
| 理由 | この doc |
| このリポジトリ専用の指示 | `AGENTS.md` |

- システムプロンプトやツールの説明が既に言うことは、どこにも書かない
- plugin が読み込まれないセッション（サインインの前・オフライン・その規則を持たない組織の plugin）では、plugin に置いた規範が外れる。手元の端末では `pre-push` と permissions が主な守りになるので、これを受け入れる
- 規則には例外を判断できる短い理由を添える。強調（太字・IMPORTANT）は使わない
- claude.ai の個人設定には `claude/CLAUDE.md` の「ローカルの端末」を除いた全文を貼っている。個人設定は同期されないので、`claude/CLAUDE.md` を直したら貼り直す
- 見直すのは、モデルや Claude Code を更新したとき（`/doctor prompt-audit`）と、同じ失敗が繰り返されたとき
  - 足すのは、繰り返された失敗に対する 1 行か、取り込むと決めた原則集（cursor/plugins の pstack）の判断基準だけにする。既存の行に重なるなら、その行を直す
  - 規則を消したら、同じ失敗が増えていないかを transcript で確かめる

## ガードを足す・消すときの基準

- 標準機能（sandbox・`permissions`・classifier）で代わりが効かないことを、先に示す
- 防ぐ対象は道具（インタプリタ名・読取コマンド名）ではなく守る資産（認証情報のパス・環境変数名・push 先ブランチ）の側で列挙する。道具には代わりがいくらでもあるが、資産の集合は閉じている
- パターンは実際に打たれる形を確かめてから書く。オプションは `--opt=value` の形も併記する

どこに置くかは操作の性質で決める。

- sandbox が制御している書込先・送信先と、git で戻せる変更（lockfile・依存）: deny に置かない
- 取り返しがつかず、正当な用途もほぼ無い操作（権限の昇格・ローカルの復旧手段の消去・専用のサブコマンドを迂回する汎用の書込口・proxy を通らない生のソケット・ガードを飛ばす口・トークンの表示）: deny
- 引数の書き方が開いていて、パターンで捉えきれない操作（`git push` のオプション）: 作用を見る層（`pre-push`）
- classifier の既定ルールが名指ししている操作: `permissions` に重ねない。重ねると、ユーザーが指示した操作にまで確認が出る
  - 指示した後でも毎回確かめたい操作（未コミットの変更の破棄・worktree の削除・ツールの uninstall・PR の merge・リポジトリのガードの変更）だけは ask に置く。worktree の削除を含めるのは、別のセッションの未 push の作業を消しうるため
  - `git branch -D` は ask に置かない。消したブランチは reflog から戻せ、reflog を消す操作は deny にある
- ガードの照合そのものを外せる操作（alias の作成）と、破壊的でも正当な用途がある操作: ask

入口が閉じている操作（`mise run sync|update`）は完全一致で ask に列挙する。引数の形が開いている操作（`mise bootstrap`）は両端だけを固定し、残りは classifier に任せる。

## subagent の基準

- 委譲するかどうかはハーネスの既定に任せ、CLAUDE.md にも設定の上限（同時実行数・入れ子の深さ）にも置かない
- model の指定が無い subagent は sonnet で動かし（`CLAUDE_CODE_SUBAGENT_MODEL`）、上位の model が要るものは呼び出し側か agent 定義で指定する。`CLAUDE_CODE_SUBAGENT_MODEL_FORCE` は、その指定も無視するので使わない
- 組込みの Explore と Plan は親の model のまま使い、同名の agent 定義で置き換えない。置き換えると、組込みの prompt と tools を自分で保守することになるため

## sandbox の基準

### 読取と書込

- 読取は既定で閉じ、ツールが要る場所だけを `allowRead` で開ける。丸ごと開けて例外を列挙する形は、列挙から漏れたものが開いたままになるので取らない
- 書込は、ツールが自分の状態を書く場所だけを開ける。他のプロセスが後で読み込んで実行する場所には開けない（`~/.azure` は開け、その拡張と設定は塞ぐ）。skill の出力は作業ディレクトリに置く。書込を開けた場所は `allowRead` にも書く
- `allowRead` を減らしたら `scripts/check` を実行する。設定を読めなくなったツールはエラーを出さずに既定値で動くことが多い
- `~/.claude` は `allowRead` で丸ごと開けず、Bash に要るのに `blockReadsOutsideWorkingDirectories` が開け直さないものだけを足す。残りにはセッションの transcript が含まれる。transcript が要るときは `/add-dir` で足す
- ツールの data / state ディレクトリ（`~/.local/share`・`~/.local/state`）は読取だけを開ける。PATH に載るバイナリと mise の trust があり、書込を開けると、差し替えたものを外のシェルに実行させられる。インストール系の操作と `mise trust` が sandbox 内で失敗することは受け入れ、ユーザーに `!` で頼む
- rule のパスは symlink を解決した実体のパスで書く。sandbox が実体のパスで判定するため。`~/.config` は実ディレクトリにし、中身をエントリごとに symlink にする
- sandbox の中から書けない場所に出すログは捨てる（`NVIM_LOG_FILE`）。ログを書けないと、nvim は作業ディレクトリに `nvim.log` を残す。Claude の中で動いた nvim の失敗を、ログで追えなくなることは受け入れる

### 書込を塞ぐもの

設定を守る主な境界は他のリポジトリのセッションから書けないこと。このリポジトリでの編集は `git status` に出るので、`.config/`・`.zshenv`・`mise.toml`・`mise-tasks/` は確認なしで書かせる。認証情報を持つ `.config/gh` は作業ディレクトリの中にあるので、`Read` / `Edit` deny で閉じる。

例外として、次のものは `denyWrite` と `Edit` の ask で塞ぐ。後から足されたファイルも覆うよう、ディレクトリ単位で書く。組込みの保護には頼らない。覆う範囲がバージョンで変わり、symlink の先まで届くとは限らないため。

| パス | 理由 |
| --- | --- |
| `claude/` | Claude Code が読み込む・実行する。自己改変には人の確認を挟む。`.claude/settings*.json` も同じ理由で ask に置く |
| `.config/git` | 書き換えた直後の `git push` で hook が sandbox の外で動き、人がレビューする間が無い |
| `.config/herdr/plugins` | gitignore されていて `git status` に出ず、設定もコマンドを持ちうる |
| `.wt`（hw の worktree） | gitignore されていて、中の hook は人がそこで Claude を起動したときに sandbox の外で動く |

塞いだパスを変える git の操作は sandbox 内で途中まで進んで失敗し、作業ツリーが新旧混在になる。そのため、`block-prompting-shapes.sh` が `git switch` / `checkout` / `merge` / `restore` を実行前に止める。見るのは、作業中のリポジトリが `.claude/settings.json` に宣言した `denyWrite` だけにする。判定できない形は実行させ、sandbox の失敗に任せる。

### キャッシュ

- 書込を開けるのは、sandbox の中のツールが自分で中身を作るキャッシュだけにする。linter・formatter のキャッシュは作業ディレクトリに置く（[shell.md](shell.md#原則)）
- GOMODCACHE は読取だけを開け、module proxy への通信も開けない。GOMODCACHE を書けると、外の `go` が実行する toolchain を差し替えられる。依存の取得は CLAUDE.md で最初から `!` を頼ませ、それでも sandbox の中で試す失敗が続いたら hook で先に拒否する
- 共有キャッシュ（GOCACHE・uv・pnpm）は、中身が sandbox の外で実行されうる経路として受け入れる。それ以上隔離するなら Claude Code をコンテナなどで動かす

### mise

Claude が mise を使うのはこのリポジトリだけ、という前提に立ち、mise の `env` は `.claude/settings.json` に置く。他のリポジトリで `mise run` が失敗することは受け入れる。他のリポジトリでも Claude に mise を使わせるようになったら、`env` ごと `claude/settings.json` に移すかを見直す。

- 暗黙の trust の記録を `MISE_PARANOID=config` で止め、メイン checkout のパスを `MISE_TRUSTED_CONFIG_PATHS` で trust する。新しい worktree で mise が trust を記録しようとして失敗するのを避けるため。メイン checkout の下の `.wt/` と `.claude/worktrees/` も trust に含まれる
- PATH に直接効くキャッシュ（`bin_paths`）は、`MISE_CACHE_DIR` で作業ディレクトリの中に分ける。共通のディレクトリに置くと、他のリポジトリのセッションから差し替えられる。`MISE_CACHE_DIR` は相対パスなので、mise はルートから実行する
- 採らないもの: `__MISE_REQUIRE_EXPLICIT_TRUST`（内部向けで予告なく変わる）、`CI`（全ての設定を trust する）、`MISE_SAFE`（task を実行できない）、`mise run` の `excludedCommands` と `mise mcp`（task が sandbox の外で動く）、state ディレクトリへの書込と `MISE_STATE_DIR` の分離（sandbox の中から trust を作れる）

### 認証情報

閉じるのは、追跡外で認証情報を持つものだけにする。追跡している公開設定は閉じない。閉じ方はその認証情報を使うツールが sandbox の外と中のどちらで動くかで決める。

| ツール | 閉じ方 |
| --- | --- |
| sandbox の外で動く（`gh`・pnpm） | `sandbox.credentials` で閉じる。Read tool には効かないので `Read` deny も足し、Bash からの参照は `block-secret-read.sh` でも止める |
| sandbox の中で動く（`az`） | 閉じるとツール自身も読めないので開け、コマンドからの参照を `block-secret-read.sh` で塞ぐ |

- pnpm は sandbox の中でも動くが、外で動くツールとして扱う。レジストリの認証を使うのは依存の取得だけで、依存の取得は `!` で外に頼むため
- 認証情報を渡す環境変数は `credentials.envVars` で閉じ、sandbox の中のツールはトークンキャッシュで認証させる
- 認証情報のファイル名（`.env`・鍵）の `Read` deny は `~/**/` を起点に書く。Linux / WSL の sandbox はコマンドごとにファイルシステムを走査して glob を展開するので、起点をホームより広げない。`*.pem` を全体で塞ぐと OS の CA バンドルも閉じ、TLS 接続が全て失敗する
  - 次の 2 つは覆わない。ホームの外（プロジェクトはホームの下でだけ開く）と、Linux / WSL の Bash で同じコマンドの中で現れたファイル（`git checkout <branch> && cat .env`）。この deny を、Linux / WSL の Bash に対する完全な境界として扱わない
  - `Read(**/.env)` は採らない。`/add-dir` で足したディレクトリと `allowRead` の下を覆わないため
  - `//tmp/**/.env` のようにホームの外を足す形と、`//**/` の併記も採らない。WSL の `/mnt` の走査は Windows のドライブ全体に及び、`//**/` は Linux / WSL で効かないため。ホームの外でプロジェクトを開くようになったら見直す
  - `/doctor` の「Glob patterns in sandbox settings are not fully supported on Linux and WSL」は、効いている `~/**/` の形も数える。この警告の件数を、効いていない rule の数として扱わない

### 除外と送信先

- `excludedCommands` のコマンドには読取制限も `credentials` も効かない。足すのは、sandbox 内で動かないもの（`gh`）と、git のネットワークや認証を使うサブコマンドだけにする
  - git を丸ごと除外しない。`-c`・alias・hook で任意のコマンドを sandbox の外で動かせるため
  - `az *` は送信先の制限を迂回し、`pull`・`submodule` は作業ツリーを書き換えるので、除外に足さない
- 除外は裸のコマンド（と `2>&1` を付けた形）でだけ保たれる。それ以外の形は `block-piped-excluded.sh` が拒否するので、除外を変えたら `block-piped-excluded.sh` の列挙も合わせる
- `network.allowedDomains` には sandbox の中で動くツールの通信先（`az` の Azure DevOps と Entra ID）と、原文で確かめる頻度が高い公式 docs だけを足す。誰でも読める投稿を匿名で作れる API が同じホストにある docs は足さない
- `strictAllowlist` を、情報流出を防ぐ仕組みとしては数えない。許可した送信先の中にも流出の経路が残る

### skill

- 自作の skill は claude.ai のアカウントから同期する plugin で入れる
- plugin に無い skill は `gh skill install --agent claude-code --scope user` で `~/.claude/skills/` に実体を置く。別のリポジトリへの symlink にすると、読むたびに確認が出る
- mise で入れるツールが skill を同梱しているなら、そのツールの `postinstall` で skill を複製する。CLI と skill のバージョンが揃い、`minimum_release_age` も効く
  - 更新は人が確かめないまま入るので、足す前に中身を読み、信頼できる発行元のものだけにする
  - `mise skills sync` は使わない。対象が `packslip:` のツールだけで、symlink を置くため

## hook の基準

- hook の用途は 2 つに限る。`permissions` のパターンが取りこぼす形を止めることと、確認や sandbox 内の失敗になると分かっている形を、代わりの形を添えて先に拒否すること
- 拒否するのは、機械で判定でき、代わりの形が決まるものだけにする。確認を避けるための拒否は、確認になることが多い形に限る。確認になる割合の低い形（gh の `--jq` の `select` など）は確認が出たときの承認に任せ、正当な用途と区別できない形（`~/.claude` の下の読取など）は CLAUDE.md に置く
- 引数の一部だけが確認になる形は、その引数を特定して判定する。判定できないときは拒否より確認を選ぶ。確認は 1 回で済むが、誤って拒否すると打ち直しになる
- `onFailure: "block"` の下では、判定できない入力も拒否になる。許可すべき入力は `exit 0` まで届くようにする

## git / gh の基準

- Claude が確認なしで進める範囲は、作業ブランチの作成から、そのブランチへの commit・push と PR の作成まで。classifier の既定ルールがこの範囲を許可するので、allow も ask も足さない
- plugin の規範の Git の規則は classifier の既定ルールと重なっても残す。既定ルールは、どのブランチへの push も、人の承認後の merge も、Azure DevOps の操作も止めない

### push

- リモートは、コマンドの書き方に左右されない層（GitHub の ruleset と `pre-push`）で守る。`pre-push` は、ruleset の無いリポジトリでは唯一の歯止めになる。何を拒否するかは `test/git/pre-push_test.sh` で定める。Claude の push には拒否を解除する手段を持たせず、必要なら人が外のターミナルで行う
- Claude の git には `GIT_CONFIG_*` で `core.hooksPath` を全体の hook の置き場所に固定する。リポジトリ側の hook は sandbox 内から書き換えられ、sandbox の外で実行されうるため。リポジトリ固有の hook が Claude の git で走らないことは受け入れる
- `pre-push` を外す経路を残さない。`--no-verify` は、省略形も含めて deny する。行頭が git / gh でない形・`&` で後ろに続けた形・引数に改行かバッククォートを含む形は `block-piped-excluded.sh` が拒否する。除外が読み飛ばす wrapper はバージョンで変わるので列挙しない

### gh・rpo・az

- gh のガードは Claude 専用のトークンではなく `permissions` と classifier に置く。merge と ref の更新は push と同じ権限で動き、トークンでは分けられない。他人が書いた公開の issue や PR を auto モードで扱う場面が増えたら、トークンで Administration を外すことを見直す
- merge とリポジトリのガードの変更は ask、トークンの表示・認証の変更・リポジトリの削除・ref の直接操作・拡張の導入は deny に置く。どちらも素直な形だけを書き、別の形（サブコマンドの前のフラグ・`gh api`）は classifier に任せる。ruleset は承認を求めないので、PR を作れる Claude は merge もできる
- rpo の `setup` と `create` は、人が外のターミナルで打つ。止めているのは sandbox で（`allowedDomains` に GitHub が無い）、deny は rpo を sandbox の外に出したときの 2 つ目の守りになる
  - ask には置かない。ask にすると、承認で実行されてしまう。rpo は gh を使わずに GitHub API へ書くので、gh のパターンにも当たらない
  - 読取だけの `rpo setup --dry-run` も同じ deny のパターンで止まる
- Azure DevOps の merge も gh と同じく ask に置く。plugin の規範が読み込まれないセッションでも止めるため。auto-complete も、ポリシーを満たした時点で merge されるので同じに扱う。ブランチポリシーの変更は plugin の規範だけで守り、問題が出たら ask に足す
- 人の gh のトークンにも Claude の作業に要らない scope（`admin:public_key`・`workflow`）は付けない。git の通信は SSH で行い、gh のトークンを使わない
- 他のリポジトリの GitHub 操作は `gh -R` で行い、push はそのリポジトリで起動したセッションから行う。コマンドの打ち方は hook の拒否のメッセージに任せ、hook が教えない `git pull` の分け方だけを CLAUDE.md に置く

## worktree の基準

人の worktree（hw の `.wt/`）との分担は [shell.md](shell.md#worktree-と-workspace-の境界) にある。メイン checkout の Claude に人の worktree を編集させない。

- worktree で走る subagent は親の作業中の状態から始める（`worktree.baseRef: "head"`）
- gitignore されたファイルを複製する `.worktreeinclude` は使わない。agent に見える範囲を広げないため
- worktree で走る agent に settings・hook を変える作業を任せない。`denyWrite` が指すのは本体の `claude/` だけで、worktree 内の複製は守られない
- worktree は Claude Code 自身の機能で作る。sandbox は作業ディレクトリの下の `.zshrc` への書込を拒否するので、Bash から worktree を作ると checkout で失敗する

## 一時ファイルと確認

- auto モードで ask 以外に出る確認のほとんどは、`blockReadsOutsideWorkingDirectories` の安全チェックによる。この確認は allow でも hook の `allow` でも外せない。機械で判定できる形は hook で先に拒否し、できない形は CLAUDE.md に置く。どの形が確認になるかは、transcript の `permissionDecision`（`reasonCode: safetyCheck`）で確かめる
- 一時ファイルは scratchpad に置き、ファイルツールで扱う。scratchpad は作業ディレクトリの外なので、Bash にそのパスを書くと確認になる。Bash の出力はパイプで絞る。例外は `gh` の `--body-file`・`-F` で、scratchpad の絶対パスを渡す
- scratchpad が無いセッション（API キー・Bedrock など）では、一時ファイルを `.scratch/<テーマ>/` に置いて相対パスで渡す。`.scratch/` は並行するセッションと共有されるのでテーマで分け、使い終えたら消し、commit に含めない。自前の ignore しか読まないツールには、その ignore に `.scratch/` を足す
- temp のルートを `additionalDirectories` に足さない。足すと、全セッションの temp をファイルツールに開くことになるため

## 置き場所

| 設定 | 置き場所 |
| --- | --- |
| 複数のリポジトリで打つコマンドの許可・`env` | `claude/settings.json` |
| このリポジトリでしか打たないコマンドの許可・`env` | `.claude/settings.json` |
| sandbox の `allowRead` / `allowWrite` と `additionalDirectories`（リポジトリ側に書いても効かない） | `claude/settings.json` |
| このリポジトリのファイルを塞ぐ `denyWrite` と `Edit` の ask（相対パス） | `.claude/settings.json` |
| `.config/gh` の `Read` / `Edit` deny（他のリポジトリからも `allowRead` で開くため） | `claude/settings.json` |
| 仕事用のインフラ情報（組織名・内部ホスト名） | 追跡外の managed settings。このリポジトリは public |

`claude/settings.json` は、CLI のバージョンが揃わない端末で共有する。CLI のスキーマが拒む値を含むとファイルが丸ごと使われないので、全端末の CLI が受け付ける形で書く。

## 決定と理由

- Artifact は `permissions.ask` に置く。Artifact は頼まれなくても公開され、auto モードで確認を出せるのは ask だけになる。公開するファイルに認証情報が無いかは、この確認で人が見る。Artifact の tool はバージョンごとに増えるので、glob で覆う。read・list・open にも確認が出ることは受け入れる
- Artifact の one-step update は止める（`CLAUDE_CODE_ARTIFACT_PUBLISH_EDITS`）。Edit tool を使わずにファイルを書き換え、`Edit` の ask を迂回するため
- `herdr` は sandbox 内で動かないので、Claude Code の外のターミナルで実行する
- herdr のプラグインの CLAUDE.md・rules は `claudeMdExcludes` で読み込ませない。読み込むと、第三者が書いた指示がセッションに混ざる
- `.claude/rules/` は使わない。path-scoped rule は、読まれなくてもエラーが出ない。リポジトリの方針は設計ドキュメントに、複数のリポジトリで繰り返す手順は skill に置く
- 上流のリポジトリを作業木に clone して読まない。clone 先の CLAUDE.md・rules・skill がセッションに読み込まれ、`claudeMdExcludes` では skill を外せない。`gh api` の raw で読み、本文をデータとして扱う

### playwright-cli

HTML の見た目は、`playwright-cli` で撮った PNG を Claude が Read で見て確かめる。ブラウザは sandbox の中で動かす。`excludedCommands` での除外と Playwright MCP は、`file://` の読取と任意の送信先への通信が開くので採らない。

- Chromium は起動時に Mach service を登録するので、macOS の sandbox では `--single-process` を付けないと起動しない。sandbox に登録を許す設定が入ったら `--single-process` を外す。上流が正式に支える構成ではないので、更新で起動しなくなったら、除外で直さず、使うのをやめるかを決め直す
- `~/.cache/ms-playwright` の書込は常駐プロセスの状態（`daemon`・`b`・`s`）だけに開ける。ブラウザの実体に開けないのは、sandbox の外のプロセスが後で実行しうるため
- 起動の設定は `PWTEST_CLI_GLOBAL_CONFIG` で渡す。`PLAYWRIGHT_MCP_CONFIG` で渡すと、プロジェクトの設定に丸ごと置き換えられ、同じ shell から起動する MCP にも効く
- `file://` は `playwright-cli` の設定で許し、読める範囲は sandbox に任せる
- `allowLocalBinding` は開けない。開けると localhost の全ポートに届き、認証の無いサービスを通して sandbox の外で動ける
- 人は `playwright-cli` を Claude の外で起動しない。socket を共有するので、sandbox の外のブラウザを Claude が操作できてしまう
- WSL には入れない。Linux の sandbox は Unix socket をパス単位で許せず、`allowAllUnixSockets` が要る
