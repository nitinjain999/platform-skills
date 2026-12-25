#!/usr/bin/env bash
# Validates the Gateway API examples and the Flux basic-monorepo that uses them.
#
# Structural checks always run. kubeconform schema checks run when kubeconform
# is installed; Gateway API, cert-manager and Flux kinds are resolved through the
# datreeio CRDs catalog, so a misspelled CRD field fails instead of being skipped.
#
# Usage: bash examples/gateway-api/gateway-api-validate.sh
# Requires: kubectl (for `kubectl kustomize`) and mikefarah yq v4
#           (https://github.com/mikefarah/yq; the Python `yq` wrapper uses a
#           different syntax and will not work). kubeconform is optional
#           locally and required in CI (CI=true), where its absence fails.

set -euo pipefail

# Fail fast with one clear message instead of a cascade of command-not-found
# errors further down: every structural check below depends on yq v4.
if ! command -v yq >/dev/null 2>&1; then
  echo "FAIL: yq not found. Install mikefarah yq v4: https://github.com/mikefarah/yq#install"
  exit 1
fi
if ! yq_version="$(yq --version 2>&1)" || ! grep -q 'mikefarah/yq.* v4\.' <<< "$yq_version"; then
  echo "FAIL: found '$(yq --version 2>&1 | head -1)', need mikefarah yq v4: https://github.com/mikefarah/yq#install"
  exit 1
fi

ERRORS=0
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ROOT_DIR="$(cd "$SCRIPT_DIR/../.." && pwd)"
MONOREPO="$ROOT_DIR/examples/fluxcd/basic-monorepo"

ok() { echo "  PASS: $1"; }
fail() { echo "  FAIL: $1"; ERRORS=$((ERRORS + 1)); }

# The schema pass is the only check that sees CRD fields in rendered overlays,
# so CI must never skip it silently.
if [ -n "${CI:-}" ] && ! command -v kubeconform >/dev/null 2>&1; then
  echo "FAIL: CI=true but kubeconform is not installed; the rendered-overlay schema checks would be skipped"
  exit 1
fi

# Pinned to the same catalog commit as .github/workflows/validate.yml
CRD_CATALOG='https://raw.githubusercontent.com/datreeio/CRDs-catalog/63669a570e231d4f1f8396d229a1de512bcf0a34/{{.Group}}/{{.ResourceKind}}_{{.ResourceAPIVersion}}.json'

# kubeconform downloads every schema on every call, and raw.githubusercontent.com
# sometimes refuses a shared CI address for a few seconds. One refusal failed all
# four schema checks at once, with the reason thrown away. So: keep downloaded
# schemas for the rest of the run, try three times, and print the last output
# when all three fail, so a real schema error can be read from the log.
KUBECONFORM_TMP="$(mktemp -d)"
trap 'rm -rf "$KUBECONFORM_TMP"' EXIT
# CI sets KUBECONFORM_CACHE to a folder it keeps between runs (validate.yml), so
# a run after the first downloads no schema at all. Retrying on the same runner
# did not get past a refusal: the address stays refused for longer than a job.
KUBECONFORM_CACHE="${KUBECONFORM_CACHE:-$KUBECONFORM_TMP}"
mkdir -p "$KUBECONFORM_CACHE"
kubeconform_strict() {
  local try out
  for try in 1 2 3; do
    if out="$(kubeconform -strict -summary -output text -cache "$KUBECONFORM_CACHE" \
        -schema-location default -schema-location "$CRD_CATALOG" "$@" 2>&1)"; then
      return 0
    fi
    if [ "$try" -lt 3 ]; then sleep 5; fi
  done
  printf '%s\n' "$out" | tail -20 | sed 's/^/      /'
  return 1
}

OVERLAYS=(
  infrastructure/production
  infrastructure/staging
  infrastructure/configs/production
  infrastructure/configs/staging
  apps/production
  apps/staging
)

echo ""
echo "=== basic-monorepo: every overlay builds ==="

if ! command -v kubectl >/dev/null 2>&1; then
  fail "kubectl not installed — cannot build overlays"
