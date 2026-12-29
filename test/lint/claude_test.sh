#!/usr/bin/env bash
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
try() {
  local w=$tmp/$n out code
  cp -Rp "$clean" "$w"
  out="$(HOME=$w.home && mkdir "$HOME" && cd "$w" && eval "$3" && "$repo/scripts/lint/claude" 2>&1)"
  code=$?
  [[ $code -eq $1 && $out == *"$2"* ]] && return
  printf 'FAIL lint/claude: %s: want exit %s "%s", got %s: %s\n' "$3" "$1" "$2" "$code" "$out" >&2
  : >"$tmp/failed"
}
queue() {
  n=$((n + 1))
  try "$@" &
  if ((n % 4 == 0)); then wait; fi
}
bad() { queue 1 "$@"; }
ok() { queue 0 '' "$1"; }
edit() { jq "$2" "$1" >"$1.new" && mv "$1.new" "$1"; }
user() { edit claude/settings.json "$1"; }
project() { edit .claude/settings.json "$1"; }
synced() {
  local b=$HOME/.claude/plugins/synced/a
  mkdir -p "$b" || return 1
  printf '{"plugins": [%s]}\n' "$1" >"$b/manifest.json"
  printf '{"rows": [%s]}\n' "${2:-}" >"$b/.marketplaces.json"
}

ok :

bad 'failIfUnavailable を true にする' "user '.sandbox.failIfUnavailable = false'"
bad 'allowUnsandboxedCommands を false にする' "user 'del(.sandbox.allowUnsandboxedCommands)'"
bad 'onFailure: "block" が無い' "user 'del(.hooks.PreToolUse[0].hooks[0].onFailure)'"
bad 'classifyAllShell を true にする' "user 'del(.autoMode.classifyAllShell)'"
bad 'baseRef を head にする' "user 'del(.worktree.baseRef)'"
bad 'core.hooksPath を ~/.config/git/hooks に固定する' "user '.env.GIT_CONFIG_COUNT = \"0\"'"
bad 'env.GIT_CONFIG_COUNT を置かない' "project '.env.GIT_CONFIG_COUNT = \"0\"'"
bad 'ask に Artifact* が無い' "user '.permissions.ask -= [\"Artifact*\"]'"
bad 'ask に mcp__claude-artifacts__* が無い' "user '.permissions.ask -= [\"mcp__claude-artifacts__*\"]'"

for p in '.env' './.env' '/**/.env' '**/.env' '//**/.env'; do
  bad 'Read deny は ~/ を起点に書く' "user '.permissions.deny += [\"Read($p)\"]'"
  bad 'Read deny は ~/ を起点に書く' "project '.permissions.deny += [\"Read($p)\"]'"
done

for p in '~/.claude' '~/.claude/projects/x' '/Users/x/.claude' '/home/x'; do
  bad 'セッションの transcript' "user '.sandbox.filesystem.allowRead += [\"$p\"]'"
done
backups='.permissions.deny -= ["Read(~/.local/state/mise/dotfiles-backups/**)"]'
bad 'dotfiles-backups/**) が無い' "user '$backups'"
ok "user '$backups | .sandbox.filesystem.allowRead -= [\"~/.local/state/mise\"]'"
bad '確かめた書込先の一覧に無い' "user '.sandbox.filesystem.allowWrite += [\"~/.local/bin\"]'"
bad 'temp のルート' "user '.permissions.additionalDirectories = [\"/private/tmp/claude-501\"]'"
ok "user '.permissions.additionalDirectories = [\"/tmp/claude-501/x/scratchpad\"]'"

bad 'excludedCommands に git * を置かない' "user '.sandbox.excludedCommands += [\"git *\"]'"
bad 'permissions.ask に Bash(~/.claude/open-worktree.sh --existing*) が無い' "user '.permissions.ask -= [\"Bash(~/.claude/open-worktree.sh --existing*)\"]'"
bad 'excludedCommands に herdr * を置かない' "user '.sandbox.excludedCommands += [\"herdr *\"]'"
bad 'allowUnixSockets に ~/.config/herdr/herdr.sock を置かない' "user '.sandbox.network.allowUnixSockets += [\"~/.config/herdr/herdr.sock\"]'"
bad 'allowAllUnixSockets を true にしない' "user '.sandbox.network.allowAllUnixSockets = true'"
bad 'allowedDomains に api.github.com を置かない' "user '.sandbox.network.allowedDomains += [\"api.github.com\"]'"
ok "user '.sandbox.network.allowedDomains += [\"docs.pytest.org\"]'"
for d in registry.npmjs.org npmjs.com registry.yarnpkg.com npm.jsr.io pypi.org files.pythonhosted.org \
  proxy.golang.org '*.org' '*.io' '*.golang.org' raw.githubusercontent.com '*.githubusercontent.com' \
  api.github.com:443 registry.npmjs.org:443 raw.githubusercontent.com:443 pypi.org. PyPI.org; do
  bad "allowedDomains に $d を置かない" "user '.sandbox.network.allowedDomains += [\"$d\"]'"
done

bad 'AGENTS.md を読まなくなる' ': >CLAUDE.md'
bad 'path-scoped rule' 'mkdir claude/rules'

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
