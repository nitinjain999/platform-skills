---
name: kubernetes
description: "Scaffold namespace baselines, fix RBAC errors, harden workloads and debug failing pods on Kubernetes. Use when a pod is in CrashLoopBackOff, Pending, OOMKilled or ImagePullBackOff, kubectl says Forbidden, or you need a hardened Deployment. Not for Helm charts: use helmchart for that."
argument-hint: "[baseline|rbac|workload|debug] [namespace or manifest path]"
---

# Kubernetes Command

Structured guidance for cluster baseline standards, RBAC, workload patterns, and operational debugging on Kubernetes.

When this skill loads from a plain-language request instead of the typed command, treat that request as the input: pick the mode it implies and ask only for what it leaves out. However the skill was started, ask before the first step that commits, pushes, posts to a pull request or issue, or changes a cluster, a cloud account or agent settings.

If a step in this skill proves wrong or out of date (a removed flag, a renamed field, a broken link, a case it does not cover), say so, carry on with the corrected step, and offer once to report it. Draft an issue for `nitinjain999/platform-skills` titled `[<this skill>] <what is wrong>` with the step as written, what happened, what worked instead and the plugin version if known, and leave out every name, path, account ID, hostname and secret from the user's project. Show the draft and say that the issue is public and is posted from the user's own GitHub account. Create it with `gh issue create --repo nitinjain999/platform-skills` only after the user says yes; otherwise give them the draft and https://github.com/nitinjain999/platform-skills/issues/new/choose to file it themselves.

## Activation

```
/platform-kubernetes:kubernetes baseline   # generate namespace, RBAC, network policy, PDB, quota scaffold
/platform-kubernetes:kubernetes rbac       # diagnose 401/403; generate Role/RoleBinding; simulate access
/platform-kubernetes:kubernetes workload   # Deployment, HPA, probes, securityContext hardening
/platform-kubernetes:kubernetes debug      # pod crashloop, OOMKill, pending scheduling, image pull errors, no shell in the image (kubectl debug)
```

---

## Interactive Wizard (fires when no mode is provided)

When invoked with no arguments, ask before proceeding:

**Q1 — Mode?**
```
What do you need?
  1. baseline  — namespace, RBAC, network policy, PDB, resource quota scaffold
  2. rbac      — diagnose 401/403, generate Role/RoleBinding, simulate access
  3. workload  — Deployment, HPA, probes, securityContext, PDB hardening
  4. debug     — crashloop, OOMKill, pending, image pull, no shell in the image, general troubleshoot

Enter 1–4 or mode name:
```

**Q2 — Context** (after mode selected):
- **baseline**: `Which namespace? What team owns it? Any special requirements (privileged workloads, GPU, ingress)?`
- **rbac**: `Paste the 403 error message or describe which service account needs which access.`
- **workload**: `Paste the Deployment manifest or describe what the workload does.`
- **debug**: `Paste the pod describe output and recent logs, or describe the symptom.`

---

## Mode: baseline

**Triggers:** baseline, scaffold, new namespace, set up namespace, platform baseline

Read `references/kubernetes.md` before responding.

Generate the minimum platform baseline for a new namespace. Ask for namespace name and team before generating.

### Namespace with ownership labels

```yaml
apiVersion: v1
kind: Namespace
metadata:
  name: app-team
  labels:
    team: app-team
    environment: production
    managed-by: platform
  annotations:
    contact: platform@org.com
```

### Resource quota

```yaml
apiVersion: v1
kind: ResourceQuota
metadata:
  name: app-team-quota
  namespace: app-team
spec:
  hard:
    requests.cpu: "4"
    requests.memory: 8Gi
    limits.cpu: "8"
    limits.memory: 16Gi
    pods: "20"
    persistentvolumeclaims: "10"
```

### LimitRange — container defaults

