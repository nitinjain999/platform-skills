#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT_DIR"

echo "Checking skill and marketplace identity..."
SKILL_NAME="$(awk '/^name:/{print $2; exit}' SKILL.md)"
MARKETPLACE_NAME="$(jq -r '.name' .claude-plugin/marketplace.json)"
PLUGIN_NAME="$(jq -r '.plugins[0].name' .claude-plugin/marketplace.json)"
PLUGIN_VERSION="$(jq -r '.version' .claude-plugin/plugin.json)"
MARKETPLACE_VERSION="$(jq -r '.plugins[0].version' .claude-plugin/marketplace.json)"
CHANGELOG_VERSION="$(awk '$1 == "##" && $2 ~ /^\[[0-9]+\.[0-9]+\.[0-9]+\]$/ {gsub(/[][]/, "", $2); print $2; exit}' CHANGELOG.md)"

if [[ "$SKILL_NAME" != "$MARKETPLACE_NAME" ]] || [[ "$SKILL_NAME" != "$PLUGIN_NAME" ]]; then
  echo "❌ Skill and marketplace names are out of sync"
  echo "SKILL.md: $SKILL_NAME"
  echo "marketplace root: $MARKETPLACE_NAME"
  echo "marketplace plugin: $PLUGIN_NAME"
  exit 1
fi

if [[ "$PLUGIN_VERSION" != "$MARKETPLACE_VERSION" ]] || [[ "$PLUGIN_VERSION" != "$CHANGELOG_VERSION" ]]; then
  echo "❌ Plugin, marketplace, and changelog versions are out of sync"
  echo "plugin.json: $PLUGIN_VERSION"
  echo "marketplace.json: $MARKETPLACE_VERSION"
  echo "CHANGELOG.md latest: $CHANGELOG_VERSION"
  exit 1
fi

if ! grep -q "platform-skills  v${PLUGIN_VERSION}  enabled" INSTALLATION.md; then
  echo "❌ INSTALLATION.md verify output does not match version $PLUGIN_VERSION"
  exit 1
fi

echo "Checking every marketplace plugin entry is pinned..."
bash tests/marketplace-pins.sh

bash tests/renovate-coverage.sh

bash tests/editor-version-consistency.sh

declare -a REQUIRED_PATHS=(
  "references/platform-operating-model.md"
  "references/terraform.md"
  "references/kubernetes.md"
  "references/openshift.md"
  "references/fluxcd.md"
  "references/argocd.md"
  "references/aws.md"
  "references/azure.md"
  "references/github-actions.md"
  "examples/fluxcd/basic-monorepo"
  "examples/argocd/app-of-apps/application.yaml"
  "examples/argocd/projects/platform-project.yaml"
  "examples/terraform/eks-cluster/main.tf"
  "examples/github-actions/terraform-cicd.yml"
  "examples/github-actions/container-build.yml"
  "examples/github-actions/flux-sync.yml"
  "examples/github-actions/reusable-workflows/terraform-plan.yml"
  "examples/github-actions/composite-actions/setup-terraform/action.yml"
  "examples/github-actions/composite-actions/configure-cloud/action.yml"
  "examples/triage/README.md"
  "skills/triage/SKILL.md"
  "examples/agent-self-improve/README.md"
  "skills/self-improve/SKILL.md"
  "references/agent-self-improve.md"
  "examples/aws/README.md"
  "examples/azure/README.md"
  "examples/kubernetes/README.md"
  "examples/openshift/README.md"
  "assets/verify-agents.sh"
  "assets/render.sh"
  "assets/AGENTS.md.template"
  "assets/copilot-setup-steps.template.yml"
  "assets/windsurfrules.template"
)

echo "Checking required handbook paths..."
for path in "${REQUIRED_PATHS[@]}"; do
  if [[ ! -e "$path" ]]; then
    echo "❌ Missing handbook path: $path"
    exit 1
  fi
done

echo "Checking example maturity labels..."
while IFS= read -r path; do
  if ! grep -q "^Status:" "$path"; then
    echo "❌ Missing maturity label in $path"
    exit 1
  fi
done < <(find examples -mindepth 2 -maxdepth 2 -name README.md | sort)

declare -a STALE_LINK_PATTERNS=(
  "\\[multi-tenant/\\]\\(multi-tenant/\\)"
  "\\[helm-releases/\\]\\(helm-releases/\\)"
  "\\[image-automation/\\]\\(image-automation/\\)"
  "\\[module-testing/\\]\\(module-testing/\\)"
  "\\[cicd-pipeline/\\]\\(cicd-pipeline/\\)"
)

echo "Checking for stale example links..."
for pattern in "${STALE_LINK_PATTERNS[@]}"; do
  if grep -rnE -- "$pattern" README.md examples >/dev/null; then
    echo "❌ Found stale example link matching: $pattern"
    exit 1
  fi
done

echo "Running checkov script tests..."
bash tests/checkov-script.sh

echo "Running trivy script tests..."
bash tests/trivy-script.sh

echo "Running Kingfisher hook tests..."
bash tests/kingfisher-hook.sh

echo "Running bundled Flux audit tests..."
bash tests/fluxcd-audit.sh

echo "Running AWS profile generation checks..."
bash tests/aws-profile-generation.sh

echo "Running ai-governance evaluator tests..."
bash examples/ai-governance/tests/evaluate_test.sh

echo "Running installer tests..."
bash tests/installer.sh

echo "Running token-optimizer script tests..."
bash tests/token-optimizer-script.sh

echo "Running triage script tests..."
bash tests/triage-script.sh

echo "Running token-optimizer policy core tests..."
bash examples/token-optimizer/tests/optimize_test.sh

echo "Running self-improve hook tests..."
bash examples/agent-self-improve/tests/self_improve_hook_test.sh

echo "Running self-improve learnings tests..."
bash examples/agent-self-improve/tests/learnings_test.sh

echo "Running skill map checks..."
bash tests/skill-map.sh

echo "Running website coverage checks..."
bash tests/website-coverage.sh

echo "✅ Handbook consistency checks passed"
