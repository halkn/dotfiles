#!/usr/bin/env bash
set -uo pipefail

repo="$(CDPATH= cd -- "$(dirname -- "$0")/../.." && pwd)"
tmp="$(mktemp -d "${TMPDIR:-/tmp}/cloud-env.XXXXXX")" || exit 1
trap 'rm -rf -- "$tmp"' EXIT
rc=0
fail() {
  printf 'FAIL cloud-env: %s\n' "$1" >&2
  rc=1
}

project="$tmp/a clone"
mkdir "$project" "$tmp/bin"
cat >"$tmp/bin/mise" <<'EOF'
#!/usr/bin/env bash
[[ -z ${BROKEN:-} ]] || exit 1
case $* in
  'env -s bash') printf 'export SEEN=%q\n' "$MISE_ENV:$MISE_TRUSTED_CONFIG_PATHS:$PWD" ;;
  'bootstrap status --missing')
    [[ ${MISE_OFFLINE:-} == 1 ]] || { echo 'the check of the tools goes online' && exit 1; }
    echo 'tools  rumdl@latest  0.4.5  installed'
    [[ -z ${MISSING:-} ]] || { printf '%s\n' "$MISSING" && exit 1; }
    ;;
esac
EOF
chmod +x "$tmp/bin/mise"

command="$(jq -r '.hooks.SessionStart[].hooks[].command' "$repo/.claude/settings.json")"
ln -s "$repo/scripts" "$project/scripts"
run() {
  env -u CLAUDE_CODE_REMOTE -u MISE_ENV PATH="$tmp/bin:$PATH" CLAUDE_PROJECT_DIR="$project" \
    CLAUDE_ENV_FILE="$tmp/env" "$@" sh -c "$command"
}

[[ $command == *'!= true ] || "$CLAUDE_PROJECT_DIR"/scripts/cloud-env' ]] ||
  fail ".claude/settings.json: CLAUDE_CODE_REMOTE の判定を scripts/cloud-env に移さない。手元の hook は sandbox の外で動き、scripts/ は sandbox の中から書き換えられる: $command"
run && [[ ! -e $tmp/env ]] || fail 'a local session must not be changed'

echo 'export KEPT=1' >"$tmp/env"
out="$(run CLAUDE_CODE_REMOTE=true)" || fail 'the hook failed in a cloud session'
[[ -z $out ]] || fail "nothing is missing, got $out"
got="$(unset MISE_ENV && MISE_TRUSTED_CONFIG_PATHS=old && . "$tmp/env" && printf '%s|' "${KEPT:-}" "${MISE_ENV:-}" "$MISE_TRUSTED_CONFIG_PATHS" "${SEEN:-}")"
real="$(cd "$project" && pwd)"
want="1|headless|$real|headless:$real:$real|"
[[ $got == "$want" ]] || fail "want $want, got $got"

for missing in 'tools  shuck@latest  0.2.13  missing' 'tools  shuck@latest  resolve error (no versions)'; do
  out="$(run CLAUDE_CODE_REMOTE=true MISSING="$missing")"
  [[ $out == *'shuck@latest'* && $out != *rumdl* ]] || fail "want only shuck reported for '$missing', got $out"
done
out="$(run CLAUDE_CODE_REMOTE=true BROKEN=1 2>/dev/null)"
[[ $out == *'mise を使えない'* ]] || fail "a broken mise goes unsaid, got $out"

((rc == 0)) && echo 'cloud-env_test: ok'
exit "$rc"
