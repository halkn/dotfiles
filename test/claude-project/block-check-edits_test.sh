#!/usr/bin/env bash
set -uo pipefail

hook="$(CDPATH= cd -- "$(dirname -- "$0")/../../.claude/hooks" && pwd)/block-check-edits.bash"
rc=0

# expect <exit code> <remote> <tool_input JSON>
expect() {
  local got input
  # Not a pipe: the hook exits before reading stdin outside a cloud session, and pipefail would
  # then report jq's broken pipe as the result.
  input="$(jq -n --argjson t "$3" '{cwd: "/repo", tool_input: $t}')" || exit 1
  CLAUDE_CODE_REMOTE="$2" CLAUDE_PROJECT_DIR=/repo bash "$hook" <<<"$input" >/dev/null 2>&1
  got=$?
  if [ "$got" -ne "$1" ]; then
    printf 'FAIL block-check-edits.bash: want %s, got %s: remote=%s %s\n' "$1" "$got" "$2" "$3" >&2
    rc=1
  fi
}

expect 2 true '{"file_path": "/repo/scripts/check"}'
expect 2 true '{"file_path": "/repo/scripts/test"}'
expect 2 true '{"file_path": "/repo/scripts/lint/claude"}'
expect 2 true '{"file_path": "/repo/.claude/settings.json"}'
expect 2 true '{"file_path": "/repo/.claude/hooks/on-stop.bash"}'
expect 2 true '{"file_path": "/repo/.github/workflows/lint.yml"}'
expect 2 true '{"notebook_path": "/repo/.claude/x.ipynb"}'
expect 2 true '{"file_path": "scripts/check"}'
expect 2 true '{"file_path": "/repo/docs/../scripts/check"}'
expect 2 true '{"file_path": "/repo/./scripts/check"}'

expect 0 true '{"file_path": "/repo/docs/claude-code.md"}'
expect 0 true '{"file_path": "/repo/test/claude/block-secret-read_test.sh"}'
expect 0 true '{"file_path": "/repo/scripts/fmt"}'
expect 0 true '{"file_path": "/repo/scripts/checker"}'
expect 0 true '{"file_path": "/other/scripts/check"}'

expect 0 '' '{"file_path": "/repo/scripts/check"}'
expect 0 '' '{"file_path": "/repo/.claude/settings.json"}'

[ "$rc" -eq 0 ] && echo 'block-check-edits_test: ok'
exit $rc
