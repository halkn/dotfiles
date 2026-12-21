# PreToolUse(Edit|Write|NotebookEdit) from .claude/settings.json: in a cloud session, refuse edits
# to the files that decide whether a change passes. A local session passes everything here.
#
# No #!: settings.json hands the file to bash, so one written by the Write tool runs without a
# chmod. The .bash extension tells shuck the dialect in place of a #!. A cloud session has no
# sandbox, so a write from Bash still gets past this.
set -uo pipefail

[[ ${CLAUDE_CODE_REMOTE:-} == true ]] || exit 0

input="$(cat)"
path="$(jq -r '.tool_input.file_path // .tool_input.notebook_path // ""' <<<"$input")" || exit 2
root="${CLAUDE_PROJECT_DIR:-$(jq -r '.cwd // ""' <<<"$input")}"

deny() {
  echo "$1" >&2
  exit 2
}

# A `.` or `..` segment would let a protected file through under another spelling.
if [[ $path =~ (^|/)\.\.?(/|$) ]]; then
  deny "パスに . や .. を含む形は判定できないので止めました。正規化した絶対パスで指定してください: $path"
fi
[[ $path == /* ]] || path="$root/$path"
rel="${path#"$root"/}"
[[ $rel != "$path" ]] || exit 0

case $rel in
  scripts/check | scripts/test | scripts/lint/* | .claude/* | .github/*)
    deny "クラウドのセッションでは、検査の入口と設定（scripts/check・scripts/test・scripts/lint/・.claude/・.github/）を変更できません。検査が誤っている、または必要なものに届かないと考えるなら、回避せずに作業を止め、どの検査がなぜ通らないかを報告してください。"
    ;;
esac
exit 0
