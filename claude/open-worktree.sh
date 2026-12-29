#!/usr/bin/env bash
# Opens a branch in a worktree under .claude/worktrees and, inside herdr, moves the calling pane to
# the worktree's workspace. Runs outside the Claude Code sandbox, and herdr starts a shell in the
# worktree there, so mise can run what the branch's mise.toml says. Hence a plain <branch> takes
# only what the remote says its default branch is, never refs, which the sandbox can rewrite.
set -euo pipefail
# The sandbox can write refs/replace/*, which swaps the content of a commit at checkout.
export GIT_NO_REPLACE_OBJECTS=1

warn() { printf 'open-worktree: %s\n' "$1" >&2; }
die() {
  warn "$1"
  exit 1
}

existing=
if [[ ${1-} == --existing ]]; then
  existing=1
  shift
fi
branch=${1-}
if [[ $# -ne 1 || $branch == -* ]] || ! git check-ref-format "refs/heads/$branch"; then
  die '使い方: open-worktree.sh [--existing] <ブランチ名>'
fi

list="$(git worktree list --porcelain)"
main="${list%%$'\n'*}"
main="$(cd "${main#worktree }" && pwd -P)"
path=$main/.claude/worktrees/$branch

# A symlink on the way would put the checkout outside the repository.
place() {
  local dir=$main part
  local -a parts
  IFS=/ read -r -a parts <<<".claude/worktrees/$branch"
  for part in "${parts[@]}"; do
    dir+=/$part
    [[ ! -L $dir ]] || die "$dir が symlink なので、worktree を作りません"
  done
  [[ ! -e $path ]] || die "$path が既にあります"
}
has() { git show-ref -q --verify "$1"; }

if [[ -z $existing ]]; then
  has "refs/heads/$branch" && die "$branch は既にあります。開くなら --existing を付けます"
  taken="$(git ls-remote origin "refs/heads/$branch")"
  [[ -z $taken ]] || die "$branch は origin に既にあります。開くなら --existing を付けます"
  place
  # Not FETCH_HEAD, which another session's fetch overwrites.
  start="$(git ls-remote origin HEAD)"
  start="${start%%[[:space:]]*}"
  [[ -n $start ]] || die 'origin の既定ブランチが分かりません'
  git fetch -q origin HEAD
  git worktree add --no-track -b "$branch" "$path" "$start" >&2
else
  remote=refs/remotes/origin/$branch
  git fetch -q origin "+refs/heads/$branch:$remote" ||
    warn "origin から $branch を取得できないので、手元のブランチを使います"
  at="$(git for-each-ref --format='%(worktreepath)' "refs/heads/$branch")"
  if [[ -n $at ]]; then
    [[ -d $at ]] || die "$at が消えています。git worktree prune をユーザーに頼みます"
    path="$(cd "$at" && pwd -P)"
    [[ $path == "$main"/.claude/worktrees/* ]] || die "$branch は $path で使用中です"
  elif has "refs/heads/$branch"; then
    place
    git worktree add "$path" "$branch" >&2
  elif has "$remote"; then
    place
    git worktree add --track -b "$branch" "$path" "origin/$branch" >&2
  else
    die "$branch が手元にも origin にもありません"
  fi
  if has "$remote"; then
    git -C "$path" merge -q --ff-only "$remote" >&2 ||
      warn "$branch を origin に進められないので、手元の位置のまま開きます"
  fi
fi

# Called where a failure is caught, which turns set -e off, so every step returns on its own.
move_pane() {
  local caller pane from to count
  caller="$(herdr pane current --current | jq -er '.result.pane | "\(.pane_id) \(.workspace_id)"')" || return
  read -r pane from <<<"$caller"
  to="$(herdr worktree open --cwd "$main" --path "$path" --no-focus | jq -er .result.workspace.workspace_id)" || return
  [[ $from != "$to" ]] || return 0
  # herdr closes a workspace with its last pane, and the worktrees are listed under the clone's.
  count="$(herdr workspace get "$from" | jq -er .result.workspace.pane_count)" || return
  if [[ $count == 1 ]]; then
    herdr tab create --workspace "$from" --cwd "$main" --no-focus >/dev/null || return
  fi
  herdr pane move "$pane" --new-tab --workspace "$to" --focus >/dev/null
}
if [[ ${HERDR_ENV-} == 1 ]]; then
  move_pane || warn 'worktree はできましたが、herdr で開いて pane を移すところで失敗しました'
fi

printf '%s\n' "$path"
