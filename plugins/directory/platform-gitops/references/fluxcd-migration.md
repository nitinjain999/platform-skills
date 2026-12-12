# FluxCD API Migration Guide

Flux has removed deprecated API versions in two waves. Running any `v1beta1` or `v1beta2` resource in a post-removal cluster will cause reconciliation failures.

---

## What was removed and when

### Flux v2.7 — `v1beta1` removals

All `v1beta1` versions across every toolkit were removed:

| API group | Removed version |
|---|---|
| `source.toolkit.fluxcd.io` | `v1beta1` (GitRepository, HelmRepository, HelmChart, Bucket, OCIRepository) |
| `kustomize.toolkit.fluxcd.io` | `v1beta1` (Kustomization) |
| `helm.toolkit.fluxcd.io` | `v1beta1` (HelmRelease) |
| `image.toolkit.fluxcd.io` | `v1beta1` (ImageRepository, ImagePolicy, ImageUpdateAutomation) |
| `notification.toolkit.fluxcd.io` | `v1beta1` (Provider, Alert, Receiver) |

### Flux v2.8 — `v1beta2` removals

All `v1beta2` versions were removed:

| API group | Removed version |
|---|---|
| `source.toolkit.fluxcd.io` | `v1beta2` (GitRepository, HelmRepository, HelmChart, Bucket, OCIRepository) |
| `kustomize.toolkit.fluxcd.io` | `v1beta2` (Kustomization) |
| `helm.toolkit.fluxcd.io` | `v1beta2` (HelmRelease) |
| `notification.toolkit.fluxcd.io` | `v1beta2` (Provider, Alert) |

### Current stable API versions (post-v2.8)

| Kind | Current apiVersion |
|---|---|
| GitRepository, OCIRepository, HelmRepository, HelmChart, Bucket | `source.toolkit.fluxcd.io/v1` |
| Kustomization | `kustomize.toolkit.fluxcd.io/v1` |
| HelmRelease | `helm.toolkit.fluxcd.io/v2` |
| Provider, Alert | `notification.toolkit.fluxcd.io/v1` on Flux 2.10+ (`v1beta3` on 2.9 and earlier) |
| Receiver | `notification.toolkit.fluxcd.io/v1` |
| ImageRepository, ImagePolicy, ImageUpdateAutomation | `image.toolkit.fluxcd.io/v1` (GA since Flux v2.7) |
| FluxInstance, ResourceSet, ResourceSetInputProvider | `fluxcd.controlplane.io/v1` |

---

## Detect deprecated APIs before migrating

```bash
# Preview all files that need updating (dry-run — no changes written)
flux migrate -f . --dry-run
```

Or run the deprecated-API helper from `$PLATFORM_SKILLS_HOME/examples/fluxcd/repo-audit`.

### Where the scripts come from

Steps that copy or run a script from the platform-skills repository use `$PLATFORM_SKILLS_HOME`. Set it once, before the first such step:

- If `${CLAUDE_PLUGIN_ROOT}/examples` exists (the full plugin from the platform-skills marketplace), use `${CLAUDE_PLUGIN_ROOT}`.
- Otherwise, if this skill's own directory holds an `examples/` folder (an Agent Skills install rendered by `scripts/render-skills.sh`), use this skill's directory.
- Otherwise (a plugin-directory edition, which ships no scripts), ask the user for the path of their local clone of https://github.com/nitinjain999/platform-skills, checked out at the tag for this plugin's version, and use that. If they have no clone, stop and ask them to make one. Never download a script yourself.

```bash
audit_dir="$PLATFORM_SKILLS_HOME/examples/fluxcd/repo-audit"
bash "$audit_dir/scripts/check-deprecated.sh" -d .
```

The helper fails when deprecated versions are found or the Flux CLI fails. See `https://github.com/nitinjain999/platform-skills/blob/v2.0.0/examples/fluxcd/repo-audit/README.md` for prerequisites and provenance.

---

## Migration path — CLI-based (3 steps)

Use when managing Flux via `flux bootstrap`.

### Step 1 — Migrate Git manifests

Run from the root of your local checkout of the GitOps repository:

```bash
# Rewrite deprecated apiVersions in all YAML files
flux migrate -f .

# Review the diff
git diff

# Commit and push
git add -A
git commit -m "chore: migrate Flux APIs to v2.8+ versions"
git push

# Trigger reconciliation
flux reconcile ks flux-system --with-source
```

