#!/usr/bin/env bash
# CI quality gates: JSON syntax, YAML syntax, shell script lint, stale versions.
# Run from the repository root: bash tests/validate-ci.sh
# Requires: bash, jq. shellcheck/yamllint used when available.

set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT_DIR"

ERRORS=0
pass() { echo "  PASS: $1"; }
fail() { echo "  FAIL: $1"; ERRORS=$((ERRORS + 1)); }

# Files to check: tracked files plus new ones that are not gitignored. Walking
# the tree with find also read whatever a developer machine holds in ignored
# folders, such as a Terraform provider cache under .terraform/ or node_modules/,
# and failed on files this repository does not own. --cached also lists files
# deleted from the work tree, hence the -f test. Without git (a source tarball),
# fall back to find with the vendored folders pruned.
if git rev-parse --is-inside-work-tree >/dev/null 2>&1; then
  CHECK_FILES="$(git -c core.quotepath=off ls-files --cached --others --exclude-standard \
    | while IFS= read -r f; do if [ -f "$f" ]; then printf './%s\n' "$f"; fi; done | sort -u)"
else
  CHECK_FILES="$(find . -type f \
    ! -path "./.git/*" \
    ! -path "*/node_modules/*" \
    ! -path "*/.terraform/*" \
    | sort)"
fi

# list_files <ERE>: the files to check whose path matches the pattern.
list_files() { grep -E -- "$1" <<< "$CHECK_FILES" || true; }

# jsonc_valid <file>: true when the file is valid JSON once // and /* */ comments
# and trailing commas outside strings are removed, which is what TypeScript
# accepts in a tsconfig.
jsonc_valid() {
  python3 - "$1" <<'PY'
import json, re, sys

text = open(sys.argv[1], encoding="utf-8").read()
string = r'"(?:\\.|[^"\\])*"'
text = re.sub(string + r"|//[^\n]*|/\*.*?\*/",
              lambda m: m.group(0) if m.group(0).startswith('"') else "", text, flags=re.S)
text = re.sub("(" + string + r")|,(\s*[}\]])", lambda m: m.group(1) or m.group(2), text)
json.loads(text)
PY
}

# ---------------------------------------------------------------------------
echo ""
echo "=== JSON syntax ==="

while IFS= read -r f; do
  case "$(basename "$f")" in
    tsconfig*.json|jsconfig*.json)
      # JSON with comments by design, so jq rejects it. Parse it with the
      # comments stripped rather than skipping it.
      if ! command -v python3 >/dev/null 2>&1; then
        echo "  INFO: python3 not found — skipping $f (JSON with comments)"
      elif jsonc_valid "$f" >/dev/null 2>&1; then
        pass "$f is valid JSON with comments"
      else
        fail "$f is invalid JSON, even with comments and trailing commas removed"
      fi
      continue
      ;;
  esac
  if jq empty "$f" >/dev/null 2>&1; then
    pass "$f is valid JSON"
  else
    fail "$f is invalid JSON"
  fi
done < <(list_files '\.json$')

# ---------------------------------------------------------------------------
echo ""
echo "=== YAML syntax ==="

if command -v yamllint >/dev/null 2>&1; then
  while IFS= read -r f; do
    # Skip template files that intentionally contain placeholder values
    if grep -q "YOUR_\|PLACEHOLDER\|<REPLACE" "$f" 2>/dev/null; then
      echo "  INFO: skipping template file $f"
      continue
    fi
    if yamllint -d "{extends: relaxed, rules: {line-length: {max: 200}}}" "$f" >/dev/null 2>&1; then
      pass "$f is valid YAML"
    else
      fail "$f has YAML issues — run: yamllint $f"
    fi
  done < <(list_files '\.(yaml|yml)$' | grep -v '/templates/')
else
  echo "  INFO: yamllint not found — skipping YAML lint (install: pip install yamllint)"
  # Fallback: check YAML files parse with python if available and PyYAML is installed
  if command -v python3 >/dev/null 2>&1 && python3 -c "import yaml" >/dev/null 2>&1; then
    while IFS= read -r f; do
      if grep -q "YOUR_\|PLACEHOLDER\|<REPLACE" "$f" 2>/dev/null; then
        continue
      fi
      # safe_load_all: manifests often hold several documents separated by ---
      if python3 -c "import yaml; list(yaml.safe_load_all(open('$f')))" >/dev/null 2>&1; then
        pass "$f parses as valid YAML"
      else
        fail "$f is invalid YAML"
      fi
    done < <(list_files '\.(yaml|yml)$' | grep -v '/templates/')
  else
    echo "  INFO: python3/PyYAML not found — YAML validation skipped entirely"
  fi
fi

# ---------------------------------------------------------------------------
echo ""
echo "=== Shell script lint ==="

if command -v shellcheck >/dev/null 2>&1; then
  while IFS= read -r script; do
    if shellcheck --severity=warning "$script" >/dev/null 2>&1; then
      pass "shellcheck: $script"
    else
      fail "shellcheck: $script has warnings — run: shellcheck $script"
    fi
  done < <(list_files '\.sh$')
else
  echo "  INFO: shellcheck not found — skipping (install: https://www.shellcheck.net)"
fi

# ---------------------------------------------------------------------------
echo ""
echo "=== Stale version strings ==="

PLUGIN_VERSION="$(jq -r '.version' .claude-plugin/plugin.json)"

# copilot-instructions.md must match plugin.json version
COPILOT_VERSION="$(grep '^# Version:' .github/copilot-instructions.md | awk '{print $3}' || true)"
if [ "$COPILOT_VERSION" = "$PLUGIN_VERSION" ]; then
  pass ".github/copilot-instructions.md version matches plugin.json ($PLUGIN_VERSION)"
