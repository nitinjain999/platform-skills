---
name: backup-dr
description: "Back up and restore Kubernetes workloads with Velero, and prove recovery works with restore drills. Use when asked to set up cluster backups, restore a namespace, test a restore, measure recovery time, plan disaster recovery to another cluster, or fix a failed or partial Velero backup."
argument-hint: "[install|schedule|drill|restore|dr|debug] [namespace or cluster]"
title: "Backup and DR Command"
sidebar_label: "backup-dr"
custom_edit_url: null
---

A backup is only as good as the last time it was restored. Set up Velero, then prove each namespace comes back and measure how long it takes.

When this skill loads from a plain-language request instead of the typed command, treat that request as the input: pick the mode it implies, ask only for what it leaves out, and ask before the first step that commits, pushes, posts to a pull request or issue, or changes a cluster, a cloud account or agent settings.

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
| `drill` | Give the user the `$PLATFORM_SKILLS_HOME/examples/backup-dr/restore-drill.sh` command to run (it restores into `<namespace>-drill` and deletes that namespace on exit), then interpret its output; compare the measured time with the recovery time objective |
| `restore` | Restore a namespace or specific resources, including into a different namespace |
| `dr` | Recovery into a new cluster: Flux bootstrap first, read-only backup location, then application namespaces |
| `debug` | Failed or partial backups and restores, from `velero backup/restore describe --details` and logs |

## Output format

Every mode ends with:

- **Changes or commands**, exact
- **Blast radius**, in one line
- **Validation**, as commands (a drill counts)
- **Rollback**
