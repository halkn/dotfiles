#!/usr/bin/env bash
# PreToolUse(Bash): refuse command shapes that permissions.blockReadsOutsideWorkingDirectories turns
# into a permission prompt even in auto mode, that are known to fail, or that touch what a parallel
# session is using, when a file tool or another plain form does the job.
#
# The hook runs before that prompt, so a refusal costs one retry instead of a human approval. Only
# shapes with a mechanical replacement are listed. Reads that need an outside path, and shapes this
# cannot tell apart from them (a path under ~/.claude, a path held in a variable), are left to the
# prompt.
set -euo pipefail

# Words inside quotes are data (`rg 'sed -i'`, `git commit -m "cd x"`), so the command-name rules
# match against the command with quoted strings emptied. A variable is data only inside single
# quotes (`rg '$TMPDIR'`); "$TMPDIR/x" still expands.
# The fourth form is the code of a gh --jq program: the program as gh receives it, with the text of
# its jq strings replaced by `x` and the code of `\(...)` kept (`"\(.title) [draft]"` holds no `[`
# of code). A regex cannot pair the parens, since `\(...)` can hold strings that hold `\(...)`
# again, so jq_code walks the program with a stack. gh keeps the last --jq, and one inside a
# quoted argument (`--title 'x --jq [.a]'`) is data.
# One jq run for all four forms, NUL-separated: the hook runs on every Bash call. A NUL inside
# the command would shift the fields, so it is dropped, as bash drops it from a $(...).
read -r -d '' split <<'JQ' || true
def quoted: "'[^']*'|\"(?:[^\"\\\\]|\\\\.)*\"";
def strip($all): gsub("(?<q>" + quoted + ")"; if $all or (.q | startswith("'")) then "''" else .q end);
def jq_prog: [match(quoted; "g") | [.offset, .offset + .length]] as $spans
  | [match("\\s(?:--jq|-q)(?:=|\\s+)(" + quoted + "|[^\\s'\"]+)"; "g")
      | .offset as $o | select(all($spans[]; $o < .[0] or $o >= .[1])) | .captures[0].string]
  | (last // "")
  | if startswith("'") then .[1:-1]
    elif startswith("\"") then .[1:-1] | gsub("\\\\(?<c>[\\\\\"$`])"; .c)
    else . end;
def jq_code: reduce (explode[] | [.] | implode) as $c ({o: "", st: [0], esc: false};
  .st[-1] as $t
  | if $t == "s" then
      if .esc then .esc = false | if $c == "(" then .st += [1] | .o += "(" else .o += "xx" end
      elif $c == "\\" then .esc = true
      elif $c == "\"" then .st |= .[:-1] | .o += "\""
      else .o += "x" end
    else
      (if $c == "\"" then .st += ["s"]
       elif $c == "(" then .st[-1] = $t + 1
       elif $c == ")" and $t == 1 and (.st | length) > 1 then .st |= .[:-1]
       elif $c == ")" and $t > 0 then .st[-1] = $t - 1
       else . end)
      | .o += $c
    end) | .o;
(.cwd // "" | gsub("\u0000"; "")) as $cwd
| (.tool_input.command // "" | gsub("\u0000"; ""))
| ., strip(true), strip(false), (if test("\\A\\s*gh\\s") then jq_prog | jq_code | gsub("\\bas\\s+\\["; "as (") else "" end), $cwd
| ., "\u0000"
JQ
{
  IFS= read -r -d '' raw
  IFS= read -r -d '' unquoted
  IFS= read -r -d '' unquoted_single
  IFS= read -r -d '' jq_code
  IFS= read -r -d '' cwd
} < <(jq -j "${split}")

s='[[:space:]]'
nl=$'\n'
at="(^|[;&|({${nl}]|(then|do|else)${s}|-exec(dir)?${s})${s}*"
prefix="([[:alpha:]_][[:alnum:]_]*=[^[:space:]]*${s}+)*(xargs(${s}+-[^[:space:]]+)*${s}+)?"
cd_cmd="${at}${prefix}(cd|pushd)(${s}|$)"
# Only these global options take the next word as their value; after any other, it is the subcommand.
git_opt="((-C|-c|--git-dir|--work-tree|--namespace|--config-env|--attr-source)${s}+[^[:space:]]+|-[^Cc[:space:]][^[:space:]]*)"
git_pull="${at}${prefix}git(${s}+${git_opt})*${s}+pull([;&|)<>[:space:]]|$)"
playwright_cmd="${at}${prefix}playwright-cli(([;&|)[:space:]].*)?)$"
playwright_launch="(^|${s})--(config|browser)(=|${s}|$)"
# Commands that touch no session.
playwright_plain="^${s}*((list|--help|--version|-h|-V)(${s}.*)?)?$"
playwright_all="^${s}*(-[^[:space:]]*${s}+)*(close|kill)-all([<>[:space:]]|$)"
playwright_session="(^|${s})-s=([^[:space:]]+)"
# A quoted sed script that opens with an address range (`/re/` or `\#re#`) is read as a path.
sed_cmd="${at}${prefix}sed${s}(.*)$"
blank='[[:blank:]]'
shell_word="([^[:space:];&|()'\"\\\\]|\\\\.|'[^']*'|\"([^\"\\\\]|\\\\.)*\")+"
address="^['\"][0-9,\$]*(/|\\\\)"
# The letters before e / f in a short option cluster, then e / f, then its attached value.
short_opts='^-([[:upper:]abcdghijklmnopqrstuvwxyz]*)([ef]?)(.*)$'
# Operands that are values of other options: -l's line length and BSD -i's suffix (`-i ''`,
# `-i .bak`). No sed script starts with `.`.
option_value="^([0-9]+|''|\"\"|['\"]?\\..*)$"
# A redirection; with nothing after the operator, the next word is its target.
redirect='^[0-9]*[<>]+(.*)$'
temp_var='\$\{?TMPDIR'
temp_path="(^|[[:space:]=:'\"<>])(/private)?/tmp/claude[-/]"
# gh reads an absolute --body-file / -F path outside the sandbox without the prompt. $TMPDIR is
# refused for gh too, since it expands to another directory outside the sandbox.
bare_gh="^${s}*gh${s}"
# gh runs outside the sandbox, where the safety check prompts on a --jq that builds an array
# (`[.a, .b]`, `[.x[] | ...]`) but not on indexing (`.x[0]`, `.[]`, `.["k"]`). A `[` right after a
# name, `.`, `]`, `)`, `?` or a string indexes; anywhere else it opens an array. The pattern after
# `as` (`as [$x]`) destructures and builds nothing, so jq_code is fed with it turned into `as (`.
jq_flag="${s}(--jq|-q)(=|${s})"
jq_array="(^|[^][:alnum:]_.)?\"])\\["
# A raw response is the file itself, so --jq works only on a JSON file; the path suffix stands in
# for that. Refusing saves no retry over the gh error, but its message says what to do instead.
# `vnd.github.raw+json` is a JSON response whose markdown fields come raw, so it is left alone.
raw_accept='vnd\.github\.raw([^+]|$)'
json_path="\\.json([?'\"[:space:]]|$)"

refuse() {
  printf '%s\n' "$1" >&2
  exit 2
}

# sed_address <words of one sed command>: whether a script argument opens with an address. The
# script is each -e / --expression value, or without them the first operand; the other operands
# are files.
sed_address() {
  local words=$1 w value first='' given='' want_script='' skip=''
  while [[ "${words}" =~ ^${blank}*(${shell_word}) ]]; do
    w=${BASH_REMATCH[1]}
    words=${words:${#BASH_REMATCH[0]}}
    if [ -n "${skip}" ]; then
      skip=''
      continue
    fi
    if [ -n "${want_script}" ]; then
      want_script=''
      [[ "${w}" =~ ${address} ]] && return 0
      continue
    fi
    if [[ "${w}" =~ ${redirect} ]]; then
      [ -n "${BASH_REMATCH[1]}" ] || skip=1
      continue
    fi
    case "${w}" in
      --expression) given=1 want_script=1 ;;
      --expression=*)
        given=1
        [[ "${w#*=}" =~ ${address} ]] && return 0
        ;;
      --file | --file=*) given=1 ;;
      --*) ;;
      -?*)
        [[ "${w}" =~ ${short_opts} ]] || continue
        value=${BASH_REMATCH[3]}
        case "${BASH_REMATCH[2]}" in
          e)
            given=1
            [ -n "${value}" ] || want_script=1
            ;;
          f) given=1 value='' ;;
        esac
        # Without e, a quoted script stuck to the cluster (`-n'/re/p'`) is checked too.
        [[ "${value}" =~ ${address} ]] && return 0
        ;;
      *) [ -n "${first}" ] || [[ "${w}" =~ ${option_value} ]] || first=${w} ;;
    esac
  done
  [ -z "${given}" ] && [[ "${first}" =~ ${address} ]]
}

