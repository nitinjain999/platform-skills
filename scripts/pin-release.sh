#!/usr/bin/env bash
# scripts/pin-release.sh — prepare the marketplace pin commit of a release, locally.
#
# Usage: bash scripts/pin-release.sh <content-merge-commit>
#
# Step 2 of a release (CONTRIBUTING.md, "Marketplace Publication"): once the
# content PR is merged, every plugin's source.sha in
# .claude-plugin/marketplace.json is set to its merge commit, in a PR that
# touches only that file. This script:
#   1. resolves <commit> to a full sha;
#   2. requires a clean working tree;
#   3. fetches origin main and requires the commit to be on origin/main;
#   4. reads VERSION from origin/main's marketplace.json (every plugin agrees);
#   5. requires that no local branch release/pin-VERSION exists;
#   6. creates release/pin-VERSION from origin/main;
#   7. sets every plugins[].source.sha to the commit;
#   8. requires that this changed marketplace.json and nothing else (if the
#      file is already pinned there, it returns to where it started);
#   9. commits "chore(release): pin marketplace to the VERSION content merge";
#  10. runs tests/marketplace-pins.sh --release HEAD.
# It never pushes; it prints the push and pull request steps instead.
#
# Exit codes: 0 pinned and committed; 1 a check failed (message on stderr);
# 2 usage.
set -euo pipefail

FILE=".claude-plugin/marketplace.json"
TMP_FILE=""
trap 'if [ -n "$TMP_FILE" ]; then rm -f "$TMP_FILE"; fi' EXIT

usage() { echo "usage: bash scripts/pin-release.sh <content-merge-commit>"; }
die() { echo "pin-release: $1" >&2; exit 1; }

if [ $# -ne 1 ]; then usage >&2; exit 2; fi
case "$1" in
  -h|--help) usage; exit 0 ;;
  -*) usage >&2; exit 2 ;;
esac
ARG="$1"

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT_DIR"

command -v git > /dev/null 2>&1 || die "git is required"
command -v jq > /dev/null 2>&1 || die "jq is required"
git rev-parse --is-inside-work-tree > /dev/null 2>&1 || die "$ROOT_DIR is not a git working tree"

# 1. The commit, as a full sha.
SHA="$(git rev-parse --verify --quiet "${ARG}^{commit}")" \
  || die "$ARG is not a commit in this repository (if it was merged recently, run git fetch origin and retry)"

# 2. A clean tree: the pin commit must carry nothing but the pin.
if ! git diff --quiet || ! git diff --cached --quiet; then
  die "the working tree is not clean; commit or stash your changes, then retry"
fi

# 3. The commit is on origin/main. The explicit refspec updates origin/main
# even in a clone whose fetch refspec leaves main out.
git fetch --quiet origin "+refs/heads/main:refs/remotes/origin/main" \
  || die "could not fetch main from origin, so the commit cannot be checked against origin/main"
if ! git merge-base --is-ancestor "$SHA" origin/main; then
  die "$SHA is not on origin/main; pin the merge commit of the content PR after it is merged to main"
fi

# 4. VERSION: every plugin on origin/main carries the same version.
main_json="$(git show "origin/main:$FILE")" || die "could not read $FILE on origin/main"
versions="$(printf '%s\n' "$main_json" | jq -r '
  .plugins
  | if type == "array" and length > 0 then .[] else error("no plugins array") end
  | .version
  | if type == "string" then . else "<\(type)>" end')" \
  || die "could not read the plugin versions in $FILE on origin/main"
VERSION="$(printf '%s\n' "$versions" | sort -u)"
case "$VERSION" in
  *$'\n'*)
    listed="$(printf '%s\n' "$main_json" | jq -r '.plugins[] | "\(.name)=\(.version)"' | tr '\n' ' ')"
    die "the plugins in $FILE on origin/main have different versions (${listed% }); the content PR sets every plugin's version"
    ;;
esac
version_re='^[0-9A-Za-z][0-9A-Za-z._+-]*$'
if ! [[ $VERSION =~ $version_re ]]; then
  die "the plugin version \"$VERSION\" in $FILE on origin/main is not a usable version"
