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
#   README.md                  scripts/directory-readme.md with the title,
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
#   - a path under examples/ that this plugin does not ship becomes a link to
#     that file at this version's tag. A guide or skill (references/, skills/)
#     it does not ship keeps its path and names the plugin that carries it: a
#     link would have Claude read instructions from GitHub. A path that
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
# The directory plugin that ships each guide and skill, by title.
my %owner;
for (lines_of("$work/owner")) { my ($p, $t) = split /\t/; $owner{$p} //= $t; }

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

# The directory's text check refused every 2.0.2 plugin whose text set up where
# packages come from or how to sign in to a registry ("Package settings"), or
# put credentials or plugin options on the page ("Settings, credentials, hooks,
# or agents"). These are the patterns each refused plugin had and the accepted
# platform-devex text did not. Keep such a step in the full plugin only, in a
# full-plugin-only block outside any code fence or table, and say in plain
# words what to do instead.
my @policy = (
  ['adds a Helm chart repository'           => qr/helm (?:repo (?:add|update)|search repo)\b[^\n`]*/],
  ['installs a chart from a repository'     => qr{helm (?:upgrade --install|upgrade|install|template|pull|show \w+)\s+(?:--?[\w-]+(?:[ =][^\s\\]+)?\s+)*(?:[\w.-]+\s+)?(?!\.{0,2}/|\$)[\w.-]*(?::/|/)[\w.:/-]+[^\n`]*}],
  ['names a chart repository address'       => qr{https?://(?:charts?\.[\w.-]+|[\w-]+\.github\.io/[\w-]*helm[\w-]*|[\w.-]+/charts?)\b[^\s)`]*}i],
  ['sets an image registry'                 => qr/--set[ =][\w.]*registry[\w.]*=[^\s`]*/i],
  ['signs in to a registry'                 => qr/registry[- ](?:auth|credentials?|login)\b|docker login|helm registry login|dockerconfigjson/i],
  ['sets package hosts'                     => qr/\b(?:hostRules|registryUrls|registryAliases)\b/],
  ['fetches cluster or cloud credentials'   => qr/get-(?:gke-)?credentials|update-kubeconfig|gke-gcloud-auth-plugin|aws configure|az login|gcloud auth|application_default_credentials/],
  ['shows a plugin option in its text'      => qr/\$\{user_config\.\w+\}/],
  ['reads a local file through file://'     => qr{file://[^\s`"')]*}],
  # "Needs a person's approval" covers a plugin that sends data elsewhere from
  # the user's account. It cleared on platform-devex once the issue-report
  # step was gone, and stayed on the plugins that still posted to GitHub or
  # uploaded scan results. Webhook alerts and git push stayed in
  # platform-gitops, which cleared, so they are not listed. In this edition the
  # skill drafts the text and the user posts it.
  ['posts to GitHub from the user\'s account' => qr{gh (?:pr (?:comment|review|merge|create|edit|close|ready)|issue (?:comment|create|edit|close)|release create|secret set|variable set|workflow run|run rerun|label create)\b[^\n`]*}],
  ['writes through the GitHub API'          => qr{gh api\b(?![^\n`|]*(?:-X|--method)\s?GET\b)(?!\s+graphql)[^\n`|]*?(?:\s(?:-X|--method)\s?(?:POST|PUT|PATCH|DELETE)\b|\s(?:-f|-F|--field|--raw-field|--input)\s)[^\n`]*}],
  ['runs a GraphQL mutation'                => qr~\bmutation\s*(?:\w+\s*)?(?:\(\s*\$|\{)[^\n`]*|\b(?:resolveReviewThread|unresolveReviewThread|addPullRequestReview\w*|addComment|minimizeComment|submitPullRequestReview)\b~],
  ['uploads scan results'                   => qr{--upload-sarif\b[^\n`]*|codeql-action/upload-sarif[^\n`]*}],
  # Any GitHub CLI call, reads included: gh signs in with the user's own
  # GitHub login, and the directory holds a plugin that runs it for a
  # person's approval. Naming `gh` alone, as the README does, is fine.
  ['runs the GitHub CLI with the user\'s login' => qr{\bgh +[a-z][\w-]*\b[^\n`]*}],
  ['sets an image registry in a chart value' => qr{`[\w.]*registry[\w.]*`\s+to\s+`[^`\n]+`}i],
);
# A command continued over several lines with a trailing backslash is read as
# one line, so `helm install name \` with the chart on the next line, or
# `gh api … \` with `--method POST` further down, is caught too.
(my $joined = $text) =~ s/\\\n[ \t]*/ /g;
for my $rule (@policy) {
  my ($what, $re) = @$rule;
  my %seen;
  my @found = grep { !$seen{$_}++ } $joined =~ /($re)/g;
  push @errors, "$what, which the directory refuses: '$_'" for @found;
}
# An email address at a real domain (an account request, a service account, a
# commit identity). example.com and the reserved test names stay, as they did
# in the accepted platform-devex text; use a YOUR_<NAME> placeholder instead.
{
  my %seen;
  for my $addr ($text =~ /(?<![\w.+-])([\w.+-]+@[\w-]+(?:\.[\w-]+)*\.[A-Za-z]{2,})\b/g) {
    next if $addr =~ /^git@|noreply/i
      || $addr =~ /\@(?:[\w-]+\.)*example\.(?:com|org|net)$/i
      || $addr =~ /\.(?:example|test|invalid|localhost|local|internal)$/i;
    push @errors, "names an email address, which the directory refuses: '$addr'" unless $seen{$addr}++;
  }
}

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
    # A guide or skill this plugin does not ship is named by the plugin that
    # carries it, never linked: a link would have Claude read instructions from
    # GitHub, which the directory policy does not allow (section 2.F). Example
    # files keep their link, for the user to compare with.
    my @elsewhere;
    $line =~ s{(?<![\w/\$.\-\}])((?:examples|references|skills)/[A-Za-z0-9_./-]+)}{
      my $path = $1;
      my $tail = '';
      $tail = $1 if $path =~ s{([./]+)\z}{};
      if    (exists $ship{$path}) { "$path$tail" }
      elsif ($path =~ m{^(?:references|skills)/} && (exists $all{$path} || exists $dirs{$path})) {
        push @elsewhere, $path;
        "$path$tail";
      }
      elsif (exists $all{$path})  { "$repo/blob/v$version/$path$tail" }
      elsif (exists $dirs{$path}) { "$repo/tree/v$version/$path$tail" }
      else                        { "$path$tail" }
    }ge;
    my %said;
    for my $path (grep { !$said{$_}++ } @elsewhere) {
      my $at = index($line, $path);
      next if $at < 0;
      my $end = $at + length $path;
      my $ticks = () = substr($line, 0, $end) =~ /`/g;
      if ($ticks % 2) {
        my $close = index($line, '`', $end);
        $end = $close + 1 if $close >= 0;
      }
      my $where = $owner{$path} ? "in the $owner{$path} plugin" : 'in the full platform-skills plugin';
      substr($line, $end, 0) = " ($where)";
    }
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

# Section 2.F of the directory policy: no instructions pulled from an outside
# source. A guide or skill linked on GitHub would be one.
while ($text =~ m{\Q$repo\E/(?:blob|tree)/[^/\s]+/((?:references|skills)/[^\s)`]+)}g) {
  push @errors, "links to $1 on GitHub; name the plugin that ships it instead";
}

print $text;
if (@errors) {
  print STDERR "❌ $src $_\n" for @errors;
  exit 3;
}
PERL

failed=0
mkdir "$work/out"

# What each plugin ships, worked out for all of them first, so a guide that
# another plugin carries can be named by that plugin (see the path rewrite).
: > "$work/owner"
while IFS=$'\t' read -r name title; do
  awk -F'\t' -v p="$name" '$2 == p { print $1 }' "$work/skillmap" > "$work/skills-$name"
  sed 's|.*|skills/&/SKILL.md|' "$work/skills-$name" > "$work/ship-$name"
  # A guide named only inside a full-plugin-only block is not shipped: the
  # block is dropped below, and nothing else in this edition points to it.
  tr '\n' '\0' < "$work/ship-$name" \
    | xargs -0 perl -0777 -ne 's{^\[//\]: # \(full-plugin-only\)[ \t]*\n.*?^\[//\]: # \(/full-plugin-only\)[ \t]*\n}{}gms; print' \
    | grep -oE 'references/[A-Za-z0-9_.-]+\.md' \
    | sort -u | comm -12 - "$work/all" >> "$work/ship-$name" || true
  { cat "$work/ship-$name"; sed 's|.*|skills/&|' "$work/skills-$name"; } \
    | awk -v t="$title" '{ print $0 "\t" t }' >> "$work/owner"
done < <(jq -r '.plugins[] | "\(.name)\t\(.title)"' "$MAP")

while IFS=$'\t' read -r name title; do
  stage="$work/out/$name"
  mkdir -p "$stage/.claude-plugin"

  cp "$work/skills-$name" "$work/skills"
  cp "$work/ship-$name" "$work/ship"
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
  # No icon: the directory refuses an image it cannot check, and the listing
  # keeps the icon it imported when the submission was made.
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
