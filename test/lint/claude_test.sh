#!/usr/bin/env bash
# Breaks one rule of scripts/lint/claude at a time in a copy of the settings.
set -uo pipefail

repo="$(CDPATH= cd -- "$(dirname -- "$0")/../.." && pwd)"
tmp="$(mktemp -d "${TMPDIR:-/tmp}/lint-claude.XXXXXX")" || exit 1
trap 'rm -rf -- "$tmp"' EXIT
# A failed init must not let git reach the repo that holds $TMPDIR.
export GIT_CEILING_DIRECTORIES=$tmp
unset CLAUDE_CODE_REMOTE

clean=$tmp/clean
mkdir -p "$clean/.claude" || exit 1
cp -Rp "$repo/claude" "$clean/" && cp "$repo/.claude/settings.json" "$clean/.claude/" || exit 1
git -C "$clean" init -q --template= && git -C "$clean" add -A || exit 1

n=0
# try <exit code> <part of the message> <change>: apply the change in a copy of its own and lint it.
try() {
  local w=$tmp/$n out code
  cp -Rp "$clean" "$w"
  out="$(HOME=$w.home && mkdir "$HOME" && cd "$w" && eval "$3" && "$repo/scripts/lint/claude" 2>&1)"
  code=$?
  [[ $code -eq $1 && $out == *"$2"* ]] && return
  printf 'FAIL lint/claude: %s: want exit %s "%s", got %s: %s\n' "$3" "$1" "$2" "$code" "$out" >&2
  : >"$tmp/failed"
}
# Four at a time.
queue() {
  n=$((n + 1))
  try "$@" &
  if ((n % 4 == 0)); then wait; fi
}
# bad <part of the message> <change> and ok <change>
bad() { queue 1 "$@"; }
ok() { queue 0 '' "$1"; }
# user <filter> and project <filter>: edit one settings file with jq.
edit() { jq "$2" "$1" >"$1.new" && mv "$1.new" "$1"; }
user() { edit claude/settings.json "$1"; }
project() { edit .claude/settings.json "$1"; }
# synced <plugin> [marketplace]: an account that syncs one plugin.
synced() {
  local b=$HOME/.claude/plugins/synced/a
  mkdir -p "$b" || return 1
  printf '{"plugins": [%s]}\n' "$1" >"$b/manifest.json"
  printf '{"rows": [%s]}\n' "${2:-}" >"$b/.marketplaces.json"
}

ok :

# Guards that must stay on.
bad 'failIfUnavailable を true にする' "user '.sandbox.failIfUnavailable = false'"
bad 'allowUnsandboxedCommands を false にする' "user 'del(.sandbox.allowUnsandboxedCommands)'"
bad 'onFailure: "block" が無い' "user 'del(.hooks.PreToolUse[0].hooks[0].onFailure)'"
bad 'classifyAllShell を true にする' "user 'del(.autoMode.classifyAllShell)'"
bad 'baseRef を head にする' "user 'del(.worktree.baseRef)'"
bad 'core.hooksPath を ~/.config/git/hooks に固定する' "user '.env.GIT_CONFIG_COUNT = \"0\"'"
bad 'env.GIT_CONFIG_COUNT を置かない' "project '.env.GIT_CONFIG_COUNT = \"0\"'"
bad 'ask に Artifact* が無い' "user '.permissions.ask -= [\"Artifact*\"]'"
bad 'ask に mcp__claude-artifacts__* が無い' "user '.permissions.ask -= [\"mcp__claude-artifacts__*\"]'"

# Read denies that do not start from ~/.
for p in '.env' './.env' '/**/.env' '**/.env' '//**/.env'; do
  bad 'Read deny は ~/ を起点に書く' "user '.permissions.deny += [\"Read($p)\"]'"
  bad 'Read deny は ~/ を起点に書く' "project '.permissions.deny += [\"Read($p)\"]'"
done

