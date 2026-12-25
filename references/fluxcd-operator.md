---
title: "Flux CD: Operator"
custom_edit_url: null
---

# FluxCD Operator Reference

The Flux Operator manages Flux installations declaratively via two CRDs: `FluxInstance` (desired state) and `FluxReport` (observed state). It replaces the `flux bootstrap` imperative workflow with a fully GitOps-managed lifecycle.

---

## Installation

Install the operator with its Helm chart (recommended) into the `flux-system` namespace, as the [operator install guide](https://fluxoperator.dev/docs/guides/install/) describes. Pin an exact chart version; the guide lists the current release. To bootstrap it with Terraform instead, see `references/fluxcd-terraform.md`.

[//]: # (full-plugin-only)

```bash
# Helm (recommended). Pin an exact chart version; the install guide at
# https://fluxoperator.dev/docs/guides/install/ lists the current release
helm install flux-operator oci://ghcr.io/controlplaneio-fluxcd/charts/flux-operator \
  --namespace flux-system --create-namespace --version 0.65.0

# Terraform — see references/fluxcd-terraform.md
```

[//]: # (/full-plugin-only)

---

## FluxInstance

One instance per cluster. Must be named `flux` in the operator's namespace.

A `FluxInstance` sets:

- **Distribution:** the Flux version to run (a semver range such as `2.x` tracks the latest matching release) and the registry the Flux controller images come from.
- **Cluster:** the cluster type (`kubernetes` by default, or `openshift`, `aws`, `azure`, `gcp`), multi-tenancy lockdown with the default service account for tenant reconciliation, NetworkPolicies that restrict access to the Flux namespace, and the cluster's internal domain (`cluster.local` by default).
- **Components:** the controllers to install; the image automation controllers and `source-watcher` are optional (see "Optional components" below).
- **Sync:** the source Flux reconciles itself from, `OCIRepository` (gitless) or `GitRepository`, with its URL, ref and path.
- **Storage:** a persistent volume claim for source-controller's artifacts, with its storage class and size.

The annotation `fluxcd.controlplane.io/reconcileEvery` sets how often the operator reconciles the instance (default `1h`). Every field is in the [FluxInstance reference](https://fluxoperator.dev/docs/crd/fluxinstance/).

[//]: # (full-plugin-only)

```yaml
apiVersion: fluxcd.controlplane.io/v1
kind: FluxInstance
metadata:
  name: flux          # must be named 'flux' — only one per cluster
  namespace: flux-system
  annotations:
    fluxcd.controlplane.io/reconcileEvery: "1h"   # auto-update check
spec:
  distribution:
    version: "2.x"                         # semver range — tracks latest 2.x
    registry: "ghcr.io/fluxcd"
  cluster:
    type: kubernetes        # kubernetes | openshift | aws | azure | gcp
    multitenant: false      # enables cross-namespace reference restrictions
    tenantDefaultServiceAccount: flux-reconciler
    networkPolicy: true     # adds NetworkPolicies to flux-system
    domain: "cluster.local"     # field is cluster.domain
  components:
    - source-controller
    - kustomize-controller
    - helm-controller
    - notification-controller
    - image-reflector-controller       # optional: required for image automation
    - image-automation-controller      # optional: required for image automation
    - source-watcher                   # optional: required for ArtifactGenerator
  sync:
    kind: OCIRepository                # OCIRepository (gitless) or GitRepository
    url: "oci://ghcr.io/my-org/fleet-manifests"
    ref: "latest"
    path: "clusters/production"
  storage:
    class: "standard"
    size: "10Gi"
```

For a private registry, two optional fields name Secrets: `spec.distribution.imagePullSecret` for pulling the Flux controller images, and `spec.sync.pullSecret` for pulling the sync source.

```yaml
spec:
  distribution:
    imagePullSecret: "ghcr-registry-auth"  # optional, for private registries
  sync:
    pullSecret: "registry-auth"
```

[//]: # (/full-plugin-only)

### Cluster sizing

| Size | Use case | Concurrency | Memory limit |
|---|---|---|---|
| `small` | dev/test, <10 tenants | 5 | 512Mi |
| `medium` | staging, 10–50 tenants | 10 | 1Gi |
| `large` | production, >50 tenants | 20 | 3Gi |

Set via `kustomize.patches` targeting the controller Deployments, or use `spec.sharding` for horizontal scaling.

### Multi-tenancy

When `multitenant: true`:
- Controllers impersonate the specified service account for reconciliation
- Cross-namespace references are disabled by default
- Each tenant's Kustomization must set `spec.serviceAccountName`

### Sync modes

| Mode | `spec.sync.kind` | When to use |
|---|---|---|
| Gitless (OCI) | `OCIRepository` | Default for Flux Operator — immutable, signable |
| Git | `GitRepository` | Migrating from `flux bootstrap` |

Both create a root Kustomization in `flux-system` that reconciles the configured path.

### Kustomize patches

Apply patches to controller Deployments without forking the distribution:

```yaml
spec:
  kustomize:
    patches:
      - target:
          kind: Deployment
          name: kustomize-controller
        patch: |
          - op: add
            path: /spec/template/spec/tolerations
            value:
              - key: dedicated
                operator: Equal
                value: flux
                effect: NoSchedule
```

### Optional components

| Component | Enables |
|---|---|
| `image-reflector-controller` | ImageRepository, ImagePolicy CRDs |
| `image-automation-controller` | ImageUpdateAutomation CRDs |
| `source-watcher` | ArtifactGenerator CRD (monorepo decomposition) |

---

## FluxReport

Auto-updated every 5 minutes. Reports distribution version, component readiness, reconciler stats, and sync status.

```bash
# Check cluster-wide Flux health
kubectl get fluxreport flux -n flux-system -o yaml

# Key fields to inspect
kubectl get fluxreport flux -n flux-system -o jsonpath='{.status.conditions}'
```

Configure reporting interval:

```yaml
metadata:
  annotations:
    fluxcd.controlplane.io/reconcileEvery: "5m"
```

---

## Runtime ConfigMap

The `flux-runtime-info` ConfigMap holds cluster variables consumed via `postBuild.substituteFrom` across all Kustomizations.

```yaml
apiVersion: v1
kind: ConfigMap
metadata:
  name: flux-runtime-info
  namespace: flux-system
  labels:
    reconcile.fluxcd.io/watch: Enabled    # triggers immediate reconciliation on change
  annotations:
    kustomize.toolkit.fluxcd.io/ssa: "Merge"  # preserves fields owned by Terraform
data:
  CLUSTER_NAME: "production-eu"
  CLUSTER_REGION: "eu-west-1"
  ENVIRONMENT: "prod"
  DOMAIN: "example.com"
```

The `reconcile.fluxcd.io/watch: Enabled` label causes any Kustomization with `substituteFrom` referencing this ConfigMap to immediately reconcile when the ConfigMap changes.

---

## Reconciliation triggers

Force immediate reconciliation on any Flux Operator resource:

```bash
kubectl annotate fluxinstance flux -n flux-system \
  fluxcd.controlplane.io/requestedAt="$(date -u +%Y-%m-%dT%H:%M:%SZ)" --overwrite

kubectl annotate fluxreport flux -n flux-system \
  fluxcd.controlplane.io/requestedAt="$(date -u +%Y-%m-%dT%H:%M:%SZ)" --overwrite
```

---

## Tag promotion pattern

Use separate tags per environment — `latest` tracks the main branch (staging), `latest-stable` tracks release tags (production). Each FluxInstance references its environment's tag:

```yaml
# staging FluxInstance
spec:
  sync:
    url: "oci://ghcr.io/my-org/fleet-manifests"
    ref: "latest"            # built from main branch

# production FluxInstance
spec:
  sync:
    url: "oci://ghcr.io/my-org/fleet-manifests"
    ref: "latest-stable"     # built from release tags only
```

CI pushes both tags — `latest` on every merge to main, `latest-stable` only on tagged releases. This gives staging automatic updates and production explicit promotion.

---

## Flux Web UI

The Flux Operator Helm chart bundles a Web UI that shows FluxInstance status, reconciler stats, and cluster sync state. Enable it via Helm values:

```yaml
# values for flux-operator Helm chart
ui:
  enabled: true
  ingress:
    enabled: true
    host: flux.internal.example.com
```

Supports SSO via OIDC providers (Dex, Keycloak, Microsoft Entra ID, OpenShift). No additional installation — it is built into the operator Helm chart.

---

## Migration from `flux bootstrap`

1. Install the Flux Operator with its Helm chart (see Installation above)
2. Create a `FluxInstance` with `sync.kind: GitRepository` pointing to your existing bootstrap repo
3. Verify `FluxReport` shows all components Ready
4. Switch `sync.kind` to `OCIRepository` once you publish OCI artifacts from CI
5. Remove the old `gotk-sync.yaml` and `gotk-components.yaml` from Git

---

## Validation

```bash
# Check FluxInstance status
kubectl get fluxinstance flux -n flux-system
kubectl describe fluxinstance flux -n flux-system

# Check cluster-wide health
kubectl get fluxreport flux -n flux-system -o yaml

# Check controller pod health
kubectl get pods -n flux-system
kubectl logs -n flux-system deploy/source-controller | tail -50
```
