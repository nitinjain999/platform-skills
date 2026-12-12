#!/usr/bin/env bash
# Freshness report: how long ago each reference guide was last changed.
#
# Reference guides pin tool and API versions, and several went stale without
# anyone noticing. This prints a Markdown table of every references/*.md with
# the date of the last commit that touched it, its age in days, and a STALE
# flag on the ones older than the threshold. .github/workflows/freshness.yml
# writes the table to its job summary once a month.
#
# A guide is flagged when its age is greater than the threshold: at exactly
# --max-age-days it is still ok.
#
# What the report cannot know, and says so instead of printing a wrong date:
#   - In a shallow clone, history stops at a boundary commit. Git shows that
#     commit as if it had added every file, so a file last touched there has an
#     unknown date. Those rows read "unknown" and are never flagged. Fetch the
#     full history for a complete report (git fetch --unshallow, or
#     fetch-depth: 0 in actions/checkout).
#   - A file with no commit yet (new or untracked) reads "not committed".
#
# Exit codes:
#   0  report printed (also when files are flagged, unless --fail is given)
#   1  --fail was given and at least one file is flagged
#   2  the report could not be produced: bad arguments, not a git repository,
#      no commits, or no references/*.md
#
# Usage: bash scripts/freshness-report.sh [--max-age-days N] [--fail] [--root <dir>]
set -euo pipefail
export LC_ALL=C

usage() { echo "usage: $0 [--max-age-days N] [--fail] [--root <dir>]"; }

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
MAX_AGE_DAYS=180
FAIL=0
while [ $# -gt 0 ]; do
  case "$1" in
    --max-age-days)
      # Checked by hand: a failed ${2:?} would exit 1, which means "flagged".
      if [ $# -lt 2 ]; then echo "error: --max-age-days needs a number" >&2; exit 2; fi
      MAX_AGE_DAYS="$2"; shift 2 ;;
    --max-age-days=*) MAX_AGE_DAYS="${1#*=}"; shift ;;
    --fail) FAIL=1; shift ;;
    --root)
      if [ $# -lt 2 ]; then echo "error: --root needs a directory" >&2; exit 2; fi
      ROOT="$2"; shift 2 ;;
    -h|--help) usage; exit 0 ;;
    *) usage >&2; exit 2 ;;
  esac
done

case "$MAX_AGE_DAYS" in
  ''|*[!0-9]*) echo "error: --max-age-days must be a whole number of days, got '$MAX_AGE_DAYS'" >&2; exit 2 ;;
esac

cd "$ROOT" 2>/dev/null || { echo "error: cannot enter $ROOT" >&2; exit 2; }

if ! git rev-parse --is-inside-work-tree >/dev/null 2>&1; then
  echo "error: $ROOT is not a git repository, so no commit dates are available" >&2
  exit 2
fi
if ! git rev-parse --verify --quiet HEAD >/dev/null; then
  echo "error: the repository at $ROOT has no commits yet" >&2
  exit 2
fi

shopt -s nullglob
files=(references/*.md)
shopt -u nullglob
if [ "${#files[@]}" -eq 0 ]; then
  echo "error: no references/*.md under $ROOT" >&2
  exit 2
fi

# The commits at which a shallow clone's history stops, one hash per line.
shallow_commits=""
if [ "$(git rev-parse --is-shallow-repository)" = "true" ]; then
  shallow_file="$(git rev-parse --git-path shallow)"
  if [ -f "$shallow_file" ]; then
    shallow_commits="$(cat "$shallow_file")"
  fi
fi

now="$(date +%s)"
dated=""      # "age<TAB>file<TAB>date<TAB>status" per line, sorted before printing
undated=""    # rows without a date, printed after the dated ones as they are
stale=0
unknown=0
uncommitted=0

for file in "${files[@]}"; do
  last="$(git log -1 --format='%H %ct %cs' -- "$file")"
  if [ -z "$last" ]; then
    uncommitted=$((uncommitted + 1))
    undated+="| \`$file\` | not committed | - | - |"$'\n'
    continue
  fi
  read -r commit epoch day <<< "$last"
  case $'\n'"$shallow_commits"$'\n' in
    *$'\n'"$commit"$'\n'*)
      unknown=$((unknown + 1))
      undated+="| \`$file\` | unknown | - | unknown |"$'\n'
      continue
      ;;
  esac
  age=$(( (now - epoch) / 86400 ))
  if [ "$age" -lt 0 ]; then age=0; fi
  if [ "$age" -gt "$MAX_AGE_DAYS" ]; then
    status="STALE"
    stale=$((stale + 1))
  else
    status="ok"
  fi
  dated+="$age"$'\t'"$file"$'\t'"$day"$'\t'"$status"$'\n'
done

echo "## Reference freshness"
echo
echo "Generated $(date -u +%Y-%m-%d). A guide is flagged \`STALE\` when the last commit that touched it is more than $MAX_AGE_DAYS days old."
echo
if [ "$unknown" -gt 0 ]; then
  note="This is a shallow clone: the last change to $unknown of ${#files[@]} files lies at or before the point where the fetched history stops, so their dates are unknown and they are not flagged. Fetch the full history for a complete report."
  echo "> **Incomplete.** $note"
  echo
  echo "warning: $note" >&2
fi
echo "| Reference | Last commit | Age (days) | Status |"
echo "|---|---|---|---|"
if [ -n "$dated" ]; then
  # Oldest first, then by name.
  sort -t$'\t' -k1,1nr -k2,2 <<< "${dated%$'\n'}" \
    | awk -F'\t' '{ printf "| `%s` | %s | %s | %s |\n", $2, $3, $1, $4 }'
fi
printf '%s' "$undated"
echo
echo "$stale of ${#files[@]} reference guides are older than $MAX_AGE_DAYS days."
if [ "$uncommitted" -gt 0 ]; then
  echo "$uncommitted have no commit yet."
fi

if [ "$FAIL" -eq 1 ] && [ "$stale" -gt 0 ]; then
  exit 1
fi
exit 0
