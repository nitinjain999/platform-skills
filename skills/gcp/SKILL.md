---
name: gcp
description: "Preview: decide and debug Google Cloud GKE, keyless identity and IAM. Use when choosing Autopilot or Standard, setting release channels or node pools, wiring Workload Identity Federation for pods or GitHub Actions, narrowing roles, or hitting a 403, a kubectl auth failure or an Autopilot rejection."
argument-hint: "[gke|identity|iam|debug] [description, error message or manifest]"
title: "GCP Command"
sidebar_label: "gcp"
custom_edit_url: null
---

# GCP Command

Preview in 2.0.0: a first draft, checked against Google Cloud documentation on 2026-12-12 but not yet exercised against a live project. Report problems as issues.

When this skill loads from a plain-language request instead of the typed command, treat that request as the input: pick the mode it implies and ask only for what it leaves out. However the skill was started, ask before each step that commits, pushes, posts to a pull request or issue, deletes something, or changes a cluster, a host, a cloud account or agent settings.

Structured guidance for GKE cluster decisions, keyless identity, least-privilege IAM, and GKE troubleshooting on Google Cloud.

## Activation

```
/platform-skills:gcp gke        # Autopilot or Standard, release channels, upgrades, node pools, control-plane access, kubectl access
/platform-skills:gcp identity   # Workload Identity Federation for GKE workloads and for GitHub Actions
/platform-skills:gcp iam        # least-privilege roles, narrowing over-broad bindings, audit
/platform-skills:gcp debug      # Workload Identity 403, kubectl auth failure, Autopilot rejection, control-plane timeout
```

---

## Interactive Wizard (fires when no mode is provided)

When invoked with no arguments, ask before proceeding:

**Q1 — Mode?**
```
What do you need?
  1. gke       — Autopilot or Standard, release channels and upgrades, node pools, private control plane, kubectl access
  2. identity  — Workload Identity Federation: GKE workload to Google APIs, or GitHub Actions to Google Cloud
  3. iam       — least-privilege roles, narrow an over-broad binding, audit who has what
  4. debug     — a pod that gets 403 from a Google API, kubectl cannot authenticate, Autopilot rejects a workload

Enter 1–4 or mode name:
```

**Q2 — Context** (after mode selected):
- **gke**: `New cluster or existing? Autopilot or Standard? Which location and release channel?`
- **identity**: `What needs Google Cloud access: a workload in GKE (namespace and ServiceAccount?) or a GitHub Actions workflow (which repository)? Which resource and what should it be able to do?`
- **iam**: `Paste the binding or describe the principal, the resource and the task it must perform.`
- **debug**: `Paste the exact error and say where it appears (pod log, kubectl, CI job).`

---

## Rules for every mode

