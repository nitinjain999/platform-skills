#!/usr/bin/env bash
# Release consistency checks — run before tagging a release.
# Verifies: version sync, command count, SKILL.md sync, doc coverage for all commands.
# Run from the repository root: bash tests/release-consistency.sh

set -euo pipefail
export LC_ALL=C  # sort and uniq must agree on one byte order, whatever the caller's locale

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT_DIR"

ERRORS=0
pass() { echo "  PASS: $1"; }
fail() { echo "  FAIL: $1"; ERRORS=$((ERRORS + 1)); }

# ---------------------------------------------------------------------------
echo ""
echo "=== Version sync ==="

PLUGIN_VERSION="$(jq -r '.version' .claude-plugin/plugin.json)"
MARKETPLACE_VERSION="$(jq -r '.plugins[0].version' .claude-plugin/marketplace.json)"
CHANGELOG_VERSION="$(awk '$1 == "##" && $2 ~ /^\[[0-9]+\.[0-9]+\.[0-9]+\]$/ {gsub(/[][]/, "", $2); print $2; exit}' CHANGELOG.md)"

pass "plugin.json version: $PLUGIN_VERSION"

if [ "$MARKETPLACE_VERSION" = "$PLUGIN_VERSION" ]; then
  pass "marketplace.json version matches plugin.json"
else
  fail "marketplace.json version $MARKETPLACE_VERSION ≠ plugin.json $PLUGIN_VERSION"
fi

if [ "$CHANGELOG_VERSION" = "$PLUGIN_VERSION" ]; then
  pass "CHANGELOG.md latest version matches plugin.json"
else
  fail "CHANGELOG.md latest [$CHANGELOG_VERSION] ≠ plugin.json $PLUGIN_VERSION"
fi

DUPLICATE_CHANGELOG_VERSIONS="$(awk '$1 == "##" && $2 ~ /^\[[0-9]+\.[0-9]+\.[0-9]+\]$/ {gsub(/[][]/, "", $2); print $2}' CHANGELOG.md | sort | uniq -d)"
if [ -z "$DUPLICATE_CHANGELOG_VERSIONS" ]; then
  pass "CHANGELOG.md has no duplicate version headings"
else
  fail "CHANGELOG.md has duplicate version heading(s): $DUPLICATE_CHANGELOG_VERSIONS"
fi

# ---------------------------------------------------------------------------
echo ""
echo "=== marketplace.json source.sha ==="

MARKETPLACE_SHA="$(jq -r '.plugins[0].source.sha' .claude-plugin/marketplace.json)"
if [ -z "$MARKETPLACE_SHA" ] || [ "$MARKETPLACE_SHA" = "null" ]; then
  fail "marketplace.json source.sha is empty — set to the release commit SHA before tagging"
else
  # Check it looks like a git SHA (40 hex chars)
  if grep -qE "^[0-9a-f]{40}$" <<< "$MARKETPLACE_SHA"; then
    pass "marketplace.json source.sha is a full 40-char SHA: ${MARKETPLACE_SHA:0:8}..."
    # Verify the SHA exists in this repo's history (warns if stale)
    if git cat-file -e "${MARKETPLACE_SHA}^{commit}" 2>/dev/null; then
      pass "marketplace.json source.sha exists in git history"
    else
      echo "  WARN: marketplace.json source.sha ${MARKETPLACE_SHA:0:8}... not found in local git history — verify before publishing"
    fi
  else
    fail "marketplace.json source.sha '$MARKETPLACE_SHA' does not look like a full git SHA"
  fi
fi

# ---------------------------------------------------------------------------
echo ""
echo "=== SKILL.md sync ==="

if diff -q SKILL.md skills/platform-skills/SKILL.md >/dev/null; then
  pass "root SKILL.md matches skills/platform-skills/SKILL.md"
else
  fail "root SKILL.md and skills/platform-skills/SKILL.md are out of sync — run: cp SKILL.md skills/platform-skills/SKILL.md"
fi

# ---------------------------------------------------------------------------
echo ""
echo "=== Codex skill metadata ==="

if [ -f agents/openai.yaml ]; then
  pass "agents/openai.yaml exists"
else
  fail "agents/openai.yaml missing"
fi

if grep -q 'default_prompt: "Use \$platform-skills' agents/openai.yaml 2>/dev/null; then
  pass 'agents/openai.yaml default_prompt references $platform-skills'
else
  fail 'agents/openai.yaml default_prompt must reference $platform-skills'
