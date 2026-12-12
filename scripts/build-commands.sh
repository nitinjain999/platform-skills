#!/usr/bin/env bash
# Regenerate the command tables in COMMANDS.md from the skills themselves.
#
# Why generated: COMMANDS.md used to be 133 KB written by hand, one section per
# command, and it drifted from the skills it described. Each row now comes from
# the frontmatter of skills/<name>/SKILL.md:
#
#   command        /platform-skills:<name>, linked to the skill file
#   what it does   the first sentence of `description`
#   arguments      `argument-hint`
#
# Grouping comes from scripts/directory-plugins.json: the six domain plugins in
# the order listed there, then the skills under `excluded`, which ship only in
# the full plugin. A skill that file does not place fails the build.
#
# Only the text between the two marker lines in COMMANDS.md is replaced. The
# introduction above the markers and "Example prompts" below them are written by
# hand in COMMANDS.md and are left alone.
#
# tests/validate-skill.sh runs this with --check, so a pull request that edits a
# skill's description or argument-hint without rerunning the script fails CI.
#
# Usage: bash scripts/build-commands.sh [--check]
#   --check  write nothing; exit 1 if COMMANDS.md is not what would be generated
set -euo pipefail
export LC_ALL=C  # comm and sort must agree on one byte order

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT"

MAP="scripts/directory-plugins.json"
DOC="COMMANDS.md"
ROUTER="platform-skills"
BEGIN_MARK='<!-- BEGIN GENERATED COMMANDS: edit skills/<name>/SKILL.md, then run bash scripts/build-commands.sh -->'
END_MARK='<!-- END GENERATED COMMANDS -->'

CHECK=0
while [ $# -gt 0 ]; do
  case "$1" in
    --check) CHECK=1; shift ;;
    *) echo "usage: $0 [--check]" >&2; exit 2 ;;
  esac
done

die() { echo "❌ $1" >&2; exit 1; }

[ -f "$MAP" ] || die "$MAP is missing"
[ -f "$DOC" ] || die "$DOC is missing; restore it, the hand-written sections live there"
for mark in "$BEGIN_MARK" "$END_MARK"; do
  n="$(grep -cxF -- "$mark" "$DOC" || true)"
  [ "$n" -eq 1 ] || die "$DOC must contain this line exactly once (found $n): $mark"
done
begin_line="$(grep -nxF -- "$BEGIN_MARK" "$DOC" | cut -d: -f1)"
end_line="$(grep -nxF -- "$END_MARK" "$DOC" | cut -d: -f1)"
[ "$begin_line" -lt "$end_line" ] || die "$DOC: the BEGIN marker must come before the END marker"

work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT

# Every skill on disk must be placed exactly once, and every placed skill must exist.
find skills -mindepth 2 -maxdepth 2 -name SKILL.md | cut -d/ -f2 | sort > "$work/have"
jq -r '.plugins[].skills[], (.excluded | keys[])' "$MAP" | sort > "$work/placed"
dupes="$(uniq -d "$work/placed" | tr '\n' ' ')"
[ -z "$dupes" ] || die "$MAP places a skill more than once: $dupes"
unplaced="$(comm -23 "$work/have" "$work/placed" | tr '\n' ' ')"
[ -z "$unplaced" ] || die "not placed in $MAP (add each to a plugin's skills or to excluded): $unplaced"
ghosts="$(comm -13 "$work/have" "$work/placed" | tr '\n' ' ')"
[ -z "$ghosts" ] || die "$MAP names a skill with no skills/<name>/SKILL.md: $ghosts"

# field <file> <key>: a one-line frontmatter value without its surrounding quotes.
field() {
  local value
  value="$(sed -n '2,/^---$/{s/^'"$2"':[[:space:]]*//p;}' "$1" | head -n 1)"
  value="${value#\"}"; value="${value%\"}"
  printf '%s\n' "$value"
}

# A pipe inside a table cell ends the cell unless it is escaped, code spans included.
cell() { printf '%s\n' "$1" | sed 's/|/\\|/g'; }

# row <skill>: one table row.
row() {
  local file="skills/$1/SKILL.md" desc hint
  desc="$(field "$file" description | sed -E 's/([.!?])[[:space:]].*$/\1/')"
  [ -n "$desc" ] || die "$file has no one-line description in its frontmatter"
  hint="$(field "$file" argument-hint)"
  case "$hint" in
    '')    hint="none" ;;
    *'`'*) die "$file: argument-hint contains a backtick, which the table cannot quote" ;;
    *)     hint="\`$hint\`" ;;
  esac
  # shellcheck disable=SC2016  # the backticks are Markdown, not a command substitution
  printf '| [`/platform-skills:%s`](skills/%s/SKILL.md) | %s | %s |\n' "$1" "$1" "$(cell "$desc")" "$(cell "$hint")"
}

table_head() {
  printf '| Command | What it does | Arguments |\n'
  printf '|---|---|---|\n'
}

command_count="$(grep -cvxF -- "$ROUTER" "$work/have" || true)"
group_count="$(jq -r '.plugins | length' "$MAP")"

{
  printf '%s commands in %s domain groups, plus the router skill.\n' "$command_count" "$group_count"

  while IFS=$'\t' read -r name title; do
    printf '\n## %s\n\n' "${title#Platform }"
    # shellcheck disable=SC2016  # the backticks are Markdown, not a command substitution
    printf 'Also published on its own as the `%s` plugin, where each command runs as `/%s:<name>`.\n\n' "$name" "$name"
    table_head
    while IFS= read -r skill; do
      row "$skill"
    done < <(jq -r --arg name "$name" '.plugins[] | select(.name == $name) | .skills[]' "$MAP")
  done < <(jq -r '.plugins[] | "\(.name)\t\(.title)"' "$MAP")

  printf '\n## Full plugin only\n\n'
  # shellcheck disable=SC2016  # the backticks are Markdown, not a command substitution
  printf 'These ship in `platform-skills` and in none of the domain plugins.\n\n'
  table_head
  while IFS= read -r skill; do
    row "$skill"
  done < <(jq -r '.excluded | keys[]' "$MAP" | sort)
  printf '\n'
  jq -r '.excluded | to_entries | sort_by(.key)[] | "- `\(.key)`: \(.value)"' "$MAP"
} > "$work/block"

awk -v block="$work/block" -v begin_mark="$BEGIN_MARK" -v end_mark="$END_MARK" '
  $0 == begin_mark {
    print; print ""
    while ((getline line < block) > 0) print line
    close(block)
    print ""
    skipping = 1
    next
  }
  $0 == end_mark { skipping = 0 }
  !skipping { print }
' "$DOC" > "$work/doc"

if [ "$CHECK" -eq 1 ]; then
  if diff -u "$DOC" "$work/doc" > "$work/diff"; then
    echo "✅ $DOC matches the skills ($command_count commands)"
    exit 0
  fi
  cat "$work/diff" >&2
  die "$DOC is stale; run: bash scripts/build-commands.sh"
fi

cat "$work/doc" > "$DOC"
echo "✅ wrote the command tables in $DOC ($command_count commands)"