```yaml
apiVersion: v1
kind: LimitRange
metadata:
  name: container-defaults
  namespace: app-team
spec:
  limits:
    - type: Container
      default:
        cpu: 500m
        memory: 512Mi
      defaultRequest:
        cpu: 100m
        memory: 128Mi
```

### Default-deny network policy

```yaml
apiVersion: networking.k8s.io/v1
kind: NetworkPolicy
metadata:
  name: default-deny-all
  namespace: app-team
spec:
  podSelector: {}
  policyTypes:
    - Ingress
    - Egress
---
# Allow DNS egress — required for pod name resolution
apiVersion: networking.k8s.io/v1
kind: NetworkPolicy
metadata:
  name: allow-dns-egress
  namespace: app-team
spec:
  podSelector: {}
  policyTypes:
    - Egress
  egress:
    - ports:
        - port: 53
          protocol: UDP
        - port: 53
          protocol: TCP
```

### PodDisruptionBudget

```yaml
apiVersion: policy/v1
kind: PodDisruptionBudget
metadata:
  name: app-pdb
  namespace: app-team
spec:
  minAvailable: 1          # keep at least 1 pod running during voluntary disruptions
  selector:
    matchLabels:
      app: app-team
```

### Validation

```bash
kubectl apply --dry-run=server -f namespace-baseline/

# Confirm quota is applied
kubectl describe resourcequota app-team-quota -n app-team

# Confirm network policy is in place
kubectl get networkpolicy -n app-team

# Test DNS still works from a throwaway pod: deleted on exit, image pinned by digest
kubectl run dns-test --restart=Never --rm -it -n app-team \
  --image=busybox:1.36.1@sha256:73aaf090f3d85aa34ee199857f03fa3a95c8ede2ffd4cc2cdb5b94e566b11662 \
  -- nslookup kubernetes.default
```

**Handoffs:**
- Policy enforcement on these namespaces → `/platform-security:kyverno` or `/platform-security:opa`
- Secrets strategy for the namespace → `/platform-security:secrets`
- Measure the result against NSA or the provider's CIS benchmark → `/platform-security:kubescape cluster` (`kubescape scan framework nsa --include-namespaces app-team`)
- Allow rules for the default-deny policy, drafted from the traffic the workloads actually send → `/platform-security:kubescape-operator netpol`

---

## Mode: rbac

**Triggers:** 401, 403, forbidden, unauthorized, role, binding, service account, RBAC, can-i

Read `references/kubernetes.md` → RBAC troubleshooting section before responding.

### Step 1 — Diagnose 401 vs 403

| Code | Layer | First check |
|---|---|---|
| `401 Unauthorized` | Authentication failed | `kubectl auth whoami` — confirm identity |
| `403 Forbidden` | Authorized identity, missing permission | `kubectl auth can-i` — confirm what is allowed |

### Step 2 — Simulate the failing request

```bash
# Test exactly what the service account can do
kubectl auth can-i <verb> <resource> \
  --as=system:serviceaccount:<namespace>:<sa-name> \
  -n <namespace>

# Examples
kubectl auth can-i get pods \
  --as=system:serviceaccount:app-team:app-controller \
  -n app-team

kubectl auth can-i list secrets \
  --as=system:serviceaccount:app-team:app-controller \
  -n app-team
```

### Step 3 — Find existing bindings for the service account

```bash
kubectl get rolebindings,clusterrolebindings -A -o json \
  | jq -r '
    .items[]
    | select(
        .subjects[]?
        | select(.kind=="ServiceAccount"
            and .name=="<sa-name>"
            and .namespace=="<namespace>")
      )
    | "\(.kind)/\(.metadata.namespace)/\(.metadata.name) -> \(.roleRef.name)"'
```

### Step 4 — Generate minimum Role and RoleBinding

