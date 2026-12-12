#!/usr/bin/env bash
# Assemble plugins/directory/<name>/, the plugins the Claude plugin directory
# lists, from the repository source and scripts/directory-plugins.json.
#
# Why these exist beside plugins/platform-skills/: from a publisher that is not
# Verified the directory accepts only Markdown, text, JSON, YAML and images, at
# most 500 KiB of text per plugin, and no scripts, agents, commands, hooks or
# settings. The full plugin is 2.9 MB of text with scripts and an agent, so the
# directory gets the handbook split by domain instead: one plugin per entry in
# scripts/directory-plugins.json, each holding only
#
#   .claude-plugin/plugin.json  the root manifest without `experimental`, under
#                               the entry's name, description and keywords
#   .claude-plugin/icon.png     the listing icon
#   README.md                   scripts/directory-readme.md with the title,
#                               command list and sibling plugins filled in
#   LICENSE, NOTICE
#   skills/<skill>/SKILL.md     the entry's skills, nothing else from skills/
#   references/<file>.md        the references those SKILL.md files name
#
# plugins/platform-skills/ (scripts/build-plugin.sh) stays the full plugin for
# this repository's own marketplace.
#
# Every shipped Markdown file is rewritten on the way in:
#   - a SKILL.md keeps only the frontmatter keys in `skillFrontmatter`; a
#     reference loses its frontmatter (docs-site keys the directory rejects)
#   - /platform-skills:<skill> becomes /<plugin>:<skill> for the plugin that
#     ships that skill; naming a skill left out of the directory fails the build
#   - a path under examples/, references/ or skills/ that this plugin does not
#     ship becomes a link to that file at this version's tag. A path that
#     follows `/` or `$` is left alone, so $PLATFORM_SKILLS_HOME/examples/...
#     and ${CLAUDE_PLUGIN_ROOT}/examples keep their meaning
#
# Edit the source, never the copies. tests/directory-plugins.sh rebuilds and
# compares, and checks each plugin against the directory's rules.
#
# Usage: bash scripts/build-directory-plugins.sh [--out <dir>]
#   --out  build into <dir> instead (tests); it must not exist yet
set -euo pipefail
export LC_ALL=C  # comm and sort must agree on one byte order

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT"

MAP="$ROOT/scripts/directory-plugins.json"
OUT="$ROOT/plugins/directory"
REPLACE=1
while [ $# -gt 0 ]; do
  case "$1" in
    --out) OUT="${2:?--out needs a directory}"; REPLACE=0; shift 2 ;;
    *) echo "usage: $0 [--out <dir>]" >&2; exit 2 ;;
  esac
done
if [ "$REPLACE" -eq 0 ] && [ -e "$OUT" ]; then
  echo "❌ --out $OUT already exists; give a path that does not" >&2
  exit 1
fi
for tool in jq perl git; do
  command -v "$tool" > /dev/null || { echo "❌ $tool is required" >&2; exit 1; }
done

work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT

version="$(jq -r '.version' .claude-plugin/plugin.json)"
repo="$(jq -r '.repository' "$MAP")"

# Tracked files plus new ones that are not ignored, as build-plugin.sh lists them.
git ls-files --cached --others --exclude-standard \
  | grep -vE '^plugins/' \
  | while IFS= read -r f; do if [ -f "$f" ]; then printf '%s\n' "$f"; fi; done \
  | sort -u > "$work/all"
# Every directory that holds one of them: a directory is linked with tree/.
awk -F/ '{ p = $1; for (i = 2; i <= NF; i++) { print p; p = p "/" $i } }' "$work/all" \
  | sort -u > "$work/dirs"

jq -r '.plugins[] | .name as $p | .skills[] | "\(.)\t\($p)"' "$MAP" > "$work/skillmap"
jq -r '.excluded | keys[]' "$MAP" > "$work/excluded"
jq -r '.skillFrontmatter[]' "$MAP" > "$work/fmfields"

# Every skill is placed in exactly one plugin or left out by name.
grep -E '^skills/[^/]+/SKILL\.md$' "$work/all" | cut -d/ -f2 | sort -u > "$work/have"
{ cut -f1 "$work/skillmap"; cat "$work/excluded"; } | sort > "$work/placed"
twice="$(uniq -d "$work/placed" | tr '\n' ' ')"
unplaced="$(sort -u "$work/placed" | comm -23 "$work/have" - | tr '\n' ' ')"
unknown="$(sort -u "$work/placed" | comm -13 "$work/have" - | tr '\n' ' ')"
# A skill still being drafted (its SKILL.md is not in git yet) is left out with
# a warning, so a half-written skill does not stop every other build. Once it
# is added to git it must be placed or excluded like the rest.
drafts=""
committed=""
for s in $unplaced; do
  if git ls-files --error-unmatch "skills/$s/SKILL.md" > /dev/null 2>&1; then
    committed="$committed$s "
  else
    drafts="$drafts$s "
  fi
