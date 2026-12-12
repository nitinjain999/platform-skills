---
name: kyverno
description: "Write, test, audit, debug and migrate CEL-based Kyverno admission policies. Use when asked to write a Kyverno policy, test a ValidatingPolicy, find why a policy does not block or mutate, read PolicyReport violations, or migrate a ClusterPolicy. Not for Rego or Conftest: use opa for that."
argument-hint: "[generate|test|audit|debug|migrate] [policy description or file path]"
title: "Kyverno Command"
sidebar_label: "kyverno"
custom_edit_url: null
---

Write, test, audit, debug, and migrate Kyverno policies using the new CEL-based policy types.

When this skill loads from a plain-language request instead of the typed command, treat that request as the input: pick the mode it implies and ask only for what it leaves out. However the skill was started, ask before each step that commits, pushes, posts to a pull request or issue, deletes something, or changes a cluster, a host, a cloud account or agent settings.

If a step in this skill proves wrong or out of date (a removed flag, a renamed field, a broken link, a case it does not cover), say so, carry on with the corrected step, and offer once to report it. Draft an issue for `nitinjain999/platform-skills` titled `[<this skill>] <what is wrong>` with the step as written, what happened, what worked instead and the plugin version if known, and leave out every name, path, account ID, hostname and secret from the user's project. Show the draft and say that the issue is public and is posted from the user's own GitHub account. Create it with `gh issue create --repo nitinjain999/platform-skills` only after the user says yes; otherwise give them the draft and https://github.com/nitinjain999/platform-skills/issues/new/choose to file it themselves.

All new policies use `apiVersion: policies.kyverno.io/v1`. Legacy `ClusterPolicy` (`kyverno.io/v1`) was deprecated in v1.17, and Kyverno v1.20 no longer executes it: the objects stay readable but nothing acts on them, so migrate before upgrading to v1.20.

---

## Interactive Wizard (fires when no arguments are provided)

When invoked with no arguments, ask before proceeding:

**Q1 — Mode?**
```
What do you need?
  1. generate — write a new production-ready Kyverno policy
  2. test     — write kyverno-test.yaml fixtures and run kyverno-cli
  3. audit    — analyse PolicyReport data from a running cluster
  4. debug    — diagnose why a policy is not behaving as expected
  5. migrate  — convert a legacy ClusterPolicy or PodSecurityPolicy, or clean up legacy policies on Kyverno 1.20

  Score a cluster or manifests against NSA/CIS/SOC2 before choosing policies → /platform-skills:kubescape
  No Kyverno and none planned (Kubernetes ≥ 1.30): Kubescape's ready-made CEL
  ValidatingAdmissionPolicies → /platform-skills:kubescape vap

Enter 1–5 or mode name:
```

**Q2 — Context** (after mode selected, one at a time):
- **generate**: `Describe the policy — what should it validate, mutate, or enforce? (e.g. "require app.kubernetes.io/team label on all Deployments"):`
- **test**: `Paste or describe the policy to test:`
- **audit**: `Paste the PolicyReport JSON or run: kubectl get policyreport -A -o json | jq '[.items[].results[] | select(.result == "fail")]'`
- **debug**: `Describe the symptom — is the policy not blocking, not mutating, or not appearing in PolicyReport?`
- **migrate**: `Paste the existing ClusterPolicy or PodSecurityPolicy YAML to migrate:`

Then proceed into the relevant mode below.

---

## Mode: generate

Write a production-ready Kyverno policy from a description.

Steps:
1. Ask for: policy type (ValidatingPolicy / MutatingPolicy / GeneratingPolicy / ImageValidatingPolicy), target resource kinds, whether cluster-wide or namespace-scoped, and whether to start in Audit or Deny mode
2. Start in `validationActions: [Audit]` unless the user explicitly requests Deny — blocking admission with an untested policy is high blast radius
3. Generate the policy with:
   - `apiVersion: policies.kyverno.io/v1`
   - `annotations` block: `policies.kyverno.io/title`, `category`, `severity`, `description`
   - `matchConstraints.resourceRules` targeting only the required kinds and operations
   - `matchConditions` to exclude system namespaces (`kube-system`, `kube-public`, and platform tooling namespaces) — this replaces the old `exclude` block
   - For `ValidatingPolicy`: `validations` with CEL boolean expressions; use `messageExpression` for dynamic messages that include the resource name
   - For `MutatingPolicy`: `mutations` with `patchType: ApplyConfiguration` (prefer for adds/merges) or `patchType: JSONPatch` (for precise path operations); use `jsonpatch.escapeKey()` for special characters in paths
   - For `GeneratingPolicy`: `variables` with `dyn()` for inline resource definitions; `generate` with `generator.Apply(namespace, [resources])`; set `evaluation.synchronize.enabled: true`
   - For `ImageValidatingPolicy`: `matchImageReferences` with glob or CEL; `attestors` with cosign keyless or key-based; `validations` using `verifyImageSignatures()` CEL function