- Read `references/gcp.md` before responding.
- Start with read-only commands (`describe`, `list`, `get-iam-policy`, `kubectl get`). Show every command that changes something (`create`, `update`, `upgrade`, `delete`, `add-iam-policy-binding`, `remove-iam-policy-binding`, `kubectl create|apply|annotate`) together with its blast radius, verification and rollback, then stop and wait for the user to confirm before it is run.
- Never create or download a service account key, and never ask the user to paste a token or key. Use federation; `gcloud config get-value account` shows which account is active without exposing anything.
- `YOUR_PROJECT_ID`, `YOUR_PROJECT_NUMBER` and `YOUR_GITHUB_ORG` are placeholders, and so are the service-account email addresses `YOUR_NODE_SA_EMAIL` (the node service account), `YOUR_DEPLOYER_SA_EMAIL` (the one GitHub Actions acts as) and `YOUR_PAYMENTS_API_SA_EMAIL` (the payments workload's); `gcloud iam service-accounts list --project=YOUR_PROJECT_ID` prints each email. Ask for the real values; do not guess them. Principal identifiers take the project **number**, not the ID.
- Do not write install commands. The gcloud CLI is installed from <https://cloud.google.com/sdk/docs/install> and the kubectl auth plugin from <https://cloud.google.com/kubernetes-engine/docs/how-to/cluster-access-for-kubectl#install_plugin>.

---

## Mode: gke

**Triggers:** GKE, Autopilot, Standard, release channel, cluster upgrade, node pool, private cluster, authorized networks, kubectl access, kubectl auth plugin

### Autopilot or Standard

| Scenario | Recommended | Reason |
|---|---|---|
| No team to run nodes; ordinary services | Autopilot | GKE manages node configuration, scaling, auto-upgrade, auto-repair and the security baseline; general-purpose Pods use Pod-based billing |
| Privileged containers, `hostNetwork` or writable `hostPath` volumes | Standard | Autopilot blocks them (privileged containers only from verified partners) |
| Zonal cluster, or Ubuntu or Windows Server nodes | Standard | Autopilot is regional and runs Container-Optimized OS with containerd |
| Machine type per pool, or a chosen node upgrade strategy | Standard | You create and manage node pools and pay for their Compute Engine instances |
| Mostly ordinary workloads, a few that need Standard | Standard plus an Autopilot ComputeClass | A Standard cluster can run some workloads in Autopilot mode |

Autopilot always has Workload Identity Federation for GKE enabled and validates resource requests: below the minimum they are raised, above the maximum the workload is rejected.

### Release channels and upgrades

| Channel | New minor version arrives | Use for |
|---|---|---|
| Rapid | 1-2 weeks after upstream GA | Pre-production; versions are excluded from the GKE SLA |
| Regular (default) | About 2 months after Rapid | Most production clusters |
| Stable | 3-4 months after Regular | Production that puts stability before features |
| Extended | Aligned with Regular | Staying on one minor version as long as possible |

"No channel" is deprecated and is removed on June 14, 2027.

```bash
# Read-only: current channel, and the versions this location offers
gcloud container clusters describe payments-prod --location=europe-west4 \
  --format="value(releaseChannel.channel)"
gcloud container get-server-config --location=europe-west4

# Mutating: control plane, then one node pool
gcloud container clusters upgrade payments-prod --master \
  --location=europe-west4 --cluster-version=YOUR_TARGET_VERSION
gcloud container clusters upgrade payments-prod --node-pool=general \
  --location=europe-west4
```

**Blast radius:** a control plane cannot be downgraded to an earlier minor version after a one-step upgrade; a node pool upgrade drains and replaces every node in the pool (default surge settings: maxSurge=1, maxUnavailable=0).
**Verify:** `gcloud container operations list --location=europe-west4` and `kubectl get nodes`.
**Rollback:** `gcloud container operations cancel OPERATION_ID --location=europe-west4`, then `gcloud container node-pools rollback general --cluster payments-prod --location=europe-west4` for a partly upgraded pool.
**Confirm with the user before either upgrade.** Maintenance windows and exclusions are in the reference; in-cluster upgrade readiness is `/platform-skills:cluster-upgrade`.

### Node pools (Standard)

```bash
gcloud container node-pools create general \
  --cluster=payments-prod --location=europe-west4 \
  --machine-type=e2-standard-4 \
  --enable-autoscaling --min-nodes=1 --max-nodes=5 \
  --workload-metadata=GKE_METADATA \
  --service-account=YOUR_NODE_SA_EMAIL
```

`--min-nodes` and `--max-nodes` count per zone. `--workload-metadata=GKE_METADATA` makes creation fail if the cluster has no workload pool. The node service account needs `roles/container.defaultNodeServiceAccount` and nothing more; do not reuse the Compute Engine default service account.
**Blast radius:** adds billable nodes; existing pools are untouched. **Rollback:** `gcloud container node-pools delete general --cluster=payments-prod --location=europe-west4`, which drains the pool's nodes. **Confirm before running.**

### Private nodes and control-plane access

| Need | Setting |
|---|---|
| Nodes without external IP addresses | `--enable-private-nodes` (add Cloud NAT if nodes pull from external registries) |
| Reach the control plane without IP allowlists | `--enable-dns-access`; IAM permission `container.clusters.connect` decides who gets in |
| Restrict the IP-based endpoint to known ranges | `--enable-master-authorized-networks --master-authorized-networks CIDR,...` |
| No external IP endpoint | `--enable-private-endpoint` |
| No IP-based endpoints at all (DNS only) | `--no-enable-ip-access` |

Without authorized networks the external endpoint accepts connections from any external IP address. Changing these flags with `gcloud container clusters update` can cut off every client that relied on the old path: read the current state first, and confirm before running.

### kubectl access

If this session has a Kubernetes connector (an MCP server the user connected for cluster access), read the cluster through its tools. Otherwise the user points kubectl at the cluster themselves, the way their team does, and says which context to use; check it with `kubectl config current-context` before the first kubectl command.

For kubectl to reach a GKE cluster, three things must be true:

- Google's kubectl auth plugin is installed and on PATH (from the page in the rules above); kubectl authenticates through it with the gcloud CLI's active account.
- kubectl has an entry for the cluster that uses the plugin and points at an endpoint the client can reach: the DNS-based endpoint (`--dns-endpoint`, IAM-governed, needs `container.clusters.connect`), the internal IP for clients inside the VPC (`--internal-ip`), or by default the canonical endpoint (the external IP if enabled). The user creates that entry the way their team does.
- The caller has `container.clusters.get`; the least-privileged role with it is `roles/container.clusterViewer`.

[//]: # (full-plugin-only)

With the user's yes, set up the entry with the gcloud CLI. `get-credentials` writes one kubeconfig entry and switches the current context to it, so the next kubectl command goes to this cluster: say so before running it on a machine that holds other contexts. Add `--dns-endpoint` or `--internal-ip` to pick the endpoint.

```bash
gke-gcloud-auth-plugin --version       # must print a version; if not, install it from Google's page
gcloud container clusters get-credentials payments-prod \
  --location=europe-west4 --project=YOUR_PROJECT_ID
kubectl config current-context
```

**Rollback:** `kubectl config use-context` with the previous context name; the other entries stay in the kubeconfig.

[//]: # (/full-plugin-only)

---

## Mode: identity

**Triggers:** Workload Identity, Workload Identity Federation, KSA, service account key, keyless, OIDC, google-github-actions/auth, principal://, principalSet://

### GKE workload to a Google API

```bash
# Read-only: workload pool on the cluster, metadata mode on the node pool, project number
gcloud container clusters describe payments-prod --location=europe-west4 \
  --format="value(workloadIdentityConfig.workloadPool)"
gcloud container node-pools describe general --cluster=payments-prod --location=europe-west4 \
  --format="value(config.workloadMetadataConfig.mode)"
gcloud projects describe YOUR_PROJECT_ID --format="value(projectNumber)"

# Mutating: bind the Kubernetes ServiceAccount to one role on one bucket
kubectl create serviceaccount payments-api --namespace payments
gcloud storage buckets add-iam-policy-binding gs://payments-invoices-prod \
  --role=roles/storage.objectViewer \
  --member=principal://iam.googleapis.com/projects/YOUR_PROJECT_NUMBER/locations/global/workloadIdentityPools/YOUR_PROJECT_ID.svc.id.goog/subject/ns/payments/sa/payments-api \
  --condition=None
```

```yaml
spec:
  serviceAccountName: payments-api
  nodeSelector:                                     # Standard only: Autopilot rejects this selector
    iam.gke.io/gke-metadata-server-enabled: "true"  # lands the Pod on a pool that runs the GKE metadata server
```

**Blast radius:** every Pod using `payments/payments-api` in any cluster of the project gets the role (identity sameness). **Rollback:** `gcloud storage buckets remove-iam-policy-binding` with the same member and role. **Confirm before running.**

| Mistake | Fix |
|---|---|
| Standard cluster without a workload pool | `gcloud container clusters update ... --workload-pool=YOUR_PROJECT_ID.svc.id.goog`, then `--workload-metadata=GKE_METADATA` on the node pool (the pool update at once stops its Pods using the node service account) |
| Project ID where the principal needs the project number | Read the number with `gcloud projects describe` |
| `iam.gke.io/gcp-service-account` annotation without the `roles/iam.workloadIdentityUser` binding, or the reverse | The service-account-linking alternative needs both |
| Pod uses `hostNetwork: true` | Such Pods do not use Workload Identity Federation for GKE |

### GitHub Actions to Google Cloud (no keys)

```bash
gcloud iam workload-identity-pools create github \
  --project=YOUR_PROJECT_ID --location=global --display-name="GitHub Actions"
gcloud iam workload-identity-pools providers create-oidc payments-api \
  --project=YOUR_PROJECT_ID --location=global --workload-identity-pool=github \
  --issuer-uri="https://token.actions.githubusercontent.com" \
  --attribute-mapping="google.subject=assertion.sub,attribute.repository=assertion.repository,attribute.repository_owner=assertion.repository_owner" \
  --attribute-condition="assertion.repository_owner == 'YOUR_GITHUB_ORG'"
gcloud iam service-accounts add-iam-policy-binding YOUR_DEPLOYER_SA_EMAIL \
  --project=YOUR_PROJECT_ID --role=roles/iam.workloadIdentityUser \
  --member="principalSet://iam.googleapis.com/projects/YOUR_PROJECT_NUMBER/locations/global/workloadIdentityPools/github/attribute.repository/YOUR_GITHUB_ORG/payments-api"
```

**Blast radius:** the attribute condition is the only gate into the pool; without one, any GitHub repository can present a token. The binding lets every workflow in `YOUR_GITHUB_ORG/payments-api` act as the deployer service account. **Rollback:** `gcloud iam service-accounts remove-iam-policy-binding` with the same member and role. **Confirm before running.**

```yaml
permissions:
  contents: read
  id-token: write   # lets the job request the GitHub OIDC token that Google exchanges

steps:
  - uses: actions/checkout@3d3c42e5aac5ba805825da76410c181273ba90b1  # v7.0.1
  - uses: google-github-actions/auth@9f7340860df7cdfaba9f643d21e26ff0024a5e77  # v3.1.0
    with:
      project_id: YOUR_PROJECT_ID
      workload_identity_provider: projects/YOUR_PROJECT_NUMBER/locations/global/workloadIdentityPools/github/providers/payments-api
      service_account: YOUR_DEPLOYER_SA_EMAIL
```

For kubectl in the same job, a step after `auth` runs Google's GKE credentials action (pinned to a full commit SHA like the steps above, with `cluster_name: payments-prod` and `location: europe-west4`), which configures kubectl for the steps after it; those then run kubectl, for example `kubectl --namespace payments get deployments`.

[//]: # (full-plugin-only)

```yaml
steps:
  # ...checkout and auth as above, then:
  - uses: google-github-actions/get-gke-credentials@3da1e46a907576cefaa90c484278bb5b259dd395  # v3.0.0
    with:
      cluster_name: payments-prod
      location: europe-west4
  - run: kubectl --namespace payments get deployments
```

[//]: # (/full-plugin-only)

Checkout must run before `auth`. Omit `service_account` for direct federation and grant roles to the `principalSet://` member instead. Workflow hardening: `/platform-skills:github-actions`.

---

## Mode: iam

**Triggers:** IAM, role, least privilege, roles/editor, roles/owner, over-permissioned, audit bindings, basic role

```bash
# ❌ Overly permissive: a basic role on the whole project for one workload
gcloud projects add-iam-policy-binding YOUR_PROJECT_ID \
  --role=roles/editor \
  --member="serviceAccount:YOUR_PAYMENTS_API_SA_EMAIL"

# ✅ Least privilege: one predefined role on the one bucket the workload reads
gcloud storage buckets add-iam-policy-binding gs://payments-invoices-prod \
  --role=roles/storage.objectViewer \
  --member="serviceAccount:YOUR_PAYMENTS_API_SA_EMAIL"
```

| Task | Role | Grant on |
|---|---|---|
| Get cluster details for kubectl access, list clusters | `roles/container.clusterViewer` | Project |
| Read-only view of resources inside clusters | `roles/container.viewer` | Project |
| Deploy Kubernetes objects | `roles/container.developer`, or `clusterViewer` plus a namespaced RBAC RoleBinding | Project / namespace |
| Create and upgrade clusters | `roles/container.clusterAdmin` | Project |
| Node service account | `roles/container.defaultNodeServiceAccount` | Project |

Narrowing order: add the narrow binding, verify the workload, then remove the broad one with `gcloud projects remove-iam-policy-binding` (same member and role). **Blast radius of the removal:** everything else that principal did through the broad role stops working, and role changes take about two minutes, sometimes seven or more, to propagate. **Rollback:** add the binding again. **Confirm before removing.** Audit commands and role recommendations are in the reference.

---

## Mode: debug

**Triggers:** 403, permission denied, cannot authenticate, kubectl auth plugin not found, no Auth Provider found, denied by autogke, i/o timeout

Answer in the handbook's shape: **Problem, Evidence to collect, Common causes, Fix, Prevention, Rollback.** Collect evidence before proposing a fix. Full runbooks: `references/gcp.md` → Troubleshooting.

| Symptom | First evidence | Usual cause |
|---|---|---|
| Pod gets 403 or cannot authenticate to a Google API | `gcloud container clusters describe ... --format="value(workloadIdentityConfig.workloadPool)"` and the resource's IAM policy | No workload pool, node pool not on `GKE_METADATA`, wrong namespace, ServiceAccount or project number in the principal, or a binding made minutes ago |
| kubectl reports the GKE auth plugin executable `not found`, or `no Auth Provider found for name "gcp"` | Run the plugin with `--version` | Plugin missing after a gcloud CLI or kubectl change, or kubectl's entry for the cluster still names the old built-in `gcp` provider |
| `denied by autogke-pod-limit-constraints` | `kubectl describe` on the ReplicaSet or Job | Request above an Autopilot maximum (for example more than 10Gi of ephemeral storage) |
| `Unable to connect to the server: ... i/o timeout` | The cluster's authorized networks and endpoint configuration | Client IP not in the authorized networks, or the cluster entry kubectl uses points at an endpoint the client cannot reach |

Anything outside these four: `/platform-skills:debug`; in-cluster symptoms: `/platform-skills:kubernetes debug`.

---

## Corner cases

| What you see | Why | How to check | What to do |
|---|---|---|---|
| Pods on new node pools authenticate, Pods on older pools get 403 | Setting the workload pool on a cluster leaves existing node pools unaffected | `gcloud container node-pools describe POOL --cluster=payments-prod --location=europe-west4 --format="value(config.workloadMetadataConfig.mode)"` for each pool | Update each old pool to `GKE_METADATA`. Show the command and ask first: it switches every workload in the pool at once |
| A binding exists, the Pod still gets 403 | The principal takes the project number after `projects/` and the project ID in the pool name `PROJECT_ID.svc.id.goog` | Compare the member in the resource's IAM policy with `gcloud projects describe YOUR_PROJECT_ID --format="value(projectNumber)"` | Re-create the binding with the right pair, after the user agrees |
| A renamed or deleted GitHub organization or repository is still trusted | Someone else may claim the freed name, and a condition on a name then matches them | The `--attribute-condition` the provider was created with | Map and test the numeric `*_id` claims, such as `repository_id`, instead of names |
| Direct federation holds the role, one API still refuses | Some Google Cloud products have API limitations with direct resource access | Whether the workflow's `auth` step sets `service_account` | Use service account impersonation for that call |
| An HCP Terraform run is refused with a direct grant | Direct resource access is not supported for HCP Terraform | The member of the grant: `principalSet://` or a service account | Grant through service account impersonation |

Sources, read 2026-12-12: [Workload Identity Federation for GKE](https://docs.cloud.google.com/kubernetes-engine/docs/how-to/workload-identity), [federation with deployment pipelines](https://docs.cloud.google.com/iam/docs/workload-identity-federation-with-deployment-pipelines).

---

## Reference

Full guidance: `references/gcp.md`

- Terraform for the same resources: `/platform-skills:terraform`
- Workloads, RBAC and network policy inside the cluster: `/platform-skills:kubernetes`
- In-cluster secrets strategy: `/platform-skills:secrets`
- Not covered in this draft: landing zones, organization policy, VPC design, Terraform examples for Google Cloud.
