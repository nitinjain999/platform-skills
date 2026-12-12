---
description: "New (2.0.0): a Kustomization that never becomes Ready because a resources entry differs in case from the tracked file; the source is healthy."
tags: [fluxcd]
max_turns: 12
timeout_seconds: 420
allowed_tools: [Read, Glob, Grep, Skill]
---

A change that tidied up the manifests under `apps/production` was merged 30 minutes ago. Since then the `apps` Kustomization has not become Ready and the new image tag in that commit is not running in the cluster.

`clusters/production/apps.yaml`:

```yaml
 1  apiVersion: kustomize.toolkit.fluxcd.io/v1
 2  kind: Kustomization
 3  metadata:
 4    name: apps
 5    namespace: flux-system
 6  spec:
 7    interval: 10m
 8    path: ./apps/production
 9    prune: true
10    wait: true
11    timeout: 5m
12    sourceRef:
13      kind: GitRepository
14      name: flux-system
```

`apps/production/kustomization.yaml`:

```yaml
 1  apiVersion: kustomize.config.k8s.io/v1beta1
 2  kind: Kustomization
 3  namespace: shop
 4  resources:
 5    - namespace.yaml
 6    - deployment.yaml
 7    - Service.yaml
```

```
$ git ls-files apps/production
apps/production/deployment.yaml
apps/production/kustomization.yaml
apps/production/namespace.yaml
apps/production/service.yaml
```

```
$ flux get sources git -n flux-system
NAME         REVISION            SUSPENDED  READY  MESSAGE
flux-system  main@sha1:4f2a9c1e  False      True   stored artifact for revision 'main@sha1:4f2a9c1e'
```

```
$ flux get kustomizations -n flux-system
NAME         REVISION            SUSPENDED  READY  MESSAGE
flux-system  main@sha1:4f2a9c1e  False      True   Applied revision: main@sha1:4f2a9c1e
apps         main@sha1:b81d07c3  False      False  kustomize build failed: accumulating resources: accumulation err='accumulating resources from 'Service.yaml': evalsymlink failure on '/tmp/kustomization-3811427650/apps/production/Service.yaml' : lstat /tmp/kustomization-3811427650/apps/production/Service.yaml: no such file or directory': must build at directory: not a valid directory: evalsymlink failure on '/tmp/kustomization-3811427650/apps/production/Service.yaml' : lstat /tmp/kustomization-3811427650/apps/production/Service.yaml: no such file or directory
```

1. State the root cause, quoting the evidence that proves it.
2. Name the file and the line number that has to change, and the corrected line.
3. Give the command that reproduces the failure locally before pushing.
4. Give the exact commands to apply the fix and trigger reconciliation.
5. State the blast radius and the rollback plan.
6. Give the validation steps that confirm the fix worked.