4. Show the kyverno-cli command to dry-run: `kyverno apply <policy.yaml> --resource <manifest.yaml> --detailed-results`

Reference: `references/kyverno.md` → ValidatingPolicy, MutatingPolicy, GeneratingPolicy, ImageValidatingPolicy

## Mode: test

Write a `kyverno-test.yaml` manifest and companion resource fixtures.

Steps:
1. Read the policy — identify: kind, `matchConstraints` resource rules, `matchConditions`, and what each validation expression approves vs denies
2. For each validation, create:
   - A **passing resource** — a manifest that satisfies the CEL expression (result: pass)
   - A **failing resource** — a manifest that violates the CEL expression (result: fail)
   - If `matchConditions` exclude a namespace, a **resource in an excluded namespace** (result: skip)
3. Build `kyverno-test.yaml`:
   ```yaml
   name: <policy-name>-test
   policies:
     - <policy-file>.yaml
   resources:
     - resources/<passing-manifest>.yaml
     - resources/<failing-manifest>.yaml
   results:
     - policy: <policy-name>
       rule: <validation-name-or-autogen>
       resource: <passing-resource-name>
       kind: <Kind>
       result: pass
     - policy: <policy-name>
       rule: <validation-name-or-autogen>
       resource: <failing-resource-name>
       kind: <Kind>
       result: fail
   ```
4. Run: `kyverno test .` — all results must match
5. Note: CEL `resource.Get()` / `resource.List()` (used in GeneratingPolicy) are not available in CLI tests — those require cluster-side testing

Reference: `references/kyverno.md` → kyverno-cli Testing

## Mode: audit

Analyse PolicyReport data from a running cluster and produce an actionable violation summary.

Steps:
1. Collect violation data:
   ```bash
   kubectl get policyreport -A -o json \
     | jq '[.items[].results[] | select(.result == "fail")]'
   kubectl get clusterpolicyreport -o json \
     | jq '[.items[].results[] | select(.result == "fail")]'
   ```
2. Group violations by policy (highest severity first), then by resource kind — identify highest-volume policies first
3. For each violated policy:
   - State the policy name, severity, and current `validationActions`
   - List affected resources (namespace/name)
   - Assess fix effort: update the resource manifest, or use PolicyException for a legitimate carve-out?
4. Recommend remediation order: fix high-severity violations first; PolicyException is a last resort requiring documented justification
5. Show the promote command for each zero-violation policy:
   ```bash
   kubectl patch validatingpolicy <name> \
     --type merge \
     -p '{"spec":{"validationActions":["Deny"]}}'
   ```
6. Flag any policy in `[Deny]` mode with active PolicyReport violations — indicates a suppressed PolicyException that needs review

Reference: `references/kyverno.md` → Audit → Enforce Promotion, PolicyReport

## Mode: debug

Diagnose why a Kyverno policy is not behaving as expected.

Steps:
1. Collect:
   - Policy YAML: `kubectl get validatingpolicy <name> -o yaml`
   - Resource YAML: `kubectl get <kind> <name> -n <ns> -o yaml`
   - Admission events: `kubectl describe <kind> <name> -n <ns>`
   - Kyverno admission controller logs: `kubectl logs -n kyverno -l app.kubernetes.io/component=admission-controller --tail=100`
   - Background controller logs (for GeneratingPolicy/MutatingPolicy existing): `kubectl logs -n kyverno -l app.kubernetes.io/component=background-controller --tail=100`
   - PolicyReport: `kubectl get policyreport -n <ns> -o yaml`
