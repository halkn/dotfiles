#!/usr/bin/env bash
set -uo pipefail

repo="$(CDPATH= cd -- "$(dirname -- "$0")/../../.." && pwd)"
tmp="$(mktemp -d "${TMPDIR:-/tmp}/lint-config.XXXXXX")" || exit 1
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
  out="$(cd "$w" && eval "$3" && "$repo/scripts/lint/machine/config" 2>&1)"
  code=$?
  [[ $code -eq $1 && $out == *"$2"* ]] && return
  printf 'FAIL lint/machine/config: %s: want exit %s "%s", got %s: %s\n' "$3" "$1" "$2" "$code" "$out" >&2
  : >"$tmp/failed"
}
queue() {
  n=$((n + 1))
  try "$@" &
  if ((n % 4 == 0)); then wait; fi
}
bad() { queue 1 "$@"; }
ok() { queue 0 '' "$1"; }
swap() {
  local text
  text="$(<"$1")"
  [[ $text == *"$2"* ]] && printf '%s\n' "${text/"$2"/$3}" >"$1"
}

ok :

config=.config/mise/config.toml
bad 'npm:@playwright/cli: node オプション' "swap $config 'node = \"lts\"' ''"
bad 'npm:x: node や python に依存する配布' "swap $config 'jq = \"latest\"' '\"npm:x\" = \"latest\"'"
bad 'node を入れない' "swap $config 'jq = \"latest\"' 'node = \"latest\"'"
bad 'ruff: 言語の標準で版を固定する' "swap $config 'jq = \"latest\"' 'ruff = \"latest\"'"
bad 'jq: 版を固定しない' "swap $config 'jq = \"latest\"' 'jq = \"1.8\"'"
bad 'jq: 版を固定しない' "swap $config 'jq = \"latest\"' 'jq = { version = \"1.8\" }'"
ok "swap $config 'jq = \"latest\"' 'jq = { version = \"latest\" }'"
bad 'github-hal-frgrd-flyline に当たるツールが' "swap $config '\"github:HalFrgrd/flyline\" = \"latest\"' ''"
bad '未知のキー' "swap $config 'auto_install' 'auto_instal'"
bad 'mise.toml: ruff: 言語の標準で版を固定する' "swap mise.toml 'rumdl = \"latest\"' 'ruff = \"latest\"'"
bad 'mise.toml: rumdl: 版を固定しない' "swap mise.toml 'rumdl = \"latest\"' 'rumdl = \"0.4\"'"
bad 'mise.toml: jq: .config/mise/config.toml と二重に宣言しない' "swap mise.toml 'rumdl = \"latest\"' 'jq = \"latest\"'"

miserc=.miserc.toml
bad 'miserc.toml: 環境 workstatoin の mise.workstatoin.toml が無い' "swap $miserc workstation workstatoin"
bad 'lint.yml: 環境 headles の mise.headles.toml が無い' "swap .github/workflows/lint.yml headless headles"
bad 'lint.yml: 環境 headles の mise.headles.toml が無い' "echo '# MISE_ENV=\"headles\"' >>.github/workflows/lint.yml"
ok "swap .github/workflows/lint.yml headless workstation"
ok "swap .github/workflows/lint.yml headless '\${{ matrix.env }}'"
ok "echo '# MISE_ENV=headless, as here' >>.github/workflows/lint.yml"
bad 'miserc.toml: 環境 headless の mise.headless.toml が無い' "swap $miserc workstation headless"
bad 'miserc.toml: env を読めない' "swap $miserc 'env =' 'envs ='"
bad 'mise.workstation.toml: [tools] を置かない' "printf '[tools]\nnode = \"latest\"\n' >>mise.workstation.toml"
for f in mise.toml $config; do
  bad "$f: [dotfiles]・[bootstrap] を置かない" "printf '[bootstrap.packages]\n\"apt:jq\" = \"latest\"\n' >>$f"
  bad "$f: [dotfiles]・[bootstrap] を置かない" "printf '[dotfiles]\n\"~/.x\" = { source = \"x\" }\n' >>$f"
done
bad 'bootstrap.user.login_shel は未知のキー' "swap mise.workstation.toml login_shell login_shel"

empty=$tmp/empty
cp -Rp "$clean" "$empty"
printf '[settings]\nauto_install = false\n' >"$empty/$config"
out="$(cd "$empty" && "$repo/scripts/lint/machine/config" 2>&1)"
[[ $? -eq 1 && $out == "$config: [tools] を読めない" ]] || {
  printf 'FAIL lint/machine/config: [tools] が無いときの出力が違う: %s\n' "$out" >&2
  : >"$tmp/failed"
}

wait
[[ ! -e $tmp/failed ]] || exit 1
echo 'lint/machine/config_test: ok'