else
  for overlay in "${OVERLAYS[@]}"; do
    if out="$(kubectl kustomize "$MONOREPO/$overlay" 2>&1)"; then
      ok "$overlay builds"
      if command -v kubeconform >/dev/null 2>&1; then
        # A file, not stdin: a retry has to read the manifests again.
        printf '%s\n' "$out" > "$KUBECONFORM_TMP/rendered.yaml"
        if kubeconform_strict "$KUBECONFORM_TMP/rendered.yaml"; then
          ok "$overlay passes kubeconform (strict, CRD catalog)"
        else
          fail "$overlay fails kubeconform — run: kubectl kustomize $overlay | kubeconform -strict -schema-location default -schema-location '$CRD_CATALOG' -"
        fi
      fi
    else
      fail "$overlay does not build: $out"
    fi
  done
fi

# Flux Kustomizations under clusters/ are applied directly, not through an
# overlay, so they need their own schema pass (healthCheckExprs, dependsOn).
if command -v kubeconform >/dev/null 2>&1; then
  if kubeconform_strict "$MONOREPO"/clusters/*/*.yaml; then
    ok "clusters/*/*.yaml pass kubeconform (strict, CRD catalog)"
  else
    fail "clusters/*/*.yaml fail kubeconform"
  fi
fi

echo ""
echo "=== basic-monorepo: no retired controller, no removed APIs ==="

# Manifests only: the README names ingress-nginx to explain the migration.
if grep -rIl --include='*.yaml' 'ingress-nginx' "$MONOREPO" >/dev/null 2>&1; then
  fail "ingress-nginx still referenced: $(grep -rIl --include='*.yaml' 'ingress-nginx' "$MONOREPO" | sed "s|$ROOT_DIR/||" | tr '\n' ' ')"
else
  ok "no ingress-nginx references in manifests"
fi

if grep -rIlE '^kind: Ingress$' "$MONOREPO" >/dev/null 2>&1; then
  fail "networking.k8s.io Ingress objects remain — use HTTPRoute"
else
  ok "no Ingress objects"
fi

if grep -rIl 'source.toolkit.fluxcd.io/v1beta2' "$MONOREPO" >/dev/null 2>&1; then
  fail "source.toolkit.fluxcd.io/v1beta2 is not served by Flux 2.9 — use v1"
else
  ok "Flux source APIs are v1"
fi

echo ""
echo "=== Repository: no manifest still depends on ingress-nginx ==="

# Excluded on purpose: the frozen token-optimizer eval fixtures (changing them
# breaks baseline comparability), the migration example's "before" state, and
# plugins/platform-skills/, the generated copy of examples/ this scan covers.
STALE="$(cd "$ROOT_DIR" && grep -rIl --include='*.yaml' --include='*.yml' 'ingress-nginx' . \
  --exclude-dir=.git --exclude-dir=node_modules --exclude-dir=.claude \
  | grep -v -E '^\./(evals/token-optimizer/|examples/gateway-api/before/|plugins/platform-skills/)' || true)"
if [ -z "$STALE" ]; then
  ok "no manifest outside the allowlist references ingress-nginx"
else
  fail "manifests still reference ingress-nginx: $(printf '%s' "$STALE" | tr '\n' ' ')"
fi

echo ""
echo "=== Migration example: before and after ==="

