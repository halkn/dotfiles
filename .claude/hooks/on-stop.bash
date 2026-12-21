# Stop from .claude/settings.json: in a cloud session, send Claude back while scripts/check fails.
# A local session passes: hooks run outside the sandbox, and the checks would run there too.
#
# No #!: settings.json hands the file to bash, so one written by the Write tool runs without a
# chmod. The .bash extension tells shuck the dialect in place of a #!.
set -uo pipefail

[[ ${CLAUDE_CODE_REMOTE:-} == true ]] || exit 0
cd "$CLAUDE_PROJECT_DIR" || exit 2

# The environment's setup script installs mise and the tools; they resolve through the
# repository's config, as in CI.
export XDG_CONFIG_HOME="$PWD/.config"
export MISE_TRUSTED_CONFIG_PATHS="$PWD"
export PATH="$HOME/.local/bin:$HOME/.local/share/mise/shims:$PATH"

tmp="${TMPDIR:-/tmp}"
tries="$tmp/claude-check-tries"
log="$tmp/claude-check.log"

if scripts/check >"$log" 2>&1 </dev/null; then
  rm -f "$tries"
  exit 0
fi

# A check that can never pass would otherwise hold the session until the hook times out.
echo try >>"$tries"
if (($(wc -l <"$tries") > 3)); then
  rm -f "$tries"
  echo '{"systemMessage": "scripts/check が 3 回続けて失敗したため、Stop hook は Claude を戻さずに終えました"}'
  exit 0
fi

{
  echo 'scripts/check が失敗しました:'
  tail -n 80 "$log" | tail -c 8000
  echo '検査が誤っている、または必要なものに届かないなら、回避せずに止まった理由を報告してください。'
} >&2
# Without stdout, a failure whose stderr reads "no such file" looks like a missing hook script.
echo 'Checks failed'
exit 2
