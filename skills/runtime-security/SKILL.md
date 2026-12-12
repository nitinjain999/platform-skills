---
name: runtime-security
description: "Detect threats inside running containers at the syscall level with Falco: install, write rules, route alerts. Use when asked to set up runtime threat detection, write a Falco rule, send Falco alerts to Slack, or debug a Falco rule that is not firing."
argument-hint: "[install|rules|alerts|debug|harden] [description or symptom]"
title: "Runtime Security Command"
sidebar_label: "runtime-security"
custom_edit_url: null
---

Detect and respond to threats inside running containers using Falco.

When this skill loads from a plain-language request instead of the typed command, treat that request as the input: pick the mode it implies and ask only for what it leaves out. However the skill was started, ask before each step that commits, pushes, posts to a pull request or issue, deletes something, or changes a cluster, a host, a cloud account or agent settings.

If a step in this skill proves wrong or out of date (a removed flag, a renamed field, a broken link, a case it does not cover), say so, carry on with the corrected step, and offer once to report it. Draft an issue for `nitinjain999/platform-skills` titled `[<this skill>] <what is wrong>` with the step as written, what happened, what worked instead and the plugin version if known, and leave out every name, path, account ID, hostname and secret from the user's project. Show the draft and say that the issue is public and is posted from the user's own GitHub account. Create it with `gh issue create --repo nitinjain999/platform-skills` only after the user says yes; otherwise give them the draft and https://github.com/nitinjain999/platform-skills/issues/new/choose to file it themselves.

---

## Interactive Wizard (fires when no arguments are provided)

When invoked with no arguments, ask before proceeding:

**Q1 — Mode?**
```
What do you need?
  1. install  — deploy Falco on Kubernetes (EKS or GKE) with eBPF driver
  2. rules    — write and test a custom Falco rule
  3. alerts   — configure Falcosidekick to route alerts (Slack, webhook, etc.)
  4. debug    — diagnose why a Falco rule is not firing
  5. harden   — map runtime Falco alerts to Kyverno admission policies

  Alerts on behaviour a container never showed while learning (profile-based,
  no rule writing), or Kubescape already runs → /platform-skills:kubescape-operator runtime

Enter 1–5 or mode name:
```

Before `install`, check for another eBPF agent: `kubectl get ds -A | grep -iE 'node-agent|tetragon'`. Kubescape's node-agent with `runtimeDetection` overlaps with Falco on the same nodes; pick one per node pool, or disable Kubescape's `runtimeDetection` and keep its posture and CVE capabilities.

**Q2 — Context** (after mode selected, one at a time):
- **install**: `Which cloud platform? EKS / GKE / other (specify node OS if known):`
- **rules**: `Describe the behaviour to detect (e.g. "shell spawned in a container", "unexpected outbound connection"):`
- **alerts**: `Which output destination? Slack / webhook / PagerDuty / other:`
- **debug**: `Describe the symptom — which rule is not firing, and what event should trigger it?`
- **harden**: `Which Falco alert or rule output should block re-admission? (paste the alert or rule name):`

Then proceed into the relevant mode below.

---

## Where the scripts come from

Steps that copy or run a script from the platform-skills repository use `$PLATFORM_SKILLS_HOME`. Set it once, before the first such step:

- If `${CLAUDE_PLUGIN_ROOT}/examples` exists (the full plugin from the platform-skills marketplace), use `${CLAUDE_PLUGIN_ROOT}`.
- Otherwise, if this skill's own directory holds an `examples/` folder (an Agent Skills install rendered by `scripts/render-skills.sh`), use this skill's directory.
- Otherwise (a plugin-directory edition, which ships no scripts), ask the user for the path of their local clone of https://github.com/nitinjain999/platform-skills, checked out at the tag for this plugin's version, and use that. If they have no clone, stop and ask them to make one. Never download a script yourself.

## Mode: install

Deploy Falco on Kubernetes (EKS or GKE) using the eBPF driver via Helm.

Prerequisites:
- Helm 3.x
- `kubectl` access to the target cluster
- Node OS: Amazon Linux 2/2023 (EKS) or Container-Optimized OS (GKE) — both support eBPF

Steps:
1. Add the Falco Helm repository:
   ```bash
   helm repo add falcosecurity https://falcosecurity.github.io/charts
   helm repo update
   ```
2. Show the current context (`kubectl config current-context`) and ask before installing. Install Falco with eBPF driver (never kernel module on managed K8s):
   ```bash
   helm install falco falcosecurity/falco \
     --namespace falco \
     --create-namespace \
     --version 8.0.5 \
     -f "$PLATFORM_SKILLS_HOME/examples/runtime-security/falco-values.yaml"
   ```
   Chart 8.0.5 installs Falco 0.43.1. Falco 0.44 dropped gRPC output, so newer charts (9.1.0 and 9.2.2 checked) reject the `falco.grpc` and `falco.grpc_output` keys that `falco-values.yaml` sets; read the chart's `BREAKING-CHANGES.md` before raising the version.
