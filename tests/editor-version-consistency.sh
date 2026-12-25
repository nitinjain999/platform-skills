#!/usr/bin/env bash
# Verifies editor and agent integration metadata stays aligned with the release.
# Run from the repository root: bash tests/editor-version-consistency.sh

set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT_DIR"

ERRORS=0
pass() { echo "  PASS: $1"; }
fail() { echo "  FAIL: $1"; ERRORS=$((ERRORS + 1)); }

PLUGIN_VERSION="$(jq -r '.version' .claude-plugin/plugin.json)"
# One command per domain skill; skills/platform-skills is the router.
COMMAND_COUNT="$(find skills -mindepth 2 -maxdepth 2 -name SKILL.md | grep -vc '^skills/platform-skills/' | tr -d ' ')"

echo ""
echo "=== Editor and agent release metadata ==="
echo "  INFO: plugin version: $PLUGIN_VERSION"
echo "  INFO: command count: $COMMAND_COUNT"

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

if grep -q "agents/openai.yaml" INSTALLATION.md 2>/dev/null; then
  pass "INSTALLATION.md documents Codex agents/openai.yaml metadata"
else
  fail "INSTALLATION.md should document agents/openai.yaml for Codex"
fi

echo ""
echo "=== Cursor rules ==="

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

for cursor_rule in .cursorrules .cursor/rules/platform-skills.mdc .cursor/rules/kubernetes.mdc .cursor/rules/terraform.mdc .cursor/rules/keda.mdc; do
  if [ -f "$cursor_rule" ]; then
    pass "$cursor_rule exists"
  else
    fail "$cursor_rule missing"
  fi
done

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
  pass ".github/copilot-instructions.md documents install.sh --copilot"
else
  fail ".github/copilot-instructions.md should document install.sh --copilot"
fi

echo ""
echo "=== Public workflow counts ==="

if grep -q "Commands-${COMMAND_COUNT}" README.md 2>/dev/null; then
  pass "README command badge matches ${COMMAND_COUNT}"
else
  fail "README command badge should use Commands-${COMMAND_COUNT}"
fi

if grep -q " ${COMMAND_COUNT} command workflows" INSTALLATION.md 2>/dev/null; then
  pass "INSTALLATION.md command workflow count matches ${COMMAND_COUNT}"
else
  fail "INSTALLATION.md command workflow count should be ${COMMAND_COUNT}"
fi

if grep -q "${COMMAND_COUNT} slash-command workflows" .claude-plugin/marketplace.json 2>/dev/null; then
  pass "marketplace.json command workflow count matches ${COMMAND_COUNT}"
else
  fail "marketplace.json command workflow count should be ${COMMAND_COUNT}"
fi

echo ""
echo "=== INSTALLATION.md is the one install page ==="

# QUICKSTART.md, GETTING_STARTED.md and EDITOR_INTEGRATIONS.md were merged into
# INSTALLATION.md in 2.0.0. A copy that comes back drifts from it.
for merged in QUICKSTART.md GETTING_STARTED.md EDITOR_INTEGRATIONS.md; do
  if [ -e "$merged" ]; then
    fail "$merged exists again; its content belongs in INSTALLATION.md"
  else
    pass "$merged stays merged into INSTALLATION.md"
  fi
  if grep -q "$merged" INSTALLATION.md 2>/dev/null; then
    fail "INSTALLATION.md links to the removed $merged"
  fi
done

for heading in "## Claude Code" "## GitHub Copilot" "### VS Code" "### Copilot CLI" \
               "### Copilot cloud agent" "## Cursor" "## Codex" "## Claude plugin directory"; do
  if grep -qxF "$heading" INSTALLATION.md 2>/dev/null; then
    pass "INSTALLATION.md has the section '$heading'"
  else
    fail "INSTALLATION.md is missing the section '$heading'"
  fi
done

# Every flag the page tells a reader to pass must be one install.sh accepts.
for flag in $(grep -oE 'install\.sh( --[a-z-]+( [^ `-][^ `]*)?)+' INSTALLATION.md | grep -oE -- '--[a-z-]+' | sort -u); do
  if grep -qE "^[[:space:]]+${flag}(\)|\|)" install.sh; then
    pass "install.sh accepts ${flag}"
  else
    fail "INSTALLATION.md documents install.sh ${flag}, which install.sh does not accept"
  fi
done

# The directory section names the plugins and skills that are actually built.
if [ -f scripts/directory-plugins.json ]; then
  while IFS=$'\t' read -r plugin skill; do
    row="$(grep -F "| \`${plugin}\` |" INSTALLATION.md || true)"
    if [ -z "$row" ]; then
      fail "INSTALLATION.md does not list the directory plugin ${plugin}"
    elif ! grep -qF "\`${skill}\`" <<<"$row"; then
      fail "INSTALLATION.md lists ${plugin} without its skill ${skill}"
    fi
  done < <(jq -r '.plugins[] | .name as $p | .skills[] | [$p, .] | @tsv' scripts/directory-plugins.json)
  pass "INSTALLATION.md directory table was checked against scripts/directory-plugins.json"
fi

# Every domain skill is named somewhere on the page, so a new one is not left out.
for skill_dir in skills/*/; do
  skill="$(basename "$skill_dir")"
  [ "$skill" = "platform-skills" ] && continue
  [ -f "$skill_dir/SKILL.md" ] || continue
  if ! grep -qF "\`${skill}\`" INSTALLATION.md; then
    fail "INSTALLATION.md does not mention the skill ${skill}"
  fi
done
pass "INSTALLATION.md skill names were checked against skills/"

echo ""

if [ "$ERRORS" -gt 0 ]; then
  echo "FAIL: $ERRORS editor/version consistency error(s)"
  exit 1
fi

echo "PASS: editor and agent version consistency checks passed"
