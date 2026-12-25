---
title: Argo CD
custom_edit_url: null
---

# Argo CD Reference

> Preview in 2.0.0: a first draft, checked against Argo CD documentation on 2026-12-12 but not yet exercised against a live cluster. Report problems as issues.

Covers all `/platform-skills:argocd` mode logic: Application, AppProject and ApplicationSet design, sync behaviour, access boundaries, and troubleshooting for the states an Application most often gets stuck in.

**Checked against:** the Argo CD 3.6 documentation (release v3.6.6, published 2026-12-10). All three kinds are `argoproj.io/v1alpha1`. Working example: `examples/argocd`. The pages behind each section are listed under [Sources](#sources).

## Contents

- Ownership boundary
- Scope
- Core objects
- Repository patterns
- Application
- ApplicationSet
- App-of-apps versus ApplicationSet
- Sync behaviour
- Access: AppProject and RBAC
- Commands that change the cluster
- Troubleshooting
- Promotion model
- Safety rules
- Sources

## Ownership boundary

| Need | Skill |
|---|---|
| Argo CD objects, sync policy, projects, RBAC, a stuck Application | **`/platform-skills:argocd`** |
| Engine-neutral debug report or a repository audit, Flux or Argo CD | `/platform-skills:gitops` |
| Flux controllers, HelmRelease, Kustomization, Flux Operator | `/platform-skills:fluxcd` |
| OpenShift GitOps (the operator-managed Argo CD), SCC interaction | `/platform-skills:openshift gitops` |
| Canary analysis and traffic shifting | `/platform-skills:progressive-delivery` |
| The workload itself is broken (CrashLoopBackOff, Pending, RBAC) | `/platform-skills:kubernetes`, `/platform-skills:debug` |

Installing Argo CD and its CLI is out of scope here. Follow the project's own pages: [installation](https://argo-cd.readthedocs.io/en/stable/operator-manual/installation/) and [CLI installation](https://argo-cd.readthedocs.io/en/stable/cli_installation/).

## Scope

Use Argo CD for:

- Declarative application deployment to Kubernetes clusters
- Multi-cluster fleet management with projects and app boundaries
- App-of-apps or ApplicationSet patterns
- Helm, Kustomize, and directory-based Git reconciliation

Argo CD fills the same last-mile delivery role as Flux in many platforms. Choose one reconciler per boundary unless there is a deliberate transition plan.

## Core objects

| Kind | apiVersion | Owns | Who should be able to write it |
|---|---|---|---|
| `Application` | `argoproj.io/v1alpha1` | One source (repo, revision, path) synced to one destination (cluster, namespace) | The team, through Git, inside its project |
| `AppProject` | `argoproj.io/v1alpha1` | Which repos, destinations and resource kinds its Applications may use, plus project roles | Platform admins only |
| `ApplicationSet` | `argoproj.io/v1alpha1` | A template plus generators that create, update and delete Applications | Platform admins only |

Argo CD documents both app-of-apps and ApplicationSet as admin-only tools: either one can create Applications in any project, and a project that can reach the Argo CD namespace is effectively admin.

## Repository patterns

Common layout:

```text
argocd/
  projects/
  applications/
clusters/
  prod/
  staging/
apps/
  base/
  overlays/
```

- `projects/` defines policy boundaries and allowed source/destination combinations.
- `applications/` defines app-of-apps roots or cluster application entrypoints.
- `apps/` contains reusable manifests or Helm/Kustomize content.

Keep Applications small, named clearly, and scoped intentionally. Prefer `ApplicationSet` for repeated cluster or tenant patterns instead of manual duplication.

## Application

```yaml
apiVersion: argoproj.io/v1alpha1
kind: Application
metadata:
  name: payments-api-production
  namespace: argocd
  finalizers:
    - resources-finalizer.argocd.argoproj.io   # deleting this Application deletes its resources
spec:
  project: payments                 # never `default` for a real workload
  source:
    repoURL: https://github.com/example-org/payments-deploy.git
    targetRevision: v1.14.2         # a tag or commit in production; a branch moves on every push
    path: overlays/production
  destination:
    server: https://kubernetes.default.svc
    namespace: payments
  syncPolicy:
    automated:
      prune: true                   # delete what Git no longer declares (default false)
      selfHeal: true                # re-sync when the live state drifts (default false)
    syncOptions:
      - PruneLast=true              # prune only after everything else is applied and healthy
      - RespectIgnoreDifferences=true
    retry:
      limit: 5                      # once retries are used up, the same commit is not attempted again
      backoff:
        duration: 5s
        factor: 2
        maxDuration: 3m
  ignoreDifferences:
    - group: apps
      kind: Deployment
      name: payments-api
      jsonPointers:
        - /spec/replicas            # the HorizontalPodAutoscaler owns replicas
```

Points that are easy to miss:

- `destination` takes `server` (API URL) or `name` (the cluster's name in Argo CD).
- Without the finalizer, deleting the Application with `kubectl` leaves its resources running. With it, deletion cascades (foreground by default; `resources-finalizer.argocd.argoproj.io/background` selects background).
- `revisionHistoryLimit` bounds the history that `argocd app rollback` can use. The documentation advises against raising it.

## ApplicationSet

An ApplicationSet renders its `template` once per parameter set a generator produces. Set `goTemplate: true` with `goTemplateOptions: ["missingkey=error"]` so a missing parameter fails generation instead of rendering an empty string.

| Generator | Parameters it produces | Use it for |
|---|---|---|
| `list` | The keys of each entry under `elements` | A short, explicit set of environments or clusters |
| `git` with `directories` | `.path.path`, `.path.basename`, `.path.basenameNormalized`, `index .path.segments n` | One Application per directory of a repo |
| `git` with `files` | The keys of each matched JSON or YAML file, plus the `.path.*` values and `.path.filename` | Per-cluster or per-tenant config files |
| `clusters` | `.name`, `.nameNormalized`, `.server`, `.metadata.labels.<key>` | Every cluster registered in Argo CD that matches a label selector |
| `matrix` | Every combination of two child generators | Add-ons times clusters |

### List generator

```yaml
apiVersion: argoproj.io/v1alpha1
kind: ApplicationSet
metadata:
  name: payments-api
  namespace: argocd
spec:
  goTemplate: true
  goTemplateOptions: ["missingkey=error"]
  generators:
    - list:
        elements:
          - stage: staging
            url: https://staging-eu1.k8s.example.com
            revision: main
          - stage: production
            url: https://production-eu1.k8s.example.com
            revision: v1.14.2
  template:
    metadata:
      name: 'payments-api-{{.stage}}'
    spec:
      project: payments             # hard-coded: a templated project lets generator input pick the project
      source:
        repoURL: https://github.com/example-org/payments-deploy.git
        targetRevision: '{{.revision}}'
        path: 'overlays/{{.stage}}'
      destination:
        server: '{{.url}}'
        namespace: payments
      syncPolicy:
        automated:
          prune: true
          selfHeal: true
```

The clusters named in `url` must already be registered in Argo CD; the controller does not create them.

### Git and cluster generators, combined with matrix

```yaml
apiVersion: argoproj.io/v1alpha1
kind: ApplicationSet
metadata:
  name: platform-addons
  namespace: argocd
spec:
  goTemplate: true
  goTemplateOptions: ["missingkey=error"]
  generators:
    - matrix:
        generators:
          - git:
              repoURL: https://github.com/example-org/platform-addons.git
              revision: HEAD
              directories:
                - path: addons/*
                - path: addons/sandbox
                  exclude: true
          - clusters:
              selector:
                matchLabels:
                  env: production
  template:
    metadata:
      name: '{{.path.basename}}-{{.nameNormalized}}'
    spec:
      project: platform-addons
      source:
        repoURL: https://github.com/example-org/platform-addons.git
        targetRevision: HEAD
        path: '{{.path.path}}'
      destination:
        server: '{{.server}}'
        namespace: '{{.path.basename}}'
  syncPolicy:
    applicationsSync: create-update     # the controller may create and update Applications, never delete them
    preserveResourcesOnDeletion: true   # deleting an Application leaves its workloads running
```

Rules the documentation states for these generators:

- **Git:** the controller polls every `requeueAfterSeconds` (default 3 minutes). Anyone with push access to the generator's repo decides how many Applications exist, so protect that repo like the ApplicationSet itself.
- **Clusters:** the selector matches the labels on each cluster's registration. The local cluster has no registration by default, so a label selector does not match it until one exists. Use `.nameNormalized` in resource names when cluster names contain characters such as underscores.
- **Matrix:** exactly two child generators, one generator per array entry, nesting only one level deep. A child that consumes another child's parameters must come after it. `template` overrides on child generators are not processed.

[//]: # (full-plugin-only)

A cluster's registration is a Secret labelled `argocd.argoproj.io/secret-type: cluster`; the cluster generator's selector matches that Secret's labels.

[//]: # (/full-plugin-only)

Preview what an ApplicationSet would generate before it reaches the cluster:

```bash
argocd appset generate platform-addons-appset.yaml -o yaml
```

### What the controller may change

| Setting | Effect |
|---|---|
| `syncPolicy.applicationsSync: sync` (default) | Create, update and delete generated Applications |
| `create-update` | Never delete an Application when a generator stops producing it |
| `create-only` | Never update or delete after creation |
| `create-delete` | Create and delete, never update |
| `syncPolicy.preserveResourcesOnDeletion: true` | Generated Applications get no resources finalizer, so deleting one keeps its workloads |
| `ignoreApplicationDifferences` | Fields the controller leaves alone on generated Applications |

A `--policy` flag on the ApplicationSet controller takes precedence over `applicationsSync`. Deleting an ApplicationSet deletes every Application it generated (owner references) and, through the finalizer, their workloads. The `applicationsSync` policies do not prevent that. Changing `spec.syncPolicy.automated` on a generated Application has no effect, because the controller writes it back; to allow a temporary pause, list `/spec/syncPolicy` under `ignoreApplicationDifferences[].jsonPointers`.

## App-of-apps versus ApplicationSet

| Situation | Recommended | Reason |
|---|---|---|
| The same application or add-on set on many clusters, environments or tenants, differing only by parameters | ApplicationSet | One template; generators add and remove Applications |
| New clusters must receive add-ons when they are registered | ApplicationSet with the `clusters` generator | Argo CD's own recommendation for cluster bootstrapping |
| A handful of unlike Applications that bootstrap one cluster, each with its own source and options | App-of-apps | Each child is a reviewed manifest in Git; nothing is templated |
| Children must come up in order (CRDs and operators before workloads) | App-of-apps with sync waves on the child Applications | Works only after the Application health check is restored, see below |
| Removing the parent must never remove workloads | ApplicationSet with `preserveResourcesOnDeletion: true` | With app-of-apps, a child that carries the resources finalizer cascades when the parent prunes it |
| Application teams propose their own Applications | Neither, as a self-service tool | Both are admin-only; give teams an AppProject and review the `project` field of every change |

Two app-of-apps facts from the documentation:

- Sync waves between child Applications need a health check for `argoproj.io/Application`. It was removed in Argo CD 1.8, so by default the parent does not wait for a child to become healthy before starting the next wave. Restore it with the `resource.customizations.health.argoproj.io_Application` key in the `argocd-cm` ConfigMap; the Lua script is on the [resource health page](https://argo-cd.readthedocs.io/en/stable/operator-manual/health/#argocd-app).
- A parent with `prune: true` deletes a child Application whose manifest leaves Git. If that child has `resources-finalizer.argocd.argoproj.io`, its workloads go with it.

`examples/argocd/app-of-apps` is a runnable root Application with two children ordered by sync wave.

## Sync behaviour

### Automated sync

Without `syncPolicy.automated`, an Application only reports `OutOfSync` and waits for a manual sync.

| Field | Default | What it does | What it risks | Guard |
|---|---|---|---|---|
| `automated` | absent | Syncs when the Application is OutOfSync. Git is polled every 120s plus up to 60s of jitter (`timeout.reconciliation` in `argocd-cm`) | A bad commit reaches the cluster within about three minutes of merge | Review on the tracked branch; pin `targetRevision` in production |
| `prune` | `false` | Deletes live resources that Git no longer declares | A renamed path, a dropped file or a wrong overlay deletes running workloads | `PruneLast=true`; `Prune=confirm` or `Prune=false` on critical resources |
| `selfHeal` | `false` | Re-syncs when the live state changes without a Git change (after 5 seconds by default) | Reverts an emergency `kubectl` fix; fights any controller that writes a field Git also sets | Narrow `ignoreDifferences`; pause automation before a break-glass change |
| `allowEmpty` | `false` | Lets an automated sync with prune leave the Application with zero resources | A source that renders nothing deletes everything | Leave it `false` |

Semantics worth knowing before debugging:

- An automated sync runs once per combination of commit and parameters. A failed attempt is retried as `syncPolicy.retry` says (the documented default for automated sync is 5 retries, 5s to 80s apart). After the last retry the same commit is not attempted again: it takes a new commit or a manual sync.
- Automated sync does not run while the Application is in an error state.
- `argocd app rollback` is refused while automated sync is enabled.

### Sync options

Set under `spec.syncPolicy.syncOptions`, or per resource with the `argocd.argoproj.io/sync-options` annotation where noted.

| Option | Effect | Per resource | Caution |
|---|---|---|---|
| `CreateNamespace=true` | Creates `spec.destination.namespace` if it is missing | no | |
| `PruneLast=true` | Prunes as a final wave, after the rest is applied and healthy | yes | |
| `PrunePropagationPolicy=foreground` | `foreground` (default), `background` or `orphan` deletion on prune | no | `orphan` leaves dependents behind |
| `Prune=false` | Never prune this resource; the Application stays OutOfSync while it is extraneous | yes | A resource-level value overrides the Application's |
| `Prune=confirm` | Prune waits for a manual confirmation; the sync stays in Syncing until then | yes | |
| `Delete=false` | Keep the resource when the Application is deleted (for example a PersistentVolumeClaim) | yes | |
| `Delete=confirm` | Deletion waits for a manual confirmation | yes | |
| `ApplyOutOfSyncOnly=true` | Applies only OutOfSync resources; hooks still run | no | |
| `ServerSideApply=true` | Uses `kubectl apply --server-side --force-conflicts` | yes | Takes ownership of conflicting fields from other managers |
| `Replace=true` | Uses `kubectl replace` or `kubectl create` | yes | Can recreate the resource and cause an outage; wins over `ServerSideApply` |
| `Force=true` | Force apply; only effective with `Replace=true` or client-side apply | yes | Deletes and recreates |
| `Validate=false` | Skips `kubectl` validation | yes | |
| `SkipDryRunOnMissingResource=true` | Skips the dry run when a custom resource's CRD is not in the cluster yet | yes | |
| `FailOnSharedResource=true` | Fails the sync if a resource is already applied by another Application | no | |
| `RespectIgnoreDifferences=true` | Applies `ignoreDifferences` during sync too, not only when diffing | no | Only for resources that already exist |

### Waves and hooks

Order within a sync: phase, then wave (lowest first), then kind (namespaces first, custom resources last), then name. Argo CD applies a wave, waits for it to be in sync and healthy, and moves on. A resource that never becomes healthy in an early wave blocks every later wave.

| Annotation | Values |
|---|---|
| `argocd.argoproj.io/sync-wave` | An integer as a string, negative allowed. Default wave is 0 |
| `argocd.argoproj.io/hook` | `PreSync`, `Sync`, `PostSync`, `SyncFail`, `PreDelete`, `PostDelete`, `Skip` |
| `argocd.argoproj.io/hook-delete-policy` | `BeforeHookCreation` (default), `HookSucceeded`, `HookFailed` |

```yaml
apiVersion: batch/v1
kind: Job
metadata:
  name: payments-db-migrate
  namespace: payments
  annotations:
    argocd.argoproj.io/hook: PreSync
    argocd.argoproj.io/hook-delete-policy: BeforeHookCreation
    argocd.argoproj.io/sync-wave: "-1"
spec:
  backoffLimit: 1               # fail the sync fast instead of retrying a broken migration
  activeDeadlineSeconds: 600    # a hung migration fails the hook instead of blocking the sync forever
  template:
    spec:
      restartPolicy: Never
      containers:
        - name: migrate
          image: ghcr.io/example-org/payments-migrations:1.14.2
          args: ["migrate", "up"]
```

- A failed `PreSync` hook stops the sync before any manifest is applied. `PostSync` runs only after every resource is healthy.
- During pruning the wave order is reversed.
- Hooks do not run during a selective sync (`--resource`), and a selective sync is not recorded in history.
- Clean hooks up with the delete policy, not `ttlSecondsAfterFinished`: if Kubernetes removes the Job first, the sync can wait for a hook that no longer exists.
- `PreDelete` and `PostDelete` run only when the whole Application is deleted, never on prune.

### ignoreDifferences

`spec.ignoreDifferences` changes what counts as drift. By default it affects the diff only: a sync still applies the full manifest from Git, unless `RespectIgnoreDifferences=true` is set.

```yaml
# Over-broad: hides every field this manager writes, on every resource of the Application
ignoreDifferences:
  - group: '*'
    kind: '*'
    managedFieldsManagers:
      - kube-controller-manager
```

```yaml
# Narrowed: one kind, one object, the fields another controller is known to own
ignoreDifferences:
  - group: apps
    kind: Deployment
    name: payments-api
    jsonPointers:
      - /spec/replicas
  - group: admissionregistration.k8s.io
    kind: MutatingWebhookConfiguration
    jqPathExpressions:
      - '.webhooks[]?.clientConfig.caBundle'
```

- `group` is the API group without a version. `name` and `namespace` match exactly; they are not globs.
- In a JSON pointer, write `/` inside a key as `~1`.
- `jqPathExpressions` selects list items by content, which pointers cannot.
- A single resource can carry `argocd.argoproj.io/ignore-differences` (JSON pointers only). Instance-wide rules go in `argocd-cm` under `resource.customizations.ignoreDifferences.<group>_<kind>`.

Every ignore rule is drift you have chosen not to see. Keep each one tied to a named controller and a named field.

## Access: AppProject and RBAC

Two layers, both required. The AppProject limits what an Application can do. RBAC limits what a person or pipeline can do to an Application.

### AppProject

```yaml
# Over-broad: any repo, any cluster, any namespace, every cluster-scoped kind.
# This is what the built-in `default` project allows.
spec:
  sourceRepos:
    - '*'
  destinations:
    - namespace: '*'
      server: '*'
  clusterResourceWhitelist:
    - group: '*'
      kind: '*'
```

```yaml
# Least privilege: one repo, named namespaces on one cluster, no cluster-scoped kinds
apiVersion: argoproj.io/v1alpha1
kind: AppProject
metadata:
  name: payments
  namespace: argocd
spec:
  description: Payments team workloads
  sourceRepos:
    - https://github.com/example-org/payments-deploy.git
  destinations:
    - namespace: payments
      server: https://kubernetes.default.svc
    - namespace: payments-*
      server: https://kubernetes.default.svc
  # No clusterResourceWhitelist: cluster-scoped kinds are an allow list.
  namespaceResourceBlacklist:       # namespaced kinds are a deny list
    - group: ''
      kind: ResourceQuota
    - group: ''
      kind: LimitRange
    - group: ''
      kind: NetworkPolicy
  roles:
    - name: deployer
      description: View and sync payments Applications
      policies:
        - p, proj:payments:deployer, applications, get, payments/*, allow
        - p, proj:payments:deployer, applications, sync, payments/*, allow
      groups:
        - example-org:payments-developers
```

- A source or destination is permitted when at least one allow rule matches and no deny rule (prefixed with an exclamation mark) rejects it.
- `clusterResourceWhitelist` entries can carry a `name` glob, for example `Namespace` with `name: payments-*`.
- The `default` project cannot be deleted. The documentation gives a manifest that empties it (`sourceRepos: []`, `destinations: []`, every namespaced kind denied). Blast radius: every Application still in `default` is denied until it is moved, so list them first with `argocd app list -p default` and confirm with the user before applying it.
- The project shipped in `examples/argocd/projects/platform-project.yaml` is a platform team's project: one repository and the in-cluster API server, with every namespace and every cluster-scoped kind allowed because it installs add-ons. Do not copy it for a workload team; narrow it as above.

### RBAC

Policies live in the `argocd-rbac-cm` ConfigMap. Line syntax: `p, <role/user/group>, <resource>, <action>, <object>, <effect>` for a permission and `g, <user/group>, <role>` for a binding. For `applications` the object is `<project>/<application>`.

```yaml
# Over-broad: every authenticated user is an admin, and the team role spans all projects
data:
  policy.default: role:admin
  policy.csv: |
    p, role:payments-deployer, applications, *, */*, allow
```

```yaml
# Least privilege: read-only by default, sync limited to one project
apiVersion: v1
kind: ConfigMap
metadata:
  name: argocd-rbac-cm
  namespace: argocd
  labels:
    app.kubernetes.io/name: argocd-rbac-cm
    app.kubernetes.io/part-of: argocd
data:
  policy.default: role:readonly
  policy.csv: |
    p, role:payments-deployer, applications, get, payments/*, allow
    p, role:payments-deployer, applications, sync, payments/*, allow
    g, example-org:payments-developers, role:payments-deployer
    g, example-org:platform-admins, role:admin
  scopes: '[groups]'
```

- Every authenticated user gets at least `policy.default`, and a `deny` rule cannot take it away. Keep the default minimal.
- A group needs a `g` line before `p` lines written for it take effect.
- `create` on `applicationsets` is in effect the right to create Applications. Scope it to a project (`p, <group>, applicationsets, *, payments/*, allow`) or keep it with admins.
- `sync` applies what the Application declares. `override` lets a user sync local manifests in place of the configured source, and a different revision too when `application.sync.requireOverridePrivilegeForRevisionSync` is enabled in `argocd-cm`. Grant it separately and rarely.
- `delete` on an Application is, with a cascading delete, the right to delete its workloads.

Check a policy before it is live, and check your own rights:

[//]: # (full-plugin-only)

```bash
argocd admin settings rbac validate --policy-file argocd-rbac-cm.yaml
argocd admin settings rbac can role:payments-deployer sync application 'payments/payments-api-production' --policy-file argocd-rbac-cm.yaml
```

[//]: # (/full-plugin-only)

```bash
argocd account can-i sync applications 'payments/*'
argocd proj get payments -o yaml
```

[//]: # (full-plugin-only)

**Credentials.** Work through the CLI session the user already has: `argocd account get-user-info` shows who is logged in. If there is no session, the user logs in themselves with single sign-on (`argocd login argocd.example.com --sso`). Do not read the initial admin Secret, print tokens, or put a credential in a command; write `YOUR_ARGOCD_SERVER` style placeholders where a value is the user's to supply.

[//]: # (/full-plugin-only)

Never put a credential in an Argo CD command.

**Compliance.** For SOC 2 and PCI change control, the audit trail is the Git history plus the Application's sync history (`argocd app history`). Manual syncs with `override`, and any `kubectl` edit under `selfHeal: false`, are changes outside that trail.

## Commands that change the cluster

Read-only first: `argocd app get`, `argocd app diff`, `argocd app manifests`, `argocd app history`, `argocd app resources`, `argocd proj get`. Every command below needs its blast radius stated and the user's explicit go-ahead.

| Command | Blast radius | Confirmation point |
|---|---|---|
| `argocd app sync payments-api-production` | Applies the Git state to every resource of the Application and runs its hooks | Show `argocd app diff` first, or run the sync with `--dry-run` or `--preview-changes` |
| `argocd app sync payments-api-production --prune` | Also deletes every live resource of the Application that Git no longer declares, including PersistentVolumeClaims and Namespaces | List each resource the diff marks for removal and have the user confirm the list |
| `argocd app sync payments-api-production --resource apps:Deployment:payments-api` | One resource; hooks do not run and the sync is not in history, so it cannot be rolled back | Confirm the resource and that skipping hooks is intended |
| `argocd app rollback payments-api-production <ID>` | Re-applies an earlier history entry. Refused while automated sync is on. Git still points at the newer commit | Show `argocd app history`; agree the ID and how Git will be brought back in line |
| `argocd app delete payments-api-production` | Cascade is the default: the Application and all its resources are deleted. `--cascade=false` removes only the Application | State which of the two is intended; never pass `--yes` on the user's behalf |
| `argocd app terminate-op payments-api-production` | Stops the running sync. The documentation describes no undo, so treat what earlier waves applied as still applied | Show `argocd app get --show-operation`; check `argocd app diff` afterwards |
| `kubectl delete applicationset platform-addons -n argocd` | Deletes every generated Application and its workloads unless `preserveResourcesOnDeletion: true` is set or `--cascade=orphan` is used | Show `argocd appset get platform-addons` and the Application list |
| `argocd app set payments-api-production --sync-policy manual` | Turns automated sync off on the live object. A parent Application or ApplicationSet that owns it writes the old value back | Confirm who owns the Application manifest |

## Troubleshooting

Layers follow `/platform-skills:gitops`: **Source** (repo, revision, path, rendering), **Diff** (desired against live), **Sync** (apply order, hooks, pruning), **Health** (resource status). Start every case with:

```bash
argocd app get payments-api-production --show-operation
argocd app get payments-api-production --output tree=detailed
```

### OutOfSync that never converges

**Layer:** Diff

**Problem:** A sync succeeds and the Application is OutOfSync again at once, or automated sync runs in a loop.

**Evidence:**

```bash
argocd app get payments-api-production --refresh
argocd app diff payments-api-production          # exit code 1 means a diff exists; Secrets are left out
kubectl get deployment payments-api -n payments -o yaml --show-managed-fields
```

**Common causes:**

- A controller or mutating webhook changes the object after apply: HPA and `spec.replicas`, injected sidecars, a webhook `caBundle`.
- The manifest has fields the API server drops or normalises: unknown fields, `1000m` stored as `1`, `spec.metrics` reordered by the HPA controller.
- A Helm chart uses a random function such as `randAlphaNum`, so every render differs.
- Pruning is off and resources are waiting to be deleted.
- Another tool sets `app.kubernetes.io/instance`, which clashes with Argo CD when label tracking is in use.

**Fix:** Change Git to the form the cluster stores where that is possible (drop `spec.replicas` when an HPA owns it, write normalised quantities). Otherwise add a narrowed `ignoreDifferences` entry, with `RespectIgnoreDifferences=true` if the sync must stop overwriting the field. For pending deletions, review the list and prune deliberately.

**Prevention:** Decide one owner per field at design time. Review `argocd app diff` in the pull request pipeline for the target environment.

**Rollback:** Revert the commit that added the ignore rule or changed the manifest. An ignore rule on its own changes no cluster object, so removing it only brings the OutOfSync status back.

### Degraded or Progressing forever

**Layer:** Health

**Problem:** The sync status is Synced but health never reaches Healthy.

**Evidence:**

```bash
argocd app get payments-api-production --output tree=detailed
argocd app logs payments-api-production --kind Deployment --name payments-api --tail 100
kubectl describe deployment payments-api -n payments
kubectl get events -n payments --sort-by=.lastTimestamp
```

**Common causes:**

- Application health is the worst health among its immediate resources, so one resource holds the whole Application back.
- A Deployment whose updated replicas never match the desired count; a Pod in `CrashLoopBackOff` or `ImagePullBackOff` reports Degraded.
- An `Ingress` whose `status.loadBalancer.ingress` stays empty reports Progressing indefinitely (some ingress controllers never fill it). A `LoadBalancer` Service is assessed on the same field.
- A `StatefulSet` or `DaemonSet` using the `OnDelete` update strategy.
- An operator-created Pod with `restartPolicy` `Never` or `OnFailure` that is meant to run forever.
- An HPA that cannot read its metrics.

**Fix:** Repair the workload first; that is a Kubernetes problem, so hand off to `/platform-skills:kubernetes` or `/platform-skills:debug`. When the built-in assessment is wrong for the resource, add a custom Lua health check under `resource.customizations.health.<group>_<kind>` in `argocd-cm`, set `argocd.argoproj.io/ignore-restart-policy: "true"` on a long-running Pod, or exclude one resource from Application health with `argocd.argoproj.io/ignore-healthcheck: "true"`. `argocd.argoproj.io/compare-options: IgnoreExtraneous` affects sync status only, not health.

[//]: # (full-plugin-only)

Test a health check offline before it reaches the cluster:

```bash
argocd admin settings resource-overrides health ./payments-api-deployment.yaml --argocd-cm-path ./argocd-cm.yaml
```

[//]: # (/full-plugin-only)

**Prevention:** Readiness probes that reflect real readiness. A health check for every custom resource that workloads in later waves depend on.

**Rollback:** Revert the commit in Git and let the sync apply it. With automated sync on, `argocd app rollback` is not available.

### ComparisonError

**Layer:** Source

**Problem:** The Application shows a `ComparisonError` condition and does not sync.

**Evidence:**

```bash
argocd app get payments-api-production --hard-refresh
argocd repo list
argocd proj get payments -o yaml
kubectl logs -n argocd deployment/argocd-repo-server --tail=200
kustomize build overlays/production          # or: helm template, from a checkout of the same revision
```

**Common causes:**

- Manifest generation fails: a Kustomize or Helm error, a wrong `path`, a `targetRevision` that does not exist. The message `Manifest generation error (cached)` means the failure was cached.
- The repository is unreachable, or Argo CD can no longer read it.
- Related, and reported as a condition of its own: the AppProject does not permit the Application's repo or destination. The condition message says which.
- A list has duplicate keys, most often two environment variables with the same name in one container. The error says the order in the patch list does not match.

**Fix:** Reproduce the render locally at the same revision and fix it in Git. After the fix, a hard refresh clears a cached error; a hard refresh does not help while the cause remains. For a project restriction, change the Application to an allowed source or destination, or have a platform admin widen the project by the one entry needed.

**Prevention:** Render every overlay in CI before merge (`/platform-skills:preflight`). Keep AppProject changes in the same repository and review as the Applications they govern.

**Rollback:** Revert the commit. Automated sync does not run while the Application is in an error state, so the cluster keeps what it had.

### Sync stuck on a hook

**Layer:** Sync

**Problem:** The operation stays in Syncing and never finishes.

**Evidence:**

```bash
argocd app get payments-api-production --show-operation
kubectl get jobs,pods -n payments
kubectl describe job payments-db-migrate -n payments
kubectl logs job/payments-db-migrate -n payments
```

**Common causes:**

- The hook Job never completes: its Pod is Pending (image pull, quota, a missing Secret) or the command hangs.
- A `PostSync` hook is waiting for all resources to be healthy, and one never is. Treat it as the previous case.
- `ttlSecondsAfterFinished` removed the Job before Argo CD read its result.
- A resource in an earlier wave is unhealthy, so the wave holding the hook is never reached.
- A resource marked `Prune=confirm` is waiting for confirmation.

**Fix:** Fix the cause in Git. To release the Application now, stop the operation and remove the stuck hook. Both steps change the cluster, so state the blast radius and wait for the user:

```bash
argocd app terminate-op payments-api-production
kubectl delete job payments-db-migrate -n payments
```

Terminating does not undo what earlier phases applied, and deleting a migration Job mid-run can leave a schema half-migrated. Check the database state before the next sync.

**Prevention:** `activeDeadlineSeconds` and a low `backoffLimit` on hook Jobs. Idempotent migrations. `argocd.argoproj.io/hook-delete-policy` instead of a TTL. A `syncPolicy.retry` block so a transient failure is retried.

**Rollback:** Revert the commit that introduced the hook change. Argo CD does not reverse what a hook did; a migration needs its own down step.

### A resource fought over by two controllers

**Layer:** Sync and Diff

**Problem:** A field or a whole resource keeps flipping. The Application alternates between Synced and OutOfSync, or `selfHeal` syncs every few seconds.

**Evidence:**

```bash
kubectl get deployment payments-api -n payments -o yaml --show-managed-fields
kubectl get deployment payments-api -n payments -o jsonpath='{.metadata.annotations.argocd\.argoproj\.io/tracking-id}'
kubectl get deployment payments-api -n payments -o jsonpath='{.metadata.labels}'
argocd app list -o name
```

`managedFields` names every writer. The tracking id (`<application>:<group>/<kind>:<namespace>/<name>`) names the Application that owns the resource. A `kustomize.toolkit.fluxcd.io/name` label means a Flux Kustomization applies it too.

**Common causes:**

- Argo CD and a controller both set one field: an HPA or KEDA and `spec.replicas`, Flagger and the workload it scales, an operator writing into its own custom resource.
- Two Applications declare the same resource.
- Flux and Argo CD both reconcile the same path, often mid-migration.
- Two Argo CD instances manage one cluster without an `installationID`.

**Fix:** Pick one owner. For a field, remove it from Git or add a narrowed `ignoreDifferences` entry with `RespectIgnoreDifferences=true`. For a resource, keep it in exactly one Application. Before removing it from the other, read the tracking id: if it names the Application you are removing the manifest from and that Application prunes, the live object is deleted. Put `argocd.argoproj.io/sync-options: Prune=false` on the resource first, and move it in a separate, reviewed change. For Flux and Argo CD, give each reconciler its own namespaces.

**Prevention:** `FailOnSharedResource=true` so a second Application fails instead of taking a resource over. AppProject destinations that do not overlap between teams. One reconciler per boundary.

**Rollback:** Revert the Git change. If a prune removed the object, the owning Application recreates it on its next sync; data in a deleted PersistentVolumeClaim does not come back.

## Promotion model

- Promote by version pins, overlay changes, or ApplicationSet inputs in Git.
- Keep environment-specific divergence minimal.
- Separate platform app promotion from workload version promotion when teams differ.

## Safety rules

- Do not let teams bypass Git with manual cluster edits and still call the result managed.
- Keep automated prune and self-heal settings aligned to the platform's risk tolerance.
- Avoid running Argo CD and Flux over the same resources without strict ownership boundaries.
- Treat bootstrap, secrets, and cloud identity as upstream dependencies owned outside the app reconciler unless explicitly designed otherwise.
- Keep real workloads out of the `default` project.
- Treat ApplicationSets, app-of-apps roots and the repositories their generators read as admin-only.

## Sources

Argo CD documentation, version 3.6 (`stable` on 2026-12-12):

- [Application specification](https://argo-cd.readthedocs.io/en/stable/user-guide/application-specification/) and [declarative setup](https://argo-cd.readthedocs.io/en/stable/operator-manual/declarative-setup/)
- [Automated sync](https://argo-cd.readthedocs.io/en/stable/user-guide/auto_sync/), [sync options](https://argo-cd.readthedocs.io/en/stable/user-guide/sync-options/), [sync phases and waves](https://argo-cd.readthedocs.io/en/stable/user-guide/sync-waves/), [selective sync](https://argo-cd.readthedocs.io/en/stable/user-guide/selective_sync/)
- [Diffing customization](https://argo-cd.readthedocs.io/en/stable/user-guide/diffing/), [compare options](https://argo-cd.readthedocs.io/en/stable/user-guide/compare-options/), [resource tracking](https://argo-cd.readthedocs.io/en/stable/user-guide/resource_tracking/)
- [Projects](https://argo-cd.readthedocs.io/en/stable/user-guide/projects/), [RBAC](https://argo-cd.readthedocs.io/en/stable/operator-manual/rbac/), [app deletion](https://argo-cd.readthedocs.io/en/stable/user-guide/app_deletion/)
- [Cluster bootstrapping](https://argo-cd.readthedocs.io/en/stable/operator-manual/cluster-bootstrapping/), [resource health](https://argo-cd.readthedocs.io/en/stable/operator-manual/health/), [FAQ](https://argo-cd.readthedocs.io/en/stable/faq/)
- ApplicationSet: [generators](https://argo-cd.readthedocs.io/en/stable/operator-manual/applicationset/Generators/), [Go templates](https://argo-cd.readthedocs.io/en/stable/operator-manual/applicationset/GoTemplate/), [controlling resource modification](https://argo-cd.readthedocs.io/en/stable/operator-manual/applicationset/Controlling-Resource-Modification/), [deletion](https://argo-cd.readthedocs.io/en/stable/operator-manual/applicationset/Application-Deletion/), [security](https://argo-cd.readthedocs.io/en/stable/operator-manual/applicationset/Security/)
- [CLI command reference](https://argo-cd.readthedocs.io/en/stable/user-guide/commands/argocd/)
