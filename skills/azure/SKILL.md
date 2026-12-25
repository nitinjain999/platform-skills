---
name: azure
description: "Set up and review Azure Workload Identity, GitHub Actions OIDC, required tags, AKS and RBAC scope. Use when a pod or workflow needs Azure access without a secret, the AKS MC_ resource group lacks tags, or a service principal holds Owner. Not for Google Cloud: use gcp for that."
argument-hint: "[identity|tagging|aks|rbac|review] [description or Terraform snippet]"
title: "Azure Command"
sidebar_label: "azure"
custom_edit_url: null
---

# Azure Command

Structured guidance for Azure identity, resource governance, AKS platform patterns, and production-readiness review.

When this skill loads from a plain-language request instead of the typed command, treat that request as the input: pick the mode it implies and ask only for what it leaves out. However the skill was started, ask before each step that commits, pushes, posts to a pull request or issue, deletes something, or changes a cluster, a host, a cloud account or agent settings.

## Activation

```
/platform-skills:azure identity   # Workload Identity, OIDC federation, managed identities, Entra ID
/platform-skills:azure tagging    # common_tags pattern, Azure Policy enforce/remediate, AKS MC_ group
/platform-skills:azure aks        # AKS provisioning, add-ons, Flux/Argo bootstrap, node pools
/platform-skills:azure rbac       # role assignment scoping, custom roles, audit over-permissioned identities
/platform-skills:azure review     # production-readiness checklist for an Azure environment
```

---

## Interactive Wizard (fires when no mode is provided)

When invoked with no arguments, ask before proceeding:

**Q1 — Mode?**
```
What do you need?
  1. identity  — Workload Identity, OIDC federation for GitHub Actions, managed identities, Entra ID
  2. tagging   — common_tags baseline, Azure Policy enforcement, MC_ resource group, cost analysis
  3. aks       — AKS cluster provisioning, node pools, workload identity, Flux/Argo bootstrap
  4. rbac      — role assignment scoping, custom roles, audit over-permissioned identities
  5. review    — production-readiness checklist (tagging, RBAC, OIDC, protected environments)

Enter 1–5 or mode name:
```

**Q2 — Context** (after mode selected):
- **identity**: `What needs Azure access — a GitHub Actions workflow, an in-cluster workload, or a human team?`
- **tagging**: `Paste your Terraform module or describe the resource types you need to tag.`
- **aks**: `New cluster or modifying existing? What add-ons are needed (Flux, Argo CD, ESO, Linkerd)?`
- **rbac**: `Describe the identity (user, group, managed identity) and what it needs to do.`
- **review**: `Describe the environment — how many subscriptions, which workloads, any compliance requirements?`

---

## Mode: identity

**Triggers:** Workload Identity, OIDC, managed identity, service principal, federated credential, GitHub Actions Azure login, Entra ID, AADSTS70021, federated login fails

Read `references/azure.md` before responding.

### GitHub Actions OIDC federation (no long-lived secrets)

These commands change the Azure subscription: show them and run them only after the user says yes, or leave them for the user to run.

```bash
# Create a user-assigned managed identity
az identity create \
  --name github-actions-deploy \
  --resource-group platform-rg \
  --location northeurope

# Get the identity's client ID
CLIENT_ID=$(az identity show \
  --name github-actions-deploy \
  --resource-group platform-rg \
  --query clientId -o tsv)

# Add a federated credential — scoped to a specific repo and branch
az identity federated-credential create \
  --name github-main-branch \
  --identity-name github-actions-deploy \
  --resource-group platform-rg \
  --issuer https://token.actions.githubusercontent.com \
  --subject repo:org/repo:ref:refs/heads/main \
  --audience api://AzureADTokenExchange
```

GitHub Actions workflow:

```yaml
permissions:
  id-token: write
  contents: read

steps:
  - uses: azure/login@dd104cccd42cbd608de2c6d3d0c5822097a29b4e  # v3.1.1
    with:
      client-id: ${{ secrets.AZURE_CLIENT_ID }}
      tenant-id: ${{ secrets.AZURE_TENANT_ID }}
      subscription-id: ${{ secrets.AZURE_SUBSCRIPTION_ID }}
```

### AKS Workload Identity (in-cluster pods)