```yaml
apiVersion: rbac.authorization.k8s.io/v1
kind: Role
metadata:
  name: pod-reader
  namespace: app-team
rules:
  - apiGroups: [""]
    resources: ["pods"]
    verbs: ["get", "list", "watch"]
  - apiGroups: ["apps"]
    resources: ["deployments"]
    verbs: ["get", "list", "watch"]
---
apiVersion: rbac.authorization.k8s.io/v1
kind: RoleBinding
metadata:
  name: pod-reader-binding
  namespace: app-team
subjects:
  - kind: ServiceAccount
    name: app-controller
    namespace: app-team
roleRef:
  kind: Role
  name: pod-reader
  apiGroup: rbac.authorization.k8s.io
```

### Scope selection

| Situation | Use |
|---|---|
| Workload needs access within one namespace | `RoleBinding` → `Role` |
| Reuse a cluster role, scoped to one namespace | `RoleBinding` → `ClusterRole` |
| Controller needs cross-namespace or node access | `ClusterRoleBinding` → `ClusterRole` |

Prefer the narrowest scope. Audit `ClusterRoleBinding` usage regularly:

```bash
kubectl get clusterrolebindings -o json \
  | jq -r '.items[] | select(.subjects[]?.kind=="ServiceAccount") | "\(.metadata.name) -> \(.roleRef.name)"'
```

### Validation

```bash
kubectl auth can-i get pods \
  --as=system:serviceaccount:app-team:app-controller \
  -n app-team
# expected: yes

kubectl auth can-i delete pods \
  --as=system:serviceaccount:app-team:app-controller \
  -n app-team
# expected: no
```

**Rollback:** Delete the `RoleBinding`. Roles and bindings are additive — removing them revokes the access without affecting running workloads beyond that access.

---

## Mode: workload

**Triggers:** deployment, statefulset, HPA, probes, securityContext, harden, resources, requests, limits

Read `references/kubernetes.md` before responding.

### Hardened Deployment template

```yaml
apiVersion: apps/v1
kind: Deployment
metadata:
  name: app
  namespace: app-team
  labels:
    app: app
    version: "1.0.0"
spec:
  replicas: 2
  selector:
    matchLabels:
      app: app
  template:
    metadata:
      labels:
        app: app
    spec:
      serviceAccountName: app-sa    # dedicated SA, not default
      securityContext:
        runAsNonRoot: true
        runAsUser: 1000
        fsGroup: 2000
        seccompProfile:
          type: RuntimeDefault
      containers:
        - name: app
          image: ghcr.io/org/app:1.0.0
          ports:
            - containerPort: 8080
          resources:
            requests:
              cpu: 100m
              memory: 128Mi
            limits:
              memory: 256Mi           # no CPU limit — throttles unnecessarily
          securityContext:
            allowPrivilegeEscalation: false
            readOnlyRootFilesystem: true
            capabilities:
              drop: ["ALL"]
          livenessProbe:
            httpGet:
              path: /healthz
              port: 8080
            initialDelaySeconds: 10
            periodSeconds: 10
            failureThreshold: 3
          readinessProbe:
            httpGet:
              path: /ready
              port: 8080
            initialDelaySeconds: 5
            periodSeconds: 5
            failureThreshold: 2
          startupProbe:             # protects slow-starting apps from liveness kills
            httpGet:
              path: /healthz
              port: 8080
            failureThreshold: 30
            periodSeconds: 10
```

### HPA — only when requests and metrics are defined

```yaml
apiVersion: autoscaling/v2
kind: HorizontalPodAutoscaler
metadata:
  name: app-hpa
  namespace: app-team
spec:
  scaleTargetRef:
    apiVersion: apps/v1
    kind: Deployment
    name: app
  minReplicas: 2
  maxReplicas: 10
  metrics:
    - type: Resource
      resource:
        name: cpu
        target:
          type: Utilization
          averageUtilization: 70
```

For event-driven or custom metric scaling → `/platform-kubernetes:keda`

### Common hardening gaps