fi

if grep -q "allow_implicit_invocation: true" agents/openai.yaml 2>/dev/null; then
  pass "agents/openai.yaml allows implicit invocation"
else
  fail "agents/openai.yaml should allow implicit invocation"
fi

# ---------------------------------------------------------------------------
echo ""
echo "=== Cursor rules ==="

CURSOR_RULES=(
  ".cursorrules"
  ".cursor/rules/platform-skills.mdc"
  ".cursor/rules/kubernetes.mdc"
  ".cursor/rules/terraform.mdc"
  ".cursor/rules/keda.mdc"
)

for cursor_rule in "${CURSOR_RULES[@]}"; do
  if [ -f "$cursor_rule" ]; then
    pass "$cursor_rule exists"
  else
    fail "$cursor_rule missing"
  fi
done

heading="$(grep -m1 -E '^# Platform Engineering Rules' .cursorrules || true)"
if [ -n "$heading" ] && ! [[ $heading =~ [0-9]+\.[0-9]+\.[0-9]+ ]]; then
  pass ".cursorrules heading carries no version"
else
  fail ".cursorrules heading is missing or carries a version"
fi

heading="$(grep -m1 -E '^# Platform Skills' .cursor/rules/platform-skills.mdc || true)"
if [ -n "$heading" ] && ! [[ $heading =~ [0-9]+\.[0-9]+\.[0-9]+ ]]; then
  pass ".cursor/rules/platform-skills.mdc heading carries no version"
else
  fail ".cursor/rules/platform-skills.mdc heading is missing or carries a version"
fi

# ---------------------------------------------------------------------------
echo ""
echo "=== Copilot instructions ==="

if [ -f .github/copilot-instructions.md ]; then
  pass ".github/copilot-instructions.md exists"
else
  fail ".github/copilot-instructions.md missing"
fi

if grep -qE '^# (Version:|.*[0-9]+\.[0-9]+\.[0-9]+)' .github/copilot-instructions.md; then
  fail ".github/copilot-instructions.md heading carries a version"
else
  pass ".github/copilot-instructions.md heading carries no version"
fi

if grep -q "install.sh --copilot" .github/copilot-instructions.md 2>/dev/null; then
  pass ".github/copilot-instructions.md documents installer path"
else
  fail ".github/copilot-instructions.md should document install.sh --copilot"
fi

while IFS= read -r copilot_ref; do
  if [ -f "$copilot_ref" ]; then
    pass ".github/copilot-instructions.md reference exists: $copilot_ref"
  else
    fail ".github/copilot-instructions.md references missing file: $copilot_ref"
  fi
done < <(grep -oE 'references/[a-z0-9-]+\.md' .github/copilot-instructions.md | sort -u)

# ---------------------------------------------------------------------------
echo ""
echo "=== Installer ==="

if [ -x install.sh ]; then
  pass "install.sh exists and is executable"
else
  fail "install.sh missing or not executable"
fi

if bash install.sh --help >/dev/null 2>&1; then
  pass "install.sh --help works"
else
  fail "install.sh --help failed"
fi

for flag in --claude --codex --cursor --copilot --all; do
  if grep -q -- "$flag" install.sh; then
    pass "install.sh supports $flag"
  else
    fail "install.sh missing $flag"
  fi
done

# ---------------------------------------------------------------------------
echo ""
echo "=== Adoption assets ==="

# The prompt library is the "Example prompts" section of COMMANDS.md, which
# README.md links to.
if grep -q "^## Example prompts$" COMMANDS.md; then
  pass "COMMANDS.md has an Example prompts section"
else
  fail "COMMANDS.md is missing its '## Example prompts' section"
fi

if grep -q "(COMMANDS.md)" README.md; then
  pass "README.md links to COMMANDS.md"
else
  fail "README.md should link to COMMANDS.md, where the example prompts live"
fi

ADOPTION_TEMPLATES=(
  ".github/ISSUE_TEMPLATE/agent_editor_support.md"
  ".github/ISSUE_TEMPLATE/domain_guide_request.md"
  ".github/ISSUE_TEMPLATE/example_contribution.md"
)

for template in "${ADOPTION_TEMPLATES[@]}"; do
  if [ -f "$template" ]; then
    pass "$template exists"
  else
    fail "$template missing"
  fi
done

# ---------------------------------------------------------------------------
echo ""
echo "=== Command count consistency ==="

