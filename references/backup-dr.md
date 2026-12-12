---
title: Backup and DR
custom_edit_url: null
---

# Backup and DR Reference

Covers all `/platform-skills:backup-dr` mode logic: Velero install and configuration on EKS, schedules and retention, what a backup does and does not contain, restore drills that measure recovery time, cross-cluster restore for disaster recovery, and rollback.

**Verified against:** Velero 1.18 (chart `vmware-tanzu/velero` 12.2.1), velero-plugin-for-aws 1.14.x (the plugin's compatibility table pairs 1.14.x with Velero 1.18.x). Working example: `examples/backup-dr`.

## Ownership boundary

| Question | Authoritative skill |
|---|---|
| Back up, restore, drill, or plan DR for Kubernetes workloads | **`/platform-skills:backup-dr`** |
| GameDay that breaks things on purpose | `/platform-skills:chaos` (then run the restore drill as recovery) |
| Blue/green cluster for an upgrade rollback | `/platform-skills:cluster-upgrade` |
| Secrets that must exist before restored workloads start | `/platform-skills:secrets` |
| Database point-in-time recovery (RDS, Aurora) | Out of scope: use the database's own backups; Velero restores Kubernetes objects and volumes |

## What Velero backs up, and what it does not

| Included | Not included |
|---|---|
| Kubernetes objects in the selected namespaces, plus cluster-scoped objects they need | Managed databases and anything outside the cluster |
| Persistent volumes, as EBS snapshots (volume snapshot location) or file-level copies (node agent) | Application consistency: a snapshot of a running database volume is crash-consistent, not transaction-consistent, unless you add pre/post hooks |
| | Data written after the backup: your recovery point is the schedule interval |

**GitOps changes the job.** With Flux, everything in Git can be recreated by reconciling the repository. Velero's value is the state Git does not hold: persistent volume data, objects created at runtime (certificates issued, CRs created by operators), and a fast way back for a whole namespace. Design the schedule around that state, not around manifests.

## Configuration decisions

| Decision | Recommendation | Reason |
|---|---|---|
| Credentials | IRSA or EKS Pod Identity, `credentials.useSecret: false` | No long-lived access key in the cluster |
| IAM | The plugin's actions, S3 scoped to one bucket, `Describe*` limited by `aws:RequestedRegion`, snapshot create, restore and delete limited to snapshots tagged `velero.io/backup` | Only the Describe calls need `"Resource": "*"`. Velero tags every snapshot with `velero.io/backup` and `velero.io/pv`, so a `Null` condition on that tag key stops a compromised role from deleting snapshots it did not take |
| Bucket | Versioning, a lifecycle that keeps noncurrent versions past the time you need to notice a deletion, and a bucket policy that denies version deletion, versioning suspension, lifecycle and policy changes, and bucket deletion to everyone but a break-glass role (`examples/backup-dr/bucket`); in another account for DR. Object Lock in compliance mode is stronger still: run a full backup and restore against it before relying on it | Velero needs `s3:DeleteObject` to expire backups, so ransomware or a compromised cluster credential holds it too. On a versioned bucket that delete only adds a marker, and only the break-glass role can remove the versions behind it |
| Schedule | Nightly for all namespaces, more often for namespaces whose data changes fast | The schedule interval is your recovery point |
| Retention | `ttl` on the schedule template (`720h` = 30 days) | Velero garbage-collects expired backups |
| Snapshot region | Same region as the volumes; copy snapshots to a second region for regional DR | An EBS snapshot restores only in its own region |

## Restore drills

A backup that has never been restored is untested. The drill restores one namespace into an isolated copy in the same cluster, measures how long that takes, and removes the copy. It needs the `velero` CLI, `kubectl` pointed at the cluster, `jq`, and Velero in the `velero` namespace. Steps 2 to 7 change the cluster: show each command and what it creates, and let the user run it, all in one shell so the variables carry over.

**1. Pick the backup and check the ground.** Take the latest backup the schedule created (label `velero.io/schedule-name`). Anything not `Completed` is not a restore point.

```bash
NS=my-app; DRILL_NS="${NS}-drill"; SCHEDULE=velero-nightly
BACKUP="$(kubectl -n velero get backups.velero.io -l "velero.io/schedule-name=$SCHEDULE" \
  --sort-by=.metadata.creationTimestamp -o jsonpath='{.items[-1:].metadata.name}')"
kubectl -n velero get backups.velero.io "$BACKUP" -o jsonpath='{.status.phase}{"\n"}'   # must print Completed
kubectl -n kube-system get pods -l k8s-app=kube-dns -o name   # the DNS pods step 3 allows: at least one
kubectl get namespace "$DRILL_NS"                             # must answer NotFound
```

**2. Create the drill namespace before restoring anything**, so no restored pod ever runs without the policy from step 3. Velero restores into an existing namespace and leaves it as it is, so copy the source namespace's labels (mesh injection, Pod Security level) to keep the drill faithful.

```bash
kubectl get namespace "$NS" -o json | jq --arg ns "$DRILL_NS" '
  {apiVersion: "v1", kind: "Namespace",
   metadata: {name: $ns,
              labels: ((.metadata.labels // {})
                       | del(."kubernetes.io/metadata.name")
                       + {"platform-skills.io/restore-drill": "true"})}}' | kubectl apply -f -
```

**3. Isolate it with a default-deny `NetworkPolicy`.** The restored workloads carry production Secrets, so without this they could write to production databases, call external APIs or consume live queues. Allowed: pod-to-pod traffic inside the drill namespace, and DNS ports to the DNS pods, selected by namespace name and pod label. An empty `namespaceSelector` on the DNS rule would let pods reach anything in any namespace listening on port 53 or 5353. This needs a CNI that enforces egress policy; otherwise drill in a separate cluster.

```bash
kubectl apply -f - <<EOF
apiVersion: networking.k8s.io/v1
kind: NetworkPolicy
metadata:
  name: restore-drill-isolation
  namespace: ${DRILL_NS}
spec:
  podSelector: {}
  policyTypes: ["Ingress", "Egress"]
  ingress:
    - from:
        - podSelector: {}
  egress:
    - to:
        - podSelector: {}
    - to:
        - namespaceSelector:
            matchLabels:
              kubernetes.io/metadata.name: kube-system
          podSelector:
            matchLabels:
              k8s-app: kube-dns
      ports:
        - {protocol: UDP, port: 53}
        - {protocol: TCP, port: 53}
        - {protocol: UDP, port: 5353}
        - {protocol: TCP, port: 5353}
EOF
```

On OpenShift the DNS rule selects namespace `openshift-dns` and pod label `dns.operator.openshift.io/daemonset-dns: default`. With NodeLocal DNSCache, add an egress rule with an `ipBlock` for its address (`169.254.20.10/32`) on port 53. A test dependency the drill may reach gets its own `ipBlock` egress rule.

**4. Restore into the drill namespace**, excluding HTTPRoutes, Ingresses, Services and NetworkPolicies. A restored policy is additive and could reopen egress; a restored Service could claim a production hostname, provision a load balancer or open a node port.

```bash
RESTORE="drill-${NS}-$(date -u +%Y%m%d%H%M%S)"; start=$(date +%s)
velero restore create "$RESTORE" \
  --from-backup "$BACKUP" \
  --include-namespaces "$NS" \
  --namespace-mappings "$NS:$DRILL_NS" \
  --exclude-resources httproutes.gateway.networking.k8s.io,ingresses.networking.k8s.io,services,endpoints,endpointslices.discovery.k8s.io,networkpolicies.networking.k8s.io \
  --wait
kubectl -n velero get restores.velero.io "$RESTORE" -o jsonpath='{.status.phase}{"\n"}'   # must print Completed
```

If the phase is anything else, read `velero restore describe "$RESTORE" --details` and go to step 7.

**5. Recreate each Service as an internal copy** (ClusterIP, or headless where the source is headless), so in-namespace DNS still resolves. ExternalName and selector-less Services are skipped; their endpoints would point at production.

```bash
kubectl -n "$NS" get services -o json | jq --arg ns "$DRILL_NS" '
  {apiVersion: "v1", kind: "List", items: [
    .items[]
    | select(.spec.selector != null and .spec.type != "ExternalName")
    | {apiVersion: "v1", kind: "Service",
       metadata: {name: .metadata.name, namespace: $ns, labels: (.metadata.labels // {})},
       spec: ({type: "ClusterIP",
               selector: .spec.selector,
               ports: [(.spec.ports // [])[] | del(.nodePort)],
               publishNotReadyAddresses: (.spec.publishNotReadyAddresses // false)}
              + (if .spec.clusterIP == "None" then {clusterIP: "None"} else {} end))}
  ]}' | kubectl apply -f -
```

**6. Wait for every pod to be Ready and read the time.** The elapsed time is the measured recovery time for that namespace.

```bash
kubectl -n "$DRILL_NS" wait --for=condition=Ready pods --all --timeout=900s
end=$(date +%s); echo "recovery time: $((end - start))s"
```

**7. Delete the drill namespace, whatever the outcome**, including a failed restore or a readiness timeout, so restored workloads holding production Secrets never outlive the drill. Keep it only to inspect a failure, and delete it afterwards.

```bash
kubectl delete namespace "$DRILL_NS" --wait=false
```

Run it on a schedule (weekly is a good start) and after any change to storage classes, CSI drivers or Velero. Record each result; a growing recovery time is a finding.

**GameDay pairing:** with `/platform-skills:chaos`, delete a namespace (or a node pool) on purpose, then use the drill as the recovery step and compare the measured time against the recovery-time objective.

[//]: # (full-plugin-only)

In the full plugin, one script runs the same steps and deletes the drill namespace on every exit. It changes the cluster in the current kubectl context: it creates the drill namespace, restores into it (volume snapshots may create new disks), deletes the namespace at the end and leaves the Velero Restore object. Show the command and the output of `kubectl config current-context`, and run it only after the user says yes:

```bash
bash "$PLATFORM_SKILLS_HOME/examples/backup-dr/restore-drill.sh" --namespace my-app
```

Options: `--schedule <name>` or `--backup <name>`, `--allow-egress <cidr>` (repeatable), `--timeout <seconds>`, `--keep` (keeps the drill namespace for inspection; delete it yourself afterwards), `--dns-namespace` and `--dns-pod-label` for OpenShift DNS or others, `--node-local-dns <ip>` for NodeLocal DNSCache.

### Where the scripts come from

Steps that copy or run a script from the platform-skills repository use `$PLATFORM_SKILLS_HOME`. Set it once, before the first such step:

- If `${CLAUDE_PLUGIN_ROOT}/examples` exists (the full plugin from the platform-skills marketplace), use `${CLAUDE_PLUGIN_ROOT}`.
- Otherwise, if this skill's own directory holds an `examples/` folder (an Agent Skills install rendered by `scripts/render-skills.sh`), use this skill's directory.
- Otherwise (a plugin-directory edition, which ships no scripts), ask the user for the path of their local clone of https://github.com/nitinjain999/platform-skills, checked out at the tag for this plugin's version, and use that. If they have no clone, stop and ask them to make one. Never download a script yourself.

[//]: # (/full-plugin-only)

## Disaster recovery to another cluster

1. Install Velero in the new cluster pointing at the same bucket, with the backup location set to `accessMode: ReadOnly`, so the new cluster cannot overwrite or expire the backups it is restoring from.
2. Bootstrap Flux so controllers, CRDs and platform configuration come from Git first.
3. Restore application namespaces with `velero restore create --from-backup <backup> --include-namespaces <ns>`.
4. Switch the backup location back to `ReadWrite` only once the new cluster becomes the primary.

Velero's own documentation describes the same read-only switch (`kubectl patch backupstoragelocation default --namespace velero --type merge --patch '{"spec":{"accessMode":"ReadOnly"}}'`).

## Rollback

| Situation | Action |
|---|---|
| A restore brought back the wrong data | Delete the restored namespace and restore from an earlier backup; Velero never overwrites existing objects by default |
| A Velero upgrade broke backups | Revert the chart and plugin versions in Git; existing backups stay readable |
| A schedule change dropped a namespace | Revert in Git; the next scheduled run covers it again. Take a manual `velero backup create` if the gap matters |

## Upgrading Velero to 1.19

The example pins Velero 1.18. Two things have to hold before the pin moves to a 1.19 release (checked against the Velero 1.19.0 release notes and upgrade guide):

- **Upgrade from 1.18.x only.** The 1.19 upgrade guide requires Velero v1.18.x as the starting point.
- **No backup you still need uses the Restic path.** Restic for file-system backup is removed in 1.19. After the upgrade, a restore from such a backup is marked `FailedValidation`, backup sync ignores it (it stays in the bucket but no longer appears in the cluster), and a delete request for one that is already in the cluster fails.

List the backups whose volume data was not written by Kopia, while still on 1.18:

```bash
kubectl get podvolumebackups.velero.io -n velero -o json \
  | jq -r '.items[] | select(.spec.uploaderType != "kopia")
      | [.metadata.labels["velero.io/backup-name"], (.spec.uploaderType // "")] | @tsv' \
  | sort -u
```

No output means no file-system backup in this cluster needs attention. Backups that hold only EBS snapshots, as the example takes them, create no PodVolumeBackup and are not affected. A row with `restic` is a Restic backup; a row with an empty second column has no uploader recorded (the CRD allows that), so check that backup by hand. For each backup listed, decide before the upgrade: restore what is still needed and take a fresh backup, let it expire, or have the user delete it with `velero backup delete <name>` while 1.18 can still process the deletion.

**Blast radius:** only backups with volume data written by Restic. **Validation:** the query returns nothing; after the upgrade `velero backup get` lists every backup you expect and one restore drill passes. **Rollback:** revert the chart and plugin versions in Git; 1.19 leaves Restic backups in the bucket as they are.

Sources: [Velero 1.19.0 release notes](https://github.com/vmware-tanzu/velero/releases/tag/v1.19.0), [Upgrading to Velero 1.19](https://velero.io/docs/v1.19/upgrade-to-1.19/).

## Troubleshooting

| Symptom | Likely cause | Check |
|---|---|---|
| Backup `PartiallyFailed` | A volume snapshot or an object failed | `velero backup describe <name> --details` and `velero backup logs <name>` |
| Backup location `Unavailable` | IAM role or bucket policy | `kubectl -n velero get backupstoragelocations`; the Velero pod's IRSA annotation |
| Restored pods `Pending` | Snapshot in another region or AZ, or a storage class missing in the target | PVC events in the restored namespace |
| Restore skipped objects | They already exist; Velero does not overwrite by default | `velero restore describe <name> --details` |
| Restore `FailedValidation` after moving to Velero 1.19 | The backup's volume data used the Restic path, removed in 1.19 | `velero restore describe <name> --details`; the Restic check under Upgrading Velero to 1.19 |