| Gap | Fix |
|---|---|
| No `resources.requests` | Pod is unschedulable under resource pressure; add requests |
| `resources.limits.cpu` set | Causes throttling even when cores are idle; remove CPU limit unless hard isolation is needed |
| `runAsUser: 0`, or no `runAsNonRoot: true` | Run as non-root; most app images support UID 1000+ |
| No `readinessProbe` | Pod receives traffic before it is ready; add readiness probe |
| No `startupProbe` for slow apps | Liveness kills pods during slow start; add startup probe |
| `default` service account | Creates implicit access to cluster APIs; create a dedicated SA |

Find these gaps across a whole manifest tree or cluster at once: `kubescape scan framework nsa <path>` (or with no path for the current cluster) lists each as a failed control with the affected resources → `/platform-security:kubescape`.

---

## Mode: debug

**Triggers:** crashloop, OOMKilled, pending, ImagePullBackOff, ErrImagePull, error, not starting, debug, distroless, no shell, kubectl debug, ephemeral container, node shell

Apply the structured checklist:

### Step 1 — Collect evidence

```bash
# Pod state and recent events
kubectl get pod <pod-name> -n <namespace>
kubectl describe pod <pod-name> -n <namespace>

# Container logs — current and previous (if restarted)
kubectl logs <pod-name> -n <namespace>
kubectl logs <pod-name> -n <namespace> --previous

# Recent events in the namespace
kubectl get events -n <namespace> --sort-by='.lastTimestamp' | tail -20
```

### Step 2 — Classify by symptom

**CrashLoopBackOff**

```bash
# Application is starting and exiting — check exit code and logs
kubectl describe pod <pod-name> -n <namespace> | grep -A5 "Last State"
kubectl logs <pod-name> -n <namespace> --previous
```

Common causes: application error on startup, missing env var or secret, wrong entrypoint, liveness probe killing a slow-starting pod (add `startupProbe`).

**OOMKilled**

```bash
# Check memory usage vs limit
kubectl top pod <pod-name> -n <namespace> --containers
kubectl get pod <pod-name> -n <namespace> \
  -o jsonpath='{.spec.containers[*].resources}'

# Check OOM events
kubectl describe pod <pod-name> -n <namespace> | grep -i oom
```

Fix: increase `resources.limits.memory` or profile the application for a memory leak. Never remove the limit — set it correctly.

**Pending**

```bash
# Events show why scheduling failed
kubectl describe pod <pod-name> -n <namespace> | grep -A10 "Events:"
```

| Pending reason | Cause | Fix |
|---|---|---|
| `Insufficient cpu/memory` | No node has enough capacity | Add nodes, reduce requests, or check Karpenter/Cluster Autoscaler |
| `didn't match node selector/affinity` | Node labels don't match | Fix the `nodeSelector` or `affinity` block |
| `Unschedulable: taint` | Node has a taint the pod doesn't tolerate | Add the matching `toleration` to the pod spec |
| `PVC not bound` | PersistentVolumeClaim is pending | `kubectl describe pvc <name> -n <ns>` — check StorageClass and provisioner |

**ImagePullBackOff / ErrImagePull**

```bash
kubectl describe pod <pod-name> -n <namespace> | grep -A5 "Failed"
```

Common causes: image tag does not exist, registry is private and `imagePullSecrets` is missing, incorrect registry hostname.

```bash
# Verify the image exists
docker manifest inspect ghcr.io/org/app:1.0.0

# Check imagePullSecrets are mounted
kubectl get pod <pod-name> -n <namespace> \
  -o jsonpath='{.spec.imagePullSecrets}'
```

**No shell in the image, or the container exits before you can exec**

`kubectl exec` is not enough when the container has crashed or the image has no debugging tools (distroless). `kubectl debug` gives three ways in. Each one changes the cluster (an ephemeral container in the pod, a second pod, or a pod on the node), so show the command and wait for the user to confirm, or leave it to the user to run.

