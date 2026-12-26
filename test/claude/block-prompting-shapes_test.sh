#!/usr/bin/env bash
set -uo pipefail

hooks="$(CDPATH= cd -- "$(dirname -- "$0")/../../claude/hooks" && pwd)"
rc=0
nl=$'\n'

tmp=''

# run_hook <cwd> <command>: print the hook's stderr and return its exit code.
run_hook() {
  jq -n --arg d "$1" --arg c "$2" '{cwd: $d, tool_input: {command: $c}}' \
    | bash "$hooks/block-prompting-shapes.sh" 2>&1 >/dev/null
}
# expect_in <cwd> <exit code> <command>
expect_in() {
  local got
  run_hook "$1" "$3" >/dev/null
  got=$?
  if [ "$got" -ne "$2" ]; then
    printf 'FAIL block-prompting-shapes.sh: want %s, got %s in %s: %.80s\n' "$2" "$got" "${1#"$tmp"/}" "$3" >&2
    rc=1
  fi
}
# expect <exit code> <command>
expect() { expect_in /repo "$@"; }

# $TMPDIR handed to gh, which runs outside the sandbox.
expect 2 'gh pr create --title x --body-file "$TMPDIR/x.md"'
expect 2 'gh issue comment 1 -F ${TMPDIR}/x.md'
# --jq on a raw response.
expect 2 "gh api -H 'Accept: application/vnd.github.raw' 'repos/o/r/contents/a.md?ref=v1' --jq ."
expect 2 "gh api -H 'Accept: application/vnd.github.raw' repos/o/r/contents/a.ts -q '.a'"
# git pull, which stays inside the sandbox.
expect 2 'git pull'
expect 2 'git pull --ff-only origin main'
expect 2 'git status && git pull'
expect 2 'git -C sub pull'
expect 2 'git -c a=b pull'
expect 2 'git --no-pager pull'
expect 2 'git pull>x.log'
# playwright-cli outside this directory's session, or without the sandbox launch settings. The
# working directory of `expect` is /repo.
expect 2 'playwright-cli open x.html'
expect 2 'playwright-cli -s=other open x.html'
expect 2 'playwright-cli -s=repo open x.html && playwright-cli screenshot'
expect 2 'playwright-cli -s=repo --config=c.json open x.html'
expect 2 'playwright-cli -s=repo open x.html --browser firefox'
# These close the browsers of every session, whatever -s says.
expect 2 'playwright-cli -s=repo close-all'
expect 2 'playwright-cli -s=repo --raw kill-all'
expect 2 'playwright-cli -s=repo close-all>x.log'

# Left to the auto mode classifier: outside paths and shapes the shell parser cannot trace.
expect 0 "sed -n '/fn a/,/^}/p' x.rs"
expect 0 'cd sub && ls'
expect 0 'cat "$TMPDIR/x.md"'
expect 0 'jq . /private/tmp/claude-501/p/s/scratchpad/a.json'
expect 0 "gh pr view 1 --json a,b --jq '[.a, .b]'"
expect 0 'git diff --stat'
expect 0 'mise run lint'
expect 0 'gh pr create --title x --body-file /private/tmp/claude-501/p/s/scratchpad/pr.md'
expect 0 "gh pr comment 1 --body 'see \$TMPDIR'"
expect 0 "gh api -H 'Accept: application/vnd.github.raw+json' repos/o/r/issues/1 --jq .body"
expect 0 "gh api -H 'Accept: application/vnd.github.raw' 'repos/o/r/contents/a.md?ref=v1'"
expect 0 "gh api -H 'Accept: application/vnd.github.raw' 'repos/o/r/contents/s.json?ref=v1' --jq '.a'"
expect 0 'git fetch origin'
expect 0 "git commit -m 'git pull'"
expect 0 'git log --grep pull'
expect 0 'git --no-pager log pull'
expect 0 'git -C pull status'
expect 0 'git stash list'
expect 0 'playwright-cli -s=repo open "file://$PWD/x.html"'
expect 0 'playwright-cli open x.html -s=repo'
expect 0 'playwright-cli -s="repo" resize 390 844'
expect 0 "playwright-cli \\${nl}  -s=repo console"
expect 0 'playwright-cli --help'
expect 0 'playwright-cli list'
expect 0 'playwright-cli -s=repo close'
expect 0 'playwright-cli --help close-all'
expect 0 'playwright-cli -s=repo type close-all'
expect 0 "rg -n 'playwright-cli open' docs"
expect 0 'echo ok'

