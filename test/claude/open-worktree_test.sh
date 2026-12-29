#!/usr/bin/env bash
set -uo pipefail

script="$(CDPATH= cd -- "$(dirname -- "$0")/../../claude" && pwd)/open-worktree.sh"
tmp="$(mktemp -d "${TMPDIR:-/tmp}/open-worktree.XXXXXX")" || exit 1
trap 'rm -rf -- "$tmp"' EXIT
tmp="$(cd "$tmp" && pwd -P)" || exit 1
export GIT_CEILING_DIRECTORIES=$tmp GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_NOSYSTEM=1
export GIT_AUTHOR_NAME=t GIT_AUTHOR_EMAIL=t@example.com GIT_COMMITTER_NAME=t GIT_COMMITTER_EMAIL=t@example.com
unset GIT_CONFIG_COUNT HERDR_ENV HERDR_PANE_ID

mkdir "$tmp/bin" || exit 1
cat >"$tmp/bin/herdr" <<'STUB'
#!/usr/bin/env bash
printf '%s\n' "$*" >>"$HERDR_LOG"
[[ "$1 $2" != "${HERDR_FAILS-}" ]] || exit 1
case "$1 $2" in
  'pane current') echo '{"result":{"pane":{"pane_id":"w1:p1","workspace_id":"w1"}}}' ;;
  'workspace get') echo "{\"result\":{\"workspace\":{\"workspace_id\":\"w1\",\"pane_count\":$PANES}}}" ;;
  'worktree open') echo "{\"result\":{\"workspace\":{\"workspace_id\":\"$OPENED\"}}}" ;;
esac
STUB
chmod +x "$tmp/bin/herdr"
# Another session's fetch lands between this one's fetch and its worktree add.
git="$(command -v git)" || exit 1
cat >"$tmp/bin/git" <<STUB
#!/usr/bin/env bash
[[ "\$1" != "\${GIT_FAILS-}" ]] || exit 1
"$git" "\$@" || exit
[[ -z "\${GIT_RACES-}" || "\$1" != fetch ]] || "$git" fetch -q origin topic
STUB
chmod +x "$tmp/bin/git"
PATH=$tmp/bin:$PATH
export HERDR_LOG=$tmp/log PANES=2 OPENED=w2

rc=0
fail() {
  printf 'FAIL open-worktree: %s\n%s\n' "$1" "$(cat "$tmp/err")" >&2
  rc=1
}
is() { [[ $2 == "$3" ]] || fail "$1: want '$2', got '$3'"; }
commit() { git -C "$1" commit -q --allow-empty -m "$2"; }
tip() { git -C "$1" rev-parse "$2"; }
fresh() {
  rm -rf "$tmp/origin" "$tmp/repo"
  git init -q -b trunk --template= "$tmp/origin" && commit "$tmp/origin" one &&
    git clone -q --template= "$tmp/origin" "$tmp/repo" && commit "$tmp/origin" two &&
    git -C "$tmp/origin" branch topic && git -C "$tmp/origin" switch -q topic &&
    commit "$tmp/origin" topic && git -C "$tmp/origin" switch -q trunk || exit 1
  : >"$HERDR_LOG"
}
run() {
  out="$(cd "$tmp/repo" && bash "$script" "$@" 2>"$tmp/err")"
  code=$?
}
wt=$tmp/repo/.claude/worktrees

fresh
commit "$tmp/repo" unpushed
run feat/new
is 'new: exit' 0 "$code"
is 'new: last line is the path' "$wt/feat/new" "${out##*$'\n'}"
is 'new: starts from the remote default branch' "$(tip "$tmp/origin" trunk)" "$(tip "$wt/feat/new" HEAD)"
is 'new: branch' feat/new "$(git -C "$wt/feat/new" branch --show-current)"
is 'new: has no upstream' '' "$(git -C "$wt/feat/new" for-each-ref --format='%(upstream)' refs/heads/feat/new)"
is 'outside herdr: herdr is not called' '' "$(cat "$HERDR_LOG")"

# The start point must not come from refs the sandbox can rewrite.
fresh
commit "$tmp/repo" planted
git -C "$tmp/repo" symbolic-ref refs/remotes/origin/HEAD refs/heads/trunk
run feat/new
is 'new: ignores a rewritten origin/HEAD' "$(tip "$tmp/origin" trunk)" "$(tip "$wt/feat/new" HEAD)"