done
unplaced="$committed"
[ -z "$drafts" ] || echo "⚠️  not in git yet and not placed in scripts/directory-plugins.json, so left out of this build: $drafts" >&2
if [ -n "$twice$unplaced$unknown" ]; then
  [ -z "$twice" ] || echo "❌ placed more than once in scripts/directory-plugins.json: $twice" >&2
  [ -z "$unplaced" ] || echo "❌ in skills/ but neither placed nor excluded in scripts/directory-plugins.json: $unplaced" >&2
  [ -z "$unknown" ] || echo "❌ in scripts/directory-plugins.json but not in skills/: $unknown" >&2
  exit 1
fi

cat > "$work/transform.pl" <<'PERL'
use strict;
use warnings;

my ($kind, $plugin, $version, $repo, $work, $src) = @ARGV;

sub lines_of {
  my ($file) = @_;
  open my $fh, '<', $file or die "$file: $!";
  chomp(my @lines = <$fh>);
  return @lines;
}
my %skillmap = map { my ($s, $p) = split /\t/; ($s => $p) } lines_of("$work/skillmap");
my %excluded = map { $_ => 1 } lines_of("$work/excluded");
my %fmfields   = map { $_ => 1 } lines_of("$work/fmfields");
my %ship     = map { $_ => 1 } lines_of("$work/shipset");
my %all      = map { $_ => 1 } lines_of("$work/all");
my %dirs     = map { $_ => 1 } lines_of("$work/dirs");

open my $in, '<', $src or die "$src: $!";
my $text = do { local $/; <$in> };
my @errors;

