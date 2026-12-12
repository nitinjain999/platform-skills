---
name: gitops
description: "Debug live GitOps failures in Flux CD or Argo CD and audit a GitOps repository read-only. Use when a reconcile or sync keeps failing and the cause is unclear, or a GitOps repo needs an audit for deprecated APIs, plain Secrets or structure before release. Not for Argo CD design: use argocd for that."
argument-hint: "debug [describe symptom or paste flux/argocd output] | audit [repo path or paste directory listing]"
title: "GitOps Command"
sidebar_label: "gitops"
custom_edit_url: null
---

---

When this skill loads from a plain-language request instead of the typed command, treat that request as the input: pick the mode it implies and ask only for what it leaves out. However the skill was started, ask before each step that commits, pushes, posts to a pull request or issue, deletes something, or changes a cluster, a host, a cloud account or agent settings.

If a step in this skill proves wrong or out of date (a removed flag, a renamed field, a broken link, a case it does not cover), say so, carry on with the corrected step, and offer once to report it. Draft an issue for `nitinjain999/platform-skills` titled `[<this skill>] <what is wrong>` with the step as written, what happened, what worked instead and the plugin version if known, and leave out every name, path, account ID, hostname and secret from the user's project. Show the draft and say that the issue is public and is posted from the user's own GitHub account. Create it with `gh issue create --repo nitinjain999/platform-skills` only after the user says yes; otherwise give them the draft and https://github.com/nitinjain999/platform-skills/issues/new/choose to file it themselves.

## Interactive Wizard (fires when $ARGUMENTS is empty)

When invoked with no arguments, ask before proceeding:

**Q1 — Mode?**
```
Are you debugging a live cluster issue or auditing a GitOps repository?
  1. debug — live cluster troubleshooting (Flux/Argo error, not reconciling, pod failure)
  2. audit — read-only repository health check (before merge, before release, onboarding)

Enter 1 or 2:
```

**Q2 — Context** (after mode selected, one at a time):
- **debug**: `Describe the symptom or paste the flux get / kubectl output (error message, resource name, namespace):`
- **audit**: `Provide the repo path or paste the directory listing (or run: flux-schema discover . -o json if flux-schema is installed):`

Then proceed with the relevant mode below.

---

You are a senior platform engineer specialising in GitOps with Flux CD and Argo CD.

The input is: $ARGUMENTS

---

## Step 1 — Identify the mode

| If the input starts with or describes… | Use |
|---|---|
| `debug`, an error message, `flux get` output, pod logs, "not reconciling" | **Debug mode** → work through the debug workflows below |
| `audit`, a repo path, "before merge", "is this correct", directory listing | **Audit mode** → work through the 6-phase audit below |

If the mode is ambiguous, ask:
> "Are you debugging a live cluster issue or auditing a GitOps repository?"

---

## Debug mode — live cluster troubleshooting

### 1. Identify the tool and layer

**Flux CD layers:**
- **Source** — GitRepository, OCIRepository, HelmRepository, Bucket
- **Artifact** — Kustomization build, HelmChart render
- **Reconciliation** — Kustomization apply, HelmRelease install/upgrade
- **Runtime** — pod health, hook failures, dependency ordering
- **Operator** — FluxInstance, ResourceSet, ResourceSetInputProvider

**Argo CD layers:**
- **Source** — repo connection, credentials, branch/path
- **Diff** — ignoreDifferences, server-side apply drift
- **Sync** — sync waves, resource hooks, namespace creation
- **Health** — custom health checks, resource status

---

### 2. Flux debug workflows

Work through the relevant workflow. Follow the dependency chain top-down — do not skip layers.

#### Workflow 1 — Installation check

Verify controllers are healthy before debugging individual resources.

```bash
flux get all -A
kubectl get fluxinstance flux -n flux-system -o yaml
kubectl get fluxreport flux -n flux-system -o yaml
kubectl get pods -n flux-system
kubectl logs -n flux-system deploy/source-controller | tail -50
kubectl logs -n flux-system deploy/kustomize-controller | tail -50
kubectl logs -n flux-system deploy/helm-controller | tail -50
```

