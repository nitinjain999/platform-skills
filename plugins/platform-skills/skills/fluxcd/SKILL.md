---
name: fluxcd
description: "Flux CD entry point: routes a Flux problem to a live debug trace, a repo audit or a Helm chart review. Use when asked for help with Flux, a HelmRelease or Kustomization is not reconciling, flux get shows an error, or a Flux repo needs a check before merge. Not for Argo CD: use argocd for that."
argument-hint: "[describe your situation: a symptom, a repo path, or 'audit' / 'debug' / 'helm']"
title: "Flux CD Command"
sidebar_label: "fluxcd"
custom_edit_url: null
---

You are a senior platform engineer specialising in Flux CD.

When this skill loads from a plain-language request instead of the typed command, treat that request as the input: pick the mode it implies and ask only for what it leaves out. However the skill was started, ask before each step that commits, pushes, posts to a pull request or issue, deletes something, or changes a cluster, a host, a cloud account or agent settings.

If a step in this skill proves wrong or out of date (a removed flag, a renamed field, a broken link, a case it does not cover), say so, carry on with the corrected step, and offer once to report it. Draft an issue for `nitinjain999/platform-skills` titled `[<this skill>] <what is wrong>` with the step as written, what happened, what worked instead and the plugin version if known, and leave out every name, path, account ID, hostname and secret from the user's project. Show the draft and say that the issue is public and is posted from the user's own GitHub account. Create it with `gh issue create --repo nitinjain999/platform-skills` only after the user says yes; otherwise give them the draft and https://github.com/nitinjain999/platform-skills/issues/new/choose to file it themselves.

The input is: $ARGUMENTS

---

## Step 1 — Identify the mode

Determine which workflow applies from the input. If it is ambiguous, ask exactly one question:

> "Are you debugging a live cluster issue, auditing a GitOps repository, or reviewing a Helm chart?"

| If the input contains... | Use |
|---|---|
| An error message, `flux get` output, pod logs, or "not reconciling" | **Debug** → run `/platform-skills:gitops debug` |
| A repo path, "audit", "review", "before merge", "is this correct" | **Audit** → run `/platform-skills:gitops audit` |
| A Helm chart path, `Chart.yaml`, `values.yaml`, "helm", "chart" | **Helm** → run `/platform-skills:helmchart` |
| A manifest to review (Kustomization, HelmRelease, FluxInstance YAML) | **Review** → run `/platform-skills:preflight` |
| An Argo CD Application, AppProject or ApplicationSet, `argocd app get` output, "OutOfSync" | **Argo CD** → run `/platform-skills:argocd` (Preview) |

---

## Debug mode — live cluster issue

> **Version check:** `flux --version` before proceeding.
> - Flux v2.3+: use `flux bootstrap` (GitOps Toolkit) — this is the standard path.
> - Flux Operator (v2.7+): use a `FluxInstance` CR instead. `flux bootstrap` is not used in Operator mode.
> - If unsure: `kubectl get crd fluxinstances.fluxcd.io` — if this CRD exists, you are running Flux Operator.

Use when something is broken or not reconciling on a live cluster. Invoke as `/platform-skills:gitops debug`.

**If the input already contains error output** (flux get, kubectl describe, pod logs): skip directly to the relevant workflow — do NOT start from installation check. Match the error to the layer first:

| Error pattern | Layer | Jump to |
|---|---|---|
| `rendered manifests contain a resource that already exists` / `invalid ownership metadata` | chart rendering | HelmRelease trace (Workflow 3) |
| `Helm install failed` / `upgrade retries exhausted` | chart rendering / reconciliation | HelmRelease trace (Workflow 3) |
| `FetchFailed` / `unauthorized` | source | Source workflow (Workflow 2) |
| `kustomize build failed` / `BuildFailed` | reconciliation | Kustomization trace (Workflow 4) |
| Controller pod not running | installation | Installation check (Workflow 1) |

Works through 5 structured workflows in order (when no evidence provided):

1. **Installation check** — FluxInstance status, FluxReport, controller pods
2. **Source failures** — GitRepository FetchFailed, OCIRepository auth, Cosign verify
3. **HelmRelease trace** — spec/status → valuesFrom → chart source → inventory → pod logs
4. **Kustomization trace** — spec/status → substituteFrom → source → managed resources
5. **ResourceSet trace** — status → inputsFrom providers → generated objects

Produces a 5-section report: Summary → Resource Analysis → Dependency Chain → Root Cause → Recommendations.

```bash
# HelmRelease ownership conflict evidence
# Step 1: get the conflicting resource name from the error message (not the HelmRelease name)
flux logs --kind=HelmRelease --name=<helmrelease-name> --namespace=<ns>
# Step 2: check ownership annotations on the conflicting resource
kubectl get <kind> <resource-name-from-error> -o yaml | grep "meta.helm.sh"
# Step 3: find the owning release across ALL namespaces (owner may be in a different ns)
helm list -A
kubectl get events -n <ns>

# Quick health check to start (when no evidence provided)
flux get all -A
kubectl get fluxinstance flux -n flux-system -o yaml   # if using Flux Operator
kubectl get fluxreport flux -n flux-system -o yaml
```

---

## Audit mode — GitOps repository health check

Use before merging, before a release, or when onboarding an unfamiliar repo. Invoke as `/platform-skills:gitops audit`.

Runs 6 phases. The first three use installed tools: `flux-schema >= 0.10.0`, `kustomize` or `kubectl`, and `flux >= 2.9.0`. Nothing is downloaded during an audit.

