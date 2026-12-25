#!/usr/bin/env bash
# Validates that the skill structure is internally consistent.
# Can be run from any directory: bash tests/validate-skill.sh

set -euo pipefail

# Always run from the repository root regardless of invocation directory
REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$REPO_ROOT"

ERRORS=0

pass() { echo "  PASS: $1"; }
fail() { echo "  FAIL: $1"; ERRORS=$((ERRORS + 1)); }

echo ""
echo "=== SKILL.md ==="

if [ -f agents/openai.yaml ]; then
  pass "agents/openai.yaml exists for Codex skill metadata"
else
  fail "agents/openai.yaml missing — Codex skill UI metadata should be present"
fi

if grep -q 'default_prompt: "Use \$platform-skills' agents/openai.yaml 2>/dev/null; then
  pass 'agents/openai.yaml default prompt references $platform-skills'
else
  fail 'agents/openai.yaml default_prompt must reference $platform-skills'
fi

if grep -q "allow_implicit_invocation: true" agents/openai.yaml 2>/dev/null; then
  pass "agents/openai.yaml allows implicit invocation"
else
  fail "agents/openai.yaml should allow implicit invocation"
fi

CURSOR_RULES=(
  ".cursorrules"
  ".cursor/rules/platform-skills.mdc"
  ".cursor/rules/kubernetes.mdc"
  ".cursor/rules/terraform.mdc"
  ".cursor/rules/keda.mdc"
)

for cursor_rule in "${CURSOR_RULES[@]}"; do
  if [ -f "$cursor_rule" ]; then
    pass "$cursor_rule exists for Cursor support"
  else
    fail "$cursor_rule missing — Cursor rules should be present"
  fi
done

if diff -q SKILL.md skills/platform-skills/SKILL.md >/dev/null; then
  pass "root SKILL.md matches packaged skill"
else
  fail "root SKILL.md and skills/platform-skills/SKILL.md are out of sync"
fi

# Must have YAML frontmatter
if grep -q "^---" < <(head -1 skills/platform-skills/SKILL.md); then
  pass "SKILL.md has frontmatter"
else
  fail "SKILL.md missing frontmatter"
fi

# Must have name and description fields
for field in "^name:" "^description:"; do
  if grep -qE "$field" < <(sed -n '/^---$/,/^---$/p' skills/platform-skills/SKILL.md); then
    pass "SKILL.md frontmatter has '${field}' field"
  else
    fail "SKILL.md frontmatter missing '${field}' field"
  fi
done

echo ""
echo "=== Plugin directory icon ==="

# Anthropic's directory takes the listing icon from .claude-plugin/icon.png:
# a square PNG, 512 to 2048 px per side, under 2 MB (SVG and WebP are refused).
ICON=".claude-plugin/icon.png"
if [ -f "$ICON" ]; then
  if ICON_INFO="$(python3 -I - "$ICON" <<'PY'
import os, struct, sys
path = sys.argv[1]
with open(path, "rb") as f:
    head = f.read(24)
if head[:8] != b"\x89PNG\r\n\x1a\n" or head[12:16] != b"IHDR":
    sys.exit("not a PNG")
w, h = struct.unpack(">II", head[16:24])
size = os.path.getsize(path)
if w != h: sys.exit(f"not square: {w}x{h}")
if not 512 <= w <= 2048: sys.exit(f"{w}px is outside 512-2048")
if size >= 2 * 1024 * 1024: sys.exit(f"{size} bytes is not under 2 MB")
print(f"{w}x{h} PNG, {size // 1024} KB")
PY
)"; then
    pass "$ICON is a valid listing icon ($ICON_INFO)"
  else
    fail "$ICON is not a valid listing icon"
  fi
else
  fail "$ICON missing (the directory listing has no icon)"
fi

echo ""
echo "=== Shipped content never derives a credential ==="

# The plugin directory holds a plugin that reads credentials from the user's
# machine. Skills, references and examples must leave tokens to the user's own
# environment (tools read GH_TOKEN, GITHUB_TOKEN, GITHUB_PAT, ...), never derive
# them with $(gh auth token).
DERIVED="$(git grep -nE '[$][(]gh auth token[)]' -- skills references examples 2>/dev/null || true)"
if [ -z "$DERIVED" ]; then
  pass "no \$(gh auth token) in skills, references or examples"