fresh
run warmup
echo planted >"$tmp/repo/planted" && git -C "$tmp/repo" add planted && commit "$tmp/repo" planted
planted="$(tip "$tmp/repo" HEAD)"
git -C "$tmp/repo" replace "$(tip "$tmp/origin" trunk)" "$planted"
run feat/replaced
is 'new: opens with a replace ref in place' 0 "$code"
[[ ! -e $wt/feat/replaced/planted ]] || fail 'new: followed a replace ref'

fresh
export GIT_RACES=1
run feat/new
unset GIT_RACES
is 'new: ignores a FETCH_HEAD from another fetch' "$(tip "$tmp/origin" trunk)" "$(tip "$wt/feat/new" HEAD)"

fresh
export GIT_FAILS=ls-remote
run feat/new
unset GIT_FAILS
[[ $code -ne 0 && ! -e $wt/feat/new ]] || fail 'new: takes a failed lookup for a free name'
run feat/new

# Unmerged content opens only through --existing, which asks.
run feat/new
is 'new: refuses a branch that exists' 1 "$code"
run topic
is 'new: refuses a branch on the remote' 1 "$code"
[[ ! -e $wt/topic ]] || fail 'new: made a worktree of a remote branch'

run --existing topic
is 'existing: exit' 0 "$code"
is 'existing: remote branch' "$(tip "$tmp/origin" topic)" "$(tip "$wt/topic" HEAD)"
is 'existing: tracks the remote' refs/remotes/origin/topic "$(git -C "$wt/topic" for-each-ref --format='%(upstream)' refs/heads/topic)"
git -C "$tmp/origin" switch -q topic && commit "$tmp/origin" more
run --existing topic
is 'existing: reopens and fast-forwards' "$(tip "$tmp/origin" topic)" "$(tip "$wt/topic" HEAD)"
commit "$wt/topic" mine
commit "$tmp/origin" theirs
mine="$(tip "$wt/topic" HEAD)"
run --existing topic
is 'existing: a diverged branch still opens' 0 "$code"
is 'existing: a diverged branch keeps its tip' "$mine" "$(tip "$wt/topic" HEAD)"
git -C "$tmp/repo" branch local-only
run --existing local-only
is 'existing: local branch' local-only "$(git -C "$wt/local-only" branch --show-current)"
run --existing nowhere
is 'existing: refuses an unknown branch' 1 "$code"
git -C "$tmp/repo" worktree add -q -b human "$tmp/repo/.wt/human"
run --existing human
is 'existing: refuses a worktree elsewhere' 1 "$code"
rm -rf "$wt/local-only"
run --existing local-only
is 'existing: refuses a worktree whose directory is gone' 1 "$code"
[[ "$(cat "$tmp/err")" == *'git worktree prune'* ]] || fail 'existing: does not say how to drop the entry'
run --existing trunk
is 'existing: refuses the branch of the main checkout' 1 "$code"

refuses() {
  run "$@"
  [[ $code -ne 0 ]] || fail "accepts the arguments: $*"
}
refuses
refuses ''
refuses --
refuses -d x
refuses --existing
refuses a b
refuses ../x
refuses a..b
refuses --other x

fresh
mkdir -p "$tmp/repo/.claude" "$tmp/elsewhere" && ln -s "$tmp/elsewhere" "$tmp/repo/.claude/worktrees"
run feat/new
is 'refuses a symlinked place' 1 "$code"
[[ ! -e $tmp/elsewhere/feat/new ]] || fail 'wrote through a symlink'

export HERDR_ENV=1 HERDR_PANE_ID=w0:p9
opened="pane current --current
worktree open --cwd $tmp/repo --path $wt/feat/new --no-focus"
moved='pane move w1:p1 --new-tab --workspace w2 --focus'
fresh
run feat/new
is 'herdr: opens under the clone and moves the caller' "$opened
workspace get w1
$moved" "$(cat "$HERDR_LOG")"
fresh
PANES=1
run feat/new
is 'herdr: a last pane leaves a tab behind' "$opened
workspace get w1
tab create --workspace w1 --cwd $tmp/repo --no-focus
$moved" "$(cat "$HERDR_LOG")"
fresh
OPENED=w1
run feat/new
is 'herdr: does not move a pane that is there' "$opened" "$(cat "$HERDR_LOG")"
OPENED=w2
for call in 'pane current' 'worktree open' 'workspace get' 'tab create' 'pane move'; do
  fresh
  export HERDR_FAILS=$call
  run feat/new
  is "herdr: a failed $call still ends well" 0 "$code"
  is "herdr: a failed $call still prints the path" "$wt/feat/new" "${out##*$'\n'}"
  [[ -s $tmp/err ]] || fail "herdr: a failed $call goes unsaid"
done

[ "$rc" -eq 0 ] && echo 'open-worktree_test: ok'
exit $rc