# Paths that open the transcripts, a file run outside the sandbox, or every session's temp.
for p in '~/.claude' '~/.claude/projects/x' '/Users/x/.claude' '/home/x'; do
  bad 'セッションの transcript' "user '.sandbox.filesystem.allowRead += [\"$p\"]'"
done
bad '確かめた書込先の一覧に無い' "user '.sandbox.filesystem.allowWrite += [\"~/.local/bin\"]'"
bad 'temp のルート' "user '.permissions.additionalDirectories = [\"/private/tmp/claude-501\"]'"
ok "user '.permissions.additionalDirectories = [\"/tmp/claude-501/x/scratchpad\"]'"

# Credentials that open only after a prompt.
for p in '~/.azure' '~/repos/github.com/halkn/dotfiles/.config/snowflake/connections.toml'; do
  bad "sandbox.filesystem.ask に $p が無い" "user '.sandbox.filesystem.ask |= map(select(.path != \"$p\"))'"
  bad "sandbox.filesystem.ask に $p が無い" "user '(.sandbox.filesystem.ask[] | select(.path == \"$p\")).access = \"write\"'"
  bad "yesLasts: \"session\" が無い" "user '(.sandbox.filesystem.ask[] | select(.path == \"$p\")) |= .path'"
  bad "ask の $p を承認の前から開ける" "user '.sandbox.filesystem.allowRead += [\"$p\"]'"
done
bad 'ask の ~/.azure を承認の前から開ける' "user '.sandbox.filesystem.allowRead += [\"~/.azure/x\"]'"
bad 'ask の ~/.azure を承認の前から開ける' "user '.sandbox.filesystem.allowRead += [\"~/.azure/\"]'"
bad 'ask の ~/.azure を承認の前から開ける' "user '.sandbox.filesystem.allowWrite += [\"~/.azure\"]'"
bad 'か Read(~/repos/github.com/halkn/dotfiles/.config/snowflake/connections.toml/**) が permissions.ask に無い' "user '.permissions.ask |= map(select(endswith(\"connections.toml)\") | not))'"
bad 'denyWrite に ~/.azure/config が無い' "user '.sandbox.filesystem.denyWrite -= [\"~/.azure/config\"]'"

# Commands and hosts that leave the sandbox.
bad 'excludedCommands に git * を置かない' "user '.sandbox.excludedCommands += [\"git *\"]'"
bad 'allowedDomains に api.github.com を置かない' "user '.sandbox.network.allowedDomains += [\"api.github.com\"]'"
ok "user '.sandbox.network.allowedDomains += [\"raw.githubusercontent.com\"]'"

# Files that take effect by being there.
bad 'AGENTS.md を読まなくなる' ': >CLAUDE.md'
bad 'path-scoped rule' 'mkdir claude/rules'

# Synced plugins.
other='{"name": "x", "pluginId": "plugin_x", "marketplaceName": "m"}'
ok "synced '{\"name\": \"x\", \"pluginId\": \"plugin_x\", \"marketplaceKind\": \"anthropic_catalog\"}'"
ok "synced '$other' '{\"name\": \"m\", \"scope\": \"account\", \"source\": {\"source\": \"github\", \"repo\": \"halkn/x\"}}'"
bad '自分が merge するリポジトリと公式以外の plugin' "synced '$other' '{\"name\": \"m\", \"scope\": \"account\", \"source\": {\"source\": \"github\", \"repo\": \"other/x\"}}'"
ok "synced '$other' && user '.enabledPlugins[\"x@synced\"] = false'"
# A cloud session has no .marketplaces.json; on a machine its absence is a finding.
lost="synced '$other' && rm \"\$HOME/.claude/plugins/synced/a/.marketplaces.json\""
bad '.marketplaces.json を読めない' "$lost"
ok "$lost && export CLAUDE_CODE_REMOTE=true"
bad 'failIfUnavailable を true にする' "export CLAUDE_CODE_REMOTE=true && user '.sandbox.failIfUnavailable = false'"

wait
[[ ! -e $tmp/failed ]] || exit 1
echo 'lint/claude_test: ok'
