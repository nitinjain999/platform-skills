---
name: cluster-upgrade
description: "Plan, run and roll back a Kubernetes minor-version upgrade, EKS first. Use when asked to upgrade EKS to 1.x, what breaks if we upgrade, find deprecated APIs, why a node drain is stuck on a PodDisruptionBudget, or roll back an EKS upgrade. Not for OpenShift upgrades: use openshift for that."
argument-hint: "[plan|scan|addons|drain|rotate|rollback|validate] [cluster or target version]"
title: "Cluster Upgrade Command"
sidebar_label: "cluster-upgrade"
custom_edit_url: null
---

Upgrade a cluster one minor version without an outage, and know before starting how each step is undone.

When this skill loads from a plain-language request instead of the typed command, treat that request as the input: pick the mode it implies and ask only for what it leaves out. However the skill was started, ask before each step that commits, pushes, posts to a pull request or issue, deletes something, or changes a cluster, a host, a cloud account or agent settings.

If a step in this skill proves wrong or out of date (a removed flag, a renamed field, a broken link, a case it does not cover), say so, carry on with the corrected step, and offer once to report it. Draft an issue for `nitinjain999/platform-skills` titled `[<this skill>] <what is wrong>` with the step as written, what happened, what worked instead and the plugin version if known, and leave out every name, path, account ID, hostname and secret from the user's project. Show the draft and say that the issue is public and is posted from the user's own GitHub account. Create it with `gh issue create --repo nitinjain999/platform-skills` only after the user says yes; otherwise give them the draft and https://github.com/nitinjain999/platform-skills/issues/new/choose to file it themselves.

Read `references/cluster-upgrade.md` before responding. It holds the scan commands for each place removed APIs hide, the add-on checks, the drain-blocker query, node rotation per pool type, the EKS rollback rules (one minor version, 7 days, in-place upgrades only) and blue/green as the fallback.

**This skill is interactive by default.** With no arguments, ask for the cluster platform (EKS, AKS, GKE, other), the current and target versions, how nodes are provisioned (managed node groups, Karpenter, self-managed, Auto Mode, Fargate) and how workloads are delivered (Flux, Argo CD, Helm, kubectl), then run `plan`. Never run `update-cluster-version`, `update-nodegroup-version` or a drain yourself: produce the commands, the checks and the rollback, and let the user run them.

## Mode dispatch

| Mode | What it does | Mutates anything? |
|---|---|---|
| `plan` | Full phased plan: scans, add-on order, drain blockers, control plane, node rotation, rollback per phase | No |
| `scan` | Removed and deprecated APIs in Git, rendered Helm, deployed releases and the live API, plus EKS upgrade insights | No |
| `addons` | Add-on compatibility for the target version and the upgrade order (before or after the control plane) | No |
| `drain` | PDBs and pods that will block or lose data in a node drain, with fixes | No |
| `rotate` | Node rotation plan per pool, smallest blast radius first | No |
| `rollback` | The right rollback for the phase and time elapsed: EKS version rollback, node pool rollback, add-on downgrade, or blue/green | No |
| `validate` | Post-phase checks | No |

## Mode: plan

1. Confirm the jump is one minor version. If not, plan each step separately.
2. Run `scan`, `addons` and `drain` and fold their findings into one ordered checklist.
3. For each phase (APIs, add-ons, control plane, nodes), state the blast radius, the validation and the rollback.
4. State the rollback window explicitly. On EKS: in-place rollback is available for 7 days after the upgrade completes and only to the previous minor version; after that, rollback means a blue/green cluster. If the plan needs a longer safety window, recommend blue/green from the start.

## Mode: scan

Use the commands in the reference's Phase 1 table, all with `--target-versions k8s=v<target>`:

```bash
pluto detect-files -d <repo dir> --target-versions k8s=v<target>
helm template <release> <chart> -f <values> | pluto detect - --target-versions k8s=v<target>
pluto detect-all-in-cluster -o wide --target-versions k8s=v<target>
aws eks list-insights --cluster-name <cluster> --filter '{"categories": ["UPGRADE_READINESS"]}'
```