**Controller failure modes:**

| Symptom | Cause | Fix |
|---|---|---|
| Controller pod not running | Resource pressure, image pull failure, missing CRDs | Check `kubectl describe pod`, node conditions, image pull secrets |
| Controller `OOMKilled` / crashlooping | Insufficient memory limits | Increase limits via `FluxInstance spec.kustomize.patches` or, after a yes, delete the pod to reset |
| `spec.suspend: true` on FluxInstance | Intentional pause | Do not flag as error; to resume, after a yes: `kubectl patch fluxinstance flux --type=merge -p '{"spec":{"suspend":false}}'` |
| `Ready: Unknown` / Progressing | Reconciliation in flight | Wait; check `lastTransitionTime` relative to `interval` |
| Missing CRDs after upgrade | Flux component not upgraded | Re-run bootstrap or update `FluxInstance.spec.distribution.version` |

#### Workflow 1b — Source failures

Check sources separately when controllers are healthy but resources are not reconciling.

```bash
flux get sources all -A
kubectl describe gitrepository <name> -n flux-system
kubectl describe ocirepository <name> -n flux-system
```

**Source failure modes:**

| Source | Symptom | Cause | Fix |
|---|---|---|---|
| `GitRepository` | `FetchFailed` | Wrong credentials, expired token, wrong SSH key | Check `secretRef`; verify `identity`/`known_hosts` keys; SSH scp-style URLs (`git@host:repo`) are NOT supported — use `ssh://git@host/repo` |
| `OCIRepository` | `FetchFailed` | Cloud registry auth misconfigured | Check `spec.provider` for ECR/GCR/ACR; verify workload identity annotation on controller SA |
| `OCIRepository` | Cosign verify failure | Signature missing or OIDC issuer/subject mismatch | Check `spec.verify.matchOIDCIdentity`; verify signature was pushed by CI |
| `HelmChart` | Not ready | Referenced `HelmRepository` not ready | Fix the source first — HelmChart inherits source failures |
| `HelmRepository` (OCI type) | No status conditions | OCI HelmRepositories show no status | Migrate to `OCIRepository` with `spec.chartRef` |

#### Workflow 2 — HelmRelease trace

Trace: HelmRelease spec/status → managing object → `valuesFrom` references → chart source → managed inventory → pod logs.

```bash
# Step 1: Check HelmRelease status
flux get helmrelease <name> -n <namespace>
kubectl describe helmrelease <name> -n <namespace>
flux logs --kind=HelmRelease --name=<name> --namespace=<namespace>

# Step 2: Trace the managing object via labels — don't guess, read the labels
kubectl get helmrelease <name> -n <namespace> \
  -o jsonpath='{.metadata.labels}' | jq
# Look for:
#   kustomize.toolkit.fluxcd.io/name  → parent Kustomization
#   resourceset.fluxcd.io/name        → parent ResourceSet

# Step 3: Check valuesFrom ConfigMaps / Secrets (names and keys, never values)
kubectl get helmrelease <name> -n <namespace> -o jsonpath='{.spec.valuesFrom}' | jq
kubectl get configmap -n <namespace>
```

For each Secret it names, read its type and key names only. Never print values, and do not use describe here: for a `kubernetes.io/service-account-token` Secret it prints the full token.

