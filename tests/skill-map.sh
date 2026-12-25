#!/usr/bin/env bash
# The skill map lists exactly the skills in skills/, and its outputs are current.
# Run from the repository root: bash tests/skill-map.sh
set -euo pipefail
export LC_ALL=C
cd "$(dirname "$0")/.."

data=website/skill-map/skills.json
page=website/static/skill-map/index.html
drawio=docs/diagrams/skill-map.drawio
rc=0
fail() { echo "  FAIL: $1"; rc=1; }

for f in "$data" "$page" "$drawio"; do
  [ -f "$f" ] || fail "$f is missing"
done
[ "$rc" -eq 0 ] || exit 1

folders="$(for d in skills/*/; do basename "$d"; done | sort)"
listed="$(jq -r '.skills[].name' "$data" | sort)"

for name in $folders; do
  grep -qxF "$name" <<<"$listed" || fail "skills/$name is not in $data: add name, lane, moments, use, example, handoffs, keywords, then run python3 website/skill-map/build.py"
  # The closing quote keeps aws from matching aws-profile.
  grep -qF "\"command\": \"/platform-skills:$name\"" "$page" || fail "/platform-skills:$name is not in $page"
  grep -qF "id=\"p-overview-n-$name\"" "$drawio" || fail "$name is not in $drawio"
done
for name in $listed; do
  grep -qxF "$name" <<<"$folders" || fail "$data lists $name, which has no folder in skills/"
done

if ! command -v python3 >/dev/null 2>&1; then
  echo "  SKIP: python3 not found; did not check that the generated files are current"
elif ! out="$(python3 website/skill-map/build.py 2>&1)"; then
  printf '%s\n' "$out"
  fail "website/skill-map/build.py failed; its output is above"
elif ! git diff --quiet -- website/static/skill-map "$drawio"; then
  fail "the skill map is stale: run python3 website/skill-map/build.py and stage or commit the result"
fi

[ "$rc" -eq 0 ] && echo "PASS: the skill map lists every skill and is up to date"
exit "$rc"