# Text only the full plugin should carry (a step that runs a bundled script)
# sits between two marker lines, [//]: # (full-plugin-only) and
# [//]: # (/full-plugin-only). This edition drops it. Markers must pair up.
{
  my $open  = () = $text =~ m{^\[//\]: # \(full-plugin-only\)[ \t]*$}mg;
  my $close = () = $text =~ m{^\[//\]: # \(/full-plugin-only\)[ \t]*$}mg;
  push @errors, "has $open opening and $close closing full-plugin-only markers" if $open != $close;
  $text =~ s{^\[//\]: # \(full-plugin-only\)[ \t]*\n.*?^\[//\]: # \(/full-plugin-only\)[ \t]*\n\n?}{}gms;
}

# This edition ships no scripts, so the section that locates them says where
# the example files are instead.
$text =~ s{^Steps that copy or run a script from the platform-skills repository use `\$PLATFORM_SKILLS_HOME`\. Set it once, before the first such step:\n\n(?:- [^\n]*\n){3}}{This edition ships no scripts and runs none. A step that names a file under `\$PLATFORM_SKILLS_HOME/` refers to an example file (a manifest, a values file, a workflow, a dashboard) that this edition does not carry. Write that file into the user's repository from this skill and its reference guide, show it to the user before saving it, and use the saved path wherever a command names the `\$PLATFORM_SKILLS_HOME/` one. Give them $repo/tree/v$version to compare it with the published example. Never clone that repository, fetch a file from it or run a script from it.\n}mg;
$text =~ s{Where the scripts come from}{Where the example files come from}g;
# A reworded source paragraph would slip past the rewrite above and ship the
# full plugin's instructions; stop the build instead.
push @errors, "still has the full plugin's \$PLATFORM_SKILLS_HOME setup text (reword it to match the rewrite in build-directory-plugins.sh)"
  if $text =~ /Set it once, before the first such step|\$\{CLAUDE_PLUGIN_ROOT\}\/examples/;

# The directory sends a plugin that posts data to a fixed outside place, such
# as an issue on this repository from the user's GitHub account, to a person
# for approval. Nothing in this edition may offer that.
push @errors, "offers to post an issue to this repository; remove it from the source"
  if $text =~ /gh issue create|offer once to report it/;

# Frontmatter: an allowlist for a skill, none for a reference.
if ($text =~ /\A---\n(.*?\n)---\n/s) {
  my $front = $1;
  my $rest = substr($text, $+[0]);
  if ($kind eq 'skill') {
    my ($keep, @kept) = (0);
    for my $line (split /^/, $front) {
      $keep = exists $fmfields{$1} if $line =~ /^([A-Za-z_][A-Za-z0-9_-]*):/;
      push @kept, $line if $keep;
    }
    $text = "---\n" . join('', @kept) . "---\n" . $rest;
  } else {
    $rest =~ s/\A\n+//;
    $text = $rest;
  }
}

# A reference is read on its own as well as from a skill, so it states the
# skills' ask-first rule once, under its title, for every command it shows.
if ($kind eq 'reference') {
  my $rule = "> Run a command from this guide that changes a cluster, a cloud account, a host, a repository, a pull request or an organization setting only after the user says yes to it, or print it for the user's own terminal.\n";
  $text = "$rule\n$text" unless $text =~ s{\A(# [^\n]*\n)\n*}{$1\n$rule\n};
}

# Command names follow the plugin that ships the skill.
$text =~ s{/platform-skills:([a-z0-9][a-z0-9-]*)}{
  my $skill = $1;
  if (exists $skillmap{$skill}) {
    "/$skillmap{$skill}:$skill";
  } elsif (exists $excluded{$skill}) {
    "/platform-skills:$skill";   # only the full plugin has it; noted below
  } else {
    push @errors, "names /platform-skills:$skill, which no directory plugin ships";
    "/platform-skills:$skill";
  }
}ge;
$text =~ s{/platform-skills:(?![a-z0-9])}{/$plugin:}g;

# Prose only; a fenced block is literal (a command to run, or a sample of the
# user's own files) and is left as it is.
#
# A repository path this plugin does not ship becomes a link to it at the tag.
# A file a command consumes is written as $PLATFORM_SKILLS_HOME/<path> in the
# source, which the lookbehind leaves alone.
#
# A command of a skill the directory editions leave out keeps the full plugin's
# name. The first mention on a line says so, after its code span if it is in one.
my $note = ' (a command of the full platform-skills plugin; skip this step if that plugin is not installed)';
my $fence = 0;
$text = join '', map {
  my $line = $_;
  if ($line =~ /^\s*```/) {
    $fence = !$fence;
  } elsif (!$fence) {
    # A relative link out of the plugin (../examples/...) would lead nowhere in
    # a Markdown-only plugin: point it at the same path at this version's tag.
    $line =~ s{\]\((?:\.\./)+((?:examples|references|skills)/[A-Za-z0-9_./-]+?)(/?)\)}{
      my ($path, $slash) = ($1, $2);
      if    (exists $ship{$path}) { $& }
      elsif (exists $all{$path})  { "]($repo/blob/v$version/$path)" }
      elsif (exists $dirs{$path}) { "]($repo/tree/v$version/$path$slash)" }
      else                        { $& }
    }ge;
    $line =~ s{(?<![\w/\$.\-\}])((?:examples|references|skills)/[A-Za-z0-9_./-]+)}{
      my $path = $1;
      my $tail = '';
      $tail = $1 if $path =~ s{([./]+)\z}{};
      if    (exists $ship{$path}) { "$path$tail" }
      elsif (exists $all{$path})  { "$repo/blob/v$version/$path$tail" }
      elsif (exists $dirs{$path}) { "$repo/tree/v$version/$path$tail" }
      else                        { "$path$tail" }
    }ge;
    while ($line =~ m{/platform-skills:([a-z0-9][a-z0-9-]*)}g) {
      next unless exists $excluded{$1};
      my $end = pos($line);
      my $ticks = () = substr($line, 0, $end) =~ /`/g;
      if ($ticks % 2) {
        my $close = index($line, '`', $end);
        $end = $close + 1 if $close >= 0;
      }
      substr($line, $end, 0) = $note;
      last;
    }
  }
  $line;
} split /^/, $text;


print $text;
if (@errors) {
  print STDERR "❌ $src $_\n" for @errors;
  exit 3;
}
PERL

failed=0
mkdir "$work/out"
while IFS=$'\t' read -r name title; do
  stage="$work/out/$name"
  mkdir -p "$stage/.claude-plugin"

  awk -F'\t' -v p="$name" '$2 == p { print $1 }' "$work/skillmap" > "$work/skills"
  sed 's|.*|skills/&/SKILL.md|' "$work/skills" > "$work/ship"
  # A guide named only inside a full-plugin-only block is not shipped: the
  # block is dropped below, and nothing else in this edition points to it.
  tr '\n' '\0' < "$work/ship" \
    | xargs -0 perl -0777 -ne 's{^\[//\]: # \(full-plugin-only\)[ \t]*\n.*?^\[//\]: # \(/full-plugin-only\)[ \t]*\n}{}gms; print' \
    | grep -oE 'references/[A-Za-z0-9_.-]+\.md' \
    | sort -u | comm -12 - "$work/all" >> "$work/ship" || true
  # What the path rewrite leaves alone: shipped files and shipped skill folders.
  { cat "$work/ship"; sed 's|.*|skills/&|' "$work/skills"; } > "$work/shipset"

  while IFS= read -r f; do
    kind=reference
    case "$f" in skills/*) kind=skill ;; esac
    mkdir -p "$stage/$(dirname "$f")"
    perl "$work/transform.pl" "$kind" "$name" "$version" "$repo" "$work" "$f" > "$stage/$f" || failed=1
  done < "$work/ship"

  # A setting is offered only by a plugin whose own files read it, so nobody is
  # asked for a value nothing uses.
  used_settings="$( { grep -rhoE 'user_config\.[a-z_]+' "$stage/skills" "$stage/references" 2>/dev/null || true; } \
    | sed 's/^user_config\.//' | sort -u | jq -R . | jq -cs .)"
  jq --arg name "$name" --argjson used "$used_settings" --slurpfile map "$MAP" '
    ($map[0].plugins[] | select(.name == $name)) as $entry
    | del(.experimental)
    # The directory shows displayName; without it, the name becomes "Platform Cicd".
    | {name: $entry.name, displayName: $entry.title} + del(.name)
    | .description = $entry.description | .keywords = $entry.keywords
    | .userConfig = ((.userConfig // {}) | with_entries(select(.key as $k | $used | index($k))))
    | if (.userConfig | length) == 0 then del(.userConfig) else . end
  ' .claude-plugin/plugin.json > "$stage/.claude-plugin/plugin.json"
  cp .claude-plugin/icon.png "$stage/.claude-plugin/icon.png"
  cp LICENSE NOTICE "$stage/"

  # One line per slash command: the first sentence of the staged skill's
  # description, so a command it names already carries its directory name.
  sort "$work/skills" | while IFS= read -r skill; do
    f="$stage/skills/$skill/SKILL.md"
    desc="$(sed -n '2,/^---$/{s/^description:[[:space:]]*//p;}' "$f" | head -n 1)"
    desc="${desc#\"}"; desc="${desc%\"}"
    desc="$(printf '%s\n' "$desc" | sed -E 's/([.!?])[[:space:]].*$/\1/')"
    printf -- '- `/%s:%s`: %s\n' "$name" "$skill" "$desc"
  done > "$work/commands"
  jq -r --arg name "$name" '
    .plugins[] | select(.name != $name)
    | "- **\(.title)** (`\(.name)`): \(.skills | sort | join(", "))"
  ' "$MAP" > "$work/siblings"
  printf '# %s\n' "$title" > "$work/title"
  jq -r --arg name "$name" '.plugins[] | select(.name == $name) | .description' "$MAP" > "$work/description"
  jq -r '"  " + (.excluded | keys | map("`" + . + "`") | join(", ")) + "."' "$MAP" > "$work/excluded-line"
  awk -v dir="$work" '
    function paste(file,   line) { while ((getline line < file) > 0) print line; close(file) }
    $0 == "<!-- title -->"       { paste(dir "/title"); next }
    $0 == "<!-- description -->" { paste(dir "/description"); next }
    $0 == "<!-- commands -->"    { paste(dir "/commands"); next }
    $0 == "<!-- siblings -->"    { paste(dir "/siblings"); next }
    $0 == "<!-- excluded -->"    { paste(dir "/excluded-line"); next }
    { print }' scripts/directory-readme.md > "$stage/README.md"
done < <(jq -r '.plugins[] | "\(.name)\t\(.title)"' "$MAP")

if [ "$failed" -ne 0 ]; then
  echo "❌ nothing written; fix the source files named above" >&2
  exit 1
fi

if [ "$REPLACE" -eq 1 ]; then
  rm -rf "$ROOT/plugins/directory"
fi
mkdir -p "$(dirname "$OUT")"
mv "$work/out" "$OUT"
chmod 755 "$OUT"  # mktemp -d creates 0700

for dir in "$OUT"/*/; do
  count="$(find "$dir" -type f | wc -l | tr -d ' ')"
  text="$(find "$dir" -type f ! -iname '*.png' -exec cat {} + | wc -c | tr -d ' ')"
  rel="${dir%/}"
  echo "✅ built ${rel#"$ROOT"/} ($count files, $((text / 1024)) KiB of text)"
done
