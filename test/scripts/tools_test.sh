#!/usr/bin/env bash
set -uo pipefail

repo="$(CDPATH= cd -- "$(dirname -- "$0")/../.." && pwd)"
tmp="$(mktemp -d "${TMPDIR:-/tmp}/tools.XXXXXX")" || exit 1
trap 'rm -rf -- "$tmp"' EXIT

fail=0
check() {
  [[ $2 == "$3" ]] && return
  printf 'FAIL tools: %s: want "%s", got "%s"\n' "$1" "$3" "$2" >&2
  fail=1
}
sha() { if command -v sha256sum >/dev/null; then sha256sum "$1"; else shasum -a 256 "$1"; fi | cut -d ' ' -f 1; }
has() { [[ $1 == *"$2"* ]] && echo yes || echo no; }

# curl serves the files in $tmp/web and records each URL.
mkdir -p "$tmp/bin" "$tmp/web" "$tmp/work/scripts" || exit 1
export WEB=$tmp/web LOG=$tmp/log RELEASES=$tmp/releases
cat >"$tmp/bin/curl" <<'STUB'
#!/usr/bin/env bash
while (($#)); do
  case $1 in
    -o) out=$2 && shift ;;
    http*) url=$1 ;;
  esac
  shift
done
echo "$url" >>"$LOG"
cp "$WEB/${url##*/}" "$out"
STUB
cat >"$tmp/bin/gh" <<'STUB'
#!/usr/bin/env bash
cat "$RELEASES/$(tr / _ <<<"$2" | sed 's/?.*//').json"
STUB
chmod +x "$tmp/bin/curl" "$tmp/bin/gh"
PATH=$tmp/bin:$PATH
cp "$repo/scripts/tools" "$tmp/work/scripts/" || exit 1
cd "$tmp/work" && git init -q --template= || exit 1

platform="$(uname -s)-$(uname -m)"
binary() { printf '#!/bin/sh\necho %s\n' "$1"; }
mkdir -p "$tmp/src/dir/bin"
binary raw-1 >"$WEB/raw"
binary tar-1 >"$tmp/src/dir/bin/tarred" && chmod +x "$tmp/src/dir/bin/tarred"
tar -czf "$WEB/tarred.tar.gz" -C "$tmp/src" dir || exit 1
declare_tools() {
  jq -n --arg p "$platform" --arg raw "$(sha "$WEB/raw")" --arg tar "$(sha "$WEB/tarred.tar.gz")" '{
    raw: {repo: "o/raw", tag: "v1", assets: {($p): {name: "raw", sha256: $raw, bin: "raw"}}},
    tarred: {repo: "o/tarred", tag: "v1", assets: {($p): {name: "tarred.tar.gz", sha256: $tar, bin: "dir/bin/tarred"}}}
  }' >tools.json
}
declare_tools

out="$(scripts/tools path raw 2>&1)"
check 'path before install: status' $? 1
check 'path before install: names the command' "$(has "$out" scripts/prepare)" yes

scripts/tools install >/dev/null 2>&1
check 'install: status' $? 0
check 'install: raw binary' "$("$(scripts/tools path raw)")" raw-1
check 'install: archive' "$("$(scripts/tools path tarred)")" tar-1
check 'install: pinned URL' "$(grep -c '^https://github.com/o/raw/releases/download/v1/raw$' "$LOG")" 1

: >"$LOG"
scripts/tools install >/dev/null 2>&1
check 'reinstall: downloads nothing' "$(wc -l <"$LOG" | tr -d ' ')" 0

# A new release with a wrong checksum leaves the old version in place.
binary raw-2 >"$WEB/raw"
jq '.raw.tag = "v2" | .raw.assets[].sha256 = ("0" * 64)' tools.json >"$tmp/j" && cp "$tmp/j" tools.json
scripts/tools install >/dev/null 2>&1
check 'bad checksum: status' $? 1
check 'bad checksum: old version kept' "$(.tools/raw/raw)" raw-1
scripts/tools path raw >/dev/null 2>&1
check 'bad checksum: path refuses the old version' $? 1
check 'bad checksum: no leftovers' "$(find .tools -name 'tmp.*' | wc -l | tr -d ' ')" 0

declare_tools
scripts/tools install >/dev/null 2>&1
check 'upgrade: new version' "$("$(scripts/tools path raw)")" raw-2

# mv fails after the download. File modes would not stop root.
mkdir "$tmp/nomv" && printf '#!/bin/sh\nexit 1\n' >"$tmp/nomv/mv" && chmod +x "$tmp/nomv/mv" || exit 1
rm .tools/tarred/.sha256
PATH=$tmp/nomv:$PATH scripts/tools install >/dev/null 2>&1
check 'failed replacement: status' $? 1
scripts/tools install >/dev/null 2>&1
check 'failed replacement: recovers' "$("$(scripts/tools path tarred)")" tar-1

jq 'del(.raw.assets[])' tools.json >"$tmp/j" && cp "$tmp/j" tools.json
out="$(scripts/tools path raw 2>&1)"
check 'other platform: status' $? 1
check 'other platform: named' "$(has "$out" "$platform")" yes
scripts/tools path nothing >/dev/null 2>&1
check 'unknown tool: status' $? 1

# update takes the newest release that has waited a day.
declare_tools
mkdir -p "$RELEASES"
iso() { jq -nr --argjson ago "$1" 'now - $ago | todate'; }
release() {
  jq -n --arg tag "$1" --arg at "$2" --arg name "$3" --arg digest "$4" --argjson pre "${5:-false}" \
    '{tag_name: $tag, published_at: $at, draft: false, prerelease: $pre,
      assets: [{name: $name, digest: (if $digest == "" then null else "sha256:" + $digest end), updated_at: $at}]}'
}
a="$(printf 'a%.0s' {1..64})" b="$(printf 'b%.0s' {1..64})"
{
  release v5 "$(iso 3600)" raw "$b"
  release v4 "$(iso 200000)" raw "$b" true
  release stable "$(iso 250000)" raw "$b"
  release v2.9 "$(iso 260000)" raw "$b"
  release v3 "$(iso 300000)" raw "$a"
} | jq -s . >"$RELEASES/repos_o_raw_releases.json"
release v1 "$(iso 900000)" tarred.tar.gz "$(sha "$WEB/tarred.tar.gz")" | jq -s . >"$RELEASES/repos_o_tarred_releases.json"
scripts/tools update >/dev/null 2>&1
check 'update: status' $? 0
check 'update: skips a prerelease, one from today, a moving tag and a backport' "$(jq -r .raw.tag tools.json)" v3
check 'update: digest' "$(jq -r '.raw.assets[].sha256' tools.json)" "$a"
check 'update: keeps the rest' "$(jq -r '.tarred.assets[].bin' tools.json)" dir/bin/tarred

cp tools.json "$tmp/before"
release v6 "$(iso 300000)" raw '' | jq -s . >"$RELEASES/repos_o_raw_releases.json"
scripts/tools update >/dev/null 2>&1
check 'update without a digest: status' $? 1
check 'update without a digest: unchanged' "$(cmp -s tools.json "$tmp/before" && echo same)" same

((fail == 0)) || exit 1
echo 'scripts/tools_test: ok'