```bash
# 1. Pod is running but the image has no tools: add an ephemeral container that
#    shares the process namespace of the target container
kubectl debug <pod-name> -n <namespace> -it --profile=general \
  --image=busybox:1.36.1@sha256:73aaf090f3d85aa34ee199857f03fa3a95c8ede2ffd4cc2cdb5b94e566b11662 \
  --target=<container-name>

# 2. Container exits at once: copy the pod and put a debug container next to it,
#    with the process namespace shared
kubectl debug <pod-name> -n <namespace> -it --profile=general \
  --copy-to=<pod-name>-debug --share-processes \
  --image=busybox:1.36.1@sha256:73aaf090f3d85aa34ee199857f03fa3a95c8ede2ffd4cc2cdb5b94e566b11662

#    or, when the image has a shell, start the same container with a shell instead of its command
kubectl debug <pod-name> -n <namespace> -it --copy-to=<pod-name>-debug --container=<container-name> -- sh

# 3. The problem is on the node: a pod in the node's host IPC, network and PID namespaces,
#    with the node's root filesystem mounted at /host
kubectl debug node/<node-name> -it --profile=general \
  --image=busybox:1.36.1@sha256:73aaf090f3d85aa34ee199857f03fa3a95c8ede2ffd4cc2cdb5b94e566b11662
```

Name the profile every time instead of relying on the default, and pick the one that fits the namespace's Pod Security level:

| `--profile` | What the debug container gets |
|---|---|
| `general` | a reasonable set of generic properties for debugging |
| `baseline` | properties compatible with the Pod Security Standard baseline policy |
| `restricted` | properties compatible with the Pod Security Standard restricted policy |
| `netadmin` | network administrator privileges |
| `sysadmin` | system administrator (root) privileges; the container runs privileged |

- `--target` must be supported by the container runtime. Where it is not, the ephemeral container may not start, or it starts with an isolated process namespace and `ps` shows nothing from the other container.
- The node pod from 3 is not privileged with `general`, so reading some process information or `chroot /host` may fail. Use `--profile=sysadmin` only when that is needed and the user agrees to a privileged pod on the node.
- When the target pod sets a non-root user for the whole pod, some capabilities a profile grants may not work.

Clean up when the session ends. Copies and node pods keep running until they are deleted:

```bash
kubectl delete pod <pod-name>-debug -n <namespace>     # the copy from 2
kubectl get pods | grep node-debugger                  # the node pod from 3 is named node-debugger-<node-name>-<suffix>
kubectl delete pod node-debugger-<node-name>-<suffix>
```

### Validation

After applying a fix, confirm the pod reaches `Running` and passes readiness:

```bash
kubectl rollout status deployment/<name> -n <namespace>
kubectl get pod -n <namespace> -l app=<label> -w
```

### Rollback

```bash
# Roll back the Deployment to the previous revision
kubectl rollout undo deployment/<name> -n <namespace>

# Check rollout history
kubectl rollout history deployment/<name> -n <namespace>
```

---

## Corner cases

Situations where the modes above give a confusing result. Checked against the Kubernetes v1.37 documentation.

