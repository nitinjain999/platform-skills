#!/usr/bin/env bash
# Tests scripts/freshness-report.sh against a throwaway git repository.
#
# The report reads commit dates, so it cannot be tested against this
# repository: every result would change from day to day. This builds a small
# repository under mktemp -d with commits at controlled dates
# (GIT_COMMITTER_DATE), then checks:
#   1. a guide older than the threshold is flagged STALE, a newer one is not,
#      and a guide exactly at the threshold is still ok
#   2. the exit code is 0 without --fail, 1 with --fail when a file is
#      flagged, 0 with --fail when none is, and 2 on bad arguments
#   3. a file with no commit is listed as such and never flagged
#   4. in a shallow clone, a date the history cannot give reads "unknown";
#      the date of the boundary commit is not printed in its place
#
# Usage: bash tests/freshness-report.sh
set -euo pipefail
export LC_ALL=C

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
SCRIPT="$ROOT_DIR/scripts/freshness-report.sh"

ERRORS=0
pass() { echo "✅ $1"; }
fail() { echo "❌ $1"; ERRORS=$((ERRORS + 1)); }

if [ ! -f "$SCRIPT" ]; then
  echo "❌ $SCRIPT is missing"
  exit 1
fi

TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT

# The developer's own git configuration must not reach the fixture: a global
# commit.gpgsign or a commit hook would fail or change the commits below.
export GIT_CONFIG_GLOBAL=/dev/null
export GIT_CONFIG_SYSTEM=/dev/null
export GIT_AUTHOR_NAME="Freshness Test" GIT_AUTHOR_EMAIL="freshness-test@example.invalid"
export GIT_COMMITTER_NAME="Freshness Test" GIT_COMMITTER_EMAIL="freshness-test@example.invalid"

REPO="$TMP/repo"
NOW="$(date +%s)"

# commit_at <days-ago> <file>: commit <file> with author and committer dates
# that many days in the past.
commit_at() {
  local when="$(( NOW - $1 * 86400 )) +0000"
  printf '# %s\n' "$2" > "$REPO/$2"
  git -C "$REPO" add -- "$2"
  GIT_AUTHOR_DATE="$when" GIT_COMMITTER_DATE="$when" \
    git -C "$REPO" commit --quiet --message "Add $2"
}

git init --quiet --initial-branch=main "$REPO"
mkdir "$REPO/references"
commit_at 400 references/old-guide.md
commit_at 180 references/edge-guide.md
commit_at 10 references/fresh-guide.md

# run <args...>: run the report on the fixture; sets OUT (stdout) and RC.
# stderr goes to $TMP/stderr.
run_in() {
  local root="$1"; shift
  RC=0
  OUT="$(bash "$SCRIPT" --root "$root" "$@" 2>"$TMP/stderr")" || RC=$?
}
run() { run_in "$REPO" "$@"; }

# has <ERE> / lacks <ERE>: whether a line of OUT matches.
has() { grep -qE -- "$1" <<< "$OUT"; }
lacks() { ! grep -qE -- "$1" <<< "$OUT"; }

# shellcheck disable=SC2016  # the backticks are Markdown, matched literally
row() { printf '^\\| `references/%s` \\| %s \\| %s \\| %s \\|$' "$1" "$2" "$3" "$4"; }
DATE='[0-9]{4}-[0-9]{2}-[0-9]{2}'

echo "Default threshold (180 days)..."
run
if [ "$RC" -eq 0 ]; then pass "exits 0 without --fail"; else fail "expected exit 0 without --fail, got $RC"; fi
if has "$(row 'old-guide\.md' "$DATE" 400 STALE)"; then pass "400-day-old guide is flagged STALE"; else fail "400-day-old guide is not flagged STALE"; fi
if has "$(row 'edge-guide\.md' "$DATE" 180 ok)"; then pass "guide at exactly 180 days is still ok"; else fail "guide at exactly 180 days should be ok"; fi
if has "$(row 'fresh-guide\.md' "$DATE" 10 ok)"; then pass "10-day-old guide is ok"; else fail "10-day-old guide should be ok"; fi
if has '^\| Reference \| Last commit \| Age \(days\) \| Status \|$'; then pass "prints the Markdown table header"; else fail "Markdown table header is missing"; fi
if has '^1 of 3 reference guides are older than 180 days\.$'; then pass "summary line counts 1 of 3"; else fail "summary line should read '1 of 3 ... 180 days.'"; fi