### Step 2 — Migrate in-cluster resources

```bash
# Update resources already stored in etcd, in the current kubeconfig context
# (needs cluster-admin). Safe to run multiple times — idempotent
flux migrate

# For a specific cluster context
flux migrate --context my-cluster
```

### Step 3 — Upgrade Flux components

Upgrade the Flux CLI to the target version from the [official install docs](https://fluxcd.io/flux/installation/#install-the-flux-cli) and confirm it with `flux --version`. Then regenerate the components manifest in Git, the Git-based path in the [Flux upgrade guide](https://fluxcd.io/flux/installation/upgrade/). Re-running your original `flux bootstrap` command with the new CLI also works; that guide covers it.

```bash
# In the bootstrap repo checkout. If you bootstrapped extra controllers, pass them too:
#   --components-extra image-reflector-controller,image-automation-controller
flux install --export > ./clusters/production/flux-system/gotk-components.yaml
git add clusters/production/flux-system/gotk-components.yaml
git commit -m "chore: upgrade Flux components"
git push

# Apply now instead of waiting for the next sync
flux reconcile ks flux-system --with-source

# Verify
flux check
```

---

## Migration path — Flux Operator-based (3 steps)

Use when managing Flux via `FluxInstance`.

### Step 1 — Upgrade Flux Operator

Pin an exact chart version, 0.43.0 or later; the [operator install guide](https://fluxoperator.dev/docs/guides/install/) lists the current release. If a Flux `HelmRelease` or `ResourceSet` manages the operator, as that guide recommends, bump the version in Git instead.

```bash
helm upgrade flux-operator oci://ghcr.io/controlplaneio-fluxcd/charts/flux-operator \
  --namespace flux-system \
  --version 0.65.0
```

### Step 2 — Migrate Git manifests

Same as CLI Step 1 — run `flux migrate -f .` in your GitOps repo, commit, push.

### Step 3 — Update FluxInstance target version

```yaml
apiVersion: fluxcd.controlplane.io/v1
kind: FluxInstance
metadata:
  name: flux
  namespace: flux-system
spec:
  distribution:
    version: "2.8.x"    # or "2.x" to track latest
```

The Flux Operator automatically handles in-cluster API migrations when the version target is updated.

---

## Post-migration validation

```bash
# Validate manifests and overlays with the audit helper
# ($PLATFORM_SKILLS_HOME as set in "Where the scripts come from" above)
audit_dir="$PLATFORM_SKILLS_HOME/examples/fluxcd/repo-audit"
bash "$audit_dir/scripts/validate.sh" -d .

# Check Flux component health
flux check

# Check all sources and kustomizations
flux get all -A
```

---

## CI gate — block deprecated API merges

Add to your GitHub Actions workflow:

```yaml
- name: Check for deprecated Flux APIs
  run: |
    # GitHub runs this script with bash -e, so a "$?" test after a failing
    # command never runs: handle the failure inline instead. The dry run's
    # exit status on finding deprecated APIs is undocumented, so also fail on
    # its "<kind> v<old> -> v<new>" lines (the bundled audit helper's check).
    flux migrate -f . --dry-run > flux-migrate.txt 2>&1 || { cat flux-migrate.txt; exit 1; }
    cat flux-migrate.txt
    if grep -qE ' v[0-9][a-zA-Z0-9]* -> v[0-9]' flux-migrate.txt; then
      echo "Deprecated Flux API versions found — run 'flux migrate -f .' to fix"
      exit 1
    fi
```

The step needs the Flux CLI on the runner; see the [install docs](https://fluxcd.io/flux/installation/#install-the-flux-cli).

---

## Common issues after migration

| Symptom | Cause | Fix |
|---|---|---|
| `no matches for kind "HelmRelease" in version "helm.toolkit.fluxcd.io/v2beta2"` | YAML not migrated | Run `flux migrate -f .` |
| Resources stuck after `flux migrate` | Cached schema in kubeconfig | Run `rm -rf ~/.kube/cache` |
| `flux check` shows outdated components | Components not upgraded | Regenerate `gotk-components.yaml` (CLI Step 3) or update FluxInstance version |
| `flux migrate` shows no changes but errors persist | In-cluster resources not migrated | Run `flux migrate` (without `-f .`) to update etcd |