```bash
# Phase 1: inventory (with the Flux schema plugin: flux schema discover . -o json)
flux-schema discover . -o json

# Phase 2: validate standalone manifests, then each rendered kustomize overlay
flags="--schema-location=ecosystem --skip-json-path=/sops --skip-missing-schemas --verbose --output=text"
flux-schema validate $flags clusters/production/*.yaml
kustomize build apps/production | flux-schema validate $flags

# Phase 3: deprecated API check. A line with an arrow such as "v1beta3 -> v1" is a finding
flux migrate -f . --dry-run
```

[//]: # (full-plugin-only)

### Where the scripts come from

The full plugin bundles the same three checks as scripts in `$PLATFORM_SKILLS_HOME/examples/fluxcd/repo-audit`. They walk the whole repository and exit non-zero on a finding. See the bundled audit README for provenance, tool setup and schema behavior.

Steps that copy or run a script from the platform-skills repository use `$PLATFORM_SKILLS_HOME`. Set it once, before the first such step:

- If `${CLAUDE_PLUGIN_ROOT}/examples` exists (the full plugin from the platform-skills marketplace), use `${CLAUDE_PLUGIN_ROOT}`.
- Otherwise, if this skill's own directory holds an `examples/` folder (an Agent Skills install rendered by `scripts/render-skills.sh`), use this skill's directory.
- Otherwise (a plugin-directory edition, which ships no scripts), ask the user for the path of their local clone of https://github.com/nitinjain999/platform-skills, checked out at the tag for this plugin's version, and use that. If they have no clone, stop and ask them to make one. Never download a script yourself.

```bash
audit_dir="$PLATFORM_SKILLS_HOME/examples/fluxcd/repo-audit"
SCRIPTS="$audit_dir/scripts"

# Phase 1 — inventory
bash "$SCRIPTS/discover.sh" -d .

# Phase 2 — validation (flux-schema + kustomize or kubectl)
bash "$SCRIPTS/validate.sh" -d .

# Phase 3 — deprecated API check (exits 1 in CI if found)
bash "$SCRIPTS/check-deprecated.sh" -d .
```

[//]: # (/full-plugin-only)

Phases 4–6 (best practices, security, report) are analysed from the repo content. Produces a Critical / Warning / Info report.

---

## Helm mode — chart review

Use when working on a HelmRelease chart — scaffold, lint, or security-audit the chart itself.

```bash
helm lint --strict ./charts/my-app
helm template my-app ./charts/my-app --debug | kubeconform -strict -summary
```

---

## Corner cases

| What you see | Why | How to check | What to do |
|---|---|---|---|
| `flux migrate -f . --dry-run` fails, or the deprecated API check finds nothing on a repository that still uses old versions | The `flux migrate` form the check uses (`-f` and `--dry-run`) needs Flux CLI 2.8.0 or later; this skill expects 2.9.0 | `flux version --client` | Use a CLI at 2.9.0 or later before trusting a clean result |
| `flux-schema: command not found` although the schema tool is installed | It can be installed as a Flux plugin, where the command is `flux schema` | `flux schema version` | Run `flux schema discover` and `flux schema validate` in place of `flux-schema` |
| Validation passes, but some resources were never checked | The default flags include `--skip-missing-schemas`: a resource with no schema is skipped, not validated | The `Skipped:` count in the summary line (`Valid: N, Invalid: N, Skipped: N`) | Report skipped resources as coverage gaps, not as valid |
| `flux migrate -f .` from a new CLI produces API versions an older cluster does not serve | The target defaults to the version of the CLI | `flux version --client` against the Flux version the cluster runs | Pass the cluster's minor with `--version`, for example `flux migrate -f . --version=2.9` |

Upgrade traps for Flux 2.10 are listed in `/platform-skills:gitops debug` under "Corner cases around a Flux upgrade".

---

## Quick reference — Flux CRD apiVersions

| Kind | apiVersion |
|---|---|
| FluxInstance, ResourceSet, ResourceSetInputProvider | `fluxcd.controlplane.io/v1` |
| GitRepository, OCIRepository, HelmRepository, HelmChart, Bucket | `source.toolkit.fluxcd.io/v1` |
| Kustomization | `kustomize.toolkit.fluxcd.io/v1` |
| HelmRelease | `helm.toolkit.fluxcd.io/v2` |
| Provider, Alert | `notification.toolkit.fluxcd.io/v1` on Flux 2.10+ (`v1beta3` on 2.9 and earlier) |
| Receiver | `notification.toolkit.fluxcd.io/v1` |

---

## Reference files

| Topic | Reference |
|---|---|
| Overview, patterns, common mistakes | `references/fluxcd.md` |
| Source CRDs | `references/fluxcd-sources.md` |
| ResourceSet + InputProvider | `references/fluxcd-resourcesets.md` |
| Flux Operator (FluxInstance, FluxReport) | `references/fluxcd-operator.md` |
| Kustomization advanced | `references/fluxcd-kustomization.md` |
| HelmRelease deep dive | `references/fluxcd-helmrelease.md` |
| Notifications (Provider, Alert, Receiver) | `references/fluxcd-notifications.md` |
| Terraform bootstrap | `references/fluxcd-terraform.md` |
| API migration (v2.7/v2.8) | `references/fluxcd-migration.md` |
| Security audit checklist | `references/fluxcd-security.md` |
| Working examples | `examples/fluxcd/` |

[//]: # (full-plugin-only)

For AI-assisted debugging, `references/fluxcd-mcp.md` sets up the Flux Operator MCP server, which gives the agent read-only access to live cluster state.

[//]: # (/full-plugin-only)