BEFORE="$SCRIPT_DIR/before/ingress.yaml"
AFTER="$SCRIPT_DIR/after/httproute.yaml"
if [ -f "$BEFORE" ] && [ -f "$AFTER" ]; then
  ok "before/ingress.yaml and after/httproute.yaml exist"
  if command -v kubeconform >/dev/null 2>&1; then
    if kubeconform_strict "$BEFORE" "$SCRIPT_DIR"/after/*.yaml; then
      ok "before/after pass kubeconform (strict, CRD catalog)"
    else
      fail "before/after fail kubeconform"
    fi
  fi
  # Every host in the Ingress must survive the conversion. An empty host list
  # would make the loop below pass vacuously, so it is a failure on its own.
  if [ -z "$(yq '.spec.rules[].host' "$BEFORE")" ]; then
    fail "before/ingress.yaml has no rules[].host — nothing to compare"
  fi
  for host in $(yq '.spec.rules[].host' "$BEFORE"); do
    if after_hosts="$(yq '.spec.hostnames[]' "$AFTER")" && grep -qx "$host" <<< "$after_hosts"; then
      ok "host $host carried into HTTPRoute"
    else
      fail "host $host from the Ingress is missing in the HTTPRoute"
    fi
  done
else
  fail "examples/gateway-api/before/ingress.yaml or after/httproute.yaml missing"
fi

echo ""
echo "=== basic-monorepo: ordering and access contracts ==="

EG_RELEASE="$MONOREPO/infrastructure/base/envoy-gateway/helmrelease.yaml"
EG_SOURCE="$MONOREPO/infrastructure/base/envoy-gateway/ocirepository.yaml"
CM_RELEASE="$MONOREPO/infrastructure/base/cert-manager/helmrelease.yaml"
APP_NAMESPACES="$MONOREPO/infrastructure/configs/base/app-namespaces.yaml"

# Minor lines are pinned on purpose: an Envoy Gateway minor supports specific
# Gateway API minors, so a minor bump of either needs a compatibility check and
# an edit here. Patch releases pass, so Renovate can land them unaided.
# Envoy Gateway v1.10 is built against Gateway API v1.6.1; v1.7.0 is listed only
# for the unreleased "latest" (https://gateway.envoyproxy.io/news/releases/matrix/,
# checked 2026-12-12). The chart is published under both 1.10.1 and v1.10.1, and
# Renovate's docker datasource writes the form without the v, so both pass.
GATEWAY_API_LINE='^v1\.6\.[0-9]+$'
EG_LINE='^v?1\.10\.[0-9]+$'
EG_TAG=""
[ -f "$EG_SOURCE" ] && EG_TAG="$(yq -N '.spec.ref.tag' "$EG_SOURCE")"
if [[ "$EG_TAG" =~ $EG_LINE ]]; then
  ok "Envoy Gateway controller chart pinned to $EG_TAG (v1.10.x)"
else
  fail "Envoy Gateway OCIRepository missing or not pinned to a v1.10.x tag (got '${EG_TAG}')"
fi

# The CRDs are too large for a Helm release Secret (1 MiB), so they must be
# plain Flux Kustomizations, and the controller chart must not install them.
if grep -rqE '^  name: gateway-crds$' "$MONOREPO/infrastructure" 2>/dev/null; then
  fail "a gateway-crds HelmRelease is back in infrastructure/: CRDs exceed the Helm release size limit"
else
  ok "no Helm release manages the Gateway CRDs"
fi
if [ "$(yq '.spec.values.crds.enabled' "$EG_RELEASE")" = "false" ]; then
  ok "envoy-gateway chart does not install its bundled experimental CRDs"
else
  fail "envoy-gateway must set values.crds.enabled: false"
fi

for env in production staging; do
  crds="$MONOREPO/clusters/$env/gateway-crds.yaml"
  infra="$MONOREPO/clusters/$env/infrastructure.yaml"
  if [ ! -f "$crds" ]; then
    fail "clusters/$env/gateway-crds.yaml missing"
    continue
  fi
  # Standard channel from the pinned Gateway API release, EG CRDs from the same
  # pinned chart artifact as the controller, never the experimental file.
  gwapi_tag="$(yq -N 'select(.kind == "GitRepository") | .spec.ref.tag' "$crds")"
  if [[ "$gwapi_tag" =~ $GATEWAY_API_LINE ]] \
      && [ "$(yq -N 'select(.kind == "Kustomization" and .metadata.name == "gateway-api-crds") | .spec.path' "$crds")" = "./config/crd/standard" ]; then
    ok "$env: Gateway API CRDs are the standard channel of $gwapi_tag (v1.6.x)"
  else
    fail "$env: gateway-api-crds must apply ./config/crd/standard from a v1.6.x tag (got '${gwapi_tag}')"
  fi
  # The CRDs must come from exactly the controller's chart version, not just the same minor.
  eg_crds_tag="$(yq -N 'select(.kind == "OCIRepository") | .spec.ref.tag' "$crds")"
  if [ -n "$EG_TAG" ] && [ "$eg_crds_tag" = "$EG_TAG" ] \
      && [ "$(yq -N 'select(.kind == "Kustomization" and .metadata.name == "envoy-gateway-crds") | .spec.path' "$crds")" = "./gateway-helm/charts/crds/crds/generated" ]; then
    ok "$env: Envoy Gateway CRDs come from the $EG_TAG chart's generated/ dir only"
  else
    fail "$env: envoy-gateway-crds must apply ./gateway-helm/charts/crds/crds/generated from the controller's tag '${EG_TAG}' (got '${eg_crds_tag}')"
  fi
  # Deleting a CRD deletes every Gateway and HTTPRoute in the cluster.
  if [ "$(yq -N 'select(.kind == "Kustomization") | (.spec.prune == false and .spec.deletionPolicy == "Orphan")' "$crds" | sort -u)" = "true" ]; then
    ok "$env: CRD Kustomizations never delete CRDs (prune: false, deletionPolicy: Orphan)"
  else
    fail "$env: every CRD Kustomization needs prune: false and deletionPolicy: Orphan"
  fi
  # cert-manager ignores Gateways if the CRDs appear after it starts.
  if [ "$(yq -N '.spec.dependsOn[].name' "$infra" | sort | tr '\n' ' ')" = "envoy-gateway-crds gateway-api-crds " ]; then
    ok "$env: infrastructure dependsOn both CRD Kustomizations (CRDs before cert-manager starts)"
  else
    fail "$env: clusters/$env/infrastructure.yaml must dependsOn gateway-api-crds and envoy-gateway-crds"
  fi
done

if [ -f "$CM_RELEASE" ] && [ "$(yq '.spec.values.config.gatewayAPI.enabled' "$CM_RELEASE" 2>/dev/null)" = "true" ]; then
  ok "cert-manager config.gatewayAPI.enabled is true"
else
  fail "cert-manager must set values.config.gatewayAPI.enabled: true"
fi

if [ -f "$EG_RELEASE" ] && grep -q 'kind: OCIRepository' "$EG_RELEASE"; then
  ok "Envoy Gateway HelmRelease uses chartRef to the OCIRepository"
else
  fail "Envoy Gateway HelmRelease missing chartRef kind: OCIRepository"
fi

# Each HTTPS listener must name the one namespace that owns its hostname, by
# the immutable kubernetes.io/metadata.name label. A shared opt-in label lets
# every onboarded team attach to every listener and claim another's hostname.
for env in production staging; do
  if ! listeners="$(kubectl kustomize "$MONOREPO/infrastructure/configs/$env" \
      | yq -N 'select(.kind == "Gateway") | .spec.listeners[] | select(.protocol == "HTTPS")
               | .name + " " + (.allowedRoutes.namespaces.from // "Same") + " "
                 + (.allowedRoutes.namespaces.selector.matchLabels["kubernetes.io/metadata.name"] // "-")' 2>&1)"; then
    fail "$env: listener check could not run: $listeners"
    continue
  fi
  [ -z "$listeners" ] && fail "$env: no HTTPS listeners rendered"
  while read -r lname lfrom lns; do
    [ -z "$lname" ] && continue
    if [ "$lfrom" = "Selector" ] && [ "$lns" != "-" ] && grep -qE "^  name: ${lns}\$" "$APP_NAMESPACES" 2>/dev/null; then
      ok "$env: listener $lname is bound to namespace $lns, which the platform layer creates"
    else
      fail "$env: listener $lname must select one platform-created namespace by kubernetes.io/metadata.name (got from=$lfrom ns=$lns)"
    fi
  done <<< "$listeners"
done
if grep -rq 'gateway-access' "$MONOREPO" --include='*.yaml' 2>/dev/null; then
  fail "a shared gateway-access label is back: listeners must bind to the owning namespace instead"
else
  ok "no shared gateway opt-in label"
fi

# Namespaces are the unit listeners bind to, so the app layer must not create them.
if grep -rlE '^kind: Namespace$' "$MONOREPO/apps" >/dev/null 2>&1; then
  fail "apps/ defines a Namespace; create app namespaces in infrastructure/configs (platform review)"
else
  ok "app namespaces are owned by the platform layer"
fi

# Two proxy replicas only survive a node failure if they run on different nodes.
if kubectl kustomize "$MONOREPO/infrastructure/configs/production" \
    | yq -e -N 'select(.kind == "EnvoyProxy") | .spec.provider.kubernetes.envoyDeployment.pod.topologySpreadConstraints[] | select(.topologyKey == "kubernetes.io/hostname" and .whenUnsatisfiable == "DoNotSchedule")' >/dev/null 2>&1; then
  ok "production Envoy proxies are spread across nodes (hostname, DoNotSchedule)"
else
  fail "production EnvoyProxy needs a kubernetes.io/hostname topologySpreadConstraint with DoNotSchedule"
fi

# Repository baseline: no CPU limits (CFS throttling); memory limits only.
# A yq error must fail the check, never read as "no CPU limit found".
for overlay in infrastructure/production infrastructure/staging infrastructure/configs/production infrastructure/configs/staging; do
  if ! cpu_limits="$(kubectl kustomize "$MONOREPO/$overlay" \
      | yq -N '.. | select(tag == "!!map" and has("limits")) | .limits | select(tag == "!!map" and has("cpu")) | .cpu' 2>&1)"; then
    fail "$overlay: CPU-limit check could not run: $cpu_limits"
  elif [ -n "$cpu_limits" ]; then
    fail "$overlay sets a CPU limit ($cpu_limits); the baseline is CPU requests plus memory-only limits"
  else
    ok "$overlay sets no CPU limits"
  fi
done

for env in production staging; do
  # A route hostname the listener does not cover is NoMatchingListenerHostname.
  if command -v kubectl >/dev/null 2>&1; then
    listener_hosts="$(kubectl kustomize "$MONOREPO/infrastructure/configs/$env" | yq -N 'select(.kind == "Gateway") | .spec.listeners[] | select(.protocol == "HTTPS") | .hostname')"
    route_hosts="$(kubectl kustomize "$MONOREPO/apps/$env" | yq -N 'select(.kind == "HTTPRoute") | .spec.hostnames[]')"
    if [ -z "$route_hosts" ]; then
      fail "apps/$env renders no HTTPRoute hostnames"
    fi
    for h in $route_hosts; do
      if grep -qx "$h" <<< "$listener_hosts"; then
        ok "$env: route hostname $h has a matching HTTPS listener"
      else
        fail "$env: route hostname $h has no HTTPS listener on platform-gateway"
      fi
    done
  fi

  apps="$MONOREPO/clusters/$env/apps.yaml"
  if [ "$(yq '.spec.dependsOn[].name' "$apps" 2>/dev/null)" = "infrastructure-configs" ]; then
    ok "clusters/$env/apps.yaml depends on infrastructure-configs"
  else
    fail "clusters/$env/apps.yaml must dependsOn infrastructure-configs"
  fi
  configs="$MONOREPO/clusters/$env/infrastructure-configs.yaml"
  if [ -f "$configs" ] && [ "$(yq '.spec.dependsOn[].name' "$configs")" = "infrastructure" ]; then
    ok "clusters/$env/infrastructure-configs.yaml depends on infrastructure"
  else
    fail "clusters/$env/infrastructure-configs.yaml missing or not dependent on infrastructure"
  fi
done

echo ""
if [ "$ERRORS" -gt 0 ]; then
  echo "FAIL: $ERRORS Gateway API validation error(s)"
  exit 1
fi
echo "All Gateway API checks passed"
