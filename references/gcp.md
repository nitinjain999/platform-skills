---
title: Google Cloud
custom_edit_url: null
---

# Google Cloud Reference

Preview in 2.0.0: a first draft, checked against Google Cloud documentation on 2026-12-12 but not yet exercised against a live project. Report problems as issues.

GKE cluster decisions, keyless identity and least-privilege IAM on Google Cloud. The interactive workflow is `/platform-skills:gcp`.

## Contents

- Scope and conventions
- GKE: Autopilot or Standard
- Release channels and upgrades
- Node pools
- Private nodes and control-plane access
- kubectl access
- Workload Identity Federation for GKE
- Workload Identity Federation for GitHub Actions
- Least-privilege IAM
- Troubleshooting
- Not covered in this draft
- Further reading

## Scope and conventions

Clusters, node pools, identity pools and IAM bindings belong in Terraform (`/platform-skills:terraform`); workloads, RBAC and network policy belong in Git (`/platform-skills:gitops`, `/platform-skills:kubernetes`). The `gcloud` commands here show what each setting does and serve for diagnosis.

- `YOUR_PROJECT_ID`, `YOUR_PROJECT_NUMBER` and `YOUR_GITHUB_ORG` are placeholders, and so are the service-account email addresses `YOUR_NODE_SA_EMAIL` (the node service account), `YOUR_DEPLOYER_SA_EMAIL` (`gha-deployer`, the one GitHub Actions acts as) and `YOUR_PAYMENTS_API_SA_EMAIL` (the payments workload's); `gcloud iam service-accounts list --project=YOUR_PROJECT_ID` prints each email. Everything else is an example value (`payments-prod`, `europe-west4`, namespace `payments`).
- Commands are marked **read-only** or **mutating**. A mutating command carries its blast radius and rollback, and is run only after the project's owner confirms it.
- No command here creates, downloads or prints a credential. Federation replaces service account keys throughout.
- Install the gcloud CLI from [Google's install page](https://cloud.google.com/sdk/docs/install) and the kubectl authentication plugin from [Install required plugins](https://cloud.google.com/kubernetes-engine/docs/how-to/cluster-access-for-kubectl#install_plugin).

## GKE: Autopilot or Standard

| Scenario | Recommended | Reason |
|---|---|---|
| No team to operate nodes; ordinary stateless or stateful services | Autopilot | GKE manages node configuration, autoscaling, auto-upgrade, auto-repair and the security constraints |
| Privileged containers, `hostNetwork`, or `hostPath` volumes in write mode | Standard | Autopilot blocks privileged containers (verified partner workloads excepted), allows no `hostNetwork`, and allows `hostPath` only read-only under `/var/log/` |
| Zonal cluster | Standard | Autopilot clusters are regional |
| Ubuntu or Windows Server nodes | Standard | Autopilot runs Container-Optimized OS with containerd only |
| You choose the node upgrade strategy or machine types per pool | Standard | You create and manage node pools; upgrade strategies are configurable |
| Mostly ordinary workloads, a few needing Standard features | Standard with an Autopilot ComputeClass | A Standard cluster can run some workloads in Autopilot mode on nodes GKE manages |

| Area | Autopilot | Standard |
|---|---|---|
| Billing | Pod-based for general-purpose Pods; node-based for Pods that select specific hardware | Compute Engine pricing for the nodes |
| Node auto-upgrade, auto-repair, surge upgrades | Always on | On by default with release channels; strategy configurable |
| Workload Identity Federation for GKE | Always on | Optional: enable per cluster and node pool |
| Resource requests | Defaults applied; minimums and maximums enforced | Whatever you set |

## Release channels and upgrades

### Channels

| Channel | Minor version available | Becomes auto-upgrade target | Use for |
|---|---|---|---|
| Rapid | 1-2 weeks after upstream GA | 1-2 months after release to Rapid | Pre-production testing. Versions are excluded from the GKE SLA |
| Regular (default) | About 2 months after Rapid | About 3 months after release to Regular | Most users; balance of features and stability |
| Stable | 3-4 months after Regular | About 2 months after release to Stable | Production that puts stability before new features |
| Extended | Aligned with Regular | Aligned with Regular | Staying on a minor version for up to 24 months, at an additional fee during the extended period |
| No channel | — | — | Deprecated. Removed on June 14, 2027; clusters still unenrolled move to Stable |

Keep non-production one channel ahead of production (for example Regular, then Stable). Critical security patches reach every channel.

```bash
# Read-only
gcloud container clusters describe payments-prod --location=europe-west4 \
  --format="value(releaseChannel.channel)"
gcloud container get-server-config --location=europe-west4

# Mutating: move the cluster to another channel
gcloud container clusters update payments-prod --location=europe-west4 \
  --release-channel stable
```

**Blast radius:** changes which versions GKE auto-upgrades the control plane and nodes to; nothing restarts at once. **Rollback:** the same command with the previous channel. **Confirm before running.**

### Control when upgrades happen

```bash
# Mutating: recurring maintenance window, weekends from 01:00 UTC for four hours (the minimum length)
gcloud container clusters update payments-prod --location=europe-west4 \
  --maintenance-window-start 2026-12-19T01:00:00Z \
  --maintenance-window-duration PT4H \
  --maintenance-window-recurrence 'FREQ=WEEKLY;BYDAY=SA,SU'

# Mutating: freeze all upgrades over year end
gcloud container clusters update payments-prod --location=europe-west4 \
  --add-maintenance-exclusion-name year-end-freeze \
  --add-maintenance-exclusion-start 2026-12-18T00:00:00Z \
  --add-maintenance-exclusion-end 2027-01-05T00:00:00Z \
  --add-maintenance-exclusion-scope no_upgrades
```

| Exclusion scope | Blocks | Maximum length |
|---|---|---|
| `no_upgrades` | All automatic upgrades | 90 days; keep it under 30 so the cluster does not miss critical patches |
| `no_minor_upgrades` | Minor upgrades of control plane and nodes; patches continue | Until the minor version's end of support |
| `no_minor_or_node_upgrades` | Minor upgrades and all node upgrades; control-plane patches continue | Until the minor version's end of support |

**Blast radius:** scheduling only; an exclusion that outlives its purpose leaves the cluster unpatched. **Rollback:** `--remove-maintenance-exclusion year-end-freeze` or `--clear-maintenance-window` on the same update command. **Confirm before running.**

### Manual upgrade

Upgrading ahead of the auto-upgrade date gives control over timing; GKE skips clusters already on the target version. Node pools can be no more than two minor versions behind the control plane.

```bash
# Mutating, step 1: control plane
gcloud container clusters upgrade payments-prod --master \
  --location=europe-west4 --cluster-version=YOUR_TARGET_VERSION

# Read-only: watch the operation
gcloud container operations list --location=europe-west4

# Mutating, step 2: one node pool at a time
gcloud container clusters upgrade payments-prod --node-pool=general \
  --location=europe-west4
```

- **Blast radius, control plane:** after a one-step minor upgrade the control plane cannot return to the previous minor version. A downgrade to an earlier patch of the same minor is possible while that patch is available.
- **Blast radius, node pool:** with the default surge strategy (maxSurge=1, maxUnavailable=0) GKE provisions a new node, then cordons and drains an old one, respecting PodDisruptionBudgets. Every Pod in the pool is rescheduled.
- **Verify:** `kubectl get nodes` shows the new version on every node.
- **Rollback:** for an upgrade in flight, `gcloud container operations cancel OPERATION_ID --location=europe-west4`, then `gcloud container node-pools rollback general --cluster payments-prod --location=europe-west4`. A completed node pool upgrade is reversed by downgrading the pool, not by rollback.
- **Confirm before each step.** Deprecated-API and PodDisruptionBudget checks before an upgrade: `/platform-skills:cluster-upgrade`.

## Node pools

Standard clusters only.

```bash
# Read-only
gcloud container node-pools list --cluster payments-prod --location=europe-west4

# Mutating: an autoscaled pool with its own service account
gcloud container node-pools create general \
  --cluster=payments-prod --location=europe-west4 \
  --machine-type=e2-standard-4 \
  --enable-autoscaling --min-nodes=1 --max-nodes=5 \
  --workload-metadata=GKE_METADATA \
  --service-account=YOUR_NODE_SA_EMAIL \
  --max-surge-upgrade=1 --max-unavailable-upgrade=0
```

- `--min-nodes` and `--max-nodes` are per zone. `--total-min-nodes` and `--total-max-nodes` set limits for the whole pool instead.
- `--workload-metadata=GKE_METADATA` is the default once the cluster has a workload pool; passing it makes creation fail loudly when the cluster has none.
- `--service-account`: by default nodes run as the Compute Engine default service account, which may carry more permissions than GKE needs. A dedicated node service account needs `roles/container.defaultNodeServiceAccount` on the project and nothing else. Application access goes through Workload Identity Federation for GKE, never through the node service account.

**Blast radius:** new billable nodes in every zone of the pool; existing pools and Pods are untouched. **Verify:** `gcloud container node-pools describe general --cluster=payments-prod --location=europe-west4`. **Rollback:** `gcloud container node-pools delete general --cluster=payments-prod --location=europe-west4`, which drains the pool's nodes and deletes the Pods on them, so move workloads first. **Confirm before running.**

## Private nodes and control-plane access

Two separate decisions: whether nodes have external IP addresses, and which paths reach the control plane.

**Nodes.** `--enable-private-nodes` gives nodes internal addresses only. To pull images from a registry outside Google Cloud they need outbound internet access through Cloud NAT. On an existing Standard cluster the setting applies to new node pools only; on Autopilot it takes effect after nodes are rescheduled, which can take hours.

**Control plane.** It has a DNS-based endpoint and IP-based endpoints (internal, and optionally external).

| Need | Setting | Access decided by |
|---|---|---|
| Reach the control plane without bastions or allowlists | `--enable-dns-access` | IAM permission `container.clusters.connect` (in `roles/container.developer` and `roles/container.viewer`) |
| Keep the external IP endpoint but restrict it | `--enable-master-authorized-networks --master-authorized-networks CIDR,...` | Source IP |
| No external IP endpoint | `--enable-private-endpoint` | Source inside the VPC or connected networks |
| No IP-based endpoints at all | `--no-enable-ip-access` | DNS-based endpoint only |

If the IP-based external endpoint is enabled and no authorized networks are configured, the control plane is reachable from any external IP address. Treat that state as a finding.

```bash
# Read-only: which CIDR blocks may reach the IP-based endpoint
gcloud container clusters describe payments-prod \
  --location=europe-west4 --project=YOUR_PROJECT_ID \
  --format "flattened(controlPlaneEndpointsConfig.ipEndpointsConfig.authorizedNetworksConfig.cidrBlocks[])"

# Mutating: a new Autopilot cluster with private nodes, the DNS endpoint and one authorized range
gcloud container clusters create-auto payments-prod \
  --project=YOUR_PROJECT_ID --location=europe-west4 \
  --release-channel=regular \
  --enable-private-nodes --enable-dns-access \
  --enable-master-authorized-networks \
  --master-authorized-networks 203.0.113.0/24

# Mutating: add the DNS-based endpoint to an existing cluster
gcloud container clusters update payments-prod --location=europe-west4 \
  --enable-dns-access
```

- **Blast radius:** creating a cluster adds a billable cluster and changes nothing existing. On an existing cluster, `--enable-private-endpoint`, `--no-enable-ip-access` and a shortened authorized-networks list each cut off clients that used the removed path. Enabling the DNS endpoint adds a path and removes none.
- **Verify:** `gcloud container clusters describe payments-prod --location=europe-west4` shows the `controlPlaneEndpointsConfig` block; then `kubectl get namespaces` from each client location that must keep working.
- **Rollback:** `gcloud container clusters update` with the previous flags. Record the describe output before the change.
- **Confirm before running.** Move clients to the new path first, remove the old path second.

## kubectl access

If this session has a Kubernetes connector (an MCP server the user connected for cluster access), read the cluster through its tools. Otherwise the user points kubectl at the cluster themselves, the way their team does, and says which context to use. Check it with `kubectl config current-context`, then `kubectl get namespaces`, before the first command that changes anything.

kubectl authenticates to GKE through Google's kubectl authentication plugin, a client-go credential plugin that supplies short-lived tokens for the gcloud CLI's active account. Nobody copies a key or token by hand. For kubectl to reach a GKE cluster:

- The gcloud CLI has an active account: `gcloud config get-value account` names it.
- The plugin is installed and on PATH: it prints a version when run with `--version`.
- kubectl has an entry for the cluster that calls the plugin and points at an endpoint the client can reach. The user creates that entry the way their team does.

The endpoint the entry uses is chosen when the entry is created: by default the canonical endpoint (the external IP if enabled, else the internal IP, else the DNS address). `--dns-endpoint` selects the DNS-based endpoint (IAM-governed access, which needs `container.clusters.connect`); `--internal-ip` is for clients inside the VPC or a connected network.

The caller needs `container.clusters.get`; the least-privileged role with it is `roles/container.clusterViewer`. What the caller may do inside the cluster is decided by Kubernetes RBAC, or by IAM roles such as `roles/container.developer` when no RBAC rule matches.

[//]: # (full-plugin-only)

With the user's yes, set up the entry with the gcloud CLI. The plugin uses the gcloud CLI's active account, or Application Default Credentials if configured.

```bash
# Read-only checks
gcloud auth list                       # which account is active
gke-gcloud-auth-plugin --version       # the plugin is installed and on PATH

# Writes one kubeconfig entry and switches the current context to it;
# add --dns-endpoint or --internal-ip to pick the endpoint
gcloud container clusters get-credentials payments-prod \
  --location=europe-west4 --project=YOUR_PROJECT_ID

# Read-only verification
kubectl config current-context
kubectl get namespaces
```

**Blast radius:** local only, but the current kubectl context changes, so the next kubectl command goes to this cluster. Say so before writing the entry on a machine that also holds other contexts. **Rollback:** `kubectl config use-context` with the previous context name; the other entries stay in the kubeconfig.

[//]: # (/full-plugin-only)

## Workload Identity Federation for GKE

A Pod's Kubernetes ServiceAccount becomes an IAM principal. IAM policies name that principal directly: no service account key, no reliance on the node service account.

```text
principal://iam.googleapis.com/projects/YOUR_PROJECT_NUMBER/locations/global/workloadIdentityPools/YOUR_PROJECT_ID.svc.id.goog/subject/ns/payments/sa/payments-api
```

The path uses the project **number**; the pool name uses the project **ID**.

**Identity sameness.** Clusters in one project share the pool. ServiceAccount `payments-api` in namespace `payments` is the same principal in every cluster of the project, so a binding made for production also applies to a development cluster in the same project. Keep environments in separate projects, or use IAM conditions to limit a binding to one cluster.

### Enable (Standard only)

Autopilot always has it enabled.

```bash
# Read-only
gcloud container clusters describe payments-prod --location=europe-west4 \
  --format="value(workloadIdentityConfig.workloadPool)"
gcloud container node-pools describe general --cluster=payments-prod --location=europe-west4 \
  --format="value(config.workloadMetadataConfig.mode)"

# Mutating, cluster level: existing node pools are unaffected, new pools use it
gcloud container clusters update payments-prod --location=europe-west4 \
  --workload-pool=YOUR_PROJECT_ID.svc.id.goog

# Mutating, node pool level
gcloud container node-pools update general \
  --cluster=payments-prod --location=europe-west4 \
  --workload-metadata=GKE_METADATA
```

- **Blast radius of the node pool update:** it takes effect at once for every Pod in the pool. Pods that relied on the node service account lose that access. Google's guidance is to create a new node pool and move workloads across when applications need changes.
- **Verify:** the two describe commands print `YOUR_PROJECT_ID.svc.id.goog` and `GKE_METADATA`.
- **Rollback:** `--workload-metadata=GCE_METADATA` on the node pool. Cluster level: `gcloud container clusters update payments-prod --location=europe-west4 --disable-workload-identity`, after every node pool is back on `GCE_METADATA`.
- **Confirm before running.**

### Bind a ServiceAccount to a role

```bash
# Read-only: the project number
gcloud projects describe YOUR_PROJECT_ID --format="value(projectNumber)"

# Mutating
kubectl create serviceaccount payments-api --namespace payments
gcloud storage buckets add-iam-policy-binding gs://payments-invoices-prod \
  --role=roles/storage.objectViewer \
  --member=principal://iam.googleapis.com/projects/YOUR_PROJECT_NUMBER/locations/global/workloadIdentityPools/YOUR_PROJECT_ID.svc.id.goog/subject/ns/payments/sa/payments-api \
  --condition=None
```

```yaml
# Pod template of the Deployment
spec:
  serviceAccountName: payments-api                   # the principal in the IAM binding
  nodeSelector:                                      # Standard only; Autopilot rejects this selector
    iam.gke.io/gke-metadata-server-enabled: "true"
  containers:
    - name: api
      image: europe-west4-docker.pkg.dev/YOUR_PROJECT_ID/payments-images/payments-api:1.14.2
      resources:
        requests:
          cpu: 500m
          memory: 1Gi
```

- **Blast radius:** read access to every object in the bucket for every Pod that runs as `payments/payments-api` in any cluster of the project.
- **Verify:** the application's own read succeeds. For an explicit check, run a Pod with the same ServiceAccount from an image that contains the gcloud CLI and list the bucket with `gcloud storage ls gs://payments-invoices-prod`. Role grants usually propagate in about two minutes and can take seven or more.
- **Rollback:** `gcloud storage buckets remove-iam-policy-binding gs://payments-invoices-prod` with the same `--role` and `--member`.
- **Confirm before running.**

### Alternative: link to an IAM service account

Only for Google Cloud APIs where the federated principal has limitations. Both halves are required, and the IAM Service Account Credentials API must be enabled in the cluster's project.

```bash
# Mutating
gcloud iam service-accounts add-iam-policy-binding \
  YOUR_PAYMENTS_API_SA_EMAIL \
  --role roles/iam.workloadIdentityUser \
  --member "serviceAccount:YOUR_PROJECT_ID.svc.id.goog[payments/payments-api]"

kubectl annotate serviceaccount payments-api --namespace payments \
  iam.gke.io/gcp-service-account=YOUR_PAYMENTS_API_SA_EMAIL
```

## Workload Identity Federation for GitHub Actions

The workflow presents GitHub's OIDC token; Google exchanges it for short-lived credentials. No service account key is stored in GitHub.

### Pool and provider

```bash
# Mutating: one pool, one provider
gcloud iam workload-identity-pools create github \
  --project=YOUR_PROJECT_ID --location=global \
  --display-name="GitHub Actions"

gcloud iam workload-identity-pools providers create-oidc payments-api \
  --project=YOUR_PROJECT_ID --location=global \
  --workload-identity-pool=github \
  --issuer-uri="https://token.actions.githubusercontent.com" \
  --attribute-mapping="google.subject=assertion.sub,attribute.repository=assertion.repository,attribute.repository_owner=assertion.repository_owner" \
  --attribute-condition="assertion.repository_owner == 'YOUR_GITHUB_ORG'"

# Read-only: the value for the workflow's workload_identity_provider input
gcloud iam workload-identity-pools providers describe payments-api \
  --project=YOUR_PROJECT_ID --location=global \
  --workload-identity-pool=github --format="value(name)"
```

- **The attribute condition is mandatory in practice.** GitHub uses one issuer URL for all its tenants, so the issuer proves only that the token came from GitHub; the condition admits only your organization. To admit one branch only: `assertion.repository_owner == 'YOUR_GITHUB_ORG' && assertion.ref == 'refs/heads/main'`.
- **Map every claim you intend to use.** A claim missing from `--attribute-mapping` cannot appear in a condition or in a `principalSet://` member.
- **Names can be re-registered** after an organization or repository is deleted. Google recommends the numeric `repository_id` and `repository_owner_id` claims where that risk matters.
- Creating pools and providers needs `roles/iam.workloadIdentityPoolAdmin` on the project.

**Blast radius:** the provider alone grants nothing; access exists only where an IAM binding names the pool's principals. **Rollback:** `gcloud iam workload-identity-pools providers delete payments-api --project=YOUR_PROJECT_ID --location=global --workload-identity-pool=github`. **Confirm before running.**

### Grant access

```bash
# Mutating, direct federation: this repository may create objects in one bucket, and nothing else
gcloud storage buckets add-iam-policy-binding gs://payments-release-artifacts \
  --role=roles/storage.objectCreator \
  --member="principalSet://iam.googleapis.com/projects/YOUR_PROJECT_NUMBER/locations/global/workloadIdentityPools/github/attribute.repository/YOUR_GITHUB_ORG/payments-api"

# Mutating, impersonation: this repository may act as the deployer service account
gcloud iam service-accounts create gha-deployer \
  --project=YOUR_PROJECT_ID --display-name="GitHub Actions deployer"
gcloud iam service-accounts add-iam-policy-binding \
  YOUR_DEPLOYER_SA_EMAIL \
  --project=YOUR_PROJECT_ID --role=roles/iam.workloadIdentityUser \
  --member="principalSet://iam.googleapis.com/projects/YOUR_PROJECT_NUMBER/locations/global/workloadIdentityPools/github/attribute.repository/YOUR_GITHUB_ORG/payments-api"
gcloud projects add-iam-policy-binding YOUR_PROJECT_ID \
  --role=roles/container.clusterViewer \
  --member="serviceAccount:YOUR_DEPLOYER_SA_EMAIL" \
  --condition=None
```

Direct federation has the fewest moving parts, but not every Google Cloud resource accepts `principalSet://` members and the action cannot mint OAuth 2.0 access tokens or ID tokens that way. Impersonation gives an identity Kubernetes RBAC can name, at the cost of one more object to guard.

- **Blast radius:** every workflow in `YOUR_GITHUB_ORG/payments-api` that can request an OIDC token gets the access, on any branch. Narrow with the branch condition above. A GitHub protected environment adds an approval gate to the jobs that declare it; it does not restrict other workflows in the repository.
- **Rollback:** the matching `remove-iam-policy-binding` command with the same member and role.
- **Confirm before running.**

### Namespaced deploy rights instead of a project-wide role

`roles/container.clusterViewer` lets the deployer fetch credentials and nothing more. Kubernetes RBAC then grants exactly the namespace it deploys to. An IAM service account is an RBAC `User` named by its email address.

```yaml
apiVersion: rbac.authorization.k8s.io/v1
kind: Role
metadata:
  name: deployer
  namespace: payments
rules:
  - apiGroups: ["apps"]
    resources: ["deployments"]
    verbs: ["get", "list", "watch", "create", "patch", "update"]
---
apiVersion: rbac.authorization.k8s.io/v1
kind: RoleBinding
metadata:
  name: gha-deployer
  namespace: payments
subjects:
  - kind: User
    name: YOUR_DEPLOYER_SA_EMAIL
roleRef:
  apiGroup: rbac.authorization.k8s.io
  kind: Role
  name: deployer
```

### Workflow

```yaml
name: deploy-payments-api

on:
  push:
    branches: [main]

permissions: {}

jobs:
  deploy:
    runs-on: ubuntu-latest
    environment: production          # approval gate: required reviewers confirm before the job gets credentials
    permissions:
      contents: read
      id-token: write                # lets the job request the GitHub OIDC token that Google exchanges
    steps:
      - uses: actions/checkout@3d3c42e5aac5ba805825da76410c181273ba90b1  # v7.0.1
        with:
          persist-credentials: false

      # Checkout must come first: it cleans the workspace, which would undo what auth sets up there for later steps
      - uses: google-github-actions/auth@7c6bc770dae815cd3e89ee6cdf493a5fab2cc093  # v3.0.0
        with:
          project_id: YOUR_PROJECT_ID
          workload_identity_provider: projects/YOUR_PROJECT_NUMBER/locations/global/workloadIdentityPools/github/providers/payments-api
          service_account: YOUR_DEPLOYER_SA_EMAIL
```

The job's remaining steps run Google's GKE credentials action (pinned to a full commit SHA like the steps above, with `cluster_name: payments-prod` and `location: europe-west4`), which configures kubectl for the steps after it, and then apply the manifest with `kubectl --namespace payments apply -f k8s/deployment.yaml`.

[//]: # (full-plugin-only)

```yaml
      # ...the deploy job's steps, continued after auth
      - uses: google-github-actions/get-gke-credentials@3da1e46a907576cefaa90c484278bb5b259dd395  # v3.0.0
        with:
          cluster_name: payments-prod
          location: europe-west4

      - name: Apply the Deployment
        run: kubectl --namespace payments apply -f k8s/deployment.yaml
```

[//]: # (/full-plugin-only)

- `project_id`, `workload_identity_provider` and `service_account` are identifiers, not secrets. Without `service_account` the action uses direct federation.
- The GKE credentials step needs at least `roles/container.clusterViewer`, and the action configures kubectl for every later step in the job. Its `use_dns_based_endpoint` and `use_internal_ip` inputs serve clusters without an external endpoint.
- **Blast radius:** every push to `main` changes the production Deployment once the environment's reviewers approve; the job can touch Deployments in `payments` only. **Rollback:** revert the commit; the workflow applies the previous manifest.

## Least-privilege IAM

```bash
# ❌ Overly permissive: a basic role on the whole project for one workload.
#    Basic roles include thousands of permissions across all Google Cloud services.
gcloud projects add-iam-policy-binding YOUR_PROJECT_ID \
  --role=roles/editor \
  --member="serviceAccount:YOUR_PAYMENTS_API_SA_EMAIL"

# ✅ Least privilege: one predefined role, on the one bucket the workload reads
gcloud storage buckets add-iam-policy-binding gs://payments-invoices-prod \
  --role=roles/storage.objectViewer \
  --member="serviceAccount:YOUR_PAYMENTS_API_SA_EMAIL"
```

Three questions narrow any binding: which role (the most limited predefined role that covers the task; Google's guidance is not to grant the basic roles `roles/owner`, `roles/editor` and `roles/viewer` in production unless there is no alternative), on which resource (the bucket, repository or service account rather than the project), and to which principal (one workload or one repository, not a whole pool).

| Role | Grants | Grant on |
|---|---|---|
| `roles/container.clusterViewer` | Get and list clusters; the least a caller needs for kubectl to connect | Project |
| `roles/container.viewer` | Read-only access to resources within clusters | Project |
| `roles/container.developer` | Access to Kubernetes API objects inside clusters | Project |
| `roles/container.clusterAdmin` | Management of clusters | Project |
| `roles/container.defaultNodeServiceAccount` | What a node service account needs for system tasks | Project |
| `roles/storage.objectViewer` | View and list objects | Bucket |
| `roles/storage.objectCreator` | Create objects; no view, delete or overwrite | Bucket |
| `roles/artifactregistry.reader` / `.writer` | Read artifacts / read and write artifacts | Repository |
| `roles/iam.workloadIdentityUser` | Lets a federated principal act as a service account | The service account |

GKE roles are granted on the project. To give one team one namespace, pair `roles/container.clusterViewer` with Kubernetes RBAC as shown above.

### Audit and narrow

```bash
# Read-only: who holds Editor on the project (repeat with roles/owner)
gcloud projects get-iam-policy YOUR_PROJECT_ID \
  --flatten="bindings[].members" \
  --filter="bindings.role=roles/editor" \
  --format="value(bindings.members)"

# Read-only: role recommendations based on observed use
gcloud recommender recommendations list \
  --location=global \
  --recommender=google.iam.policy.Recommender \
  --project=YOUR_PROJECT_ID \
  --format=json

# Mutating: remove the broad binding after the narrow one is in place and verified
gcloud projects remove-iam-policy-binding YOUR_PROJECT_ID \
  --role=roles/editor \
  --member="serviceAccount:YOUR_PAYMENTS_API_SA_EMAIL"
```

Order: add the narrow binding, wait for propagation (about two minutes, sometimes seven or more), verify the workload, then remove the broad binding.

- **Blast radius:** everything the principal did through the broad role and that the narrow role does not cover stops working. Read the role recommendations first: they are based on the permissions the principal actually used.
- **Rollback:** add the binding again with `gcloud projects add-iam-policy-binding`. Expect the same propagation delay.
- **Confirm before removing.**

Compliance note: SOC 2 and PCI DSS expect least-privilege access that is reviewed on a schedule. Keep the audit output with the review record.

## Troubleshooting

| Layer | Typical symptom | Start with |
|---|---|---|
| Client tooling | kubectl cannot produce credentials | Problem 2 |
| Control-plane access | kubectl times out | Problem 4 |
| Identity federation, IAM | Pod or pipeline cannot authenticate, or gets 403 | Problem 1 |
| Admission (Autopilot) | Workload rejected or changed on admission | Problem 3 |

### Problem 1: a Pod cannot reach a Google API through Workload Identity Federation for GKE

**Symptoms:**
- The application logs a 403 or "permission denied" from a Google API, or cannot obtain credentials.
- With a linked service account: `Permission 'iam.serviceAccounts.getAccessToken' denied on resource (or it may not exist)`.
- Token requests fail with `504 Gateway Timeout` or `context deadline exceeded`.

**Evidence to collect:** the two read-only describe commands under "Enable", then:

```bash
kubectl describe serviceaccount --namespace payments payments-api
kubectl describe pod --namespace payments YOUR_POD_NAME
gcloud storage buckets get-iam-policy gs://payments-invoices-prod
gcloud projects get-iam-policy YOUR_PROJECT_ID \
  --flatten="bindings[].members" \
  --filter="bindings.members:workloadIdentityPools/YOUR_PROJECT_ID.svc.id.goog"
kubectl describe networkpolicy --namespace payments
```

**Common causes:**

| Evidence | Cause |
|---|---|
| Workload pool is empty | Standard cluster without Workload Identity Federation for GKE |
| Node pool mode is not `GKE_METADATA` | The pool still serves the node service account's identity |
| The Pod's ServiceAccount is not the one in the binding | The workload runs as `default`, or the namespace or name in the principal is wrong |
| The principal has the project ID where the number belongs | Malformed principal: the binding does not match the workload |
| No binding on the resource the call targets | The role was granted on another resource |
| Binding is minutes old | IAM propagation: usually about two minutes, sometimes seven or more |
| Pod has `hostNetwork: true` | Host-network Pods do not use Workload Identity Federation for GKE |
| NetworkPolicy restricts egress | The metadata server is blocked: allow `169.254.169.252/32` port 988, or `169.254.169.254/32` port 80 on GKE Dataplane V2 |
| VPC egress is default-deny and requests time out | The GKE metadata server cannot reach `sts.googleapis.com` on port 443 |
| Annotation `iam.gke.io/gcp-service-account` present | Linked route: the `roles/iam.workloadIdentityUser` binding is missing, or the IAM Service Account Credentials API is not enabled |
| Failure only in the first seconds of a Pod's life | The metadata server was not ready yet |

**Fix:** correct the one thing the evidence shows: enable the pool or node pool mode, fix `serviceAccountName`, re-create the binding with the right principal on the right resource, allow the egress, or retry on startup. Each is a mutating change: confirm first.

**Validation:** the application's call succeeds; the target resource's IAM policy lists the exact principal.

**Prevention:** create node pools with `--workload-metadata=GKE_METADATA`; keep bindings in Terraform next to the workload's ServiceAccount name so the two cannot drift; have clients retry credential fetches on startup.

**Rollback:** remove a binding with the matching `remove-iam-policy-binding`; return a node pool with `--workload-metadata=GCE_METADATA`.

### Problem 2: kubectl cannot authenticate after a gcloud CLI or kubectl change

**Symptoms:**
- kubectl cannot run the GKE auth plugin: `Unable to connect to the server: getting credentials: exec: executable … not found`, or `exec: fork/exec …: no such file or directory` with the plugin's path
- `no Auth Provider found for name "gcp"`
- `WARNING: the gcp auth plugin is deprecated in v1.22+, unavailable in v1.25+; use gcloud instead.`

[//]: # (full-plugin-only)

The two plugin messages in full:

```text
Unable to connect to the server: getting credentials: exec: executable gke-gcloud-auth-plugin not found
exec: fork/exec /usr/lib/google-cloud-sdk/bin/gke-gcloud-auth-plugin: no such file or directory
```

[//]: # (/full-plugin-only)

**Evidence to collect:** whether the plugin runs (call it with `--version`), the kubectl client version (`kubectl version --client`), the gcloud CLI's active account (`gcloud config get-value account`) and the current context (`kubectl config current-context`).

[//]: # (full-plugin-only)

```bash
gke-gcloud-auth-plugin --version
kubectl version --client
gcloud auth list
kubectl config current-context
```

[//]: # (/full-plugin-only)

**Common causes:**

| Evidence | Cause |
|---|---|
| The plugin command is not found | The plugin was never installed, or the gcloud CLI was reinstalled through another channel (component manager, apt, yum) and the plugin was not |
| `no Auth Provider found for name "gcp"` | kubectl is built on client-go 1.26 or later, which no longer has the built-in provider that kubectl's entry for the cluster names |
| The deprecation warning | The client is older than 1.26 and still uses the built-in provider |
| The gcloud CLI shows no active account | The gcloud CLI is not signed in, so the plugin has no credentials to present |

**Fix:**
1. Install the plugin through the same channel as the gcloud CLI, following [Install required plugins](https://cloud.google.com/kubernetes-engine/docs/how-to/cluster-access-for-kubectl#install_plugin), and bring the gcloud CLI up to date.
2. Have the user recreate kubectl's entry for `payments-prod` the way their team does (see "kubectl access" above), so that the entry calls the plugin.
3. For a client older than 1.26, set the environment variable `USE_GKE_GCLOUD_AUTH_PLUGIN=True` where kubectl and the gcloud CLI run, then repeat step 2.

[//]: # (full-plugin-only)

With the user's yes, step 2 on a workstation is one gcloud CLI command. It rewrites the `payments-prod` entry in the kubeconfig and switches the current context to it. For step 3, set the variable in the shell profile so that later sessions keep it.

```bash
gcloud container clusters get-credentials payments-prod \
  --location=europe-west4 --project=YOUR_PROJECT_ID
```

[//]: # (/full-plugin-only)

**Validation:** `kubectl get namespaces` returns the list.

**Prevention:** build CI and workstation images with the gcloud CLI and the plugin from the same source. In GitHub Actions, Google's GKE credentials action by default configures kubectl with a short-lived access token instead of the plugin.

**Rollback:** the fix changes only kubectl's entry for `payments-prod`; the entries for other clusters stay as they were. If the current context changed, the user switches back to the previous one before the next kubectl command.

[//]: # (full-plugin-only)

`kubectl config use-context` with the previous context name switches back.

[//]: # (/full-plugin-only)

### Problem 3: an Autopilot cluster rejects or rewrites a workload's resource requests

**Symptoms:**
- A Deployment creates no Pods. Its ReplicaSet events show `[denied by autogke-pod-limit-constraints]`, for example: `Total ephemeral-storage requested by containers for workload '' is higher than the Autopilot maximum of '10Gi'.`
- Pods run with larger requests than the manifest states, and Pod-based billing follows the larger numbers.

**Evidence to collect:**

```bash
kubectl describe deployment/payments-api --namespace payments
kubectl describe replicaset --namespace payments
kubectl get pods --namespace payments --output yaml
```

Compare the `resources` block of a running Pod with the manifest in Git.

**Common causes** (general-purpose Pods; other ComputeClasses have their own limits):

| Evidence | Cause |
|---|---|
| Rejected, ephemeral storage | Total ephemeral storage across the Pod's containers, including containers that webhooks inject, exceeds 10 GiB |
| Rejected, CPU or memory | Above the general-purpose maximum: 30 vCPU or 110 GiB |
| Requests raised | Below the minimum: 50m CPU and 52 MiB on clusters that support bursting, 250m and 512 MiB on those that do not |
| One of CPU or memory raised | CPU-to-memory ratio outside 1:1 to 1:6.5; Autopilot increases the smaller resource |
| Requests appeared that nobody wrote | No requests set: defaults are 0.5 vCPU and 2 GiB memory, and 1 GiB ephemeral storage per container |
| Rejected for another reason | Privileged container, `hostNetwork`, or writable `hostPath`: a security constraint, not a resource limit |

**Fix:** set explicit requests inside the allowed range on every container, including sidecars. For more scratch space than 10 GiB, use a generic ephemeral volume. For more CPU or memory than the general-purpose maximum, select a ComputeClass that allows it, or run the workload on a Standard cluster.

**Validation:** Pods are created; a running Pod's requests equal the manifest's.

**Prevention:** require explicit requests in review or with a policy (`/platform-skills:kyverno`); account for containers that mesh and agent webhooks inject.

**Rollback:** re-apply the previous manifest from Git.

### Problem 4: kubectl times out reaching the control plane

**Symptoms:**
- `Unable to connect to the server: dial tcp IP_ADDRESS: connect: connection timed out`
- `Unable to connect to the server: dial tcp IP_ADDRESS: i/o timeout`

**Evidence to collect:** `kubectl config current-context`, the read-only authorized-networks command under "Private nodes and control-plane access", and the full `gcloud container clusters describe payments-prod --location=europe-west4` output. Ask where the client runs and which outgoing IP address it has.

**Common causes:**

| Evidence | Cause |
|---|---|
| The client's outgoing IP is not in the authorized networks | The client is new or its address changed |
| kubectl's entry for the cluster points at the external IP and the external endpoint is disabled | The entry predates `--enable-private-endpoint`, or was created without `--internal-ip` |
| IP access is disabled on the cluster | Only the DNS-based endpoint exists; the entry was created without `--dns-endpoint` |

**Fix, in order of preference:**
1. If the cluster has the DNS-based endpoint: the user recreates kubectl's entry for the cluster on that endpoint (`--dns-endpoint`, see "kubectl access"). The caller needs `container.clusters.connect`.
2. If the client is inside the VPC: the user recreates the entry on the internal IP (`--internal-ip`).

[//]: # (full-plugin-only)

With the user's yes, the gcloud CLI rewrites the cluster's kubeconfig entry for fix 1 or fix 2, and switches the current context to it:

```bash
# Fix 1: the DNS-based endpoint
gcloud container clusters get-credentials payments-prod \
  --location=europe-west4 --project=YOUR_PROJECT_ID --dns-endpoint

# Fix 2: the internal IP, from inside the VPC
gcloud container clusters get-credentials payments-prod \
  --location=europe-west4 --project=YOUR_PROJECT_ID --internal-ip
```

[//]: # (/full-plugin-only)

3. Otherwise add the client's range to the authorized networks:

```bash
# Mutating: the flag takes the whole list, so repeat the ranges already present
gcloud container clusters update payments-prod --location=europe-west4 \
  --enable-master-authorized-networks \
  --master-authorized-networks 203.0.113.0/24,198.51.100.17/32
```

**Blast radius:** a range left out of the list can lock out the clients that used it; a range that is too wide exposes the API server to more of the internet. **Confirm before running.**

**Validation:** `kubectl get namespaces` answers from the client that failed, and from one that worked before.

**Prevention:** prefer the DNS-based endpoint with IAM over growing IP allowlists; keep authorized networks in Terraform so the list is reviewed.

**Rollback:** run the update again with the list captured in the evidence step.

## Not covered in this draft

- Landing zones, folders, organization policy and VPC design.
- Terraform resources for anything above: use `/platform-skills:terraform` and the provider's documentation.
- A `principal://` subject in a Kubernetes RoleBinding for direct federation; the RBAC example uses the documented service account email form.
- Two-step control-plane upgrades, blue-green upgrades, Spot and tainted node pools, node auto-provisioning, custom ComputeClasses.
- Cloud NAT and firewall rule commands; deleting clusters, identity pools or service accounts.

## Further reading

- [Customize your network isolation](https://cloud.google.com/kubernetes-engine/docs/how-to/latest/network-isolation)
- [Authenticate to Google Cloud APIs from GKE workloads](https://cloud.google.com/kubernetes-engine/docs/how-to/workload-identity)
- [Workload Identity Federation with deployment pipelines](https://cloud.google.com/iam/docs/workload-identity-federation-with-deployment-pipelines)
- [google-github-actions/auth](https://github.com/google-github-actions/auth)
- Related handbook commands: `/platform-skills:kubernetes`, `/platform-skills:github-actions` and `/platform-skills:terraform`; the other clouds are in [Azure](azure.md) and [AWS](aws.md)