| What you see | Why | How to check | What to do |
|---|---|---|---|
| A Deployment applies cleanly in a namespace that has a `pod-security.kubernetes.io/enforce` label, but no pods appear | `enforce` is applied only to the resulting Pod objects. `audit` and `warn` are also applied to workload resources such as Deployments and Jobs | `kubectl get events -n app-team --sort-by='.lastTimestamp'` shows the ReplicaSet failing to create pods | Set `pod-security.kubernetes.io/warn` and `pod-security.kubernetes.io/audit` to the level you enforce, so `kubectl apply` warns at once. Then fix the pod template (see the hardened Deployment template) |
| You want to enforce `restricted` on a namespace and do not know what breaks | The baseline scaffold above sets no Pod Security labels. Levels are `privileged`, `baseline` and `restricted`; modes are `enforce`, `audit` and `warn` | `kubectl label --dry-run=server --overwrite ns app-team pod-security.kubernetes.io/enforce=restricted` runs the checks against the existing pods without changing the label | Start with `enforce: baseline`, `audit: restricted` and `warn: restricted`, clear the warnings, then raise `enforce`. Changing the label changes the cluster: show the command and ask first |
| A container has a CPU limit and is throttled although its manifest sets none | A LimitRange `default` block injects limits into containers that set none, and the baseline LimitRange above has `default.cpu: 500m`. With two or more LimitRange objects in a namespace it is not deterministic which default applies | `kubectl get pod <pod-name> -n app-team -o jsonpath='{.spec.containers[*].resources}'` and `kubectl describe limitrange -n app-team` | If the team's rule is no CPU limit, remove `cpu` from the LimitRange `default` block and keep `defaultRequest`. LimitRange is checked only at pod admission, so running pods keep the injected limit until they are recreated |
| A pod is rejected with `Invalid value: "700m": must be less than or equal to cpu limit` | The container sets a CPU request and no limit, and the request is higher than the default limit the LimitRange injects | `kubectl describe limitrange -n app-team`, then compare `default` with the container's request | Set both request and limit on the container, or raise the LimitRange default |
| New pods are rejected with `403 Forbidden` after the ResourceQuota is applied, while running pods are untouched | With a quota on `cpu` or `memory`, every new pod must set requests or limits for that resource. The scaffold's quota includes `limits.cpu`, so a pod that follows the no CPU limit advice is admitted only when a LimitRange injects a default CPU limit. Quota changes do not affect resources that already exist | `kubectl describe resourcequota app-team-quota -n app-team` and the ReplicaSet events | Decide per namespace: keep `limits.cpu` in the quota together with a LimitRange default, or drop `limits.cpu` from the quota and govern CPU with `requests.cpu` only |
| The default-deny NetworkPolicy is applied and traffic still flows | NetworkPolicy is implemented by the network plugin: creating one without a controller that implements it has no effect. Traffic to and from the node a pod runs on is always allowed | `kubectl get networkpolicy -n app-team` proves only that the object exists. Prove enforcement with the throwaway pod from baseline Validation: DNS must resolve and a connection to a pod in another namespace must fail | Confirm with the cluster owner that the network plugin enforces NetworkPolicy before treating the policy as a control |

---

## Common mistakes

- **Setting `resources.limits.cpu`** — CPU limits throttle containers even when other cores are idle. Set requests but omit the CPU limit unless hard isolation is specifically required.
- **Using the `default` service account** — it may have accumulated bindings over time and creates implicit API access. Always create a dedicated service account per workload.
- **No `startupProbe` for slow-starting apps** — liveness probes kill pods during startup if `initialDelaySeconds` is too short. Use a startup probe to gate liveness until the app is running.
- **`ClusterRoleBinding` when `RoleBinding` was sufficient** — grants access cluster-wide. Audit all ClusterRoleBindings with service account subjects.
- **`kubectl apply -f` in production without `--dry-run=server` first** — server-side dry-run catches admission errors, invalid API versions, and webhook rejections before they apply.

---

## Reference

Full guidance: `references/kubernetes.md`

For policy enforcement: `/platform-security:kyverno` or `/platform-security:opa`

For event-driven autoscaling: `/platform-kubernetes:keda`

For node provisioning: `/platform-kubernetes:karpenter`

Examples:
- `https://github.com/nitinjain999/platform-skills/blob/v2.0.0/examples/kubernetes/deployment-baseline.yaml`
- `https://github.com/nitinjain999/platform-skills/blob/v2.0.0/examples/kubernetes/namespace-baseline.yaml`
- `https://github.com/nitinjain999/platform-skills/blob/v2.0.0/examples/kubernetes/network-policy-default-deny.yaml`
- `https://github.com/nitinjain999/platform-skills/blob/v2.0.0/examples/kubernetes/pod-disruption-budget.yaml`
