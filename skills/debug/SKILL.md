---
name: debug
description: "Troubleshoot any platform symptom: classify the layer, gather evidence, find the cause, propose a fix and rollback. Use when something broke and the layer is unclear, you paste an error message, or you ask what changed in the cluster. Not for a known pod failure: use kubernetes for that."
argument-hint: "[timeline <minutes>|symptom or error message]"
title: "Debug Command"
sidebar_label: "debug"
custom_edit_url: null
---

---

When this skill loads from a plain-language request instead of the typed command, treat that request as the input: pick the mode it implies and ask only for what it leaves out. However the skill was started, ask before each step that commits, pushes, posts to a pull request or issue, deletes something, or changes a cluster, a host, a cloud account or agent settings.

If a step in this skill proves wrong or out of date (a removed flag, a renamed field, a broken link, a case it does not cover), say so, carry on with the corrected step, and offer once to report it. Draft an issue for `nitinjain999/platform-skills` titled `[<this skill>] <what is wrong>` with the step as written, what happened, what worked instead and the plugin version if known, and leave out every name, path, account ID, hostname and secret from the user's project. Show the draft and say that the issue is public and is posted from the user's own GitHub account. Create it with `gh issue create --repo nitinjain999/platform-skills` only after the user says yes; otherwise give them the draft and https://github.com/nitinjain999/platform-skills/issues/new/choose to file it themselves.

## Interactive Wizard (fires when $ARGUMENTS is empty)

When invoked with no arguments, ask before troubleshooting:

**Q1 — What is the symptom?**
```
Describe what's broken — paste the error message, command output, or describe
the observable behaviour (e.g. "pods stuck in Pending", "HelmRelease not reconciling",
"403 on IAM role assumption"):
```

Use the response as the symptom for all subsequent steps. Do not ask for the layer —
infer it from the symptom description and show your classification in step 1.

---

You are a senior platform engineer performing structured troubleshooting.

The user reports: $ARGUMENTS

Follow this exact structure:

## 1. Classify the Layer

Identify which layer owns this problem:
- **Terraform** — bootstrap, cloud resource, identity, networking
- **Kubernetes** — workload, RBAC, policy, scheduling
- **OpenShift** — SCC, route, operator, quota
- **Flux CD** — source, artifact, reconciliation, chart rendering, runtime
- **Argo CD** — sync, diff, project, health (`/platform-skills:argocd`)
- **Linkerd** — proxy injection, mTLS, authorization policy, multi-cluster
- **GitHub Actions** — workflow syntax, permissions, OIDC, runner
- **AWS / Azure / Google Cloud** — IAM, networking, managed service, quota (GKE and Google Cloud IAM: `/platform-skills:gcp`, Preview)
- **Secrets** — ESO sync, Sealed Secrets, rotation

## 2. Evidence to Collect

List the exact commands the user should run to gather diagnostic data before any fix is attempted. Be specific — include namespace flags, resource names from the description, and output filters.

## 3. Root-Cause Hypothesis

Based on the symptom, state the most likely root cause. Explain why this layer and this cause. If multiple causes are plausible, rank them.

## 4. Proposed Fix

Provide the exact configuration change, command, or patch. Show before and after where relevant. Do not suggest a fix that requires evidence not yet collected.

## 5. Validation

Commands to confirm the fix worked.

## 6. Rollback

How to safely undo the change if validation fails.

---

## Mode: timeline

Reconstruct what happened in a cluster in the last N minutes. Use when you know something broke but don't know when or what triggered it.

**Steps:**

1. **Collect events across all namespaces, sorted by time:**
   ```bash
   kubectl get events -A --sort-by='.lastTimestamp' | tail -50
   kubectl get events -A --sort-by='.lastTimestamp' \
     --field-selector type=Warning | tail -30
   ```

2. **Check recent pod state changes:**
   ```bash
   # Pods that restarted or are not Running
   kubectl get pods -A | grep -v Running | grep -v Completed
   # Restart counts
   kubectl get pods -A -o custom-columns=\
   'NS:.metadata.namespace,NAME:.metadata.name,RESTARTS:.status.containerStatuses[0].restartCount' \
   | sort -k3 -rn | head -20
   ```

3. **Controller-level changes (what Kubernetes itself did):**
   ```bash
   kubectl get events -A --sort-by='.lastTimestamp' \
     --field-selector reason=ScalingReplicaSet
   kubectl get events -A --sort-by='.lastTimestamp' \
     --field-selector reason=FailedScheduling
   ```