else
  fail ".github/copilot-instructions.md says Version: $COPILOT_VERSION but plugin.json is $PLUGIN_VERSION"
fi

if grep -q "install.sh --copilot" .github/copilot-instructions.md; then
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

# Cursor rules must match plugin.json version
CURSORRULES_VERSION="$(grep '^# Platform Engineering Rules — platform-skills v' .cursorrules | sed -E 's/.* v([0-9]+\.[0-9]+\.[0-9]+)$/\1/' || true)"
if [ "$CURSORRULES_VERSION" = "$PLUGIN_VERSION" ]; then
  pass ".cursorrules version matches plugin.json ($PLUGIN_VERSION)"
else
  fail ".cursorrules says Version: $CURSORRULES_VERSION but plugin.json is $PLUGIN_VERSION"
fi

CURSOR_MDC_VERSION="$(grep '^# Platform Skills — v' .cursor/rules/platform-skills.mdc | sed -E 's/.* v([0-9]+\.[0-9]+\.[0-9]+)$/\1/' || true)"
if [ "$CURSOR_MDC_VERSION" = "$PLUGIN_VERSION" ]; then
  pass ".cursor/rules/platform-skills.mdc version matches plugin.json ($PLUGIN_VERSION)"
else
  fail ".cursor/rules/platform-skills.mdc says Version: $CURSOR_MDC_VERSION but plugin.json is $PLUGIN_VERSION"
fi

# INSTALLATION.md verify output must match plugin.json version
if grep -q "platform-skills  v${PLUGIN_VERSION}  enabled" INSTALLATION.md; then
  pass "INSTALLATION.md verify output matches v${PLUGIN_VERSION}"
else
  fail "INSTALLATION.md verify output does not match v${PLUGIN_VERSION} — update the expected claude plugin list output"
fi

# marketplace.json version must match plugin.json
MARKETPLACE_VERSION="$(jq -r '.plugins[0].version' .claude-plugin/marketplace.json)"
if [ "$MARKETPLACE_VERSION" = "$PLUGIN_VERSION" ]; then
  pass "marketplace.json version matches plugin.json ($PLUGIN_VERSION)"
else
  fail "marketplace.json version $MARKETPLACE_VERSION does not match plugin.json $PLUGIN_VERSION"
fi

# ---------------------------------------------------------------------------
echo ""
echo "=== Installer smoke test ==="

if [ -x install.sh ]; then
  pass "install.sh is executable"
else
  fail "install.sh is missing or not executable"
fi

if bash install.sh --help >/dev/null 2>&1; then
  pass "install.sh --help exits successfully"
else
  fail "install.sh --help failed"
fi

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

for template in \
  .github/ISSUE_TEMPLATE/agent_editor_support.md \
  .github/ISSUE_TEMPLATE/domain_guide_request.md \
  .github/ISSUE_TEMPLATE/example_contribution.md; do
  if [ -f "$template" ]; then
    pass "$template exists"
  else
    fail "$template missing"
  fi
done

# ---------------------------------------------------------------------------
echo ""
echo "=== Internal Markdown link targets ==="

# skills/ is skipped in both places it lives: the source and its generated copy
# in plugins/platform-skills/ (scripts/build-plugin.sh).
BROKEN=0
while IFS= read -r md_file; do
  dir="$(dirname "$md_file")"
  # Strip fenced code blocks before extracting links (avoids matching example links inside ```)
  stripped="$(awk '/^```/{in_fence=!in_fence; next} !in_fence' "$md_file")"
  # Extract relative Markdown links: [text](path) — skip anchors, external URLs, and mailto
  while IFS= read -r link; do
    # Skip external links, anchors-only, and template placeholders
    if grep -qE "^https?://|^mailto:|^#|YOUR_|PLACEHOLDER" <<< "$link"; then
      continue
    fi
    # Strip anchor fragment
    target="${link%%#*}"
    [ -z "$target" ] && continue
    # Strip trailing slash for directory link resolution
    target_path="${target%/}"
    # A link that starts with "/" in a website page is a route of the docs
    # site, not a file path: /commands/<skill> is built from skills/<skill>/
    # and /docs/<guide> from references/<guide>.md. Check the source exists.
    if [[ "$md_file" == ./website/src/pages/* && "$target_path" == /* ]]; then
      case "$target_path" in
        /commands/*) resolved="./skills/${target_path#/commands/}/SKILL.md" ;;
        /docs/*)     resolved="./references/${target_path#/docs/}.md" ;;
        *)           resolved="./website/src/pages${target_path}.md"
                     [ -e "$resolved" ] || resolved="./website/src/pages${target_path}.tsx" ;;
      esac
      if [ ! -e "$resolved" ]; then
        fail "Broken site link in $md_file: [$target] → $resolved does not exist"
        BROKEN=$((BROKEN + 1))
      fi
      continue
    fi
    # Resolve relative to the markdown file's directory
    resolved="$dir/$target_path"
    if [ ! -e "$resolved" ]; then
      fail "Broken link in $md_file: [$target] → $resolved does not exist"
      BROKEN=$((BROKEN + 1))
    fi
  done < <(echo "$stripped" | grep -oE '\]\([^)]+\)' | sed 's/^](\(.*\))$/\1/')
done < <(list_files '\.md$' | grep -vE '^\./(skills|plugins/platform-skills/skills)/')

if [ "$BROKEN" -eq 0 ]; then
  pass "No broken internal Markdown links found"
fi

# ---------------------------------------------------------------------------
echo ""

if [ "$ERRORS" -gt 0 ]; then
  echo "FAIL: $ERRORS validation error(s)"
  exit 1
fi
echo "PASS: all CI quality gate checks passed"
