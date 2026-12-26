#!/usr/bin/env bash
# PreToolUse(Bash): refuse command shapes known to fail here, or that touch what a parallel session
# is using, and name the plain form that works. The auto mode classifier decides outside paths.
set -euo pipefail

# Words inside quotes are data (`git commit -m "git pull"`), so the command-name rules match against
# the command with quoted strings emptied. A variable is data only inside single quotes.
# One jq run, NUL-separated: the hook runs on every Bash call. A NUL inside the command would shift
# the fields, so it is dropped, as bash drops it from a $(...).
read -r -d '' split <<'JQ' || true
def strip($all): gsub("(?<q>'[^']*'|\"(?:[^\"\\\\]|\\\\.)*\")"; if $all or (.q | startswith("'")) then "''" else .q end);
(.cwd // "" | gsub("\u0000"; "")) as $cwd
| (.tool_input.command // "" | gsub("\u0000"; ""))
| ., strip(true), strip(false), $cwd
| ., "\u0000"
JQ
{
  IFS= read -r -d '' raw
  IFS= read -r -d '' unquoted
  IFS= read -r -d '' unquoted_single
  IFS= read -r -d '' cwd
} < <(jq -j "${split}")

s='[[:space:]]'
nl=$'\n'
at="(^|[;&|({${nl}]|(then|do|else)${s}|-exec(dir)?${s})${s}*"
prefix="([[:alpha:]_][[:alnum:]_]*=[^[:space:]]*${s}+)*(xargs(${s}+-[^[:space:]]+)*${s}+)?"
# Only these global options take the next word as their value; after any other, it is the subcommand.
git_opt="((-C|-c|--git-dir|--work-tree|--namespace|--config-env|--attr-source)${s}+[^[:space:]]+|-[^Cc[:space:]][^[:space:]]*)"
git_pull="${at}${prefix}git(${s}+${git_opt})*${s}+pull([;&|)<>[:space:]]|$)"
playwright_cmd="${at}${prefix}playwright-cli(([;&|)[:space:]].*)?)$"
playwright_launch="(^|${s})--(config|browser)(=|${s}|$)"
# Commands that touch no session.
playwright_plain="^${s}*((list|--help|--version|-h|-V)(${s}.*)?)?$"
playwright_all="^${s}*(-[^[:space:]]*${s}+)*(close|kill)-all([<>[:space:]]|$)"
playwright_session="(^|${s})-s=([^[:space:]]+)"
bare_gh="^${s}*gh${s}"
temp_var='\$\{?TMPDIR'
jq_flag="${s}(--jq|-q)(=|${s})"
# A raw response is the file itself, so --jq works only on a JSON file; the path suffix stands in
# for that. Refusing saves no retry over the gh error, but its message says what to do instead.
# `vnd.github.raw+json` is a JSON response whose markdown fields come raw, so it is left alone.
raw_accept='vnd\.github\.raw([^+]|$)'
json_path="\\.json([?'\"[:space:]]|$)"

refuse() {
  printf '%s\n' "$1" >&2
  exit 2
}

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

if [[ "${unquoted}" =~ ${bare_gh} ]]; then
  if [[ "${unquoted_single}" =~ ${temp_var} ]]; then
    refuse '`gh` は sandbox の外で動き、`$TMPDIR` が別の場所を指すため止めました。
scratchpad の絶対パスか、作業ディレクトリからの相対パスを書いてください。'
  fi
  if [[ "${unquoted}" =~ ${jq_flag} ]] && [[ "${raw}" =~ ${raw_accept} ]] && ! [[ "${raw}" =~ ${json_path} ]]; then
    refuse '`Accept: application/vnd.github.raw` の応答はファイルそのもので、JSON ファイル以外に `--jq` を付けると失敗するため止めました（JSON かどうかはパスの拡張子 `.json` で判定しています）。
`--jq` を外して本文をそのまま受け取ってください。'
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