3. Verify DaemonSet is running on all nodes:
   ```bash
   kubectl rollout status daemonset/falco -n falco
   kubectl get pods -n falco -o wide
   ```
4. Confirm Falco is receiving events:
   ```bash
   kubectl logs -n falco -l app.kubernetes.io/name=falco --tail=20
   ```
   Expected: lines like `Notice A shell was spawned...` (from the default ruleset test events)

EKS-specific note: if using Bottlerocket nodes, set `driver.kind: modern_ebpf` in Helm values — Bottlerocket does not ship kernel headers for the classic eBPF probe.

GKE-specific note: COS nodes require `driver.kind: modern_ebpf`. GKE Autopilot does not support Falco (no DaemonSet scheduling).

## Mode: rules

Write and test custom Falco rules.

Steps:
1. Explain the rule structure:
   ```yaml
   - rule: Shell spawned in container
     desc: A shell was spawned inside a container — potential interactive intrusion
     condition: >
       spawned_process
       and container
       and shell_procs
       and not container.image.repository in (allowed_shell_images)
     output: >
       Shell spawned in container
       (user=%user.name user_id=%user.uid
        container=%container.name image=%container.image.repository
        shell=%proc.name parent=%proc.pname cmdline=%proc.cmdline)
     priority: WARNING
     tags: [container, shell, mitre_execution]
   ```
2. Key condition fields:
   - `spawned_process` — a new process was exec'd
   - `container` — event is inside a container (not on the host)
   - `proc.name` — process name
   - `container.image.repository` — image name without tag
   - `fd.net` — network file descriptor (for connection events)
3. Test with falco-event-generator. It starts a pod that triggers Falco alerts on purpose, so tell whoever watches alerts first, and run it only after the user says yes (or print it for them to run):
   ```bash
   kubectl run event-generator \
     --image=falcosecurity/event-generator:0.13.0 \
     --restart=Never \
     --rm -it -- run syscall
   ```
   Then check logs: `kubectl logs -n falco -l app.kubernetes.io/name=falco | grep WARNING`
4. Load custom rules via Helm values:
   ```yaml
   customRules:
     custom-rules.yaml: |-
       - rule: Shell spawned in container
         ...
   ```

## Mode: alerts

Configure Falcosidekick to route Falco alerts to Slack, webhooks, or other outputs.

Steps:
1. Ask before upgrading the release, then install Falcosidekick alongside Falco:
   ```bash
   helm upgrade --install falco falcosecurity/falco \
     --namespace falco \
     --create-namespace \
     --version 8.0.5 \
     --set falcosidekick.enabled=true \
     --set falcosidekick.webui.enabled=true \
     -f "$PLATFORM_SKILLS_HOME/examples/runtime-security/falco-values.yaml" \
     -f "$PLATFORM_SKILLS_HOME/examples/runtime-security/falcosidekick-values.yaml"
   ```
2. Configure Slack output in Falcosidekick values:
   ```yaml
   falcosidekick:
     config:
       slack:
         webhookurl: "https://hooks.slack.com/services/<token>"
         minimumpriority: warning
         messageformat: >
           Alert: *{{ .Rule }}* (Priority: {{ .Priority }})
           Container: `{{ index .OutputFields "container.name" }}`
           Image: `{{ index .OutputFields "container.image.repository" }}`
   ```
3. Verify alerts are routing:
   ```bash
   kubectl port-forward -n falco svc/falco-falcosidekick-ui 2802:2802
   # Open http://localhost:2802 — events appear in the UI
   ```
4. Deduplication: set `slack.minimumpriority: warning` to suppress DEBUG/INFO noise

## Mode: debug

If you need deeper context on any Falco component, load `references/runtime-security.md`.

Diagnose why a Falco rule is not firing.

Checklist (work through in order):
1. **Is Falco running?**
   ```bash
   kubectl get pods -n falco -o wide
   kubectl logs -n falco -l app.kubernetes.io/name=falco | tail -20
   ```
2. **Is the rule loaded?**
   ```bash
   kubectl logs -n falco -l app.kubernetes.io/name=falco | grep -i "Loading rules"
   kubectl exec -n falco daemonset/falco -- cat /etc/falco/rules.d/custom-rules.yaml 2>/dev/null \
     || kubectl exec -n falco daemonset/falco -- ls /etc/falco/
   ```
3. **Is the condition correct?** Test the event type:
   ```bash
   kubectl exec -n falco daemonset/falco -- falco --validate /etc/falco/rules.d/custom-rules.yaml
   ```
4. **Is the event being generated?** Use event-generator for syscall rules. It fires alerts on purpose: warn the alert watchers and ask first, as in rules step 3:
   ```bash
   kubectl run test --image=falcosecurity/event-generator:0.13.0 --restart=Never --rm -it -- run syscall
   ```