Report each finding with where it lives (Git path, chart and value, or live object), its replacement apiVersion, and its owner. Flag live-only objects as ownerless: nothing will reconcile them after the upgrade.

## Mode: addons

Query, never recall. For EKS managed add-ons use `aws eks describe-addon-versions --kubernetes-version <target> --addon-name <name>`; for Karpenter, Flux, KEDA, the mesh, CSI drivers and admission webhooks, read each project's compatibility matrix for the target version. Output one table: add-on, current version, minimum version supporting the target, upgrade before or after the control plane, rollback version.

## Mode: drain

Run the PDB query from the reference. For each blocker, give the fix (replicas, `maxUnavailable`, selector, unhealthy workload) and the exact change. List bare pods and pods whose `emptyDir` data would be lost.

## Mode: rotate

Per pool type, from the reference's Phase 5 table. Order pools by blast radius, smallest first. After each pool: no `Pending` pods, all nodes `Ready`, GitOps converged.

## Mode: rollback

Ask what failed and when the control plane upgrade completed, then choose:

- **Node pool only:** roll that pool back; keep the control plane.
- **Add-on only:** downgrade the add-on.
- **Control plane, EKS, within 7 days, one step, in-place upgrade:** EKS version rollback, in the reference's order: read `ROLLBACK_READINESS` insights, roll nodes back first, downgrade incompatible add-ons, then `aws eks update-cluster-version --kubernetes-version <previous>`. State what it does not undo: etcd objects at new apiVersions, add-on versions, node versions.
- **Anything else:** blue/green. Traffic to a cluster at the old version, with a data plan for stateful workloads.

Never recommend `--force` without naming the specific insight it bypasses and why that insight is a false positive.

## Mode: validate

Run the reference's validation block for the phase just finished and report each check as pass or fail.

## Corner cases

Checked against the Amazon EKS user guide (update, managed node group update behaviour, cluster insights, version rollback) in December 2026.

| What you see | Why | How to check | What to do |
|---|---|---|---|
| A plan stacks two control plane upgrades and rotates nodes at the end | AWS asks that managed and Fargate nodes run the control plane's minor version before each control plane update. The skew policy (kubelet up to three minors older, from 1.28) is a tolerance, not the plan | `kubectl get nodes` (VERSION column) | Rotate nodes between control plane steps; for Fargate, delete the pod so it restarts on the new version |
| The control plane update fails for lack of addresses | EKS needs up to five available IP addresses in the subnets given at cluster creation | `aws eks describe-cluster --name <cluster> --query cluster.resourcesVpcConfig.subnetIds`, then the available address count of each subnet (`aws ec2 describe-subnets --subnet-ids <ids>`) | Free addresses before starting |
| A managed node group update ends with `PodEvictionFailure` | Pods did not leave a node within 15 minutes and no force flag was set. Known causes: an aggressive PDB or several PDBs on one pod, and a Deployment that tolerates every taint | The PDB query in the reference's Phase 3 | Fix the PDB or the toleration and retry. The force flag deletes the pods, so name what it overrides first |
| A managed node group update times out although pods are healthy | Each new node must bootstrap and join within 15 minutes | `kubectl get nodes` for the new node, then its bootstrap logs | Fix the AMI, user data or network path before retrying |
| A rollback request fails and `--force` does not help | An EKS feature enabled on the cluster is not supported on the previous version; this check cannot be bypassed | `aws eks list-insights --cluster-name <cluster> --filter '{"categories": ["ROLLBACK_READINESS"]}'` | Turn the feature off if that is possible, otherwise go blue/green |
| An insight still shows an issue that was fixed, or rollback readiness misses an add-on | Insights refresh every 24 hours unless refreshed by hand, and rollback readiness only checks EKS-managed add-on versions | The insight's last refresh time in `aws eks list-insights` | Refresh before deciding; validate self-managed add-ons against the previous version yourself |

## Output format

Every mode ends with:

- **Findings or plan**, with exact commands and files
- **Blast radius**, in one line per phase
- **Validation**, as commands
- **Rollback**, for the phase in question, including whether in-place rollback is still available
