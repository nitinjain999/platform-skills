---
title: Flux CD
custom_edit_url: null
---

# Flux Reference

## Contents

- Scope
- Controller and CRD reference
- Source selection
- Repository patterns
- Reconciliation model
- Promotion model
- Safety rules
- Flux Operator and FluxInstance
- ResourceSet and ResourceSetInputProvider
- Gitless (OCI-based) delivery
- Reactivity: reconcile.fluxcd.io/watch
- Common mistakes
- Image automation (Git-based and Gitless)

## Scope

Use Flux for:

- Cluster add-ons
- Application delivery
- Helm release management
- Kustomize overlays per cluster or environment

Flux should consume a prepared cluster. Bootstrap the cluster and its cloud prerequisites with Terraform unless there is a strong reason to use another control plane.

## Controller and CRD reference

| Kind | apiVersion | Controller |
|---|---|---|
| `FluxInstance` | `fluxcd.controlplane.io/v1` | flux-operator |
| `ResourceSet` | `fluxcd.controlplane.io/v1` | flux-operator |
| `ResourceSetInputProvider` | `fluxcd.controlplane.io/v1` | flux-operator |
| `GitRepository` | `source.toolkit.fluxcd.io/v1` | source-controller |
| `OCIRepository` | `source.toolkit.fluxcd.io/v1` | source-controller |
| `HelmRepository` | `source.toolkit.fluxcd.io/v1` | source-controller |
| `HelmChart` | `source.toolkit.fluxcd.io/v1` | source-controller |
| `Bucket` | `source.toolkit.fluxcd.io/v1` | source-controller |
| `ArtifactGenerator` | `source.extensions.fluxcd.io/v1beta1` | source-controller |
| `Kustomization` | `kustomize.toolkit.fluxcd.io/v1` | kustomize-controller |
| `HelmRelease` | `helm.toolkit.fluxcd.io/v2` | helm-controller |
| `Provider` | `notification.toolkit.fluxcd.io/v1` (Flux 2.10+; `v1beta3` on 2.9 and earlier) | notification-controller |
| `Alert` | `notification.toolkit.fluxcd.io/v1` (Flux 2.10+; `v1beta3` on 2.9 and earlier) | notification-controller |
| `Receiver` | `notification.toolkit.fluxcd.io/v1` | notification-controller |
| `ImageRepository` | `image.toolkit.fluxcd.io/v1` | image-reflector-controller |
| `ImagePolicy` | `image.toolkit.fluxcd.io/v1` | image-reflector-controller |
| `ImageUpdateAutomation` | `image.toolkit.fluxcd.io/v1` | image-automation-controller |

## Source selection

| Scenario | Use |
|---|---|
| Git repo with YAML / Kustomize overlays | `GitRepository` |
| OCI artifact (manifests, configs) | `OCIRepository` |
| Helm chart from OCI registry (recommended) | `OCIRepository` with `layerSelector.mediaType` |
| Helm chart from HTTPS repository | `HelmRepository` |
| S3 / GCS / MinIO bucket | `Bucket` |
| Monorepo — split one Git source into multiple artifact streams | `ArtifactGenerator` |

**Kustomization vs HelmRelease:**
- Plain YAML / Kustomize overlays → `Kustomization`
- Helm chart → `HelmRelease`

**ResourceSet vs Kustomization:**
- One fixed deployment of manifests → `Kustomization`
- Same template applied to N inputs (tenants, environments) → `ResourceSet`

## Repository patterns

Three primary patterns — identify which one applies before auditing or extending a repo:

### Monorepo

Everything in one repo. Best for smaller teams or those starting their GitOps journey.

```text
clusters/
  production/
  staging/
apps/
  base/          # shared definitions
  production/    # environment overlay
  staging/       # environment overlay
infrastructure/
  controllers/   # installs CRDs (cert-manager, kyverno)
  configs/       # creates CRs (ClusterIssuer, policies)
```

Dependency chain: `infra-controllers` → `infra-configs` → `apps`

Use `ArtifactGenerator` to split the repo into independent source streams — only the affected component's artifact gets a new revision when its path changes.

### Multi-repo (Git-based)

Separate repos for platform and application teams. A fleet repo orchestrates via `GitRepository` resources pointing to tenant repos. Each tenant gets a scoped `ServiceAccount` with `RoleBinding`.