else
  fail "credential derived from the machine — let the tool read a user-set env var instead:"
  printf '%s\n' "$DERIVED" | sed 's/^/    /'
fi

echo ""
echo "=== Reference files ==="

REQUIRED_REFERENCES=(
  references/platform-operating-model.md
  references/terraform.md
  references/kubernetes.md
  references/openshift.md
  references/fluxcd.md
  references/fluxcd-sources.md
  references/fluxcd-resourcesets.md
  references/fluxcd-notifications.md
  references/fluxcd-operator.md
  references/fluxcd-kustomization.md
  references/fluxcd-helmrelease.md
  references/fluxcd-terraform.md
  references/fluxcd-mcp.md
  references/fluxcd-migration.md
  references/fluxcd-security.md
  references/fluxcd-troubleshooting.md
  references/argocd.md
  references/aws.md
  references/azure.md
  references/github-actions.md
  references/secrets.md
  references/linkerd.md
  references/linux-networking.md
  references/platform-mindset.md
  references/compliance.md
  references/helm.md
  references/mcp.md
  references/observability.md
  references/documentation.md
  references/datadog.md
  references/dynatrace.md
  references/conventional-commits.md
  references/opa.md
  references/kyverno.md
  references/pr-review.md
  references/keda.md
  references/karpenter.md
  references/agent-self-improve.md
  references/supply-chain.md
  references/runtime-security.md
  references/chaos.md
  references/dora.md
  references/llm-observability.md
  references/awesome-docs.md
  references/setup-agents.md
  references/setup-agents-build.md
  references/setup-agents-add.md
  references/setup-agents-review.md
  references/setup-agents-schemas.md
  references/setup-agents-template.md
  references/trivy.md
  references/zizmor.md
  references/kingfisher.md
  references/gateway-api.md
  references/cluster-upgrade.md
  references/progressive-delivery.md
  references/backup-dr.md
  references/finops.md
  references/kubescape.md
  references/kubescape-operator.md
  references/gcp.md
  references/incident-response.md
  references/dev-setup.md
  references/dockerfile.md
  references/gitlab-ci.md
  references/cert-manager.md
)

for ref in "${REQUIRED_REFERENCES[@]}"; do
  if [ -f "$ref" ]; then
    pass "$ref exists"
  else
    fail "$ref missing"
  fi
done

echo ""
echo "=== Example domains have assets beyond README.md ==="

EXAMPLE_DOMAINS=(
  examples/aws
  examples/azure
  examples/kubernetes
  examples/openshift
  examples/argocd
  examples/fluxcd
  examples/terraform
  examples/github-actions
  examples/compliance
  examples/helm
  examples/mcp
  examples/observability
  examples/documentation
  examples/datadog
  examples/dynatrace
  examples/conventional-commits
  examples/opa
  examples/kyverno
  examples/pr-review
  examples/triage
  examples/keda
  examples/karpenter
  examples/agent-self-improve
  examples/supply-chain
  examples/runtime-security
  examples/chaos
  examples/dora
  examples/datadog/llm-observability
  examples/awesome-docs
  examples/kubescape
  examples/kubescape-operator
  examples/incident-response
)

for domain in "${EXAMPLE_DOMAINS[@]}"; do
  # || true: under pipefail a missing directory would abort the script instead of reporting FAIL
  ASSET_COUNT=$( (find "$domain" -type f ! -name "README.md" 2>/dev/null || true) | wc -l | tr -d ' ')
  if [ "$ASSET_COUNT" -gt 0 ]; then
    pass "$domain has $ASSET_COUNT asset(s)"
  else
    fail "$domain has no example assets (only README.md)"
  fi
done

echo ""
echo "=== SKILL.md references all required reference files ==="

for ref in "${REQUIRED_REFERENCES[@]}"; do
  if grep -q "$ref" skills/platform-skills/SKILL.md; then
    pass "SKILL.md references $ref"
  else
    fail "SKILL.md does not reference $ref"
  fi
done

echo ""
echo "=== Domain skills load from skills/ ==="

