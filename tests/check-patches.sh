#!/usr/bin/env bash
# Check that the patches apply to an unmodified touchHLE v0.3.0, that applying
# them again changes nothing, and that a changed patch replaces the old one.
#
#   bash tests/check-patches.sh [existing touchHLE clone, to avoid a download]
set -euo pipefail
here=$(cd "$(dirname "$0")/.." && pwd)
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT

git clone -q -c advice.detachedHead=false --depth 1 --branch v0.3.0 \
  "${1:+file://}${1:-https://github.com/touchHLE/touchHLE}" "$tmp/src"
status() { git -C "$tmp/src" status --porcelain | sort; }
expect() { [ "$2" = "$3" ] && echo "ok: $1" || { echo "FAILED: $1"; exit 1; }; }

bash "$here/patches/apply.sh" "$tmp/src"
files=$(status)
expect "patches change the files they list" \
  "$(grep -h '^+++ b/' "$here"/patches/0*.patch | wc -l)" "$(git -C "$tmp/src" add -AN && git -C "$tmp/src" diff --name-only | wc -l)"
git -C "$tmp/src" reset -q

expect "applying twice does nothing" "$(bash "$here/patches/apply.sh" "$tmp/src")" "already applied"

cp -r "$here/patches" "$tmp/patches"
sed -i 's/^+.*Bluetooth.*sessions are not supported/&, sorry/' "$tmp"/patches/0001-*.patch
cmp -s "$here"/patches/0001-*.patch "$tmp"/patches/0001-*.patch && { echo "FAILED: test edit"; exit 1; }
bash "$tmp/patches/apply.sh" "$tmp/src" >/dev/null
expect "a changed patch replaces the old one" \
  "$(grep -c 'supported, sorry' "$tmp/src/src/frameworks/game_kit/gk_session.rs")" 1
bash "$here/patches/apply.sh" "$tmp/src" >/dev/null
expect "and back again" "$(status)" "$files"
