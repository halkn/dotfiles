#!/usr/bin/env bash
# Which files a rendered page can load. The browser and the OS sandbox around it are not covered:
# neither starts inside the Claude Code sandbox, nor is Playwright installed in CI.
set -uo pipefail

bin="$(CDPATH= cd -- "$(dirname -- "$0")/../../claude/bin" && pwd)"
tmp="$(mktemp -d "${TMPDIR:-/tmp}/html-shot-test.XXXXXX")" || exit 1
trap 'rm -rf "$tmp"' EXIT
rc=0

mkdir -p "$tmp"/root/{docs,.scratch,secrets,Credentials} "$tmp/outside"
touch "$tmp"/root/docs/{a.html,'b c.css',key.pem,noext} "$tmp"/root/{.env,.env.json,.scratch/s.html} \
  "$tmp"/root/{secrets,Credentials}/x.json "$tmp/outside/o.html"
ln -s "$tmp/outside/o.html" "$tmp/root/link.html"
ln -s ../.env "$tmp/root/docs/env.html"

# expect <served|refused> <url path>
expect() {
  local got
  got="$(python3 -I -B -c '
import runpy, sys
from pathlib import Path
resolve = runpy.run_path(sys.argv[1])["resolve"]
print("served" if resolve(Path(sys.argv[2]).resolve(), sys.argv[3]) else "refused")
' "$bin/html-shot.py" "$tmp/root" "$2")"
  [[ $got == "$1" ]] && return
  printf 'FAIL html-shot: want %s, got %s: %s\n' "$1" "$got" "$2" >&2
  rc=1
}

expect served /docs/a.html
expect served /docs/b%20c.css
expect served /.scratch/s.html
expect refused /docs/missing.html
expect refused /docs/noext
expect refused /docs/key.pem
expect refused /.env
expect refused /.env.json
expect refused /secrets/x.json
expect refused /Credentials/x.json
expect refused /../outside/o.html
expect refused /%2e%2e/outside/o.html
expect refused /link.html
expect refused /docs/env.html

[[ $rc -eq 0 ]] && echo 'html-shot_test: ok'
exit $rc