rest=${raw//\\${nl}/ }
while [[ "${rest}" == *sed* ]] && [[ "${rest}" =~ ${sed_cmd} ]]; do
  rest=${BASH_REMATCH[${#BASH_REMATCH[@]}-1]}
  [[ "${rest}" =~ ^((${blank}*${shell_word})*) ]]
  if sed_address "${BASH_REMATCH[1]}"; then
    refuse 'sed の `/re/` アドレスはパスとみなされて確認になるため止めました。
行範囲の抜き出しは `rg -n -A <行数> <pattern> <file>` か、Read tool の offset / limit で行ってください。'
  fi
done

if [[ "${unquoted}" =~ ${cd_cmd} ]]; then
  refuse '`cd` は shell parser が追えなくなり確認になるため止めました。
作業ディレクトリからの相対パスで指定してください。cwd が要るツールには `go -C`・`git -C`（push・fetch・clone・ls-remote を除く）などを使ってください。'
fi

# `git pull` is not in sandbox.excludedCommands, since it also writes the work tree.
if [[ "${unquoted}" =~ ${git_pull} ]]; then
  refuse '`git pull` は sandbox の除外に入っておらず、リモートに届かず失敗するため止めました。
`git fetch` と `git merge` に分け、別々の Bash で実行してください。'
fi

# Without -s every repo shares one browser, and --config / --browser replace the settings that let
# it start inside the sandbox.
rest=${unquoted//\\${nl}/ }
while [[ "${rest}" =~ ${playwright_cmd} ]]; do
  rest=${BASH_REMATCH[${#BASH_REMATCH[@]}-1]}
  [[ "${rest}" =~ ^([^\;\&\|\)${nl}]*) ]]
  args=${BASH_REMATCH[1]}
  if [[ "${args}" =~ ${playwright_launch} ]]; then
    refuse '`playwright-cli` の `--config`・`--browser` は、sandbox の中で起動する設定を外すため止めました。
どちらも付けずに実行してください。'
  fi
  if [[ "${args}" =~ ${playwright_plain} ]]; then
    continue
  fi
  if [[ "${args}" =~ ${playwright_all} ]]; then
    refuse '`playwright-cli` の `close-all`・`kill-all` は、`-s=` を付けても他のリポジトリのブラウザまで閉じ、並行するセッションの作業を壊すため止めました。
自分のブラウザだけを `playwright-cli -s=<作業ディレクトリ名> close` で閉じてください。'
  fi
  if [ -n "${cwd}" ] &&
    ! { [[ "${args}" =~ ${playwright_session} ]] &&
      [[ "${BASH_REMATCH[2]}" == "${cwd##*/}" || "${BASH_REMATCH[2]}" == *[\'\"]* ]]; }; then
    refuse "\`playwright-cli\` に \`-s=${cwd##*/}\`（作業ディレクトリ名）が無いため止めました。付けないと全リポジトリでブラウザを共有し、並行するセッションのページと入れ替わります。
全てのコマンドに \`-s=${cwd##*/}\` を付けてください。"
  fi
done

if [[ "${unquoted_single}" =~ ${temp_var} ]] ||
  { [[ "${raw}" =~ ${temp_path} ]] && ! [[ "${unquoted}" =~ ${bare_gh} ]]; }; then
  refuse 'scratchpad・`$TMPDIR` は作業ディレクトリの外にあり、Bash のコマンドに書くと確認になるため止めました。
scratchpad のファイルは Read / Write / Edit tool で扱い、Bash の出力はファイルに書かずパイプで絞ってください。Bash で読み書きするファイルが要るなら、作業ディレクトリの `.scratch/<テーマ>/` に置いて相対パスで渡してください。`gh` の `--body-file` / `-F` には scratchpad の絶対パスを渡せます（`$TMPDIR` は `gh` の動く sandbox の外では別の場所を指すので使えません）。'
fi

if [[ "${unquoted}" =~ ${bare_gh} ]] && [[ "${unquoted}" =~ ${jq_flag} ]]; then
  if [[ "${raw}" =~ ${raw_accept} ]] && ! [[ "${raw}" =~ ${json_path} ]]; then
    refuse '`Accept: application/vnd.github.raw` の応答はファイルそのもので、JSON ファイル以外に `--jq` を付けると失敗するため止めました（JSON かどうかはパスの拡張子 `.json` で判定しています）。
`--jq` を外して本文をそのまま受け取ってください。'
  fi
  if [[ "${jq_code}" =~ ${jq_array} ]]; then
    refuse 'gh の `--jq` で配列を組む形（`[.a, .b]`・`[.x[] | …]`）は shell parser が追えず確認になるため止めました。
複数の値は文字列補間（`.[] | "\(.a)\t\(.b)"`）で並べ、配列の要素をまとめるときは `.x | map(.name) | join(",")` を使ってください。添字（`.x[0]`・`.[]`）はそのまま使えます。'
  fi
fi

# git switch / checkout / merge / restore that write a path under the sandbox denyWrite of the
# repo's .claude/settings.json fail halfway inside the sandbox and leave the work tree mixed. The
# paths differ per repo, so only the list that repo declares is read, and a repo without it is
# left alone. A shape
# whose target this cannot work out (quoted or expanded words, an unknown ref, --orphan, --patch)
# is let through to the sandbox failure, since refusing it would leave no way to approve it.
git_subs='switch|checkout|merge|restore'
git_write="${at}git${s}+(${git_subs})(${s}|$)"
if ! [[ "${unquoted}" =~ ${git_write} ]] || [ -z "${cwd}" ]; then
  exit 0
fi
top=$(git -C "${cwd}" rev-parse --show-toplevel 2>/dev/null) || exit 0
[ -f "${top}/.claude/settings.json" ] || exit 0
denied=()
while IFS= read -r d; do
  [ -n "${d}" ] && denied+=("${d%/}")
done < <(jq -r '.sandbox.filesystem.denyWrite[]? | strings | select(test("^(/|~|\\.\\.(/|$))") | not) | sub("^\\./"; "")' \
  "${top}/.claude/settings.json" 2>/dev/null || true)
[ "${#denied[@]}" -gt 0 ] || exit 0
denied_specs=("${denied[@]/#/:(top)}")

commit_of() {
  local ref=$1
  [ "${ref}" = - ] && ref='@{-1}'
  git -C "${cwd}" rev-parse --verify --quiet "${ref}^{commit}" 2>/dev/null
}
# The remote-tracking branch that `git switch <name>` and `git checkout <name>` would start from:
# git takes <remote>/<name> only when exactly one remote has it.
remote_of() {
  local r c found=''
  while IFS= read -r r; do
    if c=$(git -C "${cwd}" rev-parse --verify --quiet "refs/remotes/${r}/$1" 2>/dev/null); then
      [ -z "${found}" ] || return 1
      found=${c}
    fi
  done < <(git -C "${cwd}" remote 2>/dev/null || true)
  [ -n "${found}" ] && printf '%s\n' "${found}"
}
# `git switch` without --detach takes only a branch.
branch_of() {
  case "$1" in
    - | @\{-*\}) commit_of "$1" ;;
    *) git -C "${cwd}" rev-parse --verify --quiet "refs/heads/$1" 2>/dev/null || remote_of "$1" ;;
  esac
}
hit=''
# under_denied <file>...: sets hit.
under_denied() {
  local f d
  for f in "$@"; do
    for d in "${denied[@]}"; do
      if [ "${f}" = "${d}" ] || [ "${f#"${d}"/}" != "${f}" ]; then
        hit=${f}
        return 0
      fi
    done
  done
  return 1
}
# diff_hits <git diff args>...
# -z: core.quotePath would quote non-ASCII names, and they would no longer start with the path.
diff_hits() {
  local f
  local -a files=()
  while IFS= read -r -d '' f; do
    files+=("${f}")
  done < <(git -C "${cwd}" diff --name-only -z --no-relative "$@" 2>/dev/null || true)
  [ "${#files[@]}" -gt 0 ] && under_denied "${files[@]}"
}
# tree_hits <tree-ish, or empty for the index> <path>...
tree_hits() {
  local c=''
  if [ -n "$1" ]; then
    c=$(commit_of "$1") || return 1
  fi
  shift
  [ "$#" -gt 0 ] || return 1
  diff_hits ${c:+"${c}"} -- "$@"
}
# writes_denied <sub> <args>...
writes_denied() {
  local sub=$1 a create='' detach='' force='' staged='' worktree='' source='' dd='' skip='' want_source=''
  local -a pos=() paths=()
  shift
  for a in "$@"; do
    if [ -n "${want_source}" ]; then
      source=${a} want_source=''
      continue
    fi
    if [ -n "${skip}" ]; then
      skip=''
      continue
    fi
    if [ -n "${dd}" ]; then
      paths+=("${a}")
      continue
    fi
    case "${sub}:${a}" in
      *:--) dd=1 ;;
      *:--orphan* | *:-p | *:--patch | *:--pathspec-from-file* | merge:--abort | merge:--continue | merge:--quit | merge:--skip)
        return 1
        ;;
      switch:-c | switch:-C | switch:--create | switch:--force-create | checkout:-b | checkout:-B)
        create=1 skip=1
        ;;
      switch:-[cC]?* | switch:--create=* | switch:--force-create=* | checkout:-[bB]?*) create=1 ;;
      switch:-d | switch:--detach) detach=1 ;;
      switch:-f | switch:--force | switch:--discard-changes | checkout:-f | checkout:--force) force=1 ;;
      merge:-m | merge:-F | merge:-s | merge:-X | merge:--file | merge:--strategy | merge:--strategy-option | merge:--into-name)
        skip=1
        ;;
      restore:-s | restore:--source) want_source=1 ;;
      restore:--source=*) source=${a#--source=} ;;
      restore:-s?*) source=${a#-s} ;;
      restore:--staged) staged=1 ;;
      restore:--worktree) worktree=1 ;;
      restore:-[SW]*)
        [[ "${a}" == *S* ]] && staged=1
        [[ "${a}" == *W* ]] && worktree=1
        ;;
      *:-?*) ;;
      *) pos+=("${a}") ;;
    esac
  done
  local c
  case "${sub}" in
    merge)
      [ "${#pos[@]}" -gt 0 ] || return 1
      for a in "${pos[@]}"; do
        c=$(commit_of "${a}") || return 1
        diff_hits "HEAD...${c}" -- "${denied_specs[@]}" && return 0
      done
      return 1
      ;;
    restore)
      [ -n "${staged}" ] && [ -z "${worktree}" ] && return 1
      # With both, git restores the work tree from HEAD, not from the index.
      [ -n "${staged}" ] && [ -z "${source}" ] && source=HEAD
      tree_hits "${source}" ${pos[@]+"${pos[@]}"} ${paths[@]+"${paths[@]}"}
      return
      ;;
  esac
  # switch / checkout: a ref to move to, or for checkout, paths to check out from a tree or the index.
  if [ "${sub}" = checkout ] && [ -n "${dd}" ]; then
    [ "${#pos[@]}" -le 1 ] || return 1
    tree_hits "${pos[0]:-}" ${paths[@]+"${paths[@]}"}
    return
  fi
  if [ "${#pos[@]}" -eq 0 ]; then
    # `git checkout -f` alone resets the work tree to HEAD.
    [ "${sub}" = checkout ] && [ -n "${force}" ] && diff_hits HEAD -- "${denied_specs[@]}"
    return
  fi
  if [ "${sub}" = switch ] && [ -z "${create}" ] && [ -z "${detach}" ]; then
    c=$(branch_of "${pos[0]}") || return 1
  elif c=$(commit_of "${pos[0]}"); then
    if [ "${sub}" = checkout ] && [ "${#pos[@]}" -gt 1 ]; then
      diff_hits "${c}" -- "${pos[@]:1}"
      return
    fi
  elif [ -n "${create}" ] || ! c=$(remote_of "${pos[0]}"); then
    # Not a ref, so checkout reads the words as paths.
    [ "${sub}" = checkout ] && [ -z "${create}" ] || return 1
    tree_hits '' "${pos[@]}"
    return
  fi
  # A forced move also discards the work tree changes.
  [ -n "${force}" ] && diff_hits HEAD -- "${denied_specs[@]}" && return 0
  diff_hits HEAD "${c}" -- "${denied_specs[@]}"
}

# Quoted strings are emptied in `unquoted`, so a word holding one is an undeterminable target.
# Braces are not separators, since a ref holds them (`@{u}`); a group's `{` is a word of its own.
separator='[;&|()]'
segments=${unquoted//>&/>}
segments=${segments//${separator}/${nl}}
while IFS= read -r seg; do
  read -ra words <<<"${seg}"
  while [ "${#words[@]}" -gt 0 ] && [[ "${words[0]}" =~ ^(then|do|else|\{)$ ]]; do
    words=("${words[@]:1}")
  done
  [ "${#words[@]}" -ge 2 ] && [ "${words[0]}" = git ] || continue
  [[ "${words[1]}" =~ ^(${git_subs})$ ]] || continue
  args=()
  redirect=''
  for w in "${words[@]:2}"; do
    if [ -n "${redirect}" ]; then
      redirect=''
      continue
    fi
    case "${w}" in
      *\'* | *\"* | *\$* | *\`* | *\\* | ~*) continue 2 ;;
      *[\<\>]) redirect=1 ;;
      *[\<\>]*) ;;
      *) args+=("${w}") ;;
    esac
  done
  if writes_denied "${words[1]}" ${args[@]+"${args[@]}"}; then
    refuse "sandbox の denyWrite で塞いだパス（\`${hit}\`）を書き換えるため止めました。sandbox の中では途中まで進んで失敗し、作業ツリーが新旧混在になります。
ユーザーに次の 1 行を頼んでください:
! git ${words[1]}${args[@]+ ${args[*]}}"
  fi
done <<<"${segments}"

exit 0
