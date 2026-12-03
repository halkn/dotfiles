#!/usr/bin/env bash
# PreToolUse(Bash): refuse command shapes that permissions.blockReadsOutsideWorkingDirectories turns
# into a permission prompt even in auto mode, or that are known to fail, when a file tool or another
# plain form does the job.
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
# A sed script that opens with an address range (`/re/` or `\#re#`) is read as a path.
address="${at}${prefix}sed${s}[^;&|${nl}]*['\"][0-9,\$]*(/|\\\\)"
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

if [[ "${raw}" =~ ${address} ]]; then
  refuse 'sed の `/re/` アドレスはパスとみなされて確認になるため止めました。
行範囲の抜き出しは `rg -n -A <行数> <pattern> <file>` か、Read tool の offset / limit で行ってください。'
fi

if [[ "${unquoted}" =~ ${cd_cmd} ]]; then
  refuse '`cd` は shell parser が追えなくなり確認になるため止めました。
作業ディレクトリからの相対パスで指定してください。cwd が要るツールには `go -C`・`cargo --manifest-path`・`git -C`（push・fetch・clone・ls-remote を除く）などを使ってください。'
fi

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
# paths differ per repo and that file is their source, so a repo without it is left alone. A shape
# whose target this cannot work out (quoted or expanded words, an unknown ref, --orphan, --patch)
# is let through to the sandbox failure, since refusing it would leave no way to approve it.
git_write="(^|[;&|({${nl}]|(then|do|else)${s})${s}*git${s}+(switch|checkout|merge|restore)(${s}|$)"
if ! [[ "${unquoted}" =~ ${git_write} ]] || [ -z "${cwd}" ]; then
  exit 0
fi
top=$(git -C "${cwd}" rev-parse --show-toplevel 2>/dev/null) || exit 0
[ -f "${top}/.claude/settings.json" ] || exit 0
denied=()
while IFS= read -r d; do
  [ -n "${d}" ] && denied+=("${d%/}")
done < <(jq -r '.sandbox.filesystem.denyWrite[]? | strings | select(test("^(\\./)?[^/~.]")) | sub("^\\./"; "")' \
  "${top}/.claude/settings.json" 2>/dev/null || true)
[ "${#denied[@]}" -gt 0 ] || exit 0

commit_of() {
  local ref=$1
  [ "${ref}" = - ] && ref='@{-1}'
  git -C "${cwd}" rev-parse --verify --quiet "${ref}^{commit}" 2>/dev/null
}
# The remote-tracking branch that `git switch <name>` and `git checkout <name>` would start from.
remote_of() {
  local refs
  refs=$(git -C "${cwd}" for-each-ref --format='%(objectname)' "refs/remotes/*/$1" 2>/dev/null) || return 1
  [ -n "${refs}" ] && [ "${refs}" = "${refs%%"${nl}"*}" ] && printf '%s\n' "${refs}"
}
hit=''
# under_denied <file>...: set hit to the first repo-relative file under a denied path.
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
# diff_hits <git diff args>...: whether the files the diff names reach a denied path.
diff_hits() {
  local files
  files=$(git -C "${cwd}" diff --name-only --no-relative "$@" 2>/dev/null) || return 1
  [ -n "${files}" ] || return 1
  local IFS=${nl}
  # shellcheck disable=SC2086 # one file per line
  under_denied ${files}
}
# writes_denied <sub> <args>...: whether `git <sub> <args>` writes under a denied path. skip is
# set by an option that takes the next word as its value, to `source` for restore's tree.
writes_denied() {
  local sub=$1 a create='' staged='' worktree='' source='' dd='' skip=''
  local -a pos=() paths=()
  shift
  for a in "$@"; do
    if [ -n "${skip}" ]; then
      [ "${skip}" = source ] && source=${a}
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
      merge:-m | merge:-F | merge:-s | merge:-X | merge:--file | merge:--strategy | merge:--strategy-option | merge:--into-name)
        skip=1
        ;;
      restore:-s | restore:--source) skip=source ;;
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
        diff_hits "HEAD...${c}" -- "${denied[@]/#/:(top)}" && return 0
      done
      return 1
      ;;
    restore)
      [ -n "${staged}" ] && [ -z "${worktree}" ] && return 1
      paths=(${pos[@]+"${pos[@]}"} ${paths[@]+"${paths[@]}"})
      [ "${#paths[@]}" -gt 0 ] || return 1
      if [ -n "${source}" ]; then
        c=$(commit_of "${source}") || return 1
        diff_hits "${c}" -- "${paths[@]}"
      else
        diff_hits -- "${paths[@]}"
      fi
      return
      ;;
  esac
  # switch / checkout: a ref to move to, or for checkout, paths to check out from a tree or the index.
  if [ "${sub}" = checkout ] && [ -n "${dd}" ]; then
    [ "${#paths[@]}" -gt 0 ] || return 1
    case "${#pos[@]}" in
      0) diff_hits -- "${paths[@]}" ;;
      1) c=$(commit_of "${pos[0]}") && diff_hits "${c}" -- "${paths[@]}" ;;
      *) return 1 ;;
    esac
    return
  fi
  [ "${#pos[@]}" -gt 0 ] || return 1
  if c=$(commit_of "${pos[0]}"); then
    if [ "${sub}" = checkout ] && [ "${#pos[@]}" -gt 1 ]; then
      diff_hits "${c}" -- "${pos[@]:1}"
      return
    fi
  elif [ -z "${create}" ] && c=$(remote_of "${pos[0]}"); then
    :
  elif [ "${sub}" = checkout ] && [ -z "${create}" ]; then
    diff_hits -- "${pos[@]}"
    return
  else
    return 1
  fi
  diff_hits HEAD "${c}" -- "${denied[@]/#/:(top)}"
}

# Quoted strings are emptied in `unquoted`, so a word holding one is an undeterminable target.
separator='[;&|(){}]'
segments=${unquoted//>&/>}
segments=${segments//${separator}/${nl}}
while IFS= read -r seg; do
  read -ra words <<<"${seg}"
  while [ "${#words[@]}" -gt 0 ] && [[ "${words[0]}" =~ ^(then|do|else)$ ]]; do
    words=("${words[@]:1}")
  done
  [ "${#words[@]}" -ge 2 ] && [ "${words[0]}" = git ] || continue
  [[ "${words[1]}" =~ ^(switch|checkout|merge|restore)$ ]] || continue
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