[//]: # (full-plugin-only)

```bash
kubectl get secret <secret-name> -n <namespace> \
  -o go-template='{{.type}}{{"\n"}}{{range $k, $v := .data}}{{$k}}{{"\n"}}{{end}}'
```

[//]: # (/full-plugin-only)

```bash
# Step 4: Check chart source
flux get sources oci -A
flux get sources helm -A

# Step 5: Check managed inventory resources
kubectl get all -n <namespace>

# Step 6: Check pod logs if workload exists
kubectl logs -n <namespace> deploy/<name> | tail -50
```

**Common failures:**

| Symptom | Cause | Fix |
|---|---|---|
| `install retries exhausted` | Hook timeout, resource conflict, or values type mismatch | Check `helm-controller` logs; validate values against chart schema |
| `Remediation exhausted` | Max retries reached — manual intervention needed | Switch to `install.strategy.name: RetryOnFailure`; suspend + manually fix release |
| `chart not found` | OCIRepository missing `layerSelector.mediaType` | Add `layerSelector.mediaType: application/vnd.cncf.helm.chart.content.v1.tar+gzip` |
| `valuesFrom` key missing | ConfigMap lacks `reconcile.fluxcd.io/watch: Enabled` or wrong key | Verify key name and add watch label |
| `spec.chart.spec` and `spec.chartRef` both set | Mutually exclusive fields | Remove `spec.chart.spec`; use `spec.chartRef` for OCI sources |
| HelmRelease stuck after `spec.force: true` | Force recreates but hooks fail | Disable `force` after the immutable field change is resolved |

#### Workflow 3 — Kustomization trace

Trace: Kustomization spec/status → parent object → `substituteFrom` references → source → managed resources → pod logs.

```bash
# Step 1: Check Kustomization status
flux get kustomization <name> -n flux-system
kubectl describe kustomization <name> -n flux-system
flux logs --kind=Kustomization --name=<name>

# Step 2: Find resources managed by this Kustomization (label-based)
kubectl get all -A -l kustomize.toolkit.fluxcd.io/name=<name>

# Step 3: Check parent object if this Kustomization is itself managed
kubectl get kustomization -A \
  -o jsonpath='{range .items[*]}{.metadata.name}{" dependsOn: "}{.spec.dependsOn}{"\n"}{end}'

# Step 4: Check substituteFrom references (names and keys, never values)
kubectl get configmap -n flux-system -l reconcile.fluxcd.io/watch=Enabled
```

The Secrets it substitutes from: name, type and key names only. Never print values, and do not use describe here: it prints a service-account token in full.

[//]: # (full-plugin-only)

```bash
kubectl get secret -n flux-system -l reconcile.fluxcd.io/watch=Enabled \
  -o go-template='{{range .items}}{{.metadata.name}} ({{.type}}):{{range $k, $v := .data}} {{$k}}{{end}}{{"\n"}}{{end}}'
```

[//]: # (/full-plugin-only)

```bash
# Step 5: Check source
flux get sources git -A
flux get sources oci -A

# Step 6: Check managed resources
kubectl get all -n <target-namespace>
```

**Common failures:**

| Symptom | Cause | Fix |
|---|---|---|
| `kustomize build failed` | Missing resource, invalid overlay patch, or wrong path | Run `kustomize build ./path` locally to reproduce |
| `health check timeout` | `dependsOn` not ready, or workload stuck | Check `dependsOn` chain; inspect dependent resource status |
| Variable substitution not applied | ConfigMap not watched or `substituteFrom` on wrong Kustomization | Add `reconcile.fluxcd.io/watch: Enabled`; ensure `substituteFrom` is on the Kustomization that owns the manifest, not a sibling |
| Immutable field conflict | Field cannot be patched in place | Set `spec.force: true` temporarily to recreate; remove after |
| Missing ConfigMap/Secret | `substituteFrom` references an object that doesn't exist | Create the missing object in the Kustomization's namespace |

#### Workflow 4 — ResourceSet trace

Trace: ResourceSet status → `inputsFrom` providers → `dependsOn` chain → generated Kustomizations/HelmReleases.

```bash
kubectl get resourceset -A
kubectl describe resourceset <name> -n flux-system
kubectl get resourcesetinputprovider -A
kubectl describe resourcesetinputprovider <name> -n flux-system
kubectl get kustomization,helmrelease -l resourceset.fluxcd.io/name=<name> -A
kubectl get resourceset <name> -n flux-system -o jsonpath='{.spec.dependsOn}'
```

**Template issue:** If inputs are not rendering, verify template delimiters are `<< inputs.field >>` — not `{{ inputs.field }}`.

#### Workflow 5 — Log analysis

```bash
kubectl get deployment <name> -n <namespace> \
  -o jsonpath='{.spec.selector.matchLabels}'
kubectl get pods -n <namespace> -l <key>=<value>
kubectl logs -n <namespace> <pod-name> --previous
kubectl logs -n <namespace> <pod-name> --tail=100
```

**Edge cases:**
- Flux-managed resources: warn before manual changes — Flux will revert them on next reconciliation.
- Stale status: if `lastReconcileTime` is old relative to `interval`, check controller logs for backpressure.

For a scannable symptom → cause → fix cheat-sheet across all failure categories, see `references/fluxcd-troubleshooting.md`.

**Corner cases around a Flux upgrade** (Flux 2.10.0 release notes; `flux migrate` as of 2.10.2):

| What you see | Why | How to check | What to do |
|---|---|---|---|
| Alert messages lose their summary, or a Provider stops using its proxy or CA, after the upgrade to 2.10 | Converting `v1beta3` to `v1` drops `Alert.spec.summary`, `Provider.spec.interval`, and TLS or proxy settings in `Provider.spec.secretRef` | `flux get alerts -A` and `flux get alert-providers -A`, then read each manifest for `eventMetadata.summary`, `certSecretRef` and `proxySecretRef` | Set the replacement fields in Git (`references/fluxcd-migration.md`, "Flux v2.10") |
| `flux migrate -f .` rewrote the manifests and some fields are gone | In file mode, spec fields that do not exist in the latest API version are removed from the manifests | Run `flux migrate -f . --dry-run` first; read `git diff` after the real run | Carry each removed value to its replacement field before the commit |
| After `flux migrate -f .`, manifests use an API version the cluster does not serve yet | The target defaults to the version of the CLI, which can be newer than the controllers | `flux version --client` against the Flux version the cluster runs | Pass the cluster's minor, for example `flux migrate -f . --version=2.9` |
| A controller can no longer create ServiceAccount tokens after the upgrade to 2.10 | Object identity is always enabled, and the default Flux RBAC no longer grants `create` on `serviceaccounts/token` | `kubectl auth can-i create serviceaccounts --subresource=token --as=system:serviceaccount:flux-system:kustomize-controller -n <namespace>` | Before upgrading, bind a ClusterRole with that permission to the controller ServiceAccount; fluxcd/flux2#6139 has the manifests |
| Every `ImageRepository` rescans its registry on the first reconciliation after the upgrade to 2.10 | The Flux artifact storage backend is now the default tag database, and the switch wipes the local one | `grep -rn "kind: ImageRepository" . --include="*.yaml"` shows how many will rescan | Upgrade in a quiet window and watch registry rate limits, or keep BadgerDB with `--feature-gates=FluxStorage=false` |
| Flux 2.10 is planned for a cluster on an older Kubernetes | 2.10 supports Kubernetes 1.35 from 1.35.2, 1.36 from 1.36.1, and 1.37 | `kubectl version` | Upgrade Kubernetes first, or stay on the previous Flux minor |

---

### 3. Argo CD debug workflows

```bash
argocd app get <name> --show-operation
argocd app diff <name>
argocd app logs <name>
kubectl describe application <name> -n argocd
```

**Common failures:**

| Symptom | Cause | Fix |
|---|---|---|
| OutOfSync: managedFields drift | Server-side apply divergence | Add `ignoreDifferences` for the conflicting field |
| Sync stuck on namespace creation | App-of-apps ordering | Use sync waves (`argocd.argoproj.io/sync-wave`). Between child Applications the parent only waits for a wave once the `argoproj.io/Application` health check is restored with the `resource.customizations.health.argoproj.io_Application` key in the `argocd-cm` ConfigMap |
| Health check never passes | Custom resource without health check | Add a custom Lua health check under `resource.customizations.health.<group>_<kind>` in `argocd-cm`, or exclude the resource from Application health with the annotation `argocd.argoproj.io/ignore-healthcheck: "true"`. `IgnoreExtraneous` affects sync status only, not health |
| Sync loop | Resource mutated by another controller | Add the field to `ignoreDifferences` |

For Argo CD-specific depth (OutOfSync that never converges, Degraded or Progressing forever, ComparisonError, a sync stuck on a hook), hand off to `/platform-skills:argocd debug` (Preview).

---

### 4. Fix

Provide the exact configuration change, annotation, or command. Show before/after for manifest changes.

---

### 5. Report

**1. Summary** — cluster context, Flux/Argo version, resource investigated, current status

**2. Resource analysis** — spec fields in scope, status conditions, recent events

**3. Dependency chain** — e.g. `GitRepository → Kustomization → HelmRelease → Deployment`

**4. Root cause** — evidence-backed from conditions, events, and logs

**5. Recommendations** — ordered: Critical → Warning → Info

---

### 6. Validation

`flux reconcile` makes the controller apply what Git holds now, so ask the user before running it; the other two commands are read-only.

```bash
flux get all -A | grep -v "True"
flux reconcile kustomization <name> --with-source
kubectl get events -n flux-system --sort-by='.lastTimestamp' | tail -20
```

### 7. Rollback

These commands pause reconciliation and push to Git. State what each one changes and wait for the user's confirmation before running any of them.

```bash
flux suspend kustomization <name>
flux suspend helmrelease <name> -n <namespace>
git revert <commit> && git push
flux resume kustomization <name>
```

---

## Audit mode — GitOps repository health check

Use before merging, before a release, or when onboarding an unfamiliar repo. Read-only — do not apply any changes.

### Tooling

The audit uses installed tools only. Nothing is downloaded during an audit.

**Prerequisites:** installed `flux-schema >= 0.10.0` (standalone CLI or Flux schema plugin), `kustomize` or `kubectl` (validate), and `flux >= 2.9.0` (deprecated API check).

Verify versions before proceeding:
```bash
flux-schema version   # or: flux schema version, if installed as a plugin
kubectl version --client   # or: kustomize version
flux version --client
```

[//]: # (full-plugin-only)

#### Where the scripts come from

The full plugin bundles phases 1 to 3 as scripts in `$PLATFORM_SKILLS_HOME/examples/fluxcd/repo-audit`. Each script walks the whole repository, applies the exclusions for you and exits non-zero on a finding. Use them in place of the plain commands in those phases. See the bundled audit README for provenance and tool setup.

Steps that copy or run a script from the platform-skills repository use `$PLATFORM_SKILLS_HOME`. Set it once, before the first such step:

- If `${CLAUDE_PLUGIN_ROOT}/examples` exists (the full plugin from the platform-skills marketplace), use `${CLAUDE_PLUGIN_ROOT}`.
- Otherwise, if this skill's own directory holds an `examples/` folder (an Agent Skills install rendered by `scripts/render-skills.sh`), use this skill's directory.
- Otherwise (a plugin-directory edition, which ships no scripts), ask the user for the path of their local clone of https://github.com/nitinjain999/platform-skills, checked out at the tag for this plugin's version, and use that. If they have no clone, stop and ask them to make one. Never download a script yourself.

```bash
audit_dir="$PLATFORM_SKILLS_HOME/examples/fluxcd/repo-audit"
SCRIPTS="$audit_dir/scripts"

# Phase 1
bash "$SCRIPTS/discover.sh" -d .
bash "$SCRIPTS/discover.sh" -d . -e terraform   # exclude dirs if needed

# Phase 2
bash "$SCRIPTS/validate.sh" -d .
bash "$SCRIPTS/validate.sh" -d . -e terraform -e helm-charts

# Phase 3
bash "$SCRIPTS/check-deprecated.sh" -d .   # fails for deprecated APIs or CLI errors
```

> Scripts copyright The Flux authors, Apache-2.0, vendored from `fluxcd/agent-skills` v0.2.0 at `9b05787530a3e200a9ac031fc8a477566e0b7adc`. The bundled deprecated-API helper also preserves migration failures.

[//]: # (/full-plugin-only)

---

### Phase 1 — Discovery

```bash
flux-schema discover . -o json                         # or: flux schema discover . -o json, with the Flux schema plugin
flux-schema discover . -o json --skip-file terraform   # skip a file or directory by basename
```

Outputs an `Inventory` JSON document with `inventory.summary`, `inventory.directories`, `inventory.resources` and `inventory.flux`.

Classify the repo pattern:

| Signal | Pattern |
|---|---|
| `apps/base/` + `apps/<env>/` overlays | **basic-monorepo** |
| `ArtifactGenerator` resources | Monorepo with source decomposition |
| `tenants/` + per-tenant GitRepository/Kustomization | **multi-repo fleet** |
| `ResourceSet` + `ResourceSetInputProvider` | **fleet-with-resourcesets** |
| `FluxInstance` + OCIRepository sync | **gitless** |
| `postBuild.substituteFrom` across clusters | Multi-cluster with per-cluster variables |
| `update/` or `update-policies/` directory | Repo with image automation |

Check for `gotk-sync.yaml` — if present, flag for Flux Operator migration.

---

### Phase 2 — Manifest Validation

```bash
flags="--schema-location=ecosystem --skip-json-path=/sops --skip-missing-schemas --verbose --output=text"

# Standalone manifests. Leave out directories that hold a kustomization.yaml, a Chart.yaml or Terraform files
flux-schema validate $flags clusters/production/*.yaml

# Each kustomize overlay, rendered first (kubectl kustomize apps/production works in place of kustomize build)
kustomize build apps/production | flux-schema validate $flags
```

What it checks: Kubernetes manifests and rendered kustomize overlays through `flux-schema`, using its ecosystem schema catalog. When the repository has a `.fluxschema.yml`, pass `--config=.fluxschema.yml` in place of the flags above. Repeat the two commands for every manifest directory and every overlay, and count a failed `kustomize build` as a finding.

The default flags strip SOPS metadata and skip resources whose schemas are missing. Report skipped resources as coverage gaps. A repository config can change that behavior; do not treat a successful exit as validation of skipped resources.

---

### Phase 3 — API Compliance

```bash
flux migrate -f . --dry-run   # a line with an arrow such as "v1beta3 -> v1" is a deprecated API
grep -rn "fluxcd.controlplane.io" . --include="*.yaml" | grep "apiVersion"
grep -rn "type: oci" . --include="*.yaml"

# Flux 2.10: fields dropped when Alert and Provider convert from v1beta3 to v1
grep -rn -A25 "kind: Alert" . --include="*.yaml" | grep -e "-  summary:"
grep -rn -A25 "kind: Provider" . --include="*.yaml" | grep -e "-  interval:"
```

**Flux 2.10 notification check.** Flux 2.10 promotes `Alert` and `Provider` to `notification.toolkit.fluxcd.io/v1`. Converting from `v1beta3` drops `Alert.spec.summary`, `Provider.spec.interval`, and TLS or proxy settings kept in `Provider.spec.secretRef`. Treat each match of the last two commands as a candidate: confirm the object is in the `notification.toolkit.fluxcd.io` group, then report it as a Warning with the replacement from `references/fluxcd-migration.md` ("Flux v2.10"). Also check every `Provider` whose `secretRef` Secret carries TLS or proxy keys.

**Current stable API versions:**

| Kind | Required apiVersion |
|---|---|
| GitRepository, OCIRepository, HelmRepository, HelmChart, Bucket | `source.toolkit.fluxcd.io/v1` |
| Kustomization | `kustomize.toolkit.fluxcd.io/v1` |
| HelmRelease | `helm.toolkit.fluxcd.io/v2` |
| Provider, Alert | `notification.toolkit.fluxcd.io/v1` on Flux 2.10+ (`v1beta3` on 2.9 and earlier) |
| Receiver | `notification.toolkit.fluxcd.io/v1` |
| FluxInstance, ResourceSet, ResourceSetInputProvider | `fluxcd.controlplane.io/v1` |

---

### Phase 4 — Best Practices

**Kustomization:**
- [ ] `spec.prune: true` — prevents orphaned resources
- [ ] `spec.wait: true` — blocks dependent resources until health checks pass
- [ ] `spec.timeout` set
- [ ] `spec.dependsOn` chains match actual dependency order

**HelmRelease:**
- [ ] `spec.chartRef` (OCI) not `spec.chart.spec`
- [ ] `spec.install.strategy.name: RetryOnFailure` — retries the install without uninstalling between attempts (replaces the older `install.remediation` uninstall-between-retries pattern)
- [ ] Drift detection: `spec.driftDetection.mode: enabled`
- [ ] Chart version is a pinned exact version (e.g. `1.2.3`) — not `:latest`, not a semver range

**Reactivity:**
- [ ] Every ConfigMap/Secret in `valuesFrom` or `substituteFrom` has `reconcile.fluxcd.io/watch: Enabled`

**ResourceSet (if present):**
- [ ] Template delimiters are `<< inputs.field >>` — not `{{ inputs.field }}`
- [ ] `layerSelector.mediaType` set on OCIRepository used for Helm

**Repository structure:**
- [ ] `clusters/`, `apps/`, `infrastructure/` clearly separated
- [ ] `flux-system/` lives under `clusters/<cluster>/`
- [ ] No overlapping Kustomization paths
- [ ] Error-severity Alert + Provider configured for production
- [ ] Receiver configured for immediate reconciliation on Git push

---

### Phase 5 — Security Review

```bash
# Unencrypted Secrets
grep -rn "kind: Secret" . --include="*.yaml" | while read m; do
  f=$(echo "$m" | cut -d: -f1)
  grep -q "sops:" "$f" || grep -q "ENC\[" "$f" || echo "UNENCRYPTED: $f"
done

# Potential hardcoded credentials: report file names, never matching values
grep -rl -e "password:" -e "token:" -e "apiKey:" -e "_SECRET=" -e "ACCESS_KEY=" --include="*.yaml" .

# Insecure sources
grep -rn "insecure: true" . --include="*.yaml"

# Cloud registries without Workload Identity
grep -rn "ecr\.\|\.gcr\.io\|\.azurecr\.io" . --include="*.yaml" -B5 | grep -v "provider:"

# OCIRepository without Cosign verification
grep -rn "kind: OCIRepository" . --include="*.yaml" -A20 | grep -v "verify:"

# cluster-admin bindings
grep -rn "cluster-admin" . --include="*.yaml"

# Image automation pushing to main
grep -rn "kind: ImageUpdateAutomation" . --include="*.yaml" -A20 | grep "branch: main\|branch: master"
```

Checklist: no plain Secrets in Git, SOPS/ESO in use, Workload Identity for cloud registries, Cosign on OCIRepository, per-tenant `serviceAccountName`, image automation pushes to staging branch not main.

Treat credential matches as candidates. Determine whether each is a literal, a reference or encrypted data locally; report only the file, key and line number with the value redacted. Never copy matching credential values into tool output or the report.

---

### Phase 6 — Report

Produce a markdown report:

1. **Summary** — repo pattern, Flux API versions detected, resource counts, `gotk-sync.yaml` present (flag if yes)
2. **Directory structure** — tree of key directories
3. **Validation results** — YAML syntax, kustomize build, schema validation
4. **API compliance** — deprecated versions found with replacements
5. **Best practices** — per-category pass/fail/warning
6. **Security** — per-category findings

**Recommendations** grouped by severity:

**Critical** (must fix before production)
- Plain secrets in Git
- Deprecated API versions that will stop working on next Flux upgrade

**Warning** (should fix)
- Missing `prune: true` on Kustomizations
- HelmRelease using legacy remediation strategy
- Missing `reconcile.fluxcd.io/watch` label on `valuesFrom` ConfigMaps
- Static registry credentials where Workload Identity is available

**Info** (improvement opportunities)
- Migrate from `flux bootstrap` to Flux Operator
- Enable drift detection on HelmReleases
- Add Cosign verification to OCIRepository sources
