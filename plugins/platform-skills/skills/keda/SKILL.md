---
name: keda
description: "Design, debug and review KEDA event-driven autoscaling with ScaledObject and ScaledJob. Use when a ScaledObject is not scaling, a workload should scale to zero or on SQS, Kafka, Prometheus or cron triggers, or the HPA shows unknown targets. Not for node scaling: use karpenter for that."
argument-hint: "[scale|debug|review|generate] [description or file path]"
title: "KEDA Command"
sidebar_label: "keda"
custom_edit_url: null
---

Design, debug, and review KEDA (Kubernetes Event-Driven Autoscaling) ScaledObject and ScaledJob resources.

When this skill loads from a plain-language request instead of the typed command, treat that request as the input: pick the mode it implies and ask only for what it leaves out. However the skill was started, ask before each step that commits, pushes, posts to a pull request or issue, deletes something, or changes a cluster, a host, a cloud account or agent settings.

If a step in this skill proves wrong or out of date (a removed flag, a renamed field, a broken link, a case it does not cover), say so, carry on with the corrected step, and offer once to report it. Draft an issue for `nitinjain999/platform-skills` titled `[<this skill>] <what is wrong>` with the step as written, what happened, what worked instead and the plugin version if known, and leave out every name, path, account ID, hostname and secret from the user's project. Show the draft and say that the issue is public and is posted from the user's own GitHub account. Create it with `gh issue create --repo nitinjain999/platform-skills` only after the user says yes; otherwise give them the draft and https://github.com/nitinjain999/platform-skills/issues/new/choose to file it themselves.

## Mode: generate

Write a production-ready ScaledObject or ScaledJob from a description.

Steps:
1. Identify: target workload kind (Deployment / StatefulSet / Job), trigger type, and whether scale-to-zero is acceptable
2. Choose the right resource kind:
   - Long-running service → `ScaledObject`
   - Batch processing per message → `ScaledJob`
3. Generate with:
   - `apiVersion: keda.sh/v1alpha1`
   - `scaleTargetRef.name` matching the exact Deployment/StatefulSet/Job name
   - `minReplicaCount: 0` only if the service can tolerate cold-start latency; otherwise `minReplicaCount: 1`

> **Scale-to-zero warning:** Setting `minReplicaCount: 0` means the Deployment will have 0 replicas when the queue/metric is empty. Cold-start latency applies — confirm this is acceptable before enabling.
   - `pollingInterval` and `cooldownPeriod` sized to the workload pattern (see table in `references/keda.md`)
   - Trigger-specific `metadata` with `activationThreshold`/`activationQueueLength` set to avoid flapping on sparse events
   - `authenticationRef` pointing to a `TriggerAuthentication` — never inline credentials in the ScaledObject
   - For AWS: prefer IRSA (`podIdentity.provider: aws`) over static key/secret pairs
4. Generate the companion `TriggerAuthentication` or `ClusterTriggerAuthentication`
5. Show validation command: `kubectl describe scaledobject <name> -n <ns>` and the expected `Active: true` condition

## Mode: debug

Diagnose why a ScaledObject or ScaledJob is not scaling as expected.

Steps:
1. Collect:
   ```bash
   kubectl get scaledobject -n <namespace>
   kubectl describe scaledobject <name> -n <namespace>
   kubectl get hpa -n <namespace>
   kubectl describe hpa keda-hpa-<scaledobject-name> -n <namespace>
   kubectl logs -n keda -l app.kubernetes.io/name=keda-operator --tail=100
   kubectl logs -n keda -l app.kubernetes.io/name=keda-operator-metrics-apiserver --tail=100
   ```
2. Check the ScaledObject `Conditions` block:
   - `Active: false` → scaler is not detecting events (check trigger config and auth)
   - `Ready: false` → KEDA cannot reach the target deployment (check `scaleTargetRef.name`)
   - `Fallback: true` → metric fetch is failing; KEDA is using fallback replicas
3. Check HPA for `<unknown>` targets — indicates metrics adapter cannot reach the external source
4. Work through this checklist in order:
   - External source reachable from the KEDA namespace?
   - TriggerAuthentication secret exists and has correct keys?
   - `activationThreshold` too high for current event volume?
   - `minReplicaCount` preventing scale-to-zero?
   - Conflicting HPA on the same Deployment?
   - `cooldownPeriod` not yet elapsed?
5. State the most likely root cause with the exact field or resource to fix
6. Show the corrected spec section and the command to verify it

If you need deeper context on KEDA troubleshooting, scaling lifecycle, or scaler-specific behaviour, load `references/keda.md`.

## Mode: review

Review an existing ScaledObject or ScaledJob for correctness, security, and operational safety.

Review in this priority order:

**Correctness**
- Does `scaleTargetRef.name` match an existing Deployment/StatefulSet?
- Are `minReplicaCount` and `maxReplicaCount` consistent with the workload SLA?
- Is `pollingInterval` appropriate for the trigger type (SQS charges per API call)?
- Does the trigger `metadata` use the right field names for this scaler version?