# Each domain is a skill at skills/<name>/SKILL.md, run as /platform-skills:<name>.
# skills/platform-skills is the cross-domain router, not a domain command.
DOMAIN_SKILLS="$(find skills -mindepth 2 -maxdepth 2 -name SKILL.md | grep -v '^skills/platform-skills/' | sort)"
ACTUAL_CMD_COUNT=$(printf '%s\n' "$DOMAIN_SKILLS" | grep -c .)
pass "skills/ holds $ACTUAL_CMD_COUNT domain skills"

# All major docs must reflect the actual count. README.md carries it in the
# "Current release" line and COMMANDS.md in its generated summary line.
# tests/editor-version-consistency.sh covers the count in INSTALLATION.md.
for doc in README.md COMMANDS.md CHANGELOG.md; do
  if grep -q "$ACTUAL_CMD_COUNT command" "$doc" || grep -q "all $ACTUAL_CMD_COUNT" "$doc" || grep -q "$ACTUAL_CMD_COUNT workflow" "$doc"; then
    pass "$doc references $ACTUAL_CMD_COUNT commands"
  else
    fail "$doc does not reference $ACTUAL_CMD_COUNT commands — update the count"
  fi
done

# ---------------------------------------------------------------------------
echo ""
echo "=== All skills load under their /platform-skills:<name> command ==="

# skills/ is scanned by default. A "skills" key adds directories (the router
# would load twice) and a "commands" key replaces the commands/ scan; neither
# belongs in the manifest now that every domain is a skill.
if jq -e 'has("commands") or has("skills")' .claude-plugin/plugin.json >/dev/null; then
  fail "plugin.json declares commands or skills; remove them so skills/ is scanned by default"
else
  pass "plugin.json leaves skills/ to the default scan"
fi
# A skill takes precedence over a same-named command, so a leftover command
# file would be silently shadowed rather than run.
if [ -d commands ] && grep -q . < <(find commands -name '*.md'); then
  fail "commands/ still holds .md files; move them to skills/<name>/SKILL.md"
else
  pass "no legacy commands/ files"
fi
while IFS= read -r skill_file; do
  dir_name="$(basename "$(dirname "$skill_file")")"
  fm_name="$(awk '/^name:/{print $2; exit}' "$skill_file")"
  # name sets the command's last segment; it must match the directory so the
  # /platform-skills:<name> users already type keeps working.
  if [ "$fm_name" = "$dir_name" ]; then
    pass "$skill_file runs as /platform-skills:$dir_name"
  else
    fail "$skill_file frontmatter name '$fm_name' differs from its directory '$dir_name'"
  fi
done <<< "$DOMAIN_SKILLS"

# ---------------------------------------------------------------------------
echo ""
echo "=== All commands present in canonical docs ==="

# COMMANDS.md carries the command tables scripts/build-commands.sh generates.
REQUIRED_SLASH_DOCS=(SKILL.md skills/platform-skills/SKILL.md COMMANDS.md)

for cmd_file in $DOMAIN_SKILLS; do
  cmd_name="$(awk '/^name:/{print $2; exit}' "$cmd_file")"
  [ -z "$cmd_name" ] && continue

  for doc in "${REQUIRED_SLASH_DOCS[@]}"; do
    if grep -q "/platform-skills:${cmd_name}" "$doc"; then
      pass "$doc ∋ /platform-skills:${cmd_name}"
    else
      fail "$doc missing /platform-skills:${cmd_name}"
    fi
  done
done

# ---------------------------------------------------------------------------
echo ""
echo "=== All required references exist and are in SKILL.md ==="

while IFS= read -r ref; do
  if [ -f "$ref" ]; then
    pass "$ref exists"
  else
    fail "$ref missing"
  fi
  if grep -q "$ref" skills/platform-skills/SKILL.md; then
    pass "SKILL.md references $ref"
  else
    fail "SKILL.md does not reference $ref"
  fi
done < <(grep -oE 'references/[a-z-]+\.md' SKILL.md | sort -u)

# ---------------------------------------------------------------------------
echo ""
echo "=== Domain coverage: README.md domain plugins, SKILL.md reference, examples/ directory ==="

# README.md no longer carries a row per reference guide: the per-guide index is
# SKILL.md (checked below) and the docs site sidebar (tests/website-coverage.sh).
# What README.md must still do is name the six domain plugins the Claude plugin
# directory lists and point at the two docs that replaced its long tables.
while IFS= read -r plugin_name; do
  if grep -q "\`${plugin_name}\`" README.md; then
    pass "README.md names the $plugin_name plugin"
  else
    fail "README.md does not name the $plugin_name plugin (scripts/directory-plugins.json)"
  fi
