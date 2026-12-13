#!/usr/bin/env bash
# tests/pin-release.sh — scripts/pin-release.sh prepares the release pin commit.
#
# Every case runs the script inside a throwaway clone of a throwaway bare
# origin, under a folder whose name has a space (the maintainer's checkout path
# may have one). origin's main is:
#   A  README.md, scripts/pin-release.sh and tests/marketplace-pins.sh, copied
#      from this repository
#   B  a two-plugin .claude-plugin/marketplace.json at 9.9.9, pinned to A
#   C  a README.md change: the content merge
# The script must pin both plugins to C on release/pin-9.9.9 in one commit that
# touches only marketplace.json, pass the pin gate, and never push. It refuses
# a dirty tree, a commit that is not on origin/main, a marketplace already
# pinned to the commit, and an existing pin branch, and it takes exactly one
# argument.
#
# Run from the repository root: bash tests/pin-release.sh
set -euo pipefail
ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT_DIR"
ERRORS=0
pass() { echo "  PASS: $1"; }
fail() { echo "  FAIL: $1"; ERRORS=$((ERRORS + 1)); }

TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT
WORK="$TMP/pin release"
mkdir -p "$WORK" "$TMP/home"

# Keep the user's own git config (signing, hooks, default branch) out of the
# throwaway repositories, and any outer repository's git variables with it.
export HOME="$TMP/home"
export GIT_CONFIG_NOSYSTEM=1
unset XDG_CONFIG_HOME GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE

BRANCH="release/pin-9.9.9"
SUBJECT="chore(release): pin marketplace to the 9.9.9 content merge"
MP=".claude-plugin/marketplace.json"

g() { git -c user.name=test -c user.email=test@example.invalid "$@"; }

# write_marketplace <repo> <sha>: both plugins at 9.9.9, pinned to <sha>, in
# the jq --indent 2 shape of the real file.
write_marketplace() {
  jq -n --indent 2 --arg sha "$2" '
    def entry($n): {
      name: $n,
      version: "9.9.9",
      description: "test plugin \($n)",
      source: {source: "git-subdir", url: "https://example.invalid/pin-test.git",
               path: "plugins/\($n)", ref: "main", sha: $sha}
    };
    {name: "pin-test", owner: {name: "test"}, plugins: [entry("alpha"), entry("beta")]}
  ' > "$1/$MP"
}

# new_origin <dir> <yes|no>: a bare <dir>/origin.git whose main is A, B, C, and
# with "yes" a fourth commit that already pins both plugins to C. Prints C.
new_origin() {
  local dir="$1" seed="$1/seed" a c
  mkdir -p "$dir"
  git -c init.defaultBranch=main init --quiet --bare "$dir/origin.git"
  git -C "$dir/origin.git" symbolic-ref HEAD refs/heads/main
  git -c init.defaultBranch=main init --quiet "$seed"
  git -C "$seed" symbolic-ref HEAD refs/heads/main
  mkdir -p "$seed/scripts" "$seed/tests" "$seed/.claude-plugin"
  echo "content v1" > "$seed/README.md"
  cp "$ROOT_DIR/tests/marketplace-pins.sh" "$seed/tests/marketplace-pins.sh"
  if [ -f "$ROOT_DIR/scripts/pin-release.sh" ]; then
    cp "$ROOT_DIR/scripts/pin-release.sh" "$seed/scripts/pin-release.sh"
  fi
  g -C "$seed" add -A
  g -C "$seed" commit --quiet -m "A: scripts and README"
  a="$(git -C "$seed" rev-parse HEAD)"
  write_marketplace "$seed" "$a"
  g -C "$seed" add -A
  g -C "$seed" commit --quiet -m "B: marketplace at 9.9.9, pinned to A"
  echo "content v2" > "$seed/README.md"
  g -C "$seed" commit --quiet -am "C: content merge"
  c="$(git -C "$seed" rev-parse HEAD)"
  if [ "$2" = yes ]; then
    write_marketplace "$seed" "$c"
    g -C "$seed" commit --quiet -am "D: pin marketplace to C"
  fi
  git -C "$seed" push --quiet "$dir/origin.git" main
  echo "$c"
}

# new_clone <origin> <dir>: a fresh clone on main, with a committer identity
# for the script's own commit.
new_clone() {
  git clone --quiet "$1" "$2"
  git -C "$2" config user.name test
  git -C "$2" config user.email test@example.invalid
}

# run_pin <clone> [args...]: run the clone's copy of the script from the clone
# root. Sets RC, OUT and ERR.
run_pin() {
  local dir="$1"
  shift
  RC=0
  # ${1+"$@"}: an empty "$@" under set -u is not safe in every bash 3.x.
  (cd "$dir" && bash scripts/pin-release.sh ${1+"$@"}) > "$TMP/out" 2> "$TMP/err" || RC=$?
  OUT="$(cat "$TMP/out")"
  ERR="$(cat "$TMP/err")"
}

has_pin_branch() { git -C "$1" show-ref --verify --quiet "refs/heads/$BRANCH"; }
current_branch() { git -C "$1" symbolic-ref --quiet --short HEAD || echo "(detached)"; }

echo "=== Pin script ==="
if [ -f scripts/pin-release.sh ]; then
  pass "scripts/pin-release.sh exists"
else
  fail "scripts/pin-release.sh is missing"
fi

C="$(new_origin "$WORK/main" no)"
ORIGIN="$WORK/main/origin.git"

