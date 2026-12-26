#!/usr/bin/env bash
# PreToolUse(Bash): refuse references to Azure / Snowflake / GitHub / npm credential stores.
#
# Approving a sandbox.filesystem.ask path (~/.azure, connections.toml) for `az` or `snow` opens it
# to every command for the rest of the session, and the excludedCommands (`gh *`, network git)
# run outside the sandbox where neither the filesystem rules nor the credentials.envVars deny
# apply. Those are the gaps this hook covers; the paths the sandbox can close (~/.config/gh via
# its resolved path, ~/.snowflake, ~/.snowsql) stay listed here only as a second line of defence.
# It matches on the protected assets, which are a closed set, rather than on reading commands,
# which are not. A `cd` into .config is followed; a path held in a variable or matched by a glob
# still gets past it.
#
# Side effect: commands that only mention these paths as text (`rg '~/.azure/' README.md`)
# are refused as well. Rewrite them without a literal path.
set -euo pipefail

command="$(jq -r '.tool_input.command // ""')"

deny() {
  echo "$1" >&2
  exit 2
}

deny_path() {
  deny "Azure/Snowflake/GitHub/npm の認証情報（~/.azure・~/.snowflake・~/.snowsql・~/.config/gh・~/.config/snowflake・.npmrc・~/.config/pnpm/auth.ini）への参照は禁止です。認証は az / snowflake / gh CLI 経由で行い、レジストリの認証が要る pnpm の操作はユーザーに ! で頼んでください。"
}

# Matched in-process: `printf | grep -q` under pipefail reads an early match on a long
# command as no match, since grep exits and printf dies of SIGPIPE. Unlike grep, `^` and `$`
# anchor the whole string rather than each line; a newline still satisfies the character
# classes around the path, so a match at a line boundary is caught all the same.
env_re='\$\{?(AZURE|SNOWFLAKE|SNOWSQL|GH|GITHUB|NPM|NODE_AUTH)_'
dot_re='/\./'
lead_dot_re='^((.*[[:space:]<>|;&=(])?)\./(.*)$'
# A preceding alphanumeric or underscore excludes the match, so hostnames such as
# `management.azure.com` are not caught.
path_re='(^|[^[:alnum:]_])(\.(azure|snowflake|snowsql|npmrc)|\.config/(gh|snowflake|pnpm/auth\.ini))(/|[[:space:];|&<>)]|$)'
# The same directories named relative to .config after a `cd` into it.
cd_config_re='(^|[^[:alnum:]_])(cd|pushd)[[:space:]]+([^;&|]*/)?\.config/?[[:space:];&|)].*[^[:alnum:]_.-](gh|snowflake|pnpm/auth\.ini)(/|[[:space:];|&<>)]|$)'

# sandbox.credentials.envVars `mode: "deny"` is the primary guard, but excludedCommands
# such as `gh *` run outside the sandbox, so the expansion is caught here as well.
if [[ "$command" =~ $env_re ]]; then
  deny "Azure/Snowflake/GitHub/npm の認証系環境変数の展開は禁止です（値が transcript に漏洩するため）。設定値は az / snowflake / gh CLI のサブコマンド経由で扱ってください。"
fi

# Quoting (`~/".azure"`), repeated slashes, `/./` and a leading `./` are all equivalent to
# the shell but distinct to a plain string match, so fold them before comparing.
# Folded with builtins: the hook runs on every Bash call, and each sed or tr is a process.
# Overlaps such as `/././` and `///` need repeated passes. The slash sits in a variable because
# bash 3.2 (macOS) keeps the backslash of an escaped `\/` in the replacement.
sl=/
normalized="${command//[\"\']/}"
while [[ "$normalized" == *//* ]]; do
  normalized="${normalized//$sl$sl/$sl}"
done
while [[ "$normalized" =~ $dot_re ]]; do
  normalized="${normalized//$sl.$sl/$sl}"
done
while [[ "$normalized" =~ $lead_dot_re ]]; do
  normalized="${BASH_REMATCH[1]}${BASH_REMATCH[3]}"
done

if [[ "$normalized" =~ $path_re ]] || [[ "$normalized" =~ $cd_config_re ]]; then
  deny_path
fi

exit 0