### Multi-repo (OCI-based / Gitless)

Most advanced. `FluxInstance` syncs from an OCI registry. `ResourceSet` templates generate per-tenant resources. OCI artifacts are immutable, Cosign-signable, and clusters need no access to Git.

Tag promotion strategy: `latest` → staging, `latest-stable` → production.

### Identification heuristics

| Signal in the repo | Likely pattern |
|---|---|
| `apps/base/` + `apps/<env>/` overlays | Monorepo with Kustomize overlays |
| `ArtifactGenerator` resources | Monorepo with source decomposition |
| `tenants/` directory + per-tenant GitRepository/Kustomization | Multi-repo fleet (Git-based) |
| `ResourceSet` + `ResourceSetInputProvider` resources | Fleet with N-input templating |
| `FluxInstance` with `sync.kind: OCIRepository` | Gitless OCI-based fleet |
| `postBuild.substituteFrom` referencing `flux-runtime-info` | Multi-cluster with per-cluster variables |
| `update/` or `update-policies/` directory | Repo with image automation |
| `gotk-sync.yaml` in `clusters/` | Bootstrapped with `flux bootstrap` — consider migrating to Flux Operator |

### Common layout rules

- `clusters/` defines what each cluster reconciles.
- `apps/` defines application or service workloads.
- `infrastructure/` contains in-cluster platform components (ingress, cert-manager, observability).
- `flux-system/` belongs under `clusters/<cluster>/` — never in `apps/` or `infrastructure/`.
- Do not let overlapping Kustomization paths exist (where one path is a prefix of another).
- No workloads in the `default` namespace.

## Reconciliation model

Resource flow:

```
Sources → Artifacts → Appliers → Managed Resources → Notifications
```

- Keep reconciliation pull-based from Git.
- Pin chart and image versions intentionally.
- Prefer small, well-named `Kustomization` boundaries with clear dependencies.
- Use `dependsOn`, health checks, and intervals deliberately rather than a single large root object.

### Interval strategy

| Layer | Recommended interval | Reason |
|---|---|---|
| Sources (GitRepository, OCIRepository) | `5m` | Detect new commits/artifacts quickly |
| Appliers (Kustomization, HelmRelease) | `30m` | Reduce API server load; Receivers handle immediate triggers |
| retryInterval (on failure) | `5m` (Kustomization), `3m` (HelmRelease) | Recover from transient failures without waiting the full interval |

Receivers handle **immediate** reconciliation on Git push or OCI push events — applier intervals are the **fallback** for when no Receiver fires. Set Receivers up for every production GitRepository to avoid depending on the poll interval for fast feedback.

### GitRepository + Kustomization

```yaml
apiVersion: source.toolkit.fluxcd.io/v1
kind: GitRepository
metadata:
  name: my-app
  namespace: flux-system
spec:
  interval: 5m
  url: https://github.com/org/my-app.git
  ref:
    branch: main
---
apiVersion: kustomize.toolkit.fluxcd.io/v1
kind: Kustomization
metadata:
  name: my-app
  namespace: flux-system
spec:
  interval: 10m
  sourceRef:
    kind: GitRepository
    name: my-app
  path: ./deploy/production
  prune: true
  wait: true
  timeout: 5m
```

## Promotion model

- Promote by changing image tags, chart versions, or overlay refs in Git.
- Keep environment overlays minimal; shared defaults belong in base definitions.
- For multi-cluster fleets, separate cluster-specific settings from app version promotion.

## Safety rules

- Do not patch resources manually in-cluster and call that the deployed state.
- Keep sensitive values out of plain Git unless encrypted and operationally justified.
- Give controllers that need cloud access a workload identity.
- Treat Flux as the last-mile reconciler, not as the place to invent environment-specific business logic.

## Flux Operator and FluxInstance

The Flux Operator manages the full lifecycle of Flux controllers via a `FluxInstance` CRD — installation, configuration, upgrades, and health reporting.

**Rules:**
- Only one `FluxInstance` per cluster, and it must be named `flux`.
- The operator exposes a `FluxReport` resource for cluster-wide reconciliation health.

### FluxInstance with gitless OCI sync (recommended)