# Happy path: both plugins pinned to C on the pin branch, one commit, not pushed.
CL="$WORK/main/happy"
new_clone "$ORIGIN" "$CL"
run_pin "$CL" "$C"
problems=""
[ "$RC" = 0 ] || problems="$problems rc=$RC;"
branch="$(current_branch "$CL")"
[ "$branch" = "$BRANCH" ] || problems="$problems on branch $branch;"
changed="$(git -C "$CL" diff --name-only origin/main HEAD)"
[ "$changed" = "$MP" ] || problems="$problems origin/main..HEAD changes [$changed];"
if ! jq -e --arg c "$C" '[.plugins[].source.sha] | length == 2 and all(. == $c)' "$CL/$MP" > /dev/null; then
  problems="$problems not every source.sha is C;"
fi
jq --indent 2 . "$CL/$MP" | cmp -s - "$CL/$MP" || problems="$problems $MP not in jq --indent 2 form;"
subject="$(git -C "$CL" log -1 --format=%s)"
[ "$subject" = "$SUBJECT" ] || problems="$problems subject \"$subject\";"
body="$(git -C "$CL" log -1 --format=%B)"
if grep -qi 'co-authored-by' <<< "$body"; then
  problems="$problems commit carries a co-author trailer;"
fi
[ -z "$(git -C "$CL" status --porcelain)" ] || problems="$problems tree not clean afterwards;"
[ -z "$(git -C "$CL" ls-remote origin "$BRANCH")" ] || problems="$problems $BRANCH was pushed;"
case "$OUT" in
  *"git push"*"$BRANCH"*) ;;
  *) problems="$problems stdout does not give the push step;" ;;
esac
if [ -z "$problems" ]; then
  pass "pin: happy path"
else
  fail "pin: happy path ($problems stderr: $ERR)"
fi

# Dirty tree: an unstaged change, then the same change staged.
CL="$WORK/main/dirty"
new_clone "$ORIGIN" "$CL"
echo "local edit" >> "$CL/README.md"
run_pin "$CL" "$C"
rc_unstaged=$RC err_unstaged=$ERR
g -C "$CL" add README.md
run_pin "$CL" "$C"
if [ "$rc_unstaged" = 1 ] && grep -q clean <<< "$err_unstaged" \
  && [ "$RC" = 1 ] && grep -q clean <<< "$ERR" && ! has_pin_branch "$CL"; then
  pass "pin: dirty tree"
else
  fail "pin: dirty tree (unstaged rc=$rc_unstaged stderr: $err_unstaged; staged rc=$RC stderr: $ERR)"
fi

# A commit on a side branch that origin/main does not contain.
CL="$WORK/main/side"
new_clone "$ORIGIN" "$CL"
g -C "$CL" switch --quiet -c side
echo "side work" > "$CL/side.txt"
g -C "$CL" add side.txt
g -C "$CL" commit --quiet -m "side work"
run_pin "$CL" "$(git -C "$CL" rev-parse HEAD)"
if [ "$RC" = 1 ] && grep -q 'origin/main' <<< "$ERR" && ! has_pin_branch "$CL"; then
  pass "pin: not on origin/main"
else
  fail "pin: not on origin/main (rc=$RC stderr: $ERR)"
fi

# origin/main already pins both plugins to C: refuse, and leave the clone as it
# was (still on main, no pin branch, clean) so a rerun is possible.
C2="$(new_origin "$WORK/pinned" yes)"
CL="$WORK/pinned/clone"
new_clone "$WORK/pinned/origin.git" "$CL"
head_before="$(git -C "$CL" rev-parse HEAD)"
run_pin "$CL" "$C2"
branch="$(current_branch "$CL")"
if [ "$RC" = 1 ] && grep -q already <<< "$ERR" && ! has_pin_branch "$CL" && [ "$branch" = main ] \
  && [ "$(git -C "$CL" rev-parse HEAD)" = "$head_before" ] && [ -z "$(git -C "$CL" status --porcelain)" ]; then
  pass "pin: already pinned"
else
  fail "pin: already pinned (rc=$RC, branch $branch, pin branch exists: $(has_pin_branch "$CL" && echo yes || echo no), stderr: $ERR)"
fi

# A local pin branch is already there: refuse, and leave it untouched.
CL="$WORK/main/exists"
new_clone "$ORIGIN" "$CL"
git -C "$CL" branch "$BRANCH"
ref_before="$(git -C "$CL" rev-parse "$BRANCH")"
run_pin "$CL" "$C"
branch="$(current_branch "$CL")"
if [ "$RC" = 1 ] && [ "$branch" = main ] && [ "$(git -C "$CL" rev-parse "$BRANCH")" = "$ref_before" ]; then
  pass "pin: branch exists"
else
  fail "pin: branch exists (rc=$RC, branch $branch, stderr: $ERR)"
fi

# Usage: no argument, or more than one.
CL="$WORK/main/usage"
new_clone "$ORIGIN" "$CL"
run_pin "$CL"
rc_none=$RC
run_pin "$CL" "$C" "$C"
if [ "$rc_none" = 2 ] && [ "$RC" = 2 ] && ! has_pin_branch "$CL"; then
  pass "pin: usage"
else
  fail "pin: usage (no argument rc=$rc_none, two arguments rc=$RC)"
fi

echo ""
if [ "$ERRORS" -gt 0 ]; then echo "FAIL: $ERRORS pin-release error(s)"; exit 1; fi
echo "All pin-release checks passed"
