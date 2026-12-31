#!/usr/bin/env bash
set -uo pipefail

# kago.distro is a stub: the check itself runs at the same time and may be installing the plugins.
repo="$(CDPATH= cd -- "$(dirname -- "$0")/../../.." && pwd)"
tmp="$(mktemp -d "${TMPDIR:-/tmp}/lint-nvim-test.XXXXXX")" || exit 1
trap 'rm -rf -- "$tmp"' EXIT

# Neovim fails to start here, as it does when another one creates the same directory at that moment.
export XDG_STATE_HOME=$tmp/state
mkdir -p "$XDG_STATE_HOME/nvim" && : >"$XDG_STATE_HOME/nvim/logs" || exit 1

n=0
try() {
  local w=$tmp/$n out code
  mkdir -p "$w/.config/nvim" && printf '%s\n' "$2" >"$w/.config/nvim/init.lua" || exit 1
  out="$(cd "$w" && "$repo/scripts/lint/machine/nvim" 2>&1 </dev/null)"
  code=$?
  [[ $code -eq $1 ]] && return
  printf 'FAIL lint/machine/nvim: %s: want exit %s, got %s: %s\n' "$2" "$1" "$code" "$out" >&2
  : >"$tmp/failed"
}
queue() {
  n=$((n + 1))
  try "$@" &
  if ((n % 4 == 0)); then wait; fi
}
stub() { printf "package.loaded['kago.distro'] = { status = { done = %s, failures = { %s } } }" "$1" "$2"; }
good="$(stub true '')"

queue 0 "$good"
queue 1 "$(stub false '')"
queue 1 "$(stub true "'gitsigns'")"
queue 1 'vim.o.number = true'
queue 1 "package.loaded['kago.distro'] = { status = { done = true } }"
queue 1 "$good error('boom')"
queue 1 "$good local = 1"
queue 1 "$good vim.schedule(function() error('boom') end)"
queue 1 "$good vim.api.nvim_create_autocmd('VimEnter', { callback = function() error('boom') end })"
wait

[[ -e $tmp/failed ]] && exit 1
echo 'lint/machine/nvim_test: ok'
