#!/usr/bin/env bash
# sandbox.excludedCommands holds only for a bare command. Anything in front of it, a pipeline, a
# list, a newline, a command substitution, a redirection to or from a file, git's global options
# before the subcommand, or a `git clone` into an absolute, `~` or `..` path either keeps the call
# sandboxed, where `gh` has no config and github.com is not an allowed host, or runs it unsandboxed
# with an environment the pre-push hook cannot trust.
set -euo pipefail

# Drops the contents of quoted strings and descriptor duplications such as `2>&1`. A quoted string
# keeps a mark when it still breaks the exclusion: `$(` or a backquote substitutes inside double
# quotes, and a newline or a backquote inside any quotes takes the call into the sandbox. The
# second mark is `;`, not a newline, since `$(…)` drops a newline at the end of the command.
read -r -d '' filter <<'JQ' || true
.tool_input.command // ""
| gsub("(?<q>'[^']*'|\"(?:[^\"\\\\]|\\\\.)*\")";
    if (.q | startswith("\"")) and (.q | test("\\$\\(|`")) then "$("
    elif (.q | test("\n|`")) then ";"
    else "''" end)
| gsub("[<>]&[0-9-]"; "")
JQ
command="$(jq -r "$filter")"

s='[[:space:]]+'
network="(push|fetch|clone|ls-remote|remote${s}(update|prune))"
target="(git${s}${network}([^[:alnum:]_-]|$)|gh${s})"
excluded="(^|[^[:alnum:]_-])${target}"
bare="^[[:space:]]*${target}"
git_opts="(^|[^[:alnum:]_-])git(${s}-[^[:space:]]+(${s}[^-[:space:]][^[:space:]]*)?)+${s}${network}([[:space:]]|$)"
compound=$'\n|\\||&|;|\\$\\(|`|[<>]'
clone_path="(^|[^[:alnum:]_-])git${s}clone(${s}[^[:space:]]+)*${s}(/|~|([^[:space:]]*/)?[.][.](/|[[:space:]]|$))"

# Unlike git and gh, the script has a closed set of arguments, so only its exact form passes. The
# filter above turns `2>&1` into `2`.
own='~/\.claude/open-worktree\.sh'
own_bare="^ *${own}( --existing)? [[:alnum:]_][[:alnum:]._/@+#-]*( 2)? *$"
if [[ "$command" =~ $own ]] && ! [[ "$command" =~ $own_bare ]]; then
  cat >&2 <<'MSG'
~/.claude/open-worktree.sh を、決まった形以外で実行しようとしています。

sandbox の外で動くので、前置き（`VAR=…`・`cd`・`bash` など）・連結・リダイレクト・引用符・変数を付けず、
次のどちらかの形で単体で実行してください（`2>&1` は使えます）。

  ~/.claude/open-worktree.sh <新しいブランチ名>
  ~/.claude/open-worktree.sh --existing <今あるブランチ名>

実行せず引数として書いただけなら、パスを引用符で囲めば通ります。
MSG
  exit 2
fi

# Matched in-process: `printf | grep -q` under pipefail reads an early match on a long
# command as no match, since grep exits and printf dies of SIGPIPE.
if [[ "$command" =~ $git_opts ]] || [[ "$command" =~ $clone_path ]] ||
  { [[ "$command" =~ $excluded ]] && { ! [[ "$command" =~ $bare ]] || [[ "$command" =~ $compound ]]; }; }; then
  cat >&2 <<'MSG'
git / gh を、sandbox の除外が当てにできない形で実行しようとしています。

sandbox.excludedCommands は、行頭に裸で置いた単体のコマンドにしか確実には効きません。前置き
（`cd`・`env`・`nice`・`VAR=…` など）、パイプ・`&`・`&&`・`;`・改行（引用符の中を含む）・引用符の中のバッククォート・
コマンド置換、ファイルへのリダイレクト
（`2>/dev/null` を含む）、`git -C` などサブコマンドの前のオプション、絶対パス・`~`・`..` を含む
`git clone` の行き先があると、sandbox 内で動いて GitHub や gh の設定に届かない（CONNECT 403 や設定
読取エラーになる）か、push の判定（pre-push）を当てにできない環境で動きます。

作業ディレクトリで裸のまま実行してください（`2>&1` は使えます）。他のリポジトリの GitHub 操作は
`gh -R <owner>/<repo>` で行えます。上流のソースを読むための clone は、作業ディレクトリの中に作らず、
`! git clone --no-checkout <url> ~/repos/<host>/<path>` をユーザーに頼んでください。
ファイルの展開が要る clone は、`--no-checkout` を外して同じように頼んでください。
出力を絞るときは `--json` / `--jq` などツール自身のオプションを使うか、まず裸で実行してから結果を読んでください。複数行の本文は `$(cat <<EOF ...)` やリダイレクトではなく、Write tool で
scratchpad に書いたファイルを絶対パスで `--body-file` / `-F` に渡してください（scratchpad の無いセッションでは
作業ディレクトリの `.scratch/<テーマ>/` に書いて相対パスで渡します）。

git / gh を実行せず引数として書いただけ（`rg gh README.md` など）なら、その語を引用符で囲めば通ります。
MSG
  exit 2
fi

exit 0