```hcl
# Terraform — user-assigned managed identity for a workload
resource "azurerm_user_assigned_identity" "app" {
  name                = "app-workload-identity"
  resource_group_name = azurerm_resource_group.this.name
  location            = var.location
}

# Federated credential — links the Kubernetes service account to the managed identity
# Requires azurerm >= 5.0.0. On 4.x and earlier this resource took parent_id plus
# resource_group_name; 5.0.0 replaced both with user_assigned_identity_id.
resource "azurerm_federated_identity_credential" "app" {
  name                      = "app-k8s-sa"
  user_assigned_identity_id = azurerm_user_assigned_identity.app.id
  audience                  = ["api://AzureADTokenExchange"]
  issuer                    = azurerm_kubernetes_cluster.this.oidc_issuer_url
  subject                   = "system:serviceaccount:app-team:app-sa"
}
```

Kubernetes service account with workload identity annotation:

```yaml
apiVersion: v1
kind: ServiceAccount
metadata:
  name: app-sa
  namespace: app-team
  annotations:
    azure.workload.identity/client-id: "<managed-identity-client-id>"
```

Pod label to opt in:

```yaml
spec:
  template:
    metadata:
      labels:
        azure.workload.identity/use: "true"
```

### Common identity mistakes

| Mistake | Fix |
|---|---|
| Using service principal secrets for GitHub Actions | Replace with OIDC federated credential |
| Forgetting `azure.workload.identity/use: "true"` label on pods | Add the label to the pod template spec |
| `subject` in federated credential does not match the SA namespace/name | `system:serviceaccount:<namespace>:<sa-name>` — must match exactly |
| Identity scoped at subscription level for app workloads | Scope role assignment to the resource group or specific resource |

### Debug a failed federated login

When `azure/login` or a pod's token exchange is rejected, compare what the credential holds with what the workload sends. Both commands only read:

```bash
# Every federated credential on the identity: issuer, subject and audiences
az identity federated-credential list \
  --identity-name github-actions-deploy \
  --resource-group platform-rg

# One credential in full
az identity federated-credential show \
  --name github-main-branch \
  --identity-name github-actions-deploy \
  --resource-group platform-rg
```

| Check | What Microsoft Entra requires |
|---|---|
| Timing | A token request in the first minutes after the credential is created can fail with `AADSTS70021: No matching federated identity record found for presented assertion.` while it propagates through the region. Wait, then retry |
| `subject` | Must equal the token's `sub` claim exactly. A wrong subject is created without error and only shows when the exchange fails. `repo:org/repo:ref:refs/heads/main` matches a run on `main` and no other ref |
| `issuer` | Must equal the token's `issuer` claim; leading or trailing whitespace blocks the exchange. For a pod it is the cluster's `oidc_issuer_url` |
| Audience | Exactly one value; `api://AzureADTokenExchange` is the recommended one |
| Wildcards | Not supported in any property of the credential |
| Limits | At most 20 federated credentials per identity. Creating several at once under one user-assigned identity fails with HTTP 409 Conflict: create them one after another |

`Issuer and subject combination already exists for this Managed Identity` (HTTP 400) means another credential on the identity already holds that pair: the `list` command finds it.

Corner cases from the same two pages:

| What you see | Why | How to check | What to do |
|---|---|---|---|
| HTTP 405 `Support for federated identity credentials not enabled` when creating the credential | The user-assigned identity is in a region where federated credentials are not supported (Malaysia South on the page dated 2026-11-19) | `location` in `az identity show --name <identity> --resource-group <rg>` | Create the identity in a supported region; resources in the other region can still use it |
| HTTP 409 `Conflict` when Terraform or a template adds several credentials to one identity | Concurrent writes under the same user-assigned identity are denied, and `azurerm` before 3.40.0 created them in parallel | The provider version in `versions.tf` | Use `azurerm` 3.40.0 or later, which creates them one after another; in ARM templates chain them with `dependsOn` |
| One identity needs more branches or environments than it can hold | Each credential matches one exact subject, wildcards are not supported, and an identity holds at most 20 | `az identity federated-credential list --identity-name <identity> --resource-group <rg>` | Split the workloads across identities. `--claims-matching-expression-value` takes a wildcard-based expression, but it is marked Preview and cannot be combined with `--subject` |