# git commands that would rewrite a path under the repo's sandbox denyWrite.
tmp=$(mktemp -d "${TMPDIR:-/tmp}/shapes.XXXXXX") || exit 1
trap 'rm -rf -- "$tmp"' EXIT
# A failed init must not let the git commands below reach the repo that holds $TMPDIR.
export GIT_CEILING_DIRECTORIES=$tmp
g() { git -C "$repo" -c user.name=t -c user.email=t@example.com -c commit.gpgsign=false "$@" >/dev/null 2>&1; }
# make_repo <dir>: main; main2 changes claude/; feat changes claude/; feat2 is feat plus other/;
# cfg is feat plus .config/git/; jp is feat plus a claude/ file with a non-ASCII name; tag v1 and
# origin/rfeat are main; origin/team/foo is main2; feat tracks origin/up, which is main2.
# HEAD is feat, with @{-1} main, claude/a modified in the work tree and claude/s in the index.
make_repo() {
  repo=$1
  mkdir -p "$repo/claude" "$repo/other" "$repo/.config/git"
  # The template's sample hooks land in .git/hooks, which the Claude Code sandbox refuses to write.
  g init -q -b main --template= || {
    echo "FAIL block-prompting-shapes.sh: git init $repo" >&2
    exit 1
  }
  echo a >"$repo/claude/a"
  echo s >"$repo/claude/s"
  echo x >"$repo/other/x"
  echo c >"$repo/.config/git/config"
  g add -A && g commit -qm init
  g tag v1
  g switch -qc main2 && echo b >"$repo/claude/b" && g add -A && g commit -qm main2
  g switch -q main && g switch -qc feat && echo a2 >"$repo/claude/a" && g commit -qam feat
  g switch -qc feat2 && echo x2 >"$repo/other/x" && g commit -qam feat2
  g switch -q feat && g switch -qc cfg && echo c2 >"$repo/.config/git/config" && g commit -qam cfg
  g switch -q feat && g switch -qc jp && echo j >"$repo/claude/日本" && g add -A && g commit -qm jp
  g remote add origin "$repo/none"
  g update-ref refs/remotes/origin/rfeat main
  g update-ref refs/remotes/origin/team/foo main2
  g update-ref refs/remotes/origin/up main2
  g config branch.feat.remote origin
  g config branch.feat.merge refs/heads/up
  g switch -q main && g switch -q feat
  echo dirty >"$repo/claude/a"
  echo s2 >"$repo/claude/s"
  g add claude/s
}
r=$tmp/r
n=$tmp/n
make_repo "$r"
mkdir -p "$r/.claude"
printf '%s\n' '{"sandbox": {"filesystem": {"denyWrite": ["./claude", "./.config/git", "../x", "~/y", "/z"]}}}' >"$r/.claude/settings.json"
make_repo "$n"

expect_in "$r" 2 'git switch main'
expect_in "$r" 2 'git checkout main'
expect_in "$r" 2 'git switch -c new main'
expect_in "$r" 2 'git checkout -b new main'
expect_in "$r" 2 'git switch -'
expect_in "$r" 2 'git switch rfeat'
expect_in "$r" 2 'git status && git switch main'
expect_in "$r/other" 2 'git switch main'
expect_in "$r" 2 'git merge main2'
expect_in "$r" 2 'git merge --no-ff main2'
expect_in "$r" 2 'git checkout -- claude/a'
expect_in "$r" 2 'git checkout claude/a'
expect_in "$r" 2 'git checkout main -- claude/a'
expect_in "$r" 2 'git restore claude/a'
expect_in "$r" 2 'git restore .'
expect_in "$r" 2 'git restore --source=main2 claude'
expect_in "$r" 2 'git restore -s main2 claude'
expect_in "$r" 2 'git merge cfg'
expect_in "$r" 2 'git merge @{u}'
expect_in "$r" 2 'git switch @{-1}'
expect_in "$r" 2 '{ git switch main; }'
expect_in "$r" 2 'git restore --staged --worktree claude/s'
expect_in "$r" 2 'git restore -SW claude/s'
expect_in "$r" 2 'git checkout -f feat'
expect_in "$r" 2 'git switch --discard-changes feat'
expect_in "$r" 2 'git checkout -f'
expect_in "$r" 2 'git switch jp'
expect_in "$r" 2 'git switch --detach v1'
expect_in "$r" 2 'git checkout v1'

expect_in "$r" 0 'git switch feat2'
expect_in "$r" 0 'git switch -c new'
expect_in "$r" 0 'git switch nonexistent'
expect_in "$r" 0 'git merge main'
expect_in "$r" 0 'git merge feat2'
expect_in "$r" 0 'git checkout main -- other/x'
expect_in "$r" 0 'git restore other/x'
expect_in "$r" 0 'git restore --staged claude/a'
expect_in "$r" 0 'git -C sub switch main'
expect_in "$r" 0 "git commit -m 'git switch main'"
expect_in "$r" 0 'git log main'
expect_in "$r" 0 'git restore claude/s'
expect_in "$r" 0 'git switch feat'
expect_in "$r" 0 'git switch foo'
expect_in "$r" 0 'git switch v1'
expect_in "$r" 0 'git switch origin/rfeat'
expect_in "$n" 0 'git switch main'
expect_in "$n" 0 'git restore claude/a'

msg=$(run_hook "$r" 'git status && git switch main 2>&1')
case $msg in
  *"! git switch main${nl}"* | *'! git switch main') ;;
  *)
    printf 'FAIL block-prompting-shapes.sh: the refusal does not show `! git switch main`: %s\n' "$msg" >&2
    rc=1
    ;;
esac

[ "$rc" -eq 0 ] && echo 'block-prompting-shapes_test: ok'
exit $rc