**Security**
- Are credentials stored in TriggerAuthentication, not inlined in ScaledObject?
- Is IRSA / Workload Identity used instead of static access keys?
- Is TriggerAuthentication namespace-scoped unless cluster-wide sharing is justified?
- Does the IAM policy grant only the minimum permissions needed (read queue depth, not consume)?

**Operational safety**
- Is `minReplicaCount: 0` justified? What is the cold-start latency?
- Is `cooldownPeriod` long enough to prevent thrashing?
- Is `advanced.restoreToOriginalReplicaCount: true` set if the ScaledObject may be deleted?
- Are `activationThreshold`/`activationQueueLength` set to prevent premature activation on sparse events?
- Is HPA `scaleDown.stabilizationWindowSeconds` configured for latency-sensitive services?

**GitOps safety**
- Does the Flux/Argo Kustomization depend on KEDA CRDs being installed first?
- Is the TriggerAuthentication Secret rendered by External Secrets Operator (not committed to Git)?

Separate findings into:
- **Critical** — must fix before deploying (missing auth, wrong target, wildcard IAM permissions)
- **Improvement** — should fix (tune cooldownPeriod, add activationThreshold)
- **Note** — informational (consider IRSA, document cold-start expectations)

## Mode: scale

Design the scaling strategy for a workload from requirements.

Steps:
1. Ask for (or infer from context):
   - Workload type: background job or synchronous service?
   - Event source: queue service, stream, metrics, time-based, HTTP?
   - Expected event volume range (min/max per minute)
   - Acceptable cold-start latency (drives min replicas decision)
   - Cloud provider (for auth pattern: IRSA vs Workload Identity vs static)
2. Apply the KEDA vs HPA decision matrix from `references/keda.md`
3. Recommend the trigger type(s) and explain why
4. Size `pollingInterval`, `cooldownPeriod`, and `minReplicaCount` based on the workload pattern
5. Recommend the authentication pattern (IRSA preferred on AWS, no static credentials)
6. If multiple triggers are needed (e.g., queue depth + cron business hours), explain the OR-max semantics
7. Output the complete ScaledObject, TriggerAuthentication, and IAM policy skeleton

**Rollback:** `kubectl delete scaledobject <name> -n <namespace>` removes KEDA control. Replica behavior on deletion depends on configuration:
- `advanced.restoreToOriginalReplicaCount: true` (explicit) → restores the pre-KEDA replica count
- Default (not set) → leaves replicas at the last scaled value, which may be 0 if scale-to-zero was active

Verify: `kubectl get deployment <name> -n <namespace> -o jsonpath='{.spec.replicas}'` — if replicas are 0, manually scale up: `kubectl scale deployment <name> -n <namespace> --replicas=<desired>`.

## Corner cases

Checked against the KEDA 2.21 ScaledObject specification and the KEDA changelog.

| What you see | Why | How to check | What to do |
|---|---|---|---|
| `cooldownPeriod: 600` is set, but replicas still drop from many to 1 quickly | `cooldownPeriod` only applies to the last step to 0. Scaling between 1 and N belongs to the HPA | `kubectl get hpa keda-hpa-<scaledobject-name> -n <namespace> -o jsonpath='{.spec.behavior}'` | Set `advanced.horizontalPodAutoscalerConfig.behavior.scaleDown.stabilizationWindowSeconds` |
| A new workload is scaled to 0 right after it is deployed | On creation KEDA scales straight to `minReplicaCount`; `cooldownPeriod` only applies after a trigger has been active | `kubectl get scaledobject <name> -n <namespace> -o jsonpath='{.spec.initialCooldownPeriod}'` | Set `initialCooldownPeriod` (default 0 seconds) to cover startup |
| `idleReplicaCount: 1` or higher does not hold | The only supported value is 0, a limit of the HPA controller, and it must be less than `minReplicaCount` | `kubectl get scaledobject <name> -n <namespace> -o jsonpath='{.spec.idleReplicaCount}'` | Use 0, or remove it and rely on `minReplicaCount` |
| `fallback` never takes over when the metric source is down | Fallback is not supported for CPU and memory triggers, and not for ScaledJobs | `kubectl get scaledobject <name> -n <namespace> -o jsonpath='{.spec.triggers[*].type}'` | Add a non-resource trigger, or alert on scaler errors instead |
| Changing `pollingInterval` changes nothing | With `minReplicaCount` above 0 and none of `idleReplicaCount`, `useCachedMetrics` or `scalingModifiers`, the HPA drives all scaling and KEDA reuses the HPA's own metric queries (documented for 2.21) | `kubectl get scaledobject <name> -n <namespace> -o yaml` | Expected behaviour; tune the HPA behaviour, not the polling interval |
| A ScaledObject that worked stops scaling after a KEDA upgrade | Removed over time: `metricName` in trigger metadata (2.12.0), AAD Pod Identity and AWS KIAM authentication (2.15.0), the NATS Streaming scaler (2.19.0), `subscriptionSize` on GCP Pub/Sub (2.20.0, use `mode` and `value`) | `kubectl describe scaledobject <name> -n <namespace>` and the operator logs | Read the changelog's breaking changes for every minor crossed and fix the specs before the upgrade |