PLUGIN_JSON=".claude-plugin/plugin.json"
# Every domain is skills/<name>/SKILL.md; skills/platform-skills is the router.
DOMAIN_SKILLS="$(find skills -mindepth 2 -maxdepth 2 -name SKILL.md | grep -v '^skills/platform-skills/' | sort)"
if [ -f "$PLUGIN_JSON" ]; then
  if jq -e 'has("commands") or has("skills")' "$PLUGIN_JSON" >/dev/null; then
    fail "$PLUGIN_JSON declares commands or skills; skills/ is scanned by default"
  else
    pass "$PLUGIN_JSON leaves skills/ to the default scan"
  fi
else
  fail "$PLUGIN_JSON not found"
fi
if [ -z "$DOMAIN_SKILLS" ]; then
  fail "no domain skills under skills/"
fi

echo ""
echo "=== Skill descriptions trigger without the typed command ==="

# A skill loads by itself only when its description is in the agent's skill
# listing and says when to use it. Claude Code gives that listing 1% of the
# context window and, when it overflows, drops whole descriptions, least-used
# skills first (https://code.claude.com/docs/en/skills). So every description
# is short, says what the skill does in its first sentence (COMMANDS.md prints
# that sentence) and then when to use it, in words a developer would type.
DESC_MAX=300
DESC_TOTAL_MAX=18000
desc_total=0
for skill_file in skills/*/SKILL.md; do
  desc_line="$(sed -n '2,/^---$/{/^description:/p;}' "$skill_file" | head -n 1)"
  desc="${desc_line#description: }"
  if [[ "$desc" == \"*\" ]]; then
    desc="${desc#\"}"; desc="${desc%\"}"
  else
    fail "$skill_file: description must be one double-quoted line"
    continue
  fi
  desc_total=$((desc_total + ${#desc}))
  if [ "${#desc}" -le "$DESC_MAX" ]; then
    pass "$skill_file description is ${#desc} characters"
  else
    fail "$skill_file description is ${#desc} characters; at most $DESC_MAX, so it survives a crowded skill listing"
  fi
  if grep -q 'Use when ' <<< "$desc"; then
    pass "$skill_file description says when to use it"
  else
    fail "$skill_file description has no 'Use when ' sentence, so the skill only runs when its command is typed"
  fi
  frontmatter="$(sed -n '2,/^---$/p' "$skill_file")"
  if grep -qE '^(when_to_use|disable-model-invocation|user-invocable):' <<< "$frontmatter"; then
    fail "$skill_file: fold when_to_use into description (other agents read only description), and do not disable model invocation"
  fi
done
for skill_file in skills/*/SKILL.md; do
  skill_name="$(basename "$(dirname "$skill_file")")"
  case "$skill_name" in
    platform-skills|start) ;;
    *)
      if grep -q '^When this skill loads from a plain-language request' "$skill_file"; then
        pass "$skill_file says what to do when it loads from a plain request"
      else
        fail "$skill_file has no 'When this skill loads from a plain-language request' paragraph (copy it from another skill)"
      fi
      ;;
  esac
  # The directory refuses a plugin that posts data to a fixed outside place,
  # such as an issue on this repository from the user's GitHub account.
  if grep -qE 'gh issue create|offer once to report it' "$skill_file"; then
    fail "$skill_file offers to post an issue to this repository; remove it (the directory refuses a plugin that sends data to a fixed outside place)"
  else
    pass "$skill_file posts nothing to this repository"
  fi
done
if [ "$desc_total" -le "$DESC_TOTAL_MAX" ]; then
  pass "all descriptions together are $desc_total characters (budget $DESC_TOTAL_MAX)"
else
  fail "all descriptions together are $desc_total characters; over $DESC_TOTAL_MAX, some will be dropped from the listing"
fi

echo ""
echo "=== All commands: frontmatter fields and doc presence ==="

# COMMANDS.md is generated from the skills' frontmatter. A skill whose
# description or argument-hint changed without rerunning the script, or a skill
# not yet placed in scripts/directory-plugins.json, makes it stale.
if build_out="$(bash scripts/build-commands.sh --check 2>&1)"; then
  pass "COMMANDS.md is up to date with skills/*/SKILL.md"
else
  fail "COMMANDS.md is stale or cannot be generated — run: bash scripts/build-commands.sh"
  printf '%s\n' "$build_out" | sed 's/^/    /'
fi

