#!/usr/bin/env bash
set -uo pipefail

repo="$(CDPATH= cd -- "$(dirname -- "$0")/../.." && pwd)"
tmp="$(mktemp -d "${TMPDIR:-/tmp}/lint-layout.XXXXXX")" || exit 1
trap 'rm -rf -- "$tmp"' EXIT
# A failed init must not let git reach the repo that holds $TMPDIR.
export GIT_CEILING_DIRECTORIES=$tmp

clean=$tmp/clean
mkdir "$clean" || exit 1
# -r leaves out what the Claude Code sandbox hides.
cd "$repo" || exit 1
while IFS= read -r -d '' f; do
  [[ -f $f && -r $f ]] && printf '%s\0' "$f"
done < <(git ls-files -z) | tar -cf - --null -T - | tar -xf - -C "$clean" || exit 1
git -C "$clean" init -q --template= && git -C "$clean" add -Af || exit 1

n=0
try() {
  local w=$tmp/$n out code
  cp -Rp "$clean" "$w"
  out="$(cd "$w" && eval "$3" && "$repo/scripts/lint/layout" 2>&1)"
  code=$?
  [[ $code -eq $1 && $out == *"$2"* ]] && return
  printf 'FAIL lint/layout: %s: want exit %s "%s", got %s: %s\n' "$3" "$1" "$2" "$code" "$out" >&2
  : >"$tmp/failed"
}
queue() {
  n=$((n + 1))
  try "$@" &
  if ((n % 4 == 0)); then wait; fi
}
bad() { queue 1 "$@"; }
ok() { queue 0 '' "$1"; }
add() {
  local f=$1
  shift
  mkdir -p "$(dirname "$f")" && printf '%s\n' "$@" >>"$f" && git add -f "$f"
}
swap() {
  local text
  text="$(<"$1")"
  [[ $text == *"$2"* ]] && printf '%s\n' "${text/"$2"/$3}" >"$1"
}

ok :

bad 'dotfiles にコマンドを置かない' "add bin/x '#!/usr/bin/env bash'"
bad 'テストの test/claude/x_test.sh が無い' "add claude/hooks/x.sh '#!/usr/bin/env bash' 'set -euo pipefail'"
bad 'テストの test/lint/layout_test.sh が無い' 'git rm -qf test/lint/layout_test.sh'
bad '対象の scripts/lint/x が無い' "add test/lint/x_test.sh '#!/usr/bin/env bash'"
bad 'set -e は使わず' "add scripts/x.sh '#!/usr/bin/env bash' 'set -euo pipefail'"

for line in 'export A=1' 'true && export A=1' 'if true; then export A=1; fi' 'true && path=(/x)'; do
  bad '環境変数と PATH を置かない' "add .config/zsh/.zshrc '$line'"
done
ok "add .config/zsh/.zshrc '# export A=1'"
bad 'マシン固有の上書きファイル' "add .config/bash/bashrc.bash '. ~/.bashrc.local'"
bad 'の 1 行だけにする' "add .config/bash/completions/x.bash 'complete -F _x x'"
ok 'rm .config/bash/completions/uv.bash'

for line in 'mise run x' 'mise r x' 'mise t' 'mise -C sub run x' 'A=1 mise run x'; do
  bad 'mise run・mise tasks を呼ばない' "add scripts/check '$line'"
done
config=.config/mise/config.toml
bad 'npm:@playwright/cli: node オプション' "swap $config 'node = \"lts\"' ''"
bad 'npm:x: node や python に依存する配布' "swap $config 'jq = \"latest\"' '\"npm:x\" = \"latest\"'"
bad 'jq: 版を固定しない' "swap $config 'jq = \"latest\"' 'jq = \"1.8\"'"
bad 'task x: ' "add mise-tasks/x '#!/usr/bin/env bash'"

bad 'option の値は vim.o' "add .config/nvim/init.lua 'vim.opt.number = true'"
bad 'option の値は vim.o' "add .config/nvim/init.lua 'vim.opt.number =' '  true'"
bad 'names に無いファイルは置かない' "add .config/nvim/lua/plugins/x.lua 'return {}'"
bad 'テストは test_<領域>.lua にする' "add .config/nvim/tests/x.lua 'return {}'"

bad 'コードコメントは英語で書く' "add scripts/fmt '# 日本語'"
bad '表示する文字列は日本語で書く' "add scripts/fmt 'echo \"not in japanese\"'"
bad '強調' "add AGENTS.md '- **必ず** 確かめる'"
bad '強調' "add AGENTS.md '- **\`rg\` を使う**'"
ok "add AGENTS.md '- \`**/*.md\` と \`**/x\` を見る'"

wait
[[ ! -e $tmp/failed ]] || exit 1
echo 'lint/layout_test: ok'
