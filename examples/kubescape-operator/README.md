# Kubescape Operator Example

Status: Beta

Continuous Kubernetes security with the Kubescape operator, installed by Flux: posture scans on every change, image vulnerabilities, runtime threat detection, generated NetworkPolicies, in-cluster exceptions with an expiry, and Prometheus alerts.

Chart `kubescape-operator` 1.42.0 with the scanner pinned to v4.0.21, Flux v2.9, Kubernetes ≥ 1.28.

| File | What it does |
|---|---|
| `flux/namespace.yaml` | `kubescape` namespace, Pod Security level `privileged` (node-agent is a privileged eBPF DaemonSet) |
| `flux/helmrepository.yaml` | `https://kubescape.github.io/helm-charts/` (no OCI registry is published) |
| `flux/helmrelease.yaml` | Pinned chart, named cluster, every capability set explicitly with the reason, scanner image override, mutating capabilities and cluster-wide Secret reads off |
| `flux/kustomization.yaml` | The three above, for `kubectl apply -k` or a Flux `Kustomization` |
| `security-exception.yaml` | `SecurityException` with reason, author and `expiresAt`, suppressing one control on one Deployment |
| `ci-runners/` | Opt-in step 1: `RuntimeRuleAlertBinding` giving `ci-runners` signature rules only |
| `ci-runners/release/` | Opt-in step 2: the base install plus a `postRenderers` patch taking `ci-runners` out of the default all-rules binding |
| `prometheusrule.yaml` | Five alerts on the exporter's metrics, including a fallback for clusters without relevancy and an alert when the exporter stops reporting |
| `kubescape-operator-validate.sh` | Offline checks; renders the chart with these values when `helm` is on PATH |

## Install

```bash
# Preflight: node-agent needs eBPF and fanotify permission events on every node
kubectl debug node/<node> --image=busybox:1.37 --profile=sysadmin -- \
  sh -c 'uname -r; zcat /proc/config.gz | grep -E "CONFIG_FANOTIFY_ACCESS_PERMISSIONS|CONFIG_DEBUG_INFO_BTF"'
# want: CONFIG_FANOTIFY_ACCESS_PERMISSIONS=y and CONFIG_DEBUG_INFO_BTF=y

kubectl apply -k examples/kubescape-operator/flux      # or commit it under your Flux path
kubectl -n kubescape wait helmrelease/kubescape --for=condition=Ready --timeout=10m
kubectl -n kubescape get pods
```

Then:

```bash
kubescape operator scan configurations                 # on-demand posture scan; CLI v4.0.19 or later on chart 1.42.0
kubectl get workloadconfigurationscansummaries -A      # results per workload
kubescape operator scan vulnerabilities --include-namespaces payments
kubectl get vulnerabilitymanifestsummaries -A
kubectl apply -f examples/kubescape-operator/security-exception.yaml
```

## What was verified, and where

Live on Kubernetes 1.36 (docker-desktop, arm64) through Flux, with chart 1.40.4 and scanner v4.0.16: install, posture summaries per workload and namespace, on-demand configuration and vulnerability scans, `SecurityException` suppression (C-0237 moved to `passed (w/exceptions)` within 40 s, and the CLI honoured it on a cluster scan), the Prometheus exporter's metrics, server-side validation of the `RuntimeRuleAlertBinding`. The alerts were unit-tested with `promtool test rules`.

Chart 1.42.0 with scanner v4.0.21 was not installed live. Checked instead: the chart's defaults and the objects it renders with these values (`helm show values`, `helm template`), the `ci-runners` patch against the rendered binding (`kubectl kustomize`), and the scanner, CLI and node-agent behaviour described here against their source and release notes.

Not run live: anything that needs the node-agent (runtime detection, container profiles, relevancy, generated NetworkPolicies). Docker Desktop's kernel (7.0.14-linuxkit) is built without `CONFIG_FANOTIFY_ACCESS_PERMISSIONS`, so node-agent crash-loops there with `no container runtime can be monitored with fanotify`; the same applies to kind and minikube inside Docker Desktop. The docker-desktop run used this HelmRelease with the seven node-agent capabilities set to `disable` (see `references/kubescape-operator.md`, "Install profiles"). EKS, AKS and GKE node images ship the option.