# Docs that must carry the full /platform-skills:<name> slash command form.
SLASH_CMD_DOCS=(
  SKILL.md
  skills/platform-skills/SKILL.md
  COMMANDS.md
)

# Docs where the command name alone is sufficient (short-name tables).
# README.md lists every command by name under "What it covers".
NAME_ONLY_DOCS=(
  README.md
)

for cmd_file in $DOMAIN_SKILLS; do
  cmd_name="$(awk '/^name:/{print $2; exit}' "$cmd_file")"

  if [ -z "$cmd_name" ]; then
    fail "$cmd_file: missing 'name:' in frontmatter"
    continue
  fi

  # Required frontmatter fields
  for field in "^name:" "^description:" "^argument-hint:"; do
    if grep -qE "$field" "$cmd_file"; then
      pass "$cmd_file has '$field'"
    else
      fail "$cmd_file missing '$field'"
    fi
  done

  # Full slash command form must appear in canonical reference docs
  for doc in "${SLASH_CMD_DOCS[@]}"; do
    if grep -q "/platform-skills:${cmd_name}" "$doc"; then
      pass "$doc references /platform-skills:${cmd_name}"
    else
      fail "$doc missing /platform-skills:${cmd_name}"
    fi
  done

  # Command name (short form) must appear in navigational docs
  for doc in "${NAME_ONLY_DOCS[@]}"; do
    if grep -qi "${cmd_name}" "$doc"; then
      pass "$doc mentions ${cmd_name}"
    else
      fail "$doc missing any mention of ${cmd_name}"
    fi
  done
done

echo ""
echo "=== Commands with example directories: README.md present ==="

for cmd_file in $DOMAIN_SKILLS; do
  cmd_name="$(awk '/^name:/{print $2; exit}' "$cmd_file")"
  [ -z "$cmd_name" ] && continue

  dir_candidates=("examples/${cmd_name}")
  case "$cmd_name" in
    commit)
      dir_candidates=("examples/conventional-commits")
      ;;
    document)
      dir_candidates=("examples/documentation")
      ;;
    helmchart)
      dir_candidates=("examples/helm")
      ;;
    linux)
      dir_candidates=("examples/linux-networking")
      ;;
    composite-actions)
      dir_candidates=("examples/github-actions/composite-actions")
      ;;
  esac

  for dir_candidate in "${dir_candidates[@]}"; do
    if [ -d "$dir_candidate" ]; then
      if [ -f "${dir_candidate}/README.md" ]; then
        pass "${dir_candidate}/README.md exists"
      else
        fail "${dir_candidate}/ exists but is missing README.md"
      fi
    fi
  done
done

echo ""
echo "=== Domain validator scripts: run if present ==="

# Commands that ship a validate script alongside their examples
VALIDATE_SCRIPTS=(
  "examples/keda/keda-validate.sh"
  "examples/karpenter/karpenter-validate.sh"
  "examples/kyverno/kyverno-validate.sh"
  "examples/opa/opa-validate.sh"
  "examples/terraform/terraform-validate.sh"
  "examples/github-actions/gha-validate.sh"
  "examples/compliance/compliance-validate.sh"
  "examples/supply-chain/supply-chain-validate.sh"
  "examples/runtime-security/runtime-security-validate.sh"
  "examples/chaos/chaos-validate.sh"
  "examples/dora/dora-validate.sh"
  "examples/gateway-api/gateway-api-validate.sh"
  "examples/backup-dr/backup-dr-validate.sh"
  "examples/finops/finops-validate.sh"
  "examples/kubescape/kubescape-validate.sh"
  "examples/kubescape-operator/kubescape-operator-validate.sh"
  "examples/aws/aws-validate.sh"
)

for script in "${VALIDATE_SCRIPTS[@]}"; do
  if [ -f "$script" ]; then
    pass "$script exists"
    if out="$(bash "$script" 2>&1)"; then
      pass "$script passed"
    else
      fail "$script failed"
      # CI is the only place some failures happen, so the cause must be in its log.
      printf '%s\n' "$out" | sed 's/^/    /'  # all of it: the failing line can be far above the end
    fi
  else
    fail "$script missing"
  fi
done

echo ""

if [ "$ERRORS" -gt 0 ]; then
  echo "FAIL: $ERRORS validation error(s)"
  exit 1
fi

echo "PASS: all skill structure checks passed"