done < <(jq -r '.plugins[].name' scripts/directory-plugins.json)

for doc in COMMANDS.md INSTALLATION.md; do
  if grep -q "($doc)" README.md; then
    pass "README.md links to $doc"
  else
    fail "README.md should link to $doc"
  fi
done

# The install commands on README.md's first screen are copied from
# INSTALLATION.md, the one install page. A command changed there must change here.
while IFS= read -r install_line; do
  if grep -qxF -- "$install_line" INSTALLATION.md; then
    pass "README.md install command is in INSTALLATION.md: $install_line"
  else
    fail "README.md install command is not in INSTALLATION.md: $install_line"
  fi
done < <(grep -E '^(claude plugin |\./install\.sh )' README.md)

# Cross-cutting docs with no per-domain example directory or command — skip coverage checks
SKIP_DOMAINS="platform-operating-model|platform-mindset|secrets|pr-review|setup-agents-generate|setup-agents-build|setup-agents-add|setup-agents-prompts|setup-agents-schemas|setup-agents-template|setup-agents-review"

for ref in references/*.md; do
  domain="$(basename "$ref" .md)"
  grep -qE "^($SKIP_DOMAINS)$" <<< "$domain" && continue

  if grep -qi "$domain" SKILL.md; then
    pass "SKILL.md references $domain"
  else
    fail "SKILL.md does not reference $domain"
  fi

  if [ -d "examples/$domain" ]; then
    pass "examples/$domain/ directory exists"
  else
    echo "  INFO: examples/$domain/ does not exist (may be in progress)"
  fi
done

# ---------------------------------------------------------------------------
echo ""
echo "=== INSTALLATION.md verify output ==="

if grep -q "platform-skills  v${PLUGIN_VERSION}  enabled" INSTALLATION.md; then
  pass "INSTALLATION.md shows v${PLUGIN_VERSION}"
else
  fail "INSTALLATION.md verify output does not show v${PLUGIN_VERSION}"
fi

# ---------------------------------------------------------------------------
echo ""
echo "=== Docs site ==="
# Website assertions live in tests/website-coverage.sh, which also checks that
# every command and reference reaches the site. Keeping a second copy here is
# how this repo's YAML and Terraform gates diverged between validate.yml and
# release.yml; one gate, one home.
# Actually invoke it. A bare `pass` here reported "safe to tag" while website
# coverage or derivation checks were failing — a fake green on the one gate that
# is documented as the pre-tag check.
#
# mktemp, not "/tmp/<name>.$$.log". A PID-derived name in a world-writable
# directory is predictable, and `>` follows symlinks, so on a shared host someone
# could pre-create that path pointing at a file the operator owns and have this
# script truncate it — then feed arbitrary text into the release output that `sed`
# echoes back. mktemp creates the file itself with O_EXCL and 0600.
WEBSITE_LOG="$(mktemp "${TMPDIR:-/tmp}/website-coverage.XXXXXX")"
# shellcheck disable=SC2064  # expand WEBSITE_LOG now: it must not change later
trap "rm -f '$WEBSITE_LOG'" EXIT INT TERM
if bash tests/website-coverage.sh > "$WEBSITE_LOG" 2>&1; then
  pass "tests/website-coverage.sh passed"
else
  fail "tests/website-coverage.sh FAILED — output follows"
  sed 's/^/    /' "$WEBSITE_LOG"
fi
rm -f "$WEBSITE_LOG"
trap - EXIT INT TERM

# ---------------------------------------------------------------------------
echo ""
echo "=== Example maturity labels ==="

while IFS= read -r readme; do
  if grep -qE "^Status: (Stable|Beta|Draft|Experimental)" "$readme"; then
    pass "$readme has valid Status label"
  elif grep -q "^Status:" "$readme"; then
    fail "$readme has 'Status:' but value is not Stable/Beta/Draft/Experimental"
  else
    fail "$readme missing Status: label"
  fi
done < <(find examples -mindepth 2 -maxdepth 2 -name README.md | sort)

# ---------------------------------------------------------------------------
echo ""

if [ "$ERRORS" -gt 0 ]; then
  echo "FAIL: $ERRORS release consistency error(s) — fix before tagging"
  exit 1
fi
echo "PASS: all release consistency checks passed — safe to tag v${PLUGIN_VERSION}"