A gitless `FluxInstance` sets the Flux version to run (a semver range such as `2.x`), the registry the Flux controller images come from, and a sync source of kind `OCIRepository` with the artifact URL, the tag to follow, and the path to reconcile. Every field is in the [FluxInstance reference](https://fluxoperator.dev/docs/crd/fluxinstance/).

[//]: # (full-plugin-only)

```yaml
apiVersion: fluxcd.controlplane.io/v1
kind: FluxInstance
metadata:
  name: flux
  namespace: flux-system
spec:
  distribution:
    version: "2.x"
    registry: "ghcr.io/fluxcd"
  sync:
    kind: OCIRepository
    url: "oci://ghcr.io/my-org/fleet-manifests"
    ref: "latest"
    path: "clusters/production"
```

A private registry also needs `spec.sync.pullSecret`, naming the Secret Flux pulls the artifact with; "Registry authentication" below covers where that Secret comes from.

```yaml
spec:
  sync:
    pullSecret: "registry-auth"
```

[//]: # (/full-plugin-only)

### Check FluxReport health

```bash
kubectl get fluxreport flux -n flux-system -o yaml
```

### Install Flux Operator

Install the operator with its Helm chart into the `flux-system` namespace, as the [operator install guide](https://fluxoperator.dev/docs/guides/install/) describes. Pin an exact chart version; the guide lists the current release.

[//]: # (full-plugin-only)

```bash
helm install flux-operator oci://ghcr.io/controlplaneio-fluxcd/charts/flux-operator \
  --namespace flux-system \
  --create-namespace \
  --version 0.65.0
```

[//]: # (/full-plugin-only)

## ResourceSet and ResourceSetInputProvider

Use `ResourceSet` to apply the same template to N inputs (tenants, environments, services) without duplicating Kustomization or HelmRelease manifests.

**Template delimiters:** `<< inputs.field >>` — not `{{ }}`.

```yaml
apiVersion: fluxcd.controlplane.io/v1
kind: ResourceSet
metadata:
  name: tenant-deployments
  namespace: flux-system
spec:
  inputsFrom:
    - kind: ResourceSetInputProvider
      name: tenant-tags
  resources:
    - apiVersion: kustomize.toolkit.fluxcd.io/v1
      kind: Kustomization
      metadata:
        name: "<< inputs.tenant >>-app"
        namespace: flux-system
      spec:
        interval: 10m
        prune: true
        sourceRef:
          kind: OCIRepository
          name: "<< inputs.tenant >>-manifests"
        path: ./deploy
```

### ResourceSetInputProvider — OCIArtifactTag (gitless image automation)

```yaml
apiVersion: fluxcd.controlplane.io/v1
kind: ResourceSetInputProvider
metadata:
  name: tenant-tags
  namespace: flux-system
  annotations:
    fluxcd.controlplane.io/reconcileEvery: "5m"  # polling interval; there is no spec.interval
spec:
  type: OCIArtifactTag
  url: "oci://ghcr.io/my-org/tenant-app"
  filter:
    semver: "1.x"
```

[//]: # (full-plugin-only)

A private registry also needs `spec.secretRef`, naming the registry's pull Secret (see "Registry authentication" below).

```yaml
spec:
  secretRef:
    name: registry-auth
```

[//]: # (/full-plugin-only)

## Gitless (OCI-based) delivery

The gitless model pushes manifests as OCI artifacts to a container registry. Flux pulls from the registry, so clusters need no access to Git; artifacts are immutable and can be signed.

**Why prefer gitless for Flux Operator deployments:**
- No Git polling lag
- Clusters never write to Git
- Artifacts are immutable and signable (Cosign)
- Works natively with `FluxInstance.spec.sync.kind: OCIRepository`

### Push manifests as OCI artifact (CI side)

CI pushes the rendered manifests to the registry as an OCI artifact and records the Git source URL and the revision (`<branch>@sha1:<commit SHA>`) on it. The flags are in the [Flux CLI reference](https://fluxcd.io/flux/cmd/flux_push_artifact/).

[//]: # (full-plugin-only)

```bash
# --source is the Git repository URL; --revision is <branch>@sha1:<commit SHA>
flux push artifact oci://ghcr.io/my-org/fleet-manifests:latest \
  --path=./clusters/production \
  --source="YOUR_GIT_REPO_URL" \
  --revision="main@sha1:YOUR_COMMIT_SHA"
```

[//]: # (/full-plugin-only)

### OCIRepository source

```yaml
apiVersion: source.toolkit.fluxcd.io/v1
kind: OCIRepository
metadata:
  name: fleet-manifests
  namespace: flux-system
spec:
  interval: 5m
  url: oci://ghcr.io/my-org/fleet-manifests
  ref:
    tag: latest
```

[//]: # (full-plugin-only)

A private registry also needs `spec.secretRef`, naming the registry's pull Secret; a cloud registry uses `spec.provider` instead (see "Registry authentication" below).

```yaml
spec:
  secretRef:
    name: registry-auth
```

[//]: # (/full-plugin-only)

### HelmRelease from OCI (recommended over HTTPS)

```yaml
apiVersion: source.toolkit.fluxcd.io/v1
kind: OCIRepository
metadata:
  name: cert-manager-chart
  namespace: cert-manager
spec:
  interval: 1h
  url: oci://quay.io/jetstack/charts/cert-manager
  layerSelector:
    mediaType: "application/vnd.cncf.helm.chart.content.v1.tar+gzip"
    operation: copy
  ref:
    semver: "1.x"
---
apiVersion: helm.toolkit.fluxcd.io/v2
kind: HelmRelease
metadata:
  name: cert-manager
  namespace: cert-manager
spec:
  interval: 1h
  chartRef:
    kind: OCIRepository
    name: cert-manager-chart
  install:
    strategy:
      name: RetryOnFailure
      retryInterval: 5m
```

## Reactivity: reconcile.fluxcd.io/watch

Adding the label `reconcile.fluxcd.io/watch: Enabled` to a ConfigMap causes any Kustomization or HelmRelease that references it via `substituteFrom` or `valuesFrom` to reconcile immediately when that resource changes — bypassing the normal poll interval.

```yaml
apiVersion: v1
kind: ConfigMap
metadata:
  name: app-config
  namespace: flux-system
  labels:
    reconcile.fluxcd.io/watch: Enabled   # triggers immediate reconciliation on change
data:
  APP_VERSION: "1.4.2"
```

Use this label on every ConfigMap referenced in `substituteFrom` or `valuesFrom`.

[//]: # (full-plugin-only)

A Secret referenced in `substituteFrom` or `valuesFrom` takes the same label.

[//]: # (/full-plugin-only)

## Common mistakes

| Mistake | Correct approach |
|---|---|
| Using `{{ inputs.field }}` in ResourceSet templates | Use `<< inputs.field >>` |
| A HelmRelease with both `spec.chart.spec` and `spec.chartRef` | Keep one: `spec.chartRef` for OCI, `spec.chart.spec` for HTTPS |
| Multiple `FluxInstance` resources in a cluster | Only one, must be named `flux` |
| Using `RemediateOnFailure` or `install.remediation.retries` | Set the install strategy to `RetryOnFailure` (`spec.install.strategy`) |
| `OCIRepository` for a Helm chart without `layerSelector` | Set `layerSelector.mediaType: application/vnd.cncf.helm.chart.content.v1.tar+gzip` |
| Missing `reconcile.fluxcd.io/watch: Enabled` on `substituteFrom`/`valuesFrom` ConfigMaps | Add the label so changes trigger immediate reconciliation |
| `gotk-sync.yaml` in repo root | Indicates `flux bootstrap` install — migrate to Flux Operator for lifecycle management |

## Image automation

Flux supports two image automation models. Use the gitless model for Flux Operator deployments; use the Git-based model when Git is the canonical version record and PR-based approval is required.

### Comparison

| Dimension | Git-based | Gitless (OCIArtifactTag) |
|---|---|---|
| How version flows | Flux commits updated tag back to Git | CI pushes new OCI artifact tag; Flux ResourceSet reads it |
| Cluster writes to Git | Yes (needs write access to the repository) | No |
| Audit trail | Git commit history | OCI registry tag history |
| PR approval | Supported (push to branch, open PR) | Not applicable — version is the artifact tag |
| Recommended for | Flux bootstrap installs, PR-gated promotion | Flux Operator deployments, fleet management |

### Git-based image automation

Flux image automation watches a container registry and commits updated image tags back to Git. The Git commit then triggers normal reconciliation.

#### Components

| Resource | Purpose |
|---|---|
| `ImageRepository` | Polls a container registry for available tags |
| `ImagePolicy` | Selects which tag to deploy using semver, alphabetical, or numerical rules |
| `ImageUpdateAutomation` | Commits the selected tag back to the GitOps branch |

#### Setup

```yaml
apiVersion: image.toolkit.fluxcd.io/v1
kind: ImageRepository
metadata:
  name: my-app
  namespace: flux-system
spec:
  image: ghcr.io/your-org/my-app
  interval: 5m
---
apiVersion: image.toolkit.fluxcd.io/v1
kind: ImagePolicy
metadata:
  name: my-app
  namespace: flux-system
spec:
  imageRepositoryRef:
    name: my-app
  policy:
    semver:
      range: ">=1.0.0 <2.0.0"
---
apiVersion: image.toolkit.fluxcd.io/v1
kind: ImageUpdateAutomation
metadata:
  name: flux-system
  namespace: flux-system
spec:
  interval: 5m
  sourceRef:
    kind: GitRepository
    name: flux-system
  git:
    checkout:
      ref:
        branch: main
    commit:
      author:
        email: fluxcdbot@users.noreply.github.com
        name: fluxcdbot
      # .Updated was removed in Flux 2.7; .Changed.Summary lists what changed
      messageTemplate: |
        chore: update container images

        {{ .Changed.Summary }}
    push:
      branch: main
  update:
    path: ./clusters/production
    strategy: Setters
```

[//]: # (full-plugin-only)

A private registry also needs `spec.secretRef` on the `ImageRepository`, naming the registry's pull Secret (see "Registry authentication" below).

```yaml
# ImageRepository my-app
spec:
  secretRef:
    name: registry-credentials
```

[//]: # (/full-plugin-only)

Mark the image field in the deployment manifest:

```yaml
containers:
  - name: my-app
    image: ghcr.io/your-org/my-app:1.0.0  # {"$imagepolicy": "flux-system:my-app"}
```

### Gitless image automation

CI publishes a new OCI artifact tag. A `ResourceSetInputProvider` of type `OCIArtifactTag` polls the registry and feeds the selected tag into a `ResourceSet`, which generates the Kustomization or HelmRelease with the new version. Nothing is committed to Git.

```yaml
apiVersion: fluxcd.controlplane.io/v1
kind: ResourceSetInputProvider
metadata:
  name: app-image-tag
  namespace: flux-system
  annotations:
    fluxcd.controlplane.io/reconcileEvery: "5m"  # polling interval; there is no spec.interval
spec:
  type: OCIArtifactTag
  url: "oci://ghcr.io/my-org/my-app"
  filter:
    semver: "1.x"
---
apiVersion: fluxcd.controlplane.io/v1
kind: ResourceSet
metadata:
  name: my-app
  namespace: flux-system
spec:
  inputsFrom:
    - kind: ResourceSetInputProvider
      name: app-image-tag
  resources:
    - apiVersion: kustomize.toolkit.fluxcd.io/v1
      kind: Kustomization
      metadata:
        name: my-app
        namespace: flux-system
      spec:
        interval: 10m
        prune: true
        sourceRef:
          kind: OCIRepository
          name: my-app-manifests
        postBuild:
          substitute:
            APP_IMAGE_TAG: "<< inputs.tag >>"
```

[//]: # (full-plugin-only)

A private registry also needs `spec.secretRef` on the `ResourceSetInputProvider`, naming the registry's pull Secret (see "Registry authentication" below).

```yaml
# ResourceSetInputProvider app-image-tag
spec:
  secretRef:
    name: registry-auth
```

[//]: # (/full-plugin-only)

### Registry authentication

A source that pulls from a private or cloud registry needs sign-in settings. Prefer a workload identity on the controller to a stored registry token; [Flux integrations](https://fluxcd.io/flux/integrations/) covers the setup for each cloud.

[//]: # (full-plugin-only)

**Cloud registries (ECR, ACR, GAR): no Secret.** Set `spec.provider` and give `image-reflector-controller` a cloud identity. The controller then fetches short-lived registry tokens itself, so nobody creates, stores or refreshes a registry Secret.

```yaml
apiVersion: image.toolkit.fluxcd.io/v1
kind: ImageRepository
metadata:
  name: my-app
  namespace: flux-system
spec:
  image: 123456789012.dkr.ecr.eu-west-1.amazonaws.com/my-app
  interval: 5m
  provider: aws   # aws | azure | gcp; no secretRef, the controller's workload identity pulls
```

`OCIRepository` takes the same `spec.provider`, with the identity on source-controller. For gitless automation, the `ECRArtifactTag`, `ACRArtifactTag` and `GARArtifactTag` input provider types authenticate without a Secret. Identity setup per cloud: [Flux integrations](https://fluxcd.io/flux/integrations/).

**Other private registries (GHCR, Docker Hub):** `secretRef` names a pull Secret holding a read-only token. The real token lives in your secret store; deliver the Secret with External Secrets Operator or as a SOPS-encrypted manifest, never as plain YAML in Git.

The Secret has type `kubernetes.io/dockerconfigjson`. To create it by hand on a test cluster (the token ends up in your shell history):

```bash
kubectl create secret docker-registry registry-credentials \
  --namespace=flux-system \
  --docker-server=ghcr.io \
  --docker-username=YOUR_GHCR_USERNAME \
  --docker-password=YOUR_GHCR_READ_TOKEN
```

**Registry-specific notes:**

| Registry | Authentication | Token lifetime |
|---|---|---|
| AWS ECR | `provider: aws`; EKS Pod Identity or IRSA on the controller's service account, with `AmazonEC2ContainerRegistryReadOnly` or a repository-scoped policy | Short-lived; the controller requests new tokens itself |
| Azure Container Registry (ACR) | `provider: azure`; Workload Identity with the `AcrPull` role | Short-lived; the controller requests new tokens itself |
| Google Artifact Registry (GAR) | `provider: gcp`; Workload Identity with Artifact Registry Reader | Short-lived; the controller requests new tokens itself |
| GitHub Container Registry (GHCR) | `secretRef`; PAT with `read:packages` only, or a GitHub App token | PATs follow your expiry policy; App tokens expire, so automate refresh |
| Docker Hub | `secretRef`; access token | No expiry; rate limiting applies to anonymous pulls, so always authenticate |

After adding an IRSA or Workload Identity annotation to the controller's service account, restart the controller so it picks up the role.

[//]: # (/full-plugin-only)

### Troubleshooting image automation

```bash
# Check ImageRepository is scanning successfully
kubectl -n flux-system describe imagerepository my-app

# Check what tag the policy selected
kubectl -n flux-system get imagepolicy my-app \
  -o jsonpath='{.status.latestImage}'

# Check automation controller logs
kubectl -n flux-system logs deploy/image-automation-controller | tail -50

# Check if the Git commit was pushed
kubectl -n flux-system describe imageupdateautomation flux-system
```

**Common failures:**

| Symptom | Cause | Fix |
|---|---|---|
| `ImagePolicy` shows no `latestImage` | No tags match the policy range | Verify pushed tags conform to the semver range; check with `crane ls <image>` |
| No Git commit despite policy selecting a tag | Marker comment absent or malformed in manifest | Confirm the `# {"$imagepolicy": "..."}` comment is on the same line as `image:` |
| `ImageUpdateAutomation` failing to push | The automation has no write access to the branch | Give it write access to that branch, through a deploy key that allows writes or a GitHub App |

An `ImageRepository` that is not ready with an auth error can't sign in to its registry; see "Registry authentication" above.

[//]: # (full-plugin-only)

| Symptom | Cause | Fix |
|---|---|---|
| `ImageRepository` not ready, auth error | Cloud identity missing, or registry Secret missing, wrong, or expired | ECR/ACR/GAR: check `spec.provider`, the controller service account's identity annotation and its registry role. Other registries: rotate the token in your secret store and let ESO or SOPS update the registry Secret |

[//]: # (/full-plugin-only)

### Safety rules for image automation

- Set `push.branch` to a staging branch for staging clusters. For production, prefer committing to a release branch and merging via PR rather than direct `main` pushes.
- Give the automation its own write access, separate from the access Flux uses to read the repository.
- Use `semver` ranges rather than `latest` or `alphabetical` unless the registry enforces a reliable tag convention.

[//]: # (full-plugin-only)

- For cloud registries, use `spec.provider` with workload identity instead of a registry Secret, so no long-lived or hand-refreshed registry token exists.

[//]: # (/full-plugin-only)
