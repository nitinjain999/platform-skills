#!/usr/bin/env bash
# Gate for plugins/directory/, the plugins the Claude plugin directory lists.
# scripts/build-directory-plugins.sh generates them from
# scripts/directory-plugins.json; this checks the committed copies against the
# rules the directory applies to a publisher that is not Verified. v1.45.10 was
# refused on every one of them.
#
# Checks, each a failure (never a skip), per plugin:
#   1. layout: only .claude-plugin/plugin.json, README.md, LICENSE, NOTICE,
#      skills/<name>/SKILL.md and references/<file>.md. That is Markdown and
#      JSON: no script, agent, command, hook or settings file can be present,
#      and no image (v2.0.2 was refused for the listing icon, an image the
#      directory could not check; the listing keeps the icon it imported). No
#      symlinks, and no file .gitignore keeps out of a commit
#   2. size: text (every file) within `maxTextBytes` of
#      scripts/directory-plugins.json (the refusal of v1.45.10 put the limit at
#      500 KiB), no single text file over `maxFileBytes` and no more than
#      `maxFiles` files (the directory's published checklist holds a plugin
#      with a text file of 256 KiB or more, or with more than 512 files)
#   3. manifest: valid JSON named after its folder, at the root manifest's
#      version, with no experimental, hooks, mcpServers, agents or commands key
#   4. frontmatter: a SKILL.md has name (its folder's) and description, and only
#      keys in `skillFrontmatter`; no other Markdown file has frontmatter
#   5. text the directory blocks: scripts/directory-scan.sh finds no credential
#      read, download-and-run command or permission loosening
#   6. commands: no /platform-skills:<name> is left except for a skill the map
#      excludes (the build notes those as full-plugin commands), and every
#      /<plugin>:<skill> names a skill that plugin ships
#   7. scripts: every $PLATFORM_SKILLS_HOME/<path> is a file or folder of this
#      repository, since that is where the skill tells the user to find it; and
#      $CLAUDE_PLUGIN_ROOT is used only to test for <root>/examples, because a
#      directory plugin has nothing else to run; and no command takes as its
#      argument the repository link the build writes for an unshipped path
#   8. listing files: a README.md of at least 40 words outside code blocks, a
#      LICENSE and a NOTICE
# and across the folder:
#   9. the folders are exactly the plugins of scripts/directory-plugins.json
#  10. the folder matches a fresh build. Without --strict a mismatch is reported,
#      not failed: the folder is rebuilt in the release PR, so between releases
#      it lags the source by design
#
# Usage: bash tests/directory-plugins.sh [--strict] [--dir <folder>]
#   --dir  check another folder of plugins (mutation tests); the fresh build
#          still comes from this repository
set -euo pipefail
export LC_ALL=C

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT"

DIR="$ROOT/plugins/directory"
MAP="$ROOT/scripts/directory-plugins.json"
STRICT=0
while [ $# -gt 0 ]; do
  case "$1" in
    --strict) STRICT=1; shift ;;
    --dir) DIR="${2:?--dir needs a folder}"; shift 2 ;;
    *) echo "usage: $0 [--strict] [--dir <folder>]" >&2; exit 2 ;;
  esac
done

ERRORS=0
fail() { echo "❌ $1"; ERRORS=$((ERRORS + 1)); }

if [ ! -d "$DIR" ]; then
  echo "❌ $DIR is missing; run: bash scripts/build-directory-plugins.sh"
  exit 1
fi

work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT

max_text="$(jq -r '.maxTextBytes' "$MAP")"
max_file="$(jq -r '.maxFileBytes' "$MAP")"
max_files="$(jq -r '.maxFiles' "$MAP")"
repo_url="$(jq -r '.repository' "$MAP")"
root_version="$(jq -r '.version' .claude-plugin/plugin.json)"
jq -r '.plugins[].name' "$MAP" | sort > "$work/names"
plugin_names="$(paste -sd'|' "$work/names")"
excluded_names="$(jq -r '.excluded | keys | join("|")' "$MAP")"
jq -r '.plugins[] | .name as $p | .skills[] | "/\($p):\(.)"' "$MAP" | sort > "$work/commands"
jq -r '.skillFrontmatter[]' "$MAP" | sort > "$work/fmfields"
git ls-files | sort > "$work/tracked"
awk -F/ '{ p = $1; for (i = 2; i <= NF; i++) { print p; p = p "/" $i } }' "$work/tracked" \
  | sort -u > "$work/tracked-dirs"

LAYOUT='^(\.claude-plugin/plugin\.json|README\.md|LICENSE|NOTICE|skills/[a-z0-9-]+/SKILL\.md|references/[A-Za-z0-9_.-]+\.md)$'

check_plugin() {
  local name="$1" dir="$DIR/$1" before="$ERRORS"
  if [ ! -f "$dir/.claude-plugin/plugin.json" ]; then
    fail "$name: .claude-plugin/plugin.json is missing; run: bash scripts/build-directory-plugins.sh"
    return
  fi
  local files
  files="$(cd "$dir" && find . -type f | sed 's|^\./||' | sort)"

  # 1. layout
  local stray links ignored
  stray="$(printf '%s\n' "$files" | grep -vE "$LAYOUT" | tr '\n' ' ' || true)"
  [ -z "$stray" ] || fail "$name: files the directory does not accept from this publisher, or outside the plugin layout: $stray"
  links="$(find "$dir" -type l | tr '\n' ' ')"
  [ -z "$links" ] || fail "$name: symlinks are not loaded from a directory install: $links"
  case "$dir/" in
    "$ROOT"/*)
      ignored="$(git ls-files --others --ignored --exclude-standard -- "$dir" | tr '\n' ' ')"
      [ -z "$ignored" ] || fail "$name: files .gitignore keeps out of a commit, so a clone lacks them: $ignored"
      ;;
  esac

  # 2. size
  local text
  text="$(cd "$dir" && find . -type f -exec cat {} + | wc -c | tr -d ' ')"
  if [ "$text" -gt "$max_text" ]; then
    fail "$name: $text bytes of text, over the $max_text budget (the directory refuses above 512000). Move a skill to another plugin in scripts/directory-plugins.json"
  fi
  local big count
  big="$(cd "$dir" && find . -type f -size +"${max_file}"c | sed 's|^\./||' | tr '\n' ' ')"
  [ -z "$big" ] || fail "$name: text files over $max_file bytes (the directory holds a plugin with one of 262144 or more): $big"
  count="$(find "$dir" -type f | wc -l | tr -d ' ')"
  [ "$count" -le "$max_files" ] || fail "$name: $count files, over the directory's limit of $max_files"

  # 3. manifest
  local manifest="$dir/.claude-plugin/plugin.json"
  if ! jq -e . "$manifest" > /dev/null 2>&1; then
    fail "$name: plugin.json is not valid JSON"
  else
    [ "$(jq -r '.name' "$manifest")" = "$name" ] || fail "$name: plugin.json is named $(jq -r '.name' "$manifest")"
    [ "$(jq -r '.version' "$manifest")" = "$root_version" ] \
      || fail "$name: plugin.json is version $(jq -r '.version' "$manifest"), the root manifest $root_version; run: bash scripts/build-directory-plugins.sh"
    local banned
    banned="$(jq -r '. as $m | ("experimental", "hooks", "mcpServers", "agents", "commands") | select(. as $f | $m | has($f))' "$manifest" | tr '\n' ' ')"
    [ -z "$banned" ] || fail "$name: plugin.json carries fields a directory plugin must not: $banned"
  fi

  # 4. frontmatter
  local f skill fields extra
  while IFS= read -r f; do
    case "$f" in
      skills/*/SKILL.md)
        skill="$(printf '%s\n' "$f" | cut -d/ -f2)"
        if [ "$(head -n 1 "$dir/$f")" != "---" ]; then
          fail "$name: $f has no frontmatter"
          continue
        fi
        fields="$(awk 'NR == 1 { next } $0 == "---" { exit } /^[A-Za-z_][A-Za-z0-9_-]*:/ { sub(/:.*/, ""); print }' "$dir/$f" | sort)"
        extra="$(printf '%s\n' "$fields" | comm -23 - "$work/fmfields" | tr '\n' ' ')"
        [ -z "$extra" ] || fail "$name: $f has frontmatter keys outside the allowed list: $extra"
        grep -qx 'description' <<< "$fields" || fail "$name: $f has no description"
        [ "$(sed -n '2,/^---$/{s/^name:[[:space:]]*//p;}' "$dir/$f" | head -n 1)" = "$skill" ] \
          || fail "$name: $f is not named $skill"
        ;;
      *.md)
        [ "$(head -n 1 "$dir/$f")" != "---" ] || fail "$name: $f has frontmatter; only a SKILL.md may"
        ;;
    esac
  done <<< "$files"

  # 5. text the directory blocks
  local md findings
  md="$(printf '%s\n' "$files" | grep -E '\.md$' | sed "s|^|$dir/|")"
  # shellcheck disable=SC2086  # one path per line, none with spaces (layout check)
  local scan_rc=0
  findings="$(bash scripts/directory-scan.sh $md)" || scan_rc=$?
  [ "$scan_rc" -le 1 ] || fail "$name: scripts/directory-scan.sh did not run (exit $scan_rc), so the text was not checked"
  if [ -n "$findings" ]; then
    fail "$name: text the directory blocks ($(printf '%s\n' "$findings" | wc -l | tr -d ' ') findings); fix the source file, then rebuild:"
    printf '%s\n' "$findings" | sed "s|^$DIR/||; s|^|     |"
  fi

  # 6. commands
  local left bad
  # shellcheck disable=SC2086
  left="$(grep -noHE '/platform-skills:[a-z0-9-]*' $md | grep -vE ":/platform-skills:($excluded_names)\$" | sed "s|^$DIR/||" || true)"
  if [ -n "$left" ]; then
    fail "$name: the full plugin's command prefix is left in:"
    printf '%s\n' "$left" | sed 's|^|     |'
  fi
  # shellcheck disable=SC2086
  bad="$(grep -ohE "/($plugin_names):[a-z0-9][a-z0-9-]*" $md | sort -u | comm -23 - "$work/commands" | tr '\n' ' ' || true)"
  [ -z "$bad" ] || fail "$name: commands no directory plugin ships: $bad"

  # 7. scripts
  local missing other p
  missing=""
  # shellcheck disable=SC2086
  while IFS= read -r p; do
    [ -n "$p" ] || continue
    grep -qxF "$p" "$work/tracked" || grep -qxF "$p" "$work/tracked-dirs" || missing="$missing $p"
  done < <(grep -ohE '\$\{?PLATFORM_SKILLS_HOME\}?/[A-Za-z0-9_./-]+' $md \
             | sed -E 's|^\$\{?PLATFORM_SKILLS_HOME\}?/||; s|[./]+$||' | sort -u || true)
  [ -z "$missing" ] || fail "$name: \$PLATFORM_SKILLS_HOME paths that are not in this repository:$missing"
  # shellcheck disable=SC2086
  other="$(grep -ohE '\$\{?CLAUDE_PLUGIN_ROOT\}?/[A-Za-z0-9_./-]+' $md \
             | sed -E 's|^\$\{?CLAUDE_PLUGIN_ROOT\}?/||; s|[./]+$||' | sort -u | grep -vx 'examples' | tr '\n' ' ' || true)"
  [ -z "$other" ] || fail "$name: \$CLAUDE_PLUGIN_ROOT paths a directory plugin does not carry (use \$PLATFORM_SKILLS_HOME): $other"

  # A Markdown-only plugin cannot tell the agent to run a script it does not
  # ship, must not skip git hooks, and carries no build marker.
  local outside
  # shellcheck disable=SC2086
  outside="$(grep -nHE '(^|[[:space:];&|(`])(bash|sh|zsh|python3?|pwsh|node)[[:space:]]+(-[A-Za-z]+[[:space:]]+)*"?\$\{?(PLATFORM_SKILLS_HOME|SCRIPTS|HELPER|skill_dir)|full-plugin-only|core\.hooksPath|hooks disabled' $md | sed "s|^$DIR/||" || true)"
  if [ -n "$outside" ]; then
    fail "$name: runs a script from outside the plugin, skips git hooks, or carries a build marker; in the source, wrap the step in full-plugin-only markers and give plain commands outside them:"
    printf '%s\n' "$outside" | cut -c1-200 | sed 's|^|     |'
  fi

  # A command cannot take the link the build writes for a path the plugin does
  # not ship: `cp https://github.com/...` copies nothing.
  local linked
  # shellcheck disable=SC2086
  linked="$(grep -nHE "(^|[\`(|;&[:space:]])(cp|mv|bash|sh|source|python3?|kubectl|kustomize|helm|flux|terraform|conftest|kyverno|opa|cat|chmod)[[:space:]]+([^[:space:]\`]+[[:space:]]+){0,4}\"?$repo_url/(blob|tree)/" $md \
              | sed "s|^$DIR/||" | cut -c1-170 || true)"
  if [ -n "$linked" ]; then
    fail "$name: a command takes a repository link as its argument; in the source, write the path as \$PLATFORM_SKILLS_HOME/<path> or have the user copy the example first:"
    printf '%s\n' "$linked" | sed 's|^|     |'
  fi

  # A fenced block is something to run, so a repository link inside one is a
  # remote fetch (`helm ... -f https://github.com/...`), and so is a sentence
  # that tells the model to copy, apply or run the linked file.
  local fenced told f
  fenced=""
  # shellcheck disable=SC2086
  for f in $md; do
    fenced="$fenced$(awk -v f="${f#"$DIR"/}" -v re="$repo_url/(blob|tree)/" '
      /^[[:space:]]*```/ { fence = !fence; next }
      fence && $0 ~ re { print f ":" FNR ": " substr($0, 1, 150) }' "$f")"$'\n'
  done
  fenced="$(printf '%s' "$fenced" | grep . || true)"
  if [ -n "$fenced" ]; then
    fail "$name: a code block uses a repository link where a local file belongs; in the source, write the path as \$PLATFORM_SKILLS_HOME/<path>:"
    printf '%s\n' "$fenced" | sed 's|^|     |'
  fi
  # The build leaves code blocks literal, so a repository file named in one
  # (outside a comment) that the plugin lacks is a path that leads nowhere.
  local dangling
  # shellcheck disable=SC2086
  dangling="$(perl -e '
    my ($tracked, $root, @files) = @ARGV;
    open my $t, "<", $tracked or die "$tracked: $!";
    my %tracked = map { chomp; ($_ => 1) } <$t>;
    for my $f (@files) {
      open my $in, "<", $f or die "$f: $!";
      (my $shown = $f) =~ s{^\Q$root\E/[^/]+/}{};
      my $fence = 0;
      while (my $line = <$in>) {
        if ($line =~ /^\s*```/) { $fence = !$fence; next }
        next unless $fence;
        (my $code = $line) =~ s/(^|\s)#.*//;
        while ($code =~ m{(?<![\w/\$.\-\}])((?:examples|references|skills)/[A-Za-z0-9_./-]+)}g) {
          (my $p = $1) =~ s{[./]+\z}{};
          print "$shown:$.: $p\n" if $tracked{$p};
        }
      }
    }' "$work/tracked" "$DIR" $md | while IFS= read -r hit; do
      [ -e "$dir/${hit##*: }" ] || printf '%s\n' "$hit"
    done)"
  if [ -n "$dangling" ]; then
    fail "$name: a code block names a repository file the plugin does not ship; in the source, write it as \$PLATFORM_SKILLS_HOME/<path>:"
    printf '%s\n' "$dangling" | sed 's|^|     |'
  fi
  # shellcheck disable=SC2086
  told="$(grep -nHiE "(^|[^a-z])(copy|apply|run|install|import|execute|source|render)[^a-z][^.!?]{0,120}$repo_url/(blob|tree)/" $md \
            | sed "s|^$DIR/||" | cut -c1-200 || true)"
  if [ -n "$told" ]; then
    fail "$name: a step tells the model to copy, apply or run a file from a repository link; in the source, write the path as \$PLATFORM_SKILLS_HOME/<path>:"
    printf '%s\n' "$told" | sed 's|^|     |'
  fi

  # A guide that routes to a sibling guide by bare file name needs that guide
  # in the plugin: the build ships only the guides a SKILL.md names.
  local sibling n
  sibling=""
  while IFS= read -r n; do
    [ -n "$n" ] || continue
    if [ -f "$ROOT/references/$n" ] && [ ! -f "$dir/references/$n" ]; then sibling="$sibling $n"; fi
  done < <(cd "$dir" && { grep -ohE '(^|[^/A-Za-z0-9_.-])[A-Za-z0-9_-]+\.md' references/*.md 2>/dev/null || true; } \
             | sed -E 's/^[^A-Za-z0-9_-]//' | sort -u)
  [ -z "$sibling" ] || fail "$name: guides named by a shipped guide but not in the plugin (name them in the SKILL.md as references/<file>):$sibling"

  # 8. listing files
  if [ -f "$dir/README.md" ]; then
    local words
    words="$(awk '/^```/ { fence = !fence; next } !fence' "$dir/README.md" | wc -w | tr -d ' ')"
    [ "$words" -ge 40 ] || fail "$name: README.md has $words words outside code blocks; the directory needs 40"
  else
    fail "$name: README.md is missing"
  fi
  [ -f "$dir/LICENSE" ] || fail "$name: LICENSE is missing"
  [ -f "$dir/NOTICE" ] || fail "$name: NOTICE is missing"

  if [ "$ERRORS" -eq "$before" ]; then
    echo "✅ $name: $(printf '%s\n' "$files" | grep -c .) files, $((text / 1024)) KiB of text, $(printf '%s\n' "$files" | grep -c '/SKILL\.md$') skills"
  fi
}

while IFS= read -r name; do
  check_plugin "$name"
done < "$work/names"

# 9. exactly the mapped plugins
found="$(cd "$DIR" && find . -mindepth 1 -maxdepth 1 | sed 's|^\./||' | sort)"
extra="$(printf '%s\n' "$found" | comm -23 - "$work/names" | tr '\n' ' ')"
[ -z "$extra" ] || fail "entries in ${DIR#"$ROOT"/} that scripts/directory-plugins.json does not list: $extra"

# 10. freshness
if bash scripts/build-directory-plugins.sh --out "$work/fresh" > "$work/build.log" 2>&1; then
  if diff -r "$DIR" "$work/fresh" > "$work/diff" 2>&1; then
    echo "✅ the folder matches a fresh build"
  elif [ "$STRICT" -eq 1 ]; then
    fail "the folder differs from a fresh build; run: bash scripts/build-directory-plugins.sh"
    head -n 20 "$work/diff" | sed 's|^|     |'
  else
    echo "ℹ️  the folder differs from a fresh build ($(grep -c . "$work/diff") diff lines); it is rebuilt in the release PR"
  fi
else
  fail "scripts/build-directory-plugins.sh fails on the current source:"
  sed 's|^|     |' "$work/build.log"
fi

if [ "$ERRORS" -gt 0 ]; then
  echo
  echo "❌ $ERRORS problem(s) in ${DIR#"$ROOT"/}"
  exit 1
fi
echo
echo "✅ ${DIR#"$ROOT"/} meets the directory's rules for the checks above"