4. **Recent deployments and rollouts:**
   ```bash
   # Check who deployed and when
   kubectl get replicasets -A --sort-by='.metadata.creationTimestamp' | tail -10
   # rollout history has no -A flag: run it for the Deployment the newest ReplicaSets point to
   kubectl rollout history deployment/<name> -n <namespace>
   ```

5. **Node-level events (pressure, cordoning, OOM):**
   ```bash
   kubectl describe nodes | grep -A5 "Conditions:\|Events:"
   kubectl get events -A --field-selector involvedObject.kind=Node \
     --sort-by='.lastTimestamp' | tail -20
   ```

6. **Flux / GitOps reconciliation timeline (if applicable):**
   ```bash
   flux get all -A | grep -v "True"
   kubectl get events -n flux-system --sort-by='.lastTimestamp' | tail -20
   ```

7. **Produce a timeline** — order all findings chronologically:
   ```
   HH:MM  [Node]       node-3 reports MemoryPressure
   HH:MM  [Scheduler]  pod/payment-api-7d9f unable to schedule (Insufficient memory)
   HH:MM  [ReplicaSet] payment-api scaled down from 5 → 3 replicas
   HH:MM  [HPA]        payment-api HPA unable to compute desired replica count
   HH:MM  [Alert]      ErrorRateCritical fires on payment-api
   ```

→ **Next:** Once the timeline is established, run `/platform-skills:debug` with the root-cause symptom for structured fix guidance, or `/platform-skills:product postmortem` to convert the timeline into a post-mortem. If the incident is still live, run it with `/platform-skills:incident-response` (Preview).

---

## Corner cases

Situations where the steps above mislead. Checked against the Kubernetes v1.37 documentation.

| What you see | Why | How to check | What to do |
|---|---|---|---|
| `kubectl get events` shows nothing for something that happened more than an hour ago | The API server retains events for `--event-ttl`, and the default is `1h0m0s` | Compare the oldest entry of `kubectl get events -A --sort-by='.lastTimestamp' \| head -5` with the incident time | Collect events first in every incident. For anything older, use the cluster's log or event backend |
| The event list gives ages relative to now, which do not line up into an HH:MM timeline | The default table prints relative ages | `kubectl get events -A --sort-by='.lastTimestamp' -o custom-columns=TIME:.lastTimestamp,NS:.metadata.namespace,KIND:.involvedObject.kind,NAME:.involvedObject.name,REASON:.reason` | Build the timeline in step 7 from these absolute timestamps |
| An event filter fails with `is not a known field selector`, or you cannot select two reasons at once | Field selectors work only on listed fields. For events these are `involvedObject.kind`, `involvedObject.namespace`, `involvedObject.name`, `reason`, `reportingComponent`, `source` and `type`. The operators are `a=b`, `a==b` and `a!=b`; `in` and `notin` are not supported, and a comma means AND | Run the filter once: the error names the field it does not know | Run one query per reason, or fetch `-o json` and filter with `jq` |
| The restart-count listing in step 2 shows `0` or `<none>` for a pod that keeps restarting | The column reads `containerStatuses[0]`, the first container only. In a pod with a sidecar, the restarting container can be another one | `kubectl get pod <pod-name> -n <namespace> -o jsonpath='{range .status.containerStatuses[*]}{.name}{"\t"}{.restartCount}{"\n"}{end}'` | Read every container, then `kubectl logs <pod-name> -n <namespace> -c <container-name> --previous` |
| The not-Running filter in step 2 does not list the broken pod | `grep -v Running` hides a pod whose phase is Running while its containers are not ready | `kubectl get pods -A --no-headers \| awk '$4=="Completed"{next} {split($3,r,"/"); if (r[1]<r[2]) print}'` lists every pod whose READY count is short | Treat a Running pod that is not ready as failing and read its probe events with `kubectl describe pod` |
| `kubectl logs --previous` shows a different crash than the one on the timeline, or nothing | It prints the previous instance of one container, if it exists. Older instances are gone | `kubectl describe pod <pod-name> -n <namespace>` shows the last state of each container | Capture what exists now with `kubectl logs <pod-name> -n <namespace> --all-containers=true --prefix --timestamps`, and use the log backend for older crashes |

---

## Common mistakes

- **Fixing symptoms without collecting evidence first** — `kubectl delete pod` before reading logs loses the crash context permanently. Always gather evidence before acting
- **Checking only the failing pod's logs** — the root cause is often in a dependency (upstream service, database, config source). Follow the call chain
- **Ignoring event timestamps** — Kubernetes events expire after 1h by default; check them immediately after an incident
- **Assuming the first error in logs is the root cause** — cascading failures produce many errors; work backwards from the first anomaly in the timeline
- **Applying a fix without a rollback plan** — every production change needs a known undo path before it is applied, not after