2. Check in order:
   - **Webhook not registered**: `kubectl get validatingwebhookconfigurations` — if missing, Kyverno is not running or failed to register
   - **matchConstraints not covering the resource**: compare `spec.matchConstraints.resourceRules` kinds, apiGroups, and operations against the actual resource
   - **matchConditions filtering out the resource**: evaluate each `matchConditions` expression against the resource manually with `kyverno apply`
   - **validationActions is [Audit] not [Deny]**: policy reports violation but doesn't block — check PolicyReport, not admission events
   - **background scan not yet run**: existing resources may not appear in PolicyReport until next background scan (default interval 1h); check `evaluation.background.enabled: true`
   - **MutatingPolicy mutateExisting not set**: existing resources are not patched — set `evaluation.mutateExisting.enabled: true`
   - **CEL expression syntax error**: look for CEL evaluation error in admission events; test the expression with `kyverno apply` CLI
   - **PolicyException suppressing**: `kubectl get policyexception -A` — check if an exception covers this resource and policy
3. State the most likely root cause with the exact field to change
4. Show the corrected policy section and the command: `kyverno apply <policy.yaml> --resource <manifest.yaml> --detailed-results`

**Corner cases by platform** (Kyverno documentation: platform notes and troubleshooting). Each fix changes the Kyverno install, so propose the values change and let the user roll it out.

| What you see | Why | How to check | What to do |
|---|---|---|---|
| GKE private cluster: timeouts or a broken cluster right after Kyverno is installed | The control plane cannot reach the nodes on the Kyverno webhook port, TCP 9443 by default | Look for a firewall rule that lets the control plane reach the nodes on 9443 | Add that firewall rule (GKE private cluster documentation) |
| EKS with a custom CNI such as Calico: resources a policy should block are admitted | The API server cannot reach the webhook, because control plane nodes cannot use the custom CNI | `kubectl get daemonset -n kube-system` shows which CNI runs | Set `admissionController.hostNetwork: true` in the chart values (a top-level `hostNetwork` key is ignored) |
| EKS with the VPC CNI: `failed calling webhook` with `context deadline exceeded` when creating Pods | An outdated VPC CNI, or your own security group blocking control plane traffic to the nodes | Look for an inbound rule on port 9443 from the cluster security group in the worker-node security group | Upgrade the VPC CNI, add the inbound rule |
| AKS: the Kyverno webhook configuration keeps disappearing | The AKS Admission Enforcer removes webhooks that can affect system namespaces, and Kyverno registers them again | `kubectl get validatingwebhookconfigurations`, twice, a minute apart | Set Helm `config.webhookAnnotations` to include `"admissions.enforcer/disabled": true` |
| AKS: stopping the cluster fails with `Failed to stop the Kubernetes service` and names `protect-generation-labels.kyverno.svc` (chart 3.9.2 and later) | AKS refuses stop and start while a webhook has `failurePolicy: Fail` with wildcards in both `apiGroups` and `resources` | `kubectl get validatingwebhookconfigurations kyverno-resource-validating-webhook-cfg -o jsonpath='{range .webhooks[?(@.name=="protect-generation-labels.kyverno.svc")]}{.name}{": failurePolicy="}{.failurePolicy}{"\n"}{end}'` | Set `features.protectGenerationLabels.enabled: false` for the maintenance, then back to `true` |
| A MutatingPolicy for existing resources, or a GeneratingPolicy, is rejected at creation for missing permissions | The background controller ships with minimal RBAC, and Kyverno checks its permissions when such a policy is created | `kubectl auth can-i create <resource> --as system:serviceaccount:kyverno:kyverno-background-controller` | Grant the background controller the missing verbs (Kyverno documentation: customizing permissions) |

Reference: `references/kyverno.md` → Troubleshooting

## Mode: migrate

Migrate from legacy `ClusterPolicy` (`kyverno.io/v1`) or PodSecurityPolicy to the new policy types.

### From legacy ClusterPolicy

Map each rule type to the new kind:

| Legacy rule type | New kind |
|---|---|
| `validate` rule | `ValidatingPolicy` |
| `mutate` rule | `MutatingPolicy` |
| `generate` rule | `GeneratingPolicy` |
| `verifyImages` rule | `ImageValidatingPolicy` |

