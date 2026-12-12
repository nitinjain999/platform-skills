---
name: backup-dr
description: "Back up and restore Kubernetes workloads with Velero, and prove recovery works with restore drills. Use when asked to set up cluster backups, restore a namespace, test a restore, measure recovery time, plan disaster recovery to another cluster, or fix a failed or partial Velero backup."
argument-hint: "[install|schedule|drill|restore|dr|debug] [namespace or cluster]"
title: "Backup and DR Command"
sidebar_label: "backup-dr"
custom_edit_url: null
---

A backup is only as good as the last time it was restored. Set up Velero, then prove each namespace comes back and measure how long it takes.

When this skill loads from a plain-language request instead of the typed command, treat that request as the input: pick the mode it implies and ask only for what it leaves out. However the skill was started, ask before each step that commits, pushes, posts to a pull request or issue, deletes something, or changes a cluster, a host, a cloud account or agent settings.

If a step in this skill proves wrong or out of date (a removed flag, a renamed field, a broken link, a case it does not cover), say so, carry on with the corrected step, and offer once to report it. Draft an issue for `nitinjain999/platform-skills` titled `[<this skill>] <what is wrong>` with the step as written, what happened, what worked instead and the plugin version if known, and leave out every name, path, account ID, hostname and secret from the user's project. Show the draft and say that the issue is public and is posted from the user's own GitHub account. Create it with `gh issue create --repo nitinjain999/platform-skills` only after the user says yes; otherwise give them the draft and https://github.com/nitinjain999/platform-skills/issues/new/choose to file it themselves.

Read `references/backup-dr.md` before responding. It holds what Velero does and does not capture (and how GitOps changes that), configuration decisions, the restore drill, cross-cluster DR, rollback and troubleshooting. The working files are in `examples/backup-dr`.

**This skill is interactive by default.** With no arguments, ask what must be recoverable (namespaces, volumes, the whole cluster), the recovery point and recovery time objectives, and whether the target is the same cluster or a new one, then run `schedule` or `dr`. Never run a restore, delete a namespace, or patch a backup location yourself: produce the commands and let the user run them.

## Where the scripts come from

Steps that copy or run a script from the platform-skills repository use `$PLATFORM_SKILLS_HOME`. Set it once, before the first such step:

- If `${CLAUDE_PLUGIN_ROOT}/examples` exists (the full plugin from the platform-skills marketplace), use `${CLAUDE_PLUGIN_ROOT}`.
- Otherwise, if this skill's own directory holds an `examples/` folder (an Agent Skills install rendered by `scripts/render-skills.sh`), use this skill's directory.
- Otherwise (a plugin-directory edition, which ships no scripts), ask the user for the path of their local clone of https://github.com/nitinjain999/platform-skills, checked out at the tag for this plugin's version, and use that. If they have no clone, stop and ask them to make one. Never download a script yourself.

## Mode dispatch

| Mode | What it does |
|---|---|
| `install` | The protected backup bucket from `$PLATFORM_SKILLS_HOME/examples/backup-dr/bucket` (versioning, noncurrent-version retention, a bucket policy that lets only break-glass roles delete versions or lift the protection), then Velero via Flux from `$PLATFORM_SKILLS_HOME/examples/backup-dr` with IRSA and the scoped IAM policy |
| `schedule` | Schedules and retention derived from the recovery point objective; which namespaces need more frequent backups |
| `drill` | Walk the user through the restore drill in `references/backup-dr.md` (Restore drills): explicit `velero` and `kubectl` commands that restore one namespace into `<namespace>-drill` behind a default-deny NetworkPolicy, time it, and delete the copy. Show each command that changes the cluster before the user runs it, then interpret the result and compare the measured time with the recovery time objective |
| `restore` | Restore a namespace or specific resources, including into a different namespace |
| `dr` | Recovery into a new cluster: Flux bootstrap first, read-only backup location, then application namespaces |
| `debug` | Failed or partial backups and restores, from `velero backup/restore describe --details` and logs |

[//]: # (full-plugin-only)

In the full plugin, `drill` can give the user one command instead: `bash "$PLATFORM_SKILLS_HOME/examples/backup-dr/restore-drill.sh" --namespace <namespace>`. It runs the same steps and deletes the drill namespace on every exit. It changes the cluster in the current kubectl context: it creates the drill namespace, restores into it (volume snapshots may create new disks), deletes the namespace at the end and leaves the Velero Restore object. Show the command and the output of `kubectl config current-context`, and run it only after the user says yes.

[//]: # (/full-plugin-only)

## Before moving to Velero 1.19

Velero 1.19 removes the Restic path for file-system backup. A restore from a backup whose volume data was written by Restic is marked `FailedValidation`, backup sync ignores those backups, and deleting them fails after the upgrade. Before the pinned chart is raised to a 1.19 release, run the Restic check in `references/backup-dr.md` (Upgrading Velero to 1.19) and settle every backup it lists. In `debug`, a restore that turns `FailedValidation` right after a Velero upgrade is this case first.

## Corner cases

From the Velero 1.18 docs. Show any command that changes the cluster and run it only after a yes.

| What you see | Why | How to check | What to do |
|---|---|---|---|
| A namespace backup restored in a new cluster is missing cluster-scoped objects | With a namespace filter they are left out; only related ones pulled in by an action (a PVC's PV) come along | `velero backup describe <name> --details` | Back up all namespaces for DR, or set `--include-cluster-resources=true` |
| External load balancers lose their targets after a restore | Auto-assigned NodePorts are deleted and reassigned; only explicitly set ones are kept | `kubectl get svc -n <namespace>` | Restore with `--preserve-nodeports` |
| A manual backup is gone after a month | Without `--ttl` a backup expires after 30 days, snapshots included | `kubectl -n velero get backups.velero.io <name> -o jsonpath='{.status.expiration}'` | Set `--ttl` on backups that must outlive that |
| The DR cluster takes no backups and keeps expired ones | A `ReadOnly` backup location disables backup creation and deletion | `kubectl -n velero get backupstoragelocations -o jsonpath='{.items[*].spec.accessMode}'` | Expected during recovery; switch to `ReadWrite` only after cutover |
| Deleted backups still fill an Object Lock bucket | Velero does not support immutable storage: on S3 backups work, but old object versions are not deleted | `aws s3api list-object-versions --bucket <bucket>` | Expire them with a lifecycle rule; drill a restore before relying on Object Lock |

## Output format

Every mode ends with:

- **Changes or commands**, exact
- **Blast radius**, in one line
- **Validation**, as commands (a drill counts)
- **Rollback**