5. **Is the priority too low?** If `falcosidekick.config.slack.minimumpriority: error`, rules with `priority: WARNING` are silently dropped. Adjust priority or threshold.
6. **Is there a macro override?** Check if a built-in macro like `never_true` is shadowing your condition:
   ```bash
   kubectl exec -n falco daemonset/falco -- cat /etc/falco/falco_rules.yaml | grep -A3 "macro: <macro name>"
   kubectl exec -n falco daemonset/falco -- ls /etc/falco/rules.d/
   ```

## Mode: harden

Map Falco runtime alerts to Kyverno admission policies to prevent redeployment of flagged workloads.

Steps:
1. Explain the bridge pattern: Falco detects a runtime violation → alert metadata is added as a label/annotation to the offending Pod or Deployment → Kyverno admission policy blocks future admission of workloads with that label
2. Ask before labelling, then label the offending workload (from an alert webhook handler or manual response):
   ```bash
   kubectl label deployment <name> -n <namespace> \
     security.platform/falco-alert=critical
   ```
3. Ask before applying, then apply the Kyverno policy to block re-admission:
   ```yaml
   apiVersion: policies.kyverno.io/v1
   kind: ValidatingPolicy
   metadata:
     name: block-falco-flagged-workloads
   spec:
     validationActions: [Deny]
     matchConstraints:
       resourceRules:
       - apiGroups: ["apps"]
         apiVersions: ["v1"]
         operations: ["CREATE", "UPDATE"]
         resources: ["deployments"]
     validations:
     - expression: >
         !has(object.metadata.labels) ||
         !('security.platform/falco-alert' in object.metadata.labels) ||
         object.metadata.labels['security.platform/falco-alert'] != 'critical'
       message: "Deployment is flagged by a Falco critical alert and cannot be re-admitted. Remove the flag after remediation."
   ```
4. > **Important:** Kyverno blocks new pod admissions only — it does not terminate existing running pods that violate the policy. After applying the policy, find the flagged pods; print the deletes for the user, or run each one only after a yes:
   > ```bash
   > # Find pods matching the label that triggered the alert
   > kubectl get pods -n <namespace> -l <label-key>=<label-value>
   > # Terminate with grace period to allow in-flight requests to drain
   > kubectl delete pod <name> -n <namespace> --grace-period=30
   > ```

5. Remediation workflow: fix the workload → remove the label → re-admit

**Recovery:** If a Kyverno policy blocks a legitimate workload, remove the triggering label (after a yes):
```bash
kubectl label deployment <name> -n <namespace> security.platform/falco-alert-
```
The workload will be re-admitted on next rollout. Fix the underlying security issue, then re-apply the label to re-admit under policy enforcement.

## Corner cases

Situations where the normal path gives a wrong or confusing result. Examples: `references/runtime-security.md` → Tuning a noisy default rule.

| What you see | Why | How to check | What to do |
|---|---|---|---|
| A default rule is too noisy for one workload | Copying the whole rule into the custom file forks it from later upstream changes | The rule name in the alert, for example `Terminal shell in container` | In the custom rules file state only the difference: the rule name, the extra condition and an `override` section with `condition: append` |
| An override in the custom rules file does not take effect | Order matters: the file with the override must load after the default rules file `/etc/falco/falco_rules.yaml` | The order of the files in the `Loading rules` log lines (debug step 2); it is set by `rules_files` in `falco.yaml`, in the chart by `falco.rules_files` | List the custom file (`/etc/falco/rules.d/custom-rules.yaml`) after the default file |
| An older snippet uses `append: true`, or re-enables a rule with a bare `enabled: true` | Both are deprecated in favour of `override`. Falco 0.37.0 and later warns on `enabled: true` used as an override, and the `append` key is to be removed in Falco 1.0.0 | Warnings in the Falco log at start | Write `override:` with `condition: append`, or `enabled: replace`. A rule's `priority` and `enabled` can be replaced but not appended |
| A rule keeps firing, or stays silent, whatever the rules files say | Since Falco 0.38.0 the `rules` section of `falco.yaml` enables and disables rules by name pattern or tag, in order, regardless of `enabled` in the files or any override | `kubectl exec -n falco daemonset/falco -- cat /etc/falco/falco.yaml` and read the `rules:` entries | Use that section to switch a rule off on one cluster; remove a stale entry when a rule should fire again |
| The chart is raised from 8.0.5 to 9.x and the values are rejected or the driver is not supported | Falco 0.44.0, shipped from chart 9.0.0, dropped the legacy eBPF probe (`driver.kind=ebpf`), the gVisor engine and the gRPC output and server | `helm get values falco -n falco` shows `kind: ebpf` or `grpc` keys | Move to `driver.kind=modern_ebpf` and an HTTP output first. Keep `--version 8.0.5` until the values file is migrated |

---

After completing this task, offer to log errors and learnings with `/platform-skills:self-improve log`, and run it only after the user says yes.