Source: Microsoft Learn, [workload identity federation considerations](https://learn.microsoft.com/en-us/entra/workload-id/workload-identity-federation-considerations) and [`az identity federated-credential`](https://learn.microsoft.com/en-us/cli/azure/identity/federated-credential).

---

## Mode: tagging

**Triggers:** tags, tagging, common_tags, Azure Policy, MC_, cost allocation, chargeback, compliance tags

Read `references/azure.md` → Tagging resources section before responding.

### Shared locals pattern (Terraform)

```hcl
# variables.tf
variable "common_tags" {
  description = "Baseline tags merged into every resource. Keys are defined by the organization."
  type        = map(string)
}

# locals.tf
locals {
  common_tags = var.common_tags
}

# Every resource uses merge — resource-level tags extend the baseline
resource "azurerm_kubernetes_cluster" "this" {
  name                = var.cluster_name
  location            = var.location
  resource_group_name = azurerm_resource_group.this.name

  tags = merge(local.common_tags, {
    component = "aks-control-plane"
  })
}
```

### AKS managed resource group tagging

AKS copies the cluster's tags to the node resource group (`MC_*`) and to the cluster's related resources (route table, load balancer, network security group, public IP). It does not copy them to node pools, so tag each node pool as well:

```hcl
resource "azurerm_kubernetes_cluster" "this" {
  node_resource_group = "mc-${var.cluster_name}-nodes"

  # Reaches the node resource group and the cluster's related resources
  tags = merge(local.common_tags, {
    component = "aks-control-plane"
  })

  default_node_pool {
    # Reaches the scale set and its instances; cluster tags do not
    tags = merge(local.common_tags, {
      component = "aks-system-nodes"
    })
  }
}
```

**Validation** (read-only):

```bash
az aks show --resource-group platform-rg --name platform-aks --query '[tags]'
az aks show --resource-group platform-rg --name platform-aks --query 'agentPoolProfiles[].{nodepoolName:name,tags:tags}'
```

### Azure Policy — enforce required tags

These commands change the Azure subscription: show them and run them only after the user says yes, or leave them for the user to run.

```bash
# Start with audit during rollout, then switch to deny once estate is clean
az policy assignment create \
  --name "require-team-tag" \
  --display-name "Require team tag on all resources" \
  --policy "/providers/Microsoft.Authorization/policyDefinitions/<built-in-id>" \
  --scope "/subscriptions/<subscription-id>" \
  --enforcement-mode DoNotEnforce   # change to Default when ready to enforce

# Remediate existing non-compliant resources
az policy remediation create \
  --name "tag-remediation-$(date +%Y%m%d)" \
  --policy-assignment <assignment-id> \
  --resource-discovery-mode ExistingNonCompliant
```

**Validation:**
```bash
# Check compliance state
az policy state summarize --subscription <subscription-id> \
  --filter "policyDefinitionName eq '<policy-id>'"
```

### Tagging corner cases

| What you see | Why | How to check | What to do |
|---|---|---|---|
| Tags disappear from the cluster after someone adds one | `az aks update --tags` replaces the whole tag set; it does not merge. `az aks nodepool update --tags` does the same for a node pool | `az aks show --resource-group <rg> --name <cluster> --query '[tags]'` | Pass the full set every time, or change tags only through Terraform |
| Scale sets and VMs carry no cost tags although the cluster does | Cluster tags do not reach node pools; node pool tags reach the scale set and its instances | `az aks show --resource-group <rg> --name <cluster> --query 'agentPoolProfiles[].{nodepoolName:name,tags:tags}'` | Set `tags` on `default_node_pool` and on every `azurerm_kubernetes_cluster_node_pool` |
| Two spellings of one key (`CostCenter`, `costcenter`) and only one value survives | Tag keys are case-insensitive and values are case-sensitive; when keys differ only in case, AKS uses them in alphabetical order | Compare the keys in `common_tags` with the tags on the resource | Keep one spelling of each key in `common_tags` |

Source: Microsoft Learn, [Use Azure tags in AKS](https://learn.microsoft.com/en-us/azure/aks/use-tags).

---

## Mode: aks

**Triggers:** AKS, cluster, node pool, provision, bootstrap, Flux on AKS, Argo on AKS, add-ons

Read `references/azure.md` before responding.

### Terraform AKS baseline

```hcl
resource "azurerm_kubernetes_cluster" "this" {
  name                = var.cluster_name
  location            = var.location
  resource_group_name = azurerm_resource_group.this.name
  dns_prefix          = var.cluster_name
  kubernetes_version  = var.kubernetes_version
  node_resource_group = "mc-${var.cluster_name}-nodes"

  # System node pool
  default_node_pool {
    name                = "system"
    vm_size             = "Standard_D4s_v5"
    node_count          = 3
    os_disk_size_gb     = 128
    type                = "VirtualMachineScaleSets"
    zones               = ["1", "2", "3"]
    only_critical_addons_enabled = true   # system pool: control-plane add-ons only
  }

  # Workload identity + OIDC issuer (required for managed identity federation)
  workload_identity_enabled = true
  oidc_issuer_enabled       = true

  # Managed identity for the cluster itself
  identity {
    type = "SystemAssigned"
  }

  # Azure CNI Overlay — scales further than kubenet, simpler than full CNI
  network_profile {
    network_plugin      = "azure"
    network_plugin_mode = "overlay"
    network_policy      = "calico"
    service_cidr        = "10.96.0.0/16"
    dns_service_ip      = "10.96.0.10"
  }

  tags = merge(local.common_tags, {
    component = "aks-control-plane"
  })
}

# User node pool for workloads
resource "azurerm_kubernetes_cluster_node_pool" "workload" {
  name                  = "workload"
  kubernetes_cluster_id = azurerm_kubernetes_cluster.this.id
  vm_size               = "Standard_D8s_v5"
  node_count            = 3
  zones                 = ["1", "2", "3"]
  mode                  = "User"

  tags = merge(local.common_tags, {
    component = "aks-workload-nodes"
  })
}
```

### Post-provision bootstrap sequence

These steps push to the GitOps repository and install Flux on the cluster: print them for the user to run in their own terminal, and run none of them without the user's explicit go-ahead.

First, access to the new cluster. If this session has a Kubernetes connector (an MCP server the user connected for cluster access), read the cluster through its tools, for example to see that the nodes are Ready. Otherwise the user points kubectl at the cluster themselves, the way their team does, and says which context to use. Either way, `flux bootstrap` runs in the user's terminal against kubectl's current context: check it with `kubectl config current-context` before it runs.

[//]: # (full-plugin-only)

With the user's yes, the Azure CLI sets up kubectl's access from the resource group and cluster name. It writes the cluster's entry into the local kubeconfig, replacing an entry of the same name, and switches the current context to it:

```bash
# Get credentials
az aks get-credentials \
  --resource-group <rg> \
  --name <cluster> \
  --overwrite-existing
```

[//]: # (/full-plugin-only)

```bash
# Verify nodes are ready
kubectl get nodes
```

Then, if the cluster uses GitOps, the user bootstraps Flux from their own terminal with their own Git host credentials, as the [Flux bootstrap](https://fluxcd.io/flux/installation/bootstrap/) docs describe for their Git provider. Bootstrap installs the Flux controllers and pushes the Flux manifests to the GitOps repository, under a path such as `clusters/<cluster-name>`. Never ask for, read or handle the Git host token it uses.

[//]: # (full-plugin-only)

```bash
# Bootstrap Flux (if using GitOps)
flux bootstrap github \
  --owner=<org> \
  --repository=<gitops-repo> \
  --branch=main \
  --path=clusters/<cluster-name>
```

[//]: # (/full-plugin-only)

For Flux patterns → `/platform-skills:gitops`
For Argo CD → `/platform-skills:argocd`

### Node pool strategy

| Pool | Purpose | Node type |
|---|---|---|
| `system` | kube-system, CoreDNS, metrics-server | Small, stable, zonal |
| `workload` | Application pods | Right-sized for workload type |
| `spot` | Batch jobs, non-critical | Spot VMs for cost reduction |

Taint system pool to prevent workload scheduling:

```hcl
node_taints = ["CriticalAddonsOnly=true:NoSchedule"]
```

---

## Mode: rbac

**Triggers:** role assignment, contributor, owner, custom role, over-permissioned, least privilege, audit RBAC

Read `references/azure.md` → RBAC and identity patterns before responding.

### Role assignment scoping rules

| Identity type | Assignment scope |
|---|---|
| Platform team | Management group or subscription |
| Workload team | Resource group |
| Automation / managed identity | Specific resource or resource group |
| Never | Owner or Contributor to a service principal |

These commands change the Azure subscription: show them and run them only after the user says yes, or leave them for the user to run.

```bash
# Assign a built-in role scoped to a resource group
az role assignment create \
  --assignee <managed-identity-client-id-or-user-upn> \
  --role "Contributor" \
  --scope "/subscriptions/<sub>/resourceGroups/<rg>"

# Scoped to a specific resource
az role assignment create \
  --assignee <managed-identity-client-id> \
  --role "Key Vault Secrets User" \
  --scope "/subscriptions/<sub>/resourceGroups/<rg>/providers/Microsoft.KeyVault/vaults/<vault-name>"
```

### Audit over-permissioned identities

```bash
# Find all Owner and Contributor assignments on a subscription
az role assignment list \
  --subscription <subscription-id> \
  --query "[?roleDefinitionName=='Owner' || roleDefinitionName=='Contributor']" \
  -o table

# Find service principals with Owner
az role assignment list \
  --subscription <subscription-id> \
  --query "[?principalType=='ServicePrincipal' && roleDefinitionName=='Owner']" \
  -o table
```

### Custom role — when built-ins are too permissive

```json
{
  "Name": "AKS Metrics Reader",
  "Description": "Can read AKS metrics and node pools. Cannot modify.",
  "Actions": [
    "Microsoft.ContainerService/managedClusters/read",
    "Microsoft.ContainerService/managedClusters/agentPools/read",
    "Microsoft.Insights/metrics/read"
  ],
  "NotActions": [],
  "AssignableScopes": ["/subscriptions/<sub>"]
}
```

This command changes the Azure subscription: show it and run it only after the user says yes, or leave it for the user to run.

```bash
az role definition create --role-definition custom-role.json
```

---

## Mode: review

**Triggers:** review, production ready, production checklist, audit my Azure config

Structured production-readiness review. Ask for:
1. Subscription and resource group structure
2. AKS cluster config (or Terraform)
3. Identity model (managed identities, OIDC, service principals in use)
4. Tag baseline enforcement approach

Then evaluate against:

**CRITICAL (must fix before production)**
```
❌ Long-lived service principal secrets for automation — replace with managed identity + OIDC
❌ Owner or Contributor assigned to a service principal — violates least privilege
❌ No resource tagging — blocks cost allocation, ownership tracking, and policy compliance
❌ AKS without workload_identity_enabled = true — forces static credentials in pods
❌ No protected environments in GitHub Actions for production subscription applies
```

**WARNING (should fix)**
```
⚠️  Tags missing on node pools — cluster tags reach the MC_ resource group but not the node pools
⚠️  Single subscription for all environments — mix prod and non-prod increases blast radius
⚠️  No Azure Policy enforce tagging — relies on developer discipline
⚠️  ClusterRoleBinding to workload identity — scope to RoleBinding unless cross-namespace access is required
⚠️  System and workload nodes in same pool — system pool should have CriticalAddonsOnly taint
```

**INFORMATIONAL**
```
ℹ️  Cost Management tags not validated in CI — add OPA/Conftest gate on terraform plan JSON
ℹ️  No Management Group hierarchy — direct subscription assignment makes policy rollout harder
ℹ️  AKS node pool not zone-redundant — add zones: ["1","2","3"] for HA
```

**Handoffs:**
- Terraform generation → `/platform-skills:terraform`
- In-cluster secrets strategy → `/platform-skills:secrets`
- GitOps bootstrap on AKS → `/platform-skills:gitops`

---

## Common mistakes

- **Tags not in every resource** — `azurerm` provider has no `default_tags`; use `merge(local.common_tags, {...})` in every resource and module. The merge pattern is mandatory.
- **Tags on resource group do not propagate** — Azure does not inherit tags from resource groups. Each resource must be tagged independently.
- **AKS node pools untagged** — cluster tags reach the MC_ resource group and the cluster's related resources, not the node pools; set `tags` on `default_node_pool` and on every node pool resource.
- **Service principal secrets for GitHub Actions** — OIDC federated credentials eliminate the need; rotate secrets before migrating.

---

## Reference

Full guidance: `references/azure.md`

For Terraform module generation: `/platform-skills:terraform`

For in-cluster secrets (Azure Key Vault via ESO): `/platform-skills:secrets`

Examples:
- `examples/azure/` — AKS cluster, workload identity, resource group baseline
