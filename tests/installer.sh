#!/usr/bin/env bash
# install.sh must never lose a file it replaces.
set -euo pipefail
cd "$(dirname "$0")/.."

base="$(mktemp -d)"
trap 'rm -rf "$base"' EXIT
target="$base/my project"
mkdir -p "$target"
fail() { echo "FAIL: $1"; exit 1; }

echo "MY ORIGINAL RULES" > "$target/.cursorrules"
bash install.sh --cursor --target "$target" >/dev/null
echo "# local tweak" >> "$target/.cursorrules"
bash install.sh --cursor --target "$target" >/dev/null
bash install.sh --cursor --target "$target" >/dev/null   # nothing changed: no new backup

grep -qsx "MY ORIGINAL RULES" "$target"/.cursorrules.bak.* || fail "the first backup is gone"
grep -qs "# local tweak" "$target"/.cursorrules.bak.* || fail "the second backup is gone"
[ "$(find "$target" -maxdepth 1 -name '.cursorrules.bak.*' | wc -l)" -eq 2 ] || fail "expected two backups"
cmp -s .cursorrules "$target/.cursorrules" || fail "the new file was not installed"
echo "PASS: the installer keeps every backup"