## Narrow runtime rules for a noisy namespace (opt-in)

The base install binds the chart's default rules to every traced namespace. For a namespace where anomaly rules are pure noise (CI runners start new processes on every build), keep only the signature rules, in two steps:

```bash
# 1. after the base install is Ready (the binding's CRD comes from the Helm release)
kubectl apply -k examples/kubescape-operator/ci-runners
# 2. then add the post-renderer that removes ci-runners from the default binding
kubectl apply -k examples/kubescape-operator/ci-runners/release
kubectl get runtimerulealertbinding all-rules-all-pods -o jsonpath='{.spec.namespaceSelector.matchExpressions[0].values}'   # ends with ci-runners
```

With Flux: a Kustomization for `ci-runners/` with `dependsOn: [{name: kubescape}]`, then change the `kubescape` Kustomization's path from `flux` to `ci-runners/release`. Between the steps the namespace has both bindings, never none. Roll back in reverse order.

## Things that are not obvious

**The chart version and the scanner tag move together.** The `kubescape.image.tag` override keeps the in-cluster scanner on the CLI release CI uses (v4.0.21; chart 1.42.0 bundles v4.0.20), so the cluster and the PR gate report the same findings. Two rules, both checked by the validator: the tag is never below the chart's bundled one, and v4.0.19 or later runs only on chart 1.42.0 or later. On an older chart that scanner exits at start-up with `API auth initialization error`, because the chart does not set `POD_NAMESPACE` for it. So a chart bump and a scanner bump go in one PR, and so does their revert.

The override began as a fix. Chart 1.40.4 bundled scanner v4.0.13, whose `all` framework scans fail with `framework 'C-0042' not found` (fixed in v4.0.14, kubescape#3768). Every scheduled and operator-triggered scan uses `all`, so the operator installed cleanly and produced no results. No metric shows a failing scanner: the exporter keeps serving its gauges (0, or the last value), so watch the scanner's logs for `scanning failed` (`references/kubescape-operator.md`, Metrics).

**Chart 1.42.0 changes defaults.** It adds ingress NetworkPolicies for its components and service-account authentication on their in-cluster APIs, both on by default. On-demand scans then need CLI v4.0.19 or later, which asks through an `OperatorCommand` resource instead of a port-forward.

**Chart 1.42.0's default rule binding misses renamed rules.** The chart renamed five default rules and left the name list of `all-rules-all-pods` as it was. Rendered with these values, the binding matches 22 of the 34 rules; R1000 (execution from `/dev/shm`) and R1015 (ptrace) are enabled and unbound. The check and a binding that restores them: `references/kubescape-operator.md`, Runtime detection. Found by rendering the chart and reading the node-agent source; not run live.

**A node-agent that cannot start removes everything.** With Flux's default install wait, a node-agent that never becomes Ready fails the Helm install and Flux's remediation uninstalls the whole release, posture scanning included. Run the kernel preflight above before enabling the node-agent capabilities.

## Rollback

```bash
flux suspend helmrelease kubescape -n kubescape        # stop reconciling, keep what runs
git revert <commit> && flux resume helmrelease kubescape -n kubescape   # back to the previous values; chart version and scanner tag revert together
kubectl get rules -n kubescape -o yaml > kubescape-rules.yaml   # export custom resources in the kubescape namespace first
kubectl delete -k examples/kubescape-operator/flux      # removes the kubescape namespace and what is in it; CRDs stay
```

## See also

- `/platform-skills:kubescape-operator` and `references/kubescape-operator.md`: full guide
- `/platform-skills:kubescape` and `examples/kubescape/`: CLI scans and the PR gate
- `/platform-skills:runtime-security` (Falco) · `/platform-skills:trivy` (Trivy Operator) · `/platform-skills:observability`