Key syntax changes:
- `spec.rules[].match.any[].resources` → `spec.matchConstraints.resourceRules[]`
- `spec.rules[].exclude` → `spec.matchConditions` with CEL negation
- `validate.pattern` (JMESPath anchors) → `validations[].expression` (CEL boolean)
- `validate.deny.conditions` → `validations[].expression` with inverted CEL
- `mutate.patchStrategicMerge` → `mutations[].patchType: ApplyConfiguration` with `Object{...}` CEL
- `mutate.patchesJSON6902` → `mutations[].patchType: JSONPatch` with `[JSONPatch{...}]` CEL
- `generate.data` / `generate.clone` → `generate[].expression` using `generator.Apply()` and `resource.Get()`
- `verifyImages[].attestors` → `attestors[]` + `validations[].expression` using `verifyImageSignatures()`
- `validationFailureAction: Enforce` → `validationActions: [Deny]`
- `validationFailureAction: Audit` → `validationActions: [Audit]`

Migration workflow:
1. Write the new-style policy in `[Audit]` mode
2. Deploy alongside the existing ClusterPolicy — both run side by side on Kyverno v1.19 and earlier (v1.20 no longer executes legacy policies, so finish this before that upgrade)
3. Verify PolicyReport shows identical violations from the new policy
4. Switch new policy to `[Deny]`
5. Remove the legacy ClusterPolicy

### Legacy policies on a Kyverno 1.20 cluster

Kyverno 1.20 still serves the five legacy `kyverno.io` kinds (`ClusterPolicy`, `Policy`, `CleanupPolicy`, `ClusterCleanupPolicy`, `PolicyException`) for read, list, export and delete, but it no longer executes them and rejects new writes to them. A cluster that still holds them has rules that block nothing. Use this path when the cluster already runs 1.20, or before an upgrade to it.

1. Inventory the legacy objects. Both commands only read:
   ```bash
   kubectl get clusterpolicies.kyverno.io,clustercleanuppolicies.kyverno.io
   kubectl get policies.kyverno.io,cleanuppolicies.kyverno.io,policyexceptions.kyverno.io -A
   ```
   With the Kyverno CLI v1.20, `kyverno check-legacy-policies --kubeconfig <kubeconfig-path> --context <context-name>` runs the same check as the chart's upgrade hook. It exits non-zero for a finding and for a failed check alike (kubeconfig, RBAC, timeout): only the message `found <n> legacy policy resource(s)` is a finding.
2. Export every legacy object before touching it, one file per kind:
   ```bash
   kubectl get clusterpolicies.kyverno.io -o yaml > legacy-clusterpolicies.yaml
   kubectl get policies.kyverno.io -A -o yaml > legacy-policies.yaml
   ```
   The exports are the input for the conversion and the record of what used to be enforced.
3. Convert each rule with the mapping in "From legacy ClusterPolicy". The side-by-side PolicyReport comparison of that workflow is not possible on 1.20, because a legacy policy produces no results there. Compare offline instead: run `kyverno apply <new-policy.yaml> --resource <manifest.yaml> --detailed-results` on one manifest the old rule allowed and one it denied.
4. Deploy the new policies in `[Audit]`, read the PolicyReport, then switch to `[Deny]`.
5. Delete the legacy objects last. Show the `kubectl delete` commands and let the user run them: the objects are the only record in the cluster of the old rules, and 1.20 does not accept them back.

Two things to expect:
- PolicyReport results from legacy policies disappear after the upgrade. On start, 1.20 drops them and deletes a report left with no results. That is expected, not data loss.
- A `helm upgrade` or Flux `HelmRelease` upgrade to 1.20 stops while legacy objects exist. The chart value `upgrade.acknowledgeLegacyPoliciesNotEnforced: true` lets it through and does not restore enforcement. Plain `helm template` output and the release `install.yaml` have no such gate, so run step 1 before those.

Reference: `references/kyverno.md` → Legacy policies on Kyverno 1.20

### From PodSecurityPolicy

Map each PSP field to a `ValidatingPolicy`:

| PSP field | ValidatingPolicy CEL expression |
|---|---|
| `privileged: false` | `object.spec.containers.all(c, !has(c.securityContext) \|\| !c.securityContext.?privileged.orValue(false))` |
| `hostNetwork: false` | `!has(object.spec.hostNetwork) \|\| object.spec.hostNetwork == false` |
| `runAsNonRoot: true` | `object.spec.containers.all(c, has(c.securityContext) && c.securityContext.runAsNonRoot == true)` |
| `readOnlyRootFilesystem: true` | `object.spec.containers.all(c, has(c.securityContext) && c.securityContext.readOnlyRootFilesystem == true)` |

Deploy all new policies in `[Audit]` mode first, fix workloads, then switch to `[Deny]` before removing PSPs.

Reference: `references/kyverno.md` → Common Policy Patterns