fi
BRANCH="release/pin-$VERSION"
git check-ref-format --branch "$BRANCH" > /dev/null 2>&1 || die "$BRANCH is not a valid branch name"

# 5. No pin branch from an earlier run.
if git show-ref --verify --quiet "refs/heads/$BRANCH"; then
  die "branch $BRANCH already exists; if it is stale, delete it with git branch -D $BRANCH and retry"
fi

# Where this run started, to return there if the file is already pinned, and
# to tell the maintainer how to get back if a later step fails.
ORIG_BRANCH="$(git symbolic-ref --quiet --short HEAD || true)"
ORIG_SHA="$(git rev-parse HEAD)"
go_back() {
  if [ -n "$ORIG_BRANCH" ]; then
    git switch --quiet "$ORIG_BRANCH"
  else
    git switch --quiet --detach "$ORIG_SHA"
  fi && git branch --quiet -D "$BRANCH"
}
back_hint() {
  if [ -n "$ORIG_BRANCH" ]; then
    echo "to start over: git switch --discard-changes $ORIG_BRANCH && git branch -D $BRANCH"
  else
    echo "to start over: git switch --discard-changes --detach $ORIG_SHA && git branch -D $BRANCH"
  fi
}
die_on_branch() { die "$1. You are on $BRANCH; $(back_hint)"; }

# 6. The pin branch, from origin/main. --no-track: a bare git push from it must
# never target main.
git switch --quiet --no-track -c "$BRANCH" origin/main || die "could not create $BRANCH from origin/main"

# 7. Every source.sha set to the commit, in the file's jq --indent 2 form.
TMP_FILE="$(mktemp "$FILE.XXXXXX")" || die_on_branch "could not create a temporary file next to $FILE"
jq --indent 2 --arg sha "$SHA" '.plugins[].source.sha = $sha' "$FILE" > "$TMP_FILE" \
  || die_on_branch "could not set source.sha in $FILE (every plugin needs an object source)"
chmod 644 "$TMP_FILE"
mv "$TMP_FILE" "$FILE"
TMP_FILE=""

# 8. A change, and only to the marketplace file.
if git diff --quiet -- "$FILE"; then
  if go_back; then
    die "every plugin in $FILE on origin/main is already pinned to $SHA; nothing to commit"
  fi
  die_on_branch "every plugin in $FILE on origin/main is already pinned to $SHA, but returning to where you started failed"
fi
changed="$(git diff --name-only)"
if [ "$changed" != "$FILE" ]; then
  die_on_branch "expected only $FILE to change, but these changed: $(printf '%s\n' "$changed" | tr '\n' ' ')"
fi

# 9. The pin commit, by path.
SUBJECT="chore(release): pin marketplace to the $VERSION content merge"
git add -- "$FILE" || die_on_branch "could not stage $FILE"
git commit --quiet -m "$SUBJECT" -- "$FILE" \
  || die_on_branch "could not commit $FILE (check that user.name and user.email are set)"

# 10. The release gate, as release.yml runs it at the tag.
if gate_out="$(bash tests/marketplace-pins.sh --release HEAD 2>&1)"; then
  printf '%s\n' "$gate_out"
else
  printf '%s\n' "$gate_out" >&2
  die "the pin gate failed (bash tests/marketplace-pins.sh --release HEAD, above): something other than $FILE changed on origin/main after $SHA, so pin the latest content merge instead. The pin commit is on $BRANCH, not pushed; $(back_hint)"
fi

cat << EOF

Pinned every plugin in $FILE to $SHA,
committed on $BRANCH ("$SUBJECT"). Nothing was pushed.

Next steps:
  1. Push the branch:
       git push -u origin $BRANCH
  2. Open the pin PR; it touches only $FILE:
       gh pr create --base main --head $BRANCH --fill
  3. Once it is merged, tag its merge commit v$VERSION and push the tag
     (CONTRIBUTING.md, "Release Process").
EOF