echo "Exit codes..."
run --fail
if [ "$RC" -eq 1 ]; then pass "--fail exits 1 when a guide is flagged"; else fail "expected exit 1 with --fail, got $RC"; fi
if has "$(row 'old-guide\.md' "$DATE" 400 STALE)"; then pass "--fail still prints the table"; else fail "--fail should still print the table"; fi

run --max-age-days 500 --fail
if [ "$RC" -eq 0 ]; then pass "--fail exits 0 when nothing is flagged"; else fail "expected exit 0 at --max-age-days 500, got $RC"; fi
if lacks 'STALE \|$'; then pass "nothing is flagged at 500 days"; else fail "a guide is flagged at 500 days"; fi

run --max-age-days=179
if [ "$RC" -eq 0 ]; then pass "a flagged guide does not change the exit code without --fail"; else fail "expected exit 0 at --max-age-days=179 without --fail, got $RC"; fi
if has "$(row 'edge-guide\.md' "$DATE" 180 STALE)"; then pass "guide at 180 days is flagged at a threshold of 179"; else fail "guide at 180 days should be flagged at a threshold of 179"; fi

run --max-age-days soon
if [ "$RC" -eq 2 ]; then pass "a threshold that is not a number exits 2"; else fail "expected exit 2 for --max-age-days soon, got $RC"; fi
run --fail --max-age-days
if [ "$RC" -eq 2 ]; then pass "--max-age-days with no value exits 2, not 1"; else fail "expected exit 2 for --max-age-days with no value, got $RC"; fi
run --no-such-flag
if [ "$RC" -eq 2 ]; then pass "an unknown flag exits 2"; else fail "expected exit 2 for an unknown flag, got $RC"; fi
# The ceiling stops git from finding a repository above $TMP, should TMPDIR
# itself sit inside one.
mkdir "$TMP/plain"
GIT_CEILING_DIRECTORIES="$TMP" run_in "$TMP/plain" --fail
if [ "$RC" -eq 2 ]; then pass "a directory that is not a git repository exits 2"; else fail "expected exit 2 outside a git repository, got $RC"; fi

echo "A file with no commit..."
printf '# draft\n' > "$REPO/references/draft-guide.md"
run --max-age-days 500 --fail
if has "$(row 'draft-guide\.md' 'not committed' - -)"; then pass "uncommitted guide is listed as not committed"; else fail "uncommitted guide should read 'not committed'"; fi
if [ "$RC" -eq 0 ]; then pass "an uncommitted guide is not flagged"; else fail "an uncommitted guide should not fail --fail, got $RC"; fi
rm "$REPO/references/draft-guide.md"

echo "Shallow clones..."
# file:// is needed: git ignores --depth for a plain local path.
git clone --quiet --depth 1 "file://$REPO" "$TMP/depth1"
run_in "$TMP/depth1" --fail
if has "$(row 'old-guide\.md' unknown - unknown)" && has "$(row 'fresh-guide\.md' unknown - unknown)"; then
  pass "depth 1: every date reads unknown"
else
  fail "depth 1: every date should read unknown"
fi
if lacks "\\| $DATE \\|"; then pass "depth 1: no date is printed"; else fail "depth 1: a date was printed that the history cannot support"; fi
if has 'shallow clone'; then pass "depth 1: the report says the clone is shallow"; else fail "depth 1: the report should say the clone is shallow"; fi
if grep -q 'shallow clone' "$TMP/stderr"; then pass "depth 1: the warning is also on stderr"; else fail "depth 1: expected a warning on stderr"; fi
if [ "$RC" -eq 0 ]; then pass "depth 1: unknown dates are not flagged"; else fail "depth 1: unknown dates should not fail --fail, got $RC"; fi

git clone --quiet --depth 2 "file://$REPO" "$TMP/depth2"
run_in "$TMP/depth2"
if has "$(row 'fresh-guide\.md' "$DATE" 10 ok)"; then pass "depth 2: a guide changed inside the fetched history keeps its date"; else fail "depth 2: the newest guide should keep its date"; fi
if has "$(row 'old-guide\.md' unknown - unknown)" && has "$(row 'edge-guide\.md' unknown - unknown)"; then
  pass "depth 2: guides changed before the boundary read unknown"
else
  fail "depth 2: guides changed before the boundary should read unknown"
fi

echo ""
if [ "$ERRORS" -gt 0 ]; then
  echo "❌ $ERRORS freshness-report check(s) failed"
  exit 1
fi
echo "✅ freshness-report checks passed"
