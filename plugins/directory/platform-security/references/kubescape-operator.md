# Kubescape Operator Reference

> Run a command from this guide that changes a cluster, a cloud account, a host, a repository, a pull request or an organization setting only after the user says yes to it, or print it for the user to run in their own terminal.

Covers all `/platform-security:kubescape-operator` mode logic: installing the Kubescape operator with Flux, choosing capabilities, continuous posture results, relevancy-filtered vulnerabilities, eBPF runtime threat detection, NetworkPolicies generated from observed traffic, in-cluster exceptions, Prometheus metrics, upgrades, rollback and troubleshooting.

**Verified against:** chart `kubescape-operator` 1.42.0 (operator v0.2.209, storage v0.0.382, node-agent v0.3.310, kubevuln v0.3.578, prometheus-exporter v0.2.27, bundled scanner v4.0.20) with the scanner pinned to v4.0.21. Working example: `https://github.com/nitinjain999/platform-skills/tree/v2.0.1/examples/kubescape-operator`.

**How each fact was checked.** Live on docker-desktop (Kubernetes 1.36) through Flux v2.9.6, with chart 1.40.4 and scanner v4.0.16: install, posture and vulnerability results, on-demand scans, `SecurityException`, metrics, server-side validation of every custom resource. Those runs were not repeated on chart 1.42.0. For 1.42.0, every default, rendered object and count below was re-checked against the chart (`helm show values`, `helm template` with the example's values) and against the component source at the versions above; statements marked "measured" are the 1.40.4 runs. Node-agent features (runtime detection, container profiles, relevancy, generated NetworkPolicies) could not run on that cluster (its kernel lacks fanotify permission events, see Preflight); those sections come from the chart and component source and say so. CLI scans and the PR gate: `references/kubescape.md`.

## Ownership boundary

| Question | Authoritative skill |
|---|---|
| "Scan the cluster continuously and keep the results in the cluster" | **`/platform-security:kubescape-operator`** |
| "Which CVEs are in packages that actually load?" | **`/platform-security:kubescape-operator vulns`** |
| "Alert when a container does something it never did while learning" | **`/platform-security:kubescape-operator runtime`** |
| "Write NetworkPolicies from real traffic" | **`/platform-security:kubescape-operator netpol`** |
| "One-off cluster score, CIS audit, PR gate" | `/platform-security:kubescape` |
| "Syscall rules, Falcosidekick routing" (cluster runs Falco) | `/platform-security:runtime-security` |
| "CVE reports via Trivy Operator" (cluster runs it) | `/platform-security:trivy k8s` |
| "Enforce at admission" | `/platform-security:kyverno` or `/platform-security:kubescape vap` |
| "Grafana dashboards and alert routing" | `/platform-cloud-ops:observability` |

Run one CVE operator per cluster (Kubescape or Trivy Operator) and one eBPF runtime agent per node (node-agent or Falco) unless there is a written reason; two of either doubles cost and alert volume for the same signal.

---

## Preflight

Check before enabling anything that needs the node-agent:

```bash
kubectl version                          # chart needs Kubernetes >= 1.28
kubectl get nodes -o jsonpath='{range .items[*]}{.metadata.name}{"  "}{.status.nodeInfo.kernelVersion}{"  "}{.status.nodeInfo.containerRuntimeVersion}{"\n"}{end}'

# Kernel options node-agent needs, per node image (one node per image is enough).
# Starts a privileged debug pod on the node: ask first. kubectl prints its name.
kubectl debug node/<node> --image=busybox:1.37 --profile=sysadmin -- \
  sh -c 'zcat /proc/config.gz | grep -E "CONFIG_FANOTIFY_ACCESS_PERMISSIONS|CONFIG_DEBUG_INFO_BTF|CONFIG_BPF_SYSCALL"'
kubectl logs node-debugger-<node>-<suffix>         # the grep output
kubectl delete pod node-debugger-<node>-<suffix>   # only the pod created above

# Already running?
kubectl get ds -A | grep -iE 'falco|node-agent|tetragon'      # another eBPF agent
kubectl get deploy -A | grep -i trivy-operator                 # another CVE operator
kubectl get crd | grep -E 'kyverno|monitoring.coreos.com'      # admission engine, Prometheus Operator
```

Want: `CONFIG_FANOTIFY_ACCESS_PERMISSIONS=y`, `CONFIG_DEBUG_INFO_BTF=y`, `CONFIG_BPF_SYSCALL=y`. Docker Desktop's kernel (7.0.14-linuxkit, measured) has `# CONFIG_FANOTIFY_ACCESS_PERMISSIONS is not set`: node-agent crash-loops there, and in kind or minikube running inside Docker Desktop, because they share that kernel. Pick a profile without the node-agent on such nodes.

Namespace: node-agent is a privileged DaemonSet, so `kubescape` needs Pod Security level `privileged` on clusters that enforce it (`https://github.com/nitinjain999/platform-skills/blob/v2.0.1/examples/kubescape-operator/flux/namespace.yaml`). Keep every other namespace at `restricted` or `baseline`.

---

## Capabilities

Every capability is `enable` or `disable` under `capabilities:`. Defaults from chart 1.42.0; "node-agent" means it deploys the node-agent DaemonSet (the chart deploys it when any of `relevancy`, `runtimeObservability`, `networkPolicyService`, `runtimeDetection`, `malwareDetection`, `nodeProfileService`, `seccompProfileService`, `sandboxSeccomp` is enabled).

| Capability | Default | What it runs | Node-agent | Recommendation |
|---|---|---|---|---|
| `configurationScan` | enable | Scanner + daily scheduler CronJob | no | keep |
| `continuousScan` | disable | Re-scan on resource change | no | enable |
| `nodeScan` | enable | Host data for node-level CIS controls | uses it | keep |
| `vulnerabilityScan` | enable | kubevuln (Grype) + daily scheduler | no | keep unless Trivy Operator runs |
| `nodeSbomGeneration` | enable | SBOMs generated on the node | yes | disable without node-agent (kubevuln then pulls images itself) |
| `relevancy` | enable | Marks CVEs in packages the container loads | yes | keep where node-agent runs |
| `runtimeObservability` | enable | eBPF data collection (profiles) | yes | base for the next four |
| `networkPolicyService` | enable | `generatednetworkpolicies` | yes | keep |
| `runtimeDetection` | disable | Alerts against learned profiles + rules | yes | enable, unless Falco covers the nodes |
| `malwareDetection` | disable | ClamAV file scanning | yes | enable deliberately (CPU) |
| `nodeProfileService`, `seccompProfileService`, `httpDetection`, `networkEventsStreaming` | enable | Node profiles, seccomp profiles, HTTP and network events | yes | keep with node-agent; disable all without |
| `admissionController` | enable | Validating webhook on pods, `pods/exec`, `pods/attach`, `pods/portforward`, rolebindings, clusterrolebindings, roles, clusterroles (the last two since chart 1.41.0), networkpolicies; `failurePolicy: Ignore` (rendered; measured on 1.40.4) | no | keep: it reports (R2000 exec-to-pod and the other R2xxx rules once they are bound, see Runtime detection), never blocks |
| `riskAcceptance` | disable | Reads `SecurityException` / `ClusterSecurityException` | no | enable |
| `prometheusExporter` | disable | `prometheus-exporter` Deployment, port 8080 | no | enable |
| `global.enableClusterWideSecretAccess` (not under `capabilities`) | **true** | ClusterRoles `kubescape` and `operator` get `get/list/watch` on Secrets in every namespace (rendered and confirmed) | — | **false** in the example: Secret reads stay in `kubescape`. Measured live: posture and vulnerability results unchanged for the demo workload, 0 failed scans; the scanner logs `failed to pull resource type … secrets is forbidden` once per scan (warning). Cost: C-0212 and C-0255, the only controls that read Secret objects, see less; with `nodeSbomGeneration` off, kubevuln cannot use workloads' `imagePullSecrets`. Turn on only with explicit security approval |
| `global.networkPolicy.enabled` (not under `capabilities`) | **true** since chart 1.42.0 (false before) | Ingress NetworkPolicies for the scanner, kubevuln, operator, storage and prometheus-exporter (rendered): the scanner and kubevuln accept only the operator, the operator only its admission port; storage (8443) and the exporter (8080) stay open to any source. Egress is untouched unless `createEgressRules` is set | — | keep. Enforced only where the CNI enforces NetworkPolicy |
| `global.apiAuth.enabled` (not under `capabilities`) | **true**, new in chart 1.42.0 | The scanner, kubevuln and the operator's trigger API accept only callers that present a service-account token (TokenReview, audience `kubescape.io`) authorized by RBAC. The chart binds those three service accounts to `system:auth-delegator` and gives the operator and node-agent caller Roles (rendered) | — | keep. Needs the images 1.42.0 pins, or later (scanner v4.0.20, operator v0.2.209) |
| `remediation` | disable | Mutating RBAC for the operator: patch on Deployments, StatefulSets, DaemonSets and pods; create, update and delete NetworkPolicies (rendered). Chart 1.40.x also granted cluster-wide patch on nodes; 1.41.0 removed it until node cordon ships | no | keep disabled |
| `autoUpgrading` | disable | Self-upgrades the chart | no | keep disabled: GitOps owns versions |
| `manageWorkloads`, `syncSBOM`, `vexGeneration`, `scanEmbeddedSBOMs`, `agentRuntimePosture`, `kubescapeOffline`, `sandboxSeccomp` (new in 1.42.0, experimental, node-agent) | disable | Special purpose | — | leave unless needed |

Sizing (chart requests → limits): kubevuln 300m/1000Mi → 1500m/5000Mi (the large one; scales with image size), storage 100m/400Mi → 1500m/1500Mi, kubescape 250m/400Mi → 600m/1Gi, node-agent 100m/180Mi → 500m/1400Mi **per node**, operator 50m/100Mi, prometheus-exporter 10m/10Mi.

### Install profiles

| Profile | Use when | Capability changes from `https://github.com/nitinjain999/platform-skills/blob/v2.0.1/examples/kubescape-operator/flux/helmrelease.yaml` |
|---|---|---|
| **Full** (the example) | Supported kernels, no Falco, no Trivy Operator | none |
| **Recommended with Falco** | Falco already alerts on these nodes | `runtimeDetection: disable` |
| **Posture + vulns, no node-agent** | Kernel without fanotify permissions (Docker Desktop, some hardened images), or no privileged DaemonSets allowed | `relevancy`, `runtimeObservability`, `networkPolicyService`, `runtimeDetection`, `malwareDetection`, `nodeProfileService`, `seccompProfileService`, `nodeSbomGeneration`: `disable` |
| **Posture only** | Trivy Operator owns CVEs | the line above, plus `vulnerabilityScan: disable` |

The no-node-agent profile was installed live on chart 1.40.4: Ready in 87 s, five pods (kubescape, kubevuln, operator, storage, prometheus-exporter); chart 1.42.0 renders the same five Deployments. Without node-agent the node-level CIS controls stay skipped (`missing: hostdata…`) and `kubescape_vulnerabilities_relevant_*` stays 0.

---

## Install with Flux

`$PLATFORM_SKILLS_HOME/examples/kubescape-operator/flux/` (namespace, HelmRepository, HelmRelease; "Where the example files come from" in `skills/kubescape-operator/SKILL.md` explains `$PLATFORM_SKILLS_HOME/`). Points that matter:

- `version: "1.42.0"` exactly. The Helm index has no pre-release flag: it serves 1.40.5, which GitHub marks a pre-release, next to the stable 1.40.4, 1.41.0 and 1.42.0, so a range such as `1.40.x` installs it: a range cannot tell a pre-release published this way from a stable version.
- **`kubescape.image.tag: v4.0.21`.** It keeps the in-cluster scanner on the CLI release CI uses (`https://github.com/nitinjain999/platform-skills/blob/v2.0.1/examples/kubescape/workflows/kubescape.yml`; Renovate moves both in one PR), so the cluster and the PR gate report the same findings. Chart 1.42.0 bundles scanner v4.0.20, which produces results without the override. That was not so on chart 1.40.4: it bundled v4.0.13, whose `all` framework scans fail with `framework 'C-0042' not found` (fixed in v4.0.14, kubescape#3768), and every scheduled and on-demand operator scan uses `all`, so the install was green and produced no results (reproduced with the v4.0.13 CLI; fixed live by the override). The tag and the chart version constrain each other, so change them in one PR:
  - **Never below the chart's bundled tag.** An older scanner can lack what the chart relies on: v4.0.17 and older do not check the service-account tokens chart 1.42.0 sets up (`global.apiAuth`).
  - **v4.0.19 or later only with chart 1.42.0 or later.** From v4.0.19 the scanner exits at start-up (`API auth initialization error`: `POD_NAMESPACE must be set for API auth`) unless the chart sets `POD_NAMESPACE` for it and binds it to `system:auth-delegator`. Chart 1.42.0 is the first that does (rendered; scanner source `httphandler/main.go` at v4.0.21). v4.0.18 is a tag without a release.
- **On by default since chart 1.42.0:** ingress NetworkPolicies for the components and service-account authentication on their in-cluster APIs (Capabilities). For on-demand scans this means CLI v4.0.19 or later (Posture results).
- `clusterName`: shown in every report and metric; the default `cluster` makes clusters indistinguishable.
- `excludeNamespaces`: overriding replaces the chart default, so keep `kubescape,kube-system,kube-public,kube-node-lease,kubeconfig,gmp-system,gmp-public` and append (`flux-system`).
- `install.crds`/`upgrade.crds: CreateReplace`: the chart ships `SecurityException`, `ClusterSecurityException`, `Rules`, `OperatorCommand`, `RuntimeRuleAlertBinding` CRDs.
- `timeout: 10m`: the first install pulls about eight images and waits for the storage APIService.

Copy the folder into your GitOps repository (below, `clusters/production/kubescape-operator`), adjust the values above, and apply your copy:

```bash
kubectl apply -k clusters/production/kubescape-operator
kubectl -n kubescape wait helmrelease/kubescape --for=condition=Ready --timeout=10m
kubectl -n kubescape get pods
kubectl get apiservice v1beta1.spdx.softwarecomposition.kubescape.io   # Available=True
```

Argo CD: the same values in an `Application` with `helm.valuesObject`; set `ServerSideApply=true` for the CRDs.

- **Blast radius:** read-only cluster access for scanning (with `remediation` off); with the chart default `global.enableClusterWideSecretAccess: true` that includes reading every Secret in the cluster, so the example sets it to `false`; a privileged DaemonSet on every node when node-agent is on; a fail-open admission webhook; up to about 5 GiB for kubevuln during scans. Since chart 1.42.0 also: `system:auth-delegator` for the scanner, kubevuln and operator service accounts (they create TokenReviews and SubjectAccessReviews), and ingress NetworkPolicies in the `kubescape` namespace.
- **If node-agent cannot become Ready**, Helm's wait fails and Flux's install remediation uninstalls the whole release, posture scanning included. Run the preflight first.

### Upgrade and rollback

- Upgrade in a PR: bump `version`, read the chart's release notes for default changes, check the bundled scanner tag (`helm show values kubescape/kubescape-operator --version <v> | yq '.kubescape.image.tag'`) and keep the override at or above it. Before moving the scanner tag ahead of the bundled one, read the scanner's release notes for what it needs from the chart.
- From chart 1.41.0 or older to 1.42.0, expect: ingress NetworkPolicies in `kubescape` and authenticated in-cluster APIs (both on by default); on-demand scans only from CLI v4.0.19 or later; 34 default runtime rules instead of 28, of which the default binding covers fewer than before (Runtime detection).
- Pause: `flux suspend helmrelease kubescape -n kubescape` (stops reconciling, keeps everything running).
- Roll back: `git revert` the bump, then `flux resume helmrelease kubescape -n kubescape`; `upgrade.remediation.remediateLastFailure: true` already rolls back a failed upgrade. Revert the chart version and the scanner tag in the same commit: scanner v4.0.19 or later does not start on chart 1.41.0 or older.
- Remove: `kubectl delete -k clusters/production/kubescape-operator` (your copy of the folder). This also deletes the `kubescape` namespace and every namespaced resource in it, including custom `Rules` there. `SecurityException`s in application namespaces, and cluster-scoped `ClusterSecurityException`s and `RuntimeRuleAlertBinding`s, survive while their CRDs stay. Export what you want to keep first: `kubectl get rules -n kubescape -o yaml > kubescape-rules.yaml; kubectl get se -A -o yaml > security-exceptions.yaml; kubectl get cse,runtimerulealertbindings -o yaml > cluster-scoped.yaml`.

---

## Posture results

```bash
kubescape operator scan configurations                       # on demand; CLI v4.0.19 or later with chart 1.42.0
kubectl get workloadconfigurationscansummaries -A            # one per workload
kubectl get configurationscansummaries                       # one per namespace
kubectl -n payments get workloadconfigurationscansummaries deployment-payments-api -o jsonpath='{.spec.severities}'
```

How the CLI asks: from v4.0.19 it creates one `OperatorCommand` (`kubescape.io/v1alpha1`) per request in the `kubescape` namespace and waits up to 10 minutes for the operator to complete it, so the caller needs `create` and `get` on `operatorcommands.kubescape.io` there (CLI reference at v4.0.21). CLI v4.0.17 and older port-forward to the operator and call its trigger API without a token; chart 1.42.0's operator (v0.2.209) requires one, so those CLIs can no longer start a scan (source: kubescape#4545, operator#472; not run live).

Scheduled scans: CronJob `kubescape-scheduler` (daily); with `continuousScan` the operator also re-scans a workload when it changes.

The operator scans **all frameworks**, so it reports more than an NSA scan. Measured on the example: `payments-api` scores 100 on NSA with the CLI, while the operator reports `{"critical":0,"high":2,"medium":2,"low":1}`; the two High are C-0237 "Check if signature exists" (unsigned image → `/platform-security:supply-chain`) and C-0211 (CIS 5.6.3). The insecure copy reports 12 High.

Failed controls for one workload:

```bash
kubectl -n payments get workloadconfigurationscansummaries deployment-payments-legacy -o json \
  | jq -r '.spec.controls | to_entries[] | select(.value.status.status=="failed")
           | "\(.value.severity.severity // .value.severity)\t\(.key)"' | sort
```

---

## Vulnerabilities and relevancy

```bash
kubescape operator scan vulnerabilities --include-namespaces payments
kubectl get vulnerabilitymanifestsummaries -A
kubectl -n payments get vulnerabilitymanifestsummaries deployment-payments-api-payments-api -o jsonpath='{.spec.severities}'
# {"critical":{"all":16},"high":{"all":75},…}   (measured, podinfo:6.15.0)
```

Summaries are named `<kind>-<workload>-<container>`. Each severity has `all` and, with relevancy, `relevant`: CVEs in packages the container actually loaded during its learning period. Relevancy is what makes in-cluster CVE counts actionable; it needs the node-agent. Without it, every CVE in every layer counts.

Private registries: kubevuln pulls images itself when `nodeSbomGeneration` is off. It can use workloads' `imagePullSecrets` only with `global.enableClusterWideSecretAccess: true` (cluster-wide Secret reads), which the example turns off. Prefer `imageScanning.privateRegistries.credentials` (`registry`, `username`, `password`), scoped to the registries you name, from a SOPS- or ESO-managed source rather than plain Git (`/platform-security:secrets`). With node-agent's `nodeSbomGeneration` on, SBOMs come from the node and no registry pull is needed.

Trivy Operator instead: `/platform-security:trivy k8s`. Pick one; both scanning every image is twice the registry traffic for the same answer.

---

## Runtime detection

Source-verified (node-agent could not run on the test cluster).

Enable: `capabilities.runtimeDetection: enable` and `alertCRD.installDefault: true`. That installs:

- `Rules/default-rules` in `kubescape`: 34 rules on chart 1.42.0 (28 up to 1.41.0), generated from kubescape/rulelibrary. R0001–R0011 and R0040 (anomalies against the learned profile: unexpected process, file access, syscalls, capabilities, DNS, service-account token, Kubernetes API use, `/proc` environment reads, eBPF program load, sensitive files, egress, process arguments), R1000–R1030 (signatures: execution from `/dev/shm`, drifted binary, kernel module load, SSH, exec from mount, fileless execution, `unshare` in a container, crypto miners, symlink/hardlink over sensitive files, `LD_PRELOAD`, ptrace, io_uring), R2000–R2006 (via the admission webhook: exec and port-forward to a pod, pods sharing host namespaces, privileged pods, sensitive `hostPath` volumes, `cluster-admin` bindings, high-privilege roles). Four ship disabled: R0002, R0011, R1003, R1011.
- `RuntimeRuleAlertBinding/all-rules-all-pods` (cluster-scoped): 26 rules selected by `ruleName`, for every namespace not in `excludeNamespaces`.

**On chart 1.42.0 the default binding no longer covers what it covered on 1.41.0.**

- **Problem:** R1000 and R1015 stop alerting after the upgrade, with nothing in the logs.
- **Cause:** chart 1.42.0 regenerated the rules and renamed five of them (helm-charts#990) but left the binding's name list unchanged, and node-agent and the operator resolve a `ruleName` by exact match (`CreateRuleByName`, node-agent v0.3.310 and operator v0.2.209): a name that matches no rule binds nothing. Rendered with the example's values, the binding matches 22 of the 34 rules. Lost against 1.41.0: R1000 (was "Process executed from malicious source", now "Process Executed from /dev/shm"), R1015 (ptrace) and R1003 (ships disabled). Never in the binding: R1006, R1011, R2001 (the binding says "Port forward", the rule is named "Port forward to pod"), and the new R0040 and R2002–R2006. The chart's `main` branch still had the old list on 2026-12-12. Source-verified, not run live.
- **Evidence:** names the binding lists that no rule has (empty output means the binding is intact):

  ```bash
  kubectl get runtimerulealertbinding all-rules-all-pods -o json \
    | jq -r --argjson names "$(kubectl -n kubescape get rules.kubescape.io default-rules -o json | jq '[.spec.rules[].name]')" \
        '.spec.rules[].ruleName | select(. as $n | $names | index($n) | not)'
  ```

- **Fix:** a second binding that selects by `ruleID`, which survives renames. A pod gets the rules of every binding that selects it. Apply it after the base install is Ready (its CRD comes from the Helm release), like the `ci-runners` binding below:

  ```yaml
  apiVersion: kubescape.io/v1
  kind: RuntimeRuleAlertBinding
  metadata:
    name: renamed-default-rules        # cluster-scoped
  spec:
    namespaceSelector:
      matchExpressions:
        - key: kubernetes.io/metadata.name
          operator: NotIn               # the same list as excludeNamespaces
          values: [kubescape, kube-system, kube-public, kube-node-lease, kubeconfig, gmp-system, gmp-public, flux-system]
    rules:
      - ruleID: R1000                   # Process Executed from /dev/shm
      - ruleID: R1015                   # Unexpected Ptrace Syscall Usage
  ```

  Add R0040, R1006 and R2001–R2006 one at a time: each is a new source of alerts.
- **Prevention:** select rules by `ruleID` or `ruleTags` in your own bindings, never by name, and run the check above after every chart upgrade.
- **Rollback:** `kubectl delete runtimerulealertbinding renamed-default-rules`; delete it for good once a chart release fixes the names.

**A binding cannot reach an excluded namespace.** The chart passes `excludeNamespaces` (or `includeNamespaces`) to node-agent itself, and node-agent never traces pods there (`Config.SkipNamespace`, checked at v0.3.219 and v0.3.310), so a binding for `kube-system` with the default values never fires. Covering such a namespace means removing it from `excludeNamespaces`, which also adds it to posture and CVE scans and to the default all-rules binding.

To narrow detection for a noisy namespace instead (CI runners: every build starts new processes, so anomaly rules fire constantly), use the opt-in `$PLATFORM_SKILLS_HOME/examples/kubescape-operator/ci-runners/`. Copy it into your GitOps repository (below, `clusters/production/kubescape-ci-runners`) and, in the copy's `release/kustomization.yaml`, change `resources` from `../../flux` to your copy of the install (here `../../kubescape-operator`). Then roll it out in this order (the binding selects rules by `ruleID` and `ruleTags`):

1. **Step 1, after the base install is Ready:** `clusters/production/kubescape-ci-runners` applies a binding with signature rules only (`ruleTags: [malicious]`, R1002, R1006). Its CRD comes from the Helm release, so on a fresh cluster this fails harmlessly (`ensure CRDs are installed first`); with Flux, give its Kustomization `dependsOn` on the one that installs the operator.
2. **Step 2:** switch the operator's Kustomization from `clusters/production/kubescape-operator` to `clusters/production/kubescape-ci-runners/release` (the base plus a `postRenderers` patch appending `ci-runners` to the `NotIn` list of `all-rules-all-pods`).

Never put the patch in the base install: a fresh install would then remove the namespace from the default binding before any replacement exists. Measured through Flux on a fresh cluster (chart 1.40.4): base → default binding covers `ci-runners`; step 1 → both bindings; step 2 → default binding excludes it and the signature binding remains. On chart 1.42.0 the patch was re-checked against the rendered binding with `kubectl kustomize`. The patch assumes `includeNamespaces` is empty (the default binding then selects with `NotIn`) and `namespaceFilters.enabled: false` (the 1.42.0 default; when it is on, the binding's selector is empty and the patch fails with `doc is missing path`). Roll back in reverse: step 2 first.

### Learning period

Anomaly rules compare behaviour with a per-container profile (`containerprofiles`, `spdx.softwarecomposition.kubescape.io/v1beta1`). `nodeAgent.config.maxLearningPeriod` (default `24h`) sets how long a profile learns.

```bash
kubectl get containerprofiles -n payments \
  -o custom-columns='NAME:.metadata.name,STATUS:.metadata.annotations.kubescape\.io/status,COMPLETION:.metadata.annotations.kubescape\.io/completion'
```

| `kubescape.io/status` | Meaning |
|---|---|
| `initializing` | Profile created |
| `ready` | **Learning** (the constant is literally `Learning = "ready"`) |
| `completed` | Learning finished; anomaly rules active |
| `too-large` | Profile exceeded the size limit; anomaly rules cannot use it |

`kubescape.io/completion: partial` means the container started before the node-agent watched it; restart the workload after installing to get `complete`. Signature rules (R1xxx) and R2xxx do not need a completed profile.

`kubectl get applicationprofiles` and `networkneighborhoods`, which the docs still show, no longer exist: storage deletes them as deprecated (`pkg/registry/file/cleanup.go`, checked at v0.0.331 and v0.0.382).

### Where alerts go

| Exporter | Value |
|---|---|
| node-agent logs (default) | `nodeAgent.config.stdoutExporter: true` → `kubectl -n kubescape logs ds/node-agent` |
| Alertmanager | `nodeAgent.config.alertManagerExporterUrls: ["alertmanager-operated.monitoring:9093"]` |
| Syslog | `nodeAgent.config.syslogExporterURL: "syslog.logging:514"` |
| HTTP | `nodeAgent.config.httpExporterConfig.url` (+ `maxAlertsPerMinute`). The chart (1.40.4 through 1.42.0) renders it into node-agent's config only when the synchronizer runs, which needs backend submission (`server` plus `account`/`accessKey`). Without a backend the URL is ignored; use Alertmanager, syslog or stdout |

Roll out on one node pool first (`nodeAgent.nodeSelector` or the chart's multiple-DaemonSet options), watch alert volume for a learning period, then widen. Test with something a learned profile never saw, after `completed`: `kubectl -n payments exec deploy/payments-api -- ls /` triggers R2000 at once and R0001 against the profile.

Falco instead or as well: `/platform-security:runtime-security`. Both on the same nodes means two privileged eBPF agents for overlapping detections; pick one per node pool.

---

## NetworkPolicy generation

Source-verified. Needs `networkPolicyService` (node-agent). Storage computes a policy per workload from its container profiles' observed traffic, named `<lower(kind)>-<workload-name>` and merged across the workload's containers; nothing is applied automatically.

```bash
kubectl -n payments get generatednetworkpolicies
kubectl -n payments get generatednetworkpolicies deployment-payments-api -o yaml > /tmp/gnp.yaml
yq '.spec' /tmp/gnp.yaml > k8s/payments/networkpolicy-payments-api.yaml     # spec is a NetworkPolicy
yq '.policyRef' /tmp/gnp.yaml                                                # IP → DNS name / known server
```

Before committing:
- Wait at least one full traffic cycle (daily batch jobs, weekly reports): a policy learned in an hour blocks what happens once a day.
- Use `policyRef` (`originalIP` → `dns`, `server`) only to identify each destination, then express it in terms a NetworkPolicy accepts: in-cluster peers as `podSelector`/`namespaceSelector`, external ones as a reviewed `ipBlock` CIDR. Standard NetworkPolicy has no hostname peers, so a DNS name in the policy is rejected by the API; FQDN egress needs a CNI-specific resource (for example Cilium `toFQDNs`, Calico DNS policy).
- Start with the selected workload only: its policy (`podSelector` for that workload, `policyTypes: [Ingress, Egress]`) isolates just those pods. Add a namespace-wide default-deny in a later PR, once every workload in the namespace has a reviewed allow policy and its traffic has been validated; added first, it cuts traffic for every other pod in the namespace.
- Apply through GitOps, one namespace at a time; rollback is reverting the commit.

---

## Exceptions in the cluster

`capabilities.riskAcceptance: enable`, then `SecurityException` (namespaced, short name `se`) or `ClusterSecurityException` (`cse`, adds `namespaceSelector`), `kubescape.io/v1beta1`. Template: `$PLATFORM_SKILLS_HOME/examples/kubescape-operator/security-exception.yaml`.

```yaml
spec:
  reason: "…"                      # free text; required by this repository's convention
  author: platform-team@example.com
  expiresAt: "2026-12-31T23:59:59Z" # RFC 3339, checked at scan time
  match:
    resources: [{kind: Deployment, name: payments-api}]   # or objectSelector / namespaceSelector (cse)
  posture:
    - controlID: C-0237
      action: ignore                # ignore suppresses; alert_only keeps reporting
  # vulnerabilities: [...]          # CVE exceptions, handled by kubevuln
```

Measured: applying it moved C-0237 on `payments-api` to `passed (w/exceptions)` within 40 s (the operator re-scans on exception changes), the workload's High count fell from 2 to 1, and a CLI cluster scan (`kubescape scan control C-0237 --include-namespaces payments`) honoured it with no flag. A file exception (`--exceptions`) wins over an in-cluster one for the same control and resource. List what is accepted: `kubectl get se -A; kubectl get cse`.

---

## Metrics

`capabilities.prometheusExporter: enable` → Service `prometheus-exporter:8080/metrics`. Measured families: `kubescape_controls_total_{cluster,namespace}_{critical,high,medium,low,unknown}` and `kubescape_vulnerabilities_{total,relevant}_{cluster,namespace}_{critical,high,medium,low,negligible,unknown}`; namespace series carry a `namespace` label; workload series need `prometheusExporter.enableWorkloadMetrics: true`.

Scraping: `prometheusExporter.serviceMonitor.enabled: true` with the Prometheus Operator (kube-prometheus-stack needs `serviceMonitorSelectorNilUsesHelmValues: false` or a matching `release` label), or `configurations.prometheusAnnotations: enable` for annotation-based scraping. Chart 1.42.0's default NetworkPolicy for the exporter allows port 8080 from any source (rendered), so a Prometheus in another namespace still reaches it. node-agent has its own metrics (`nodeAgent.config.prometheusExporter: enable`, `nodeAgent.serviceMonitor.enabled: true`): `node_agent_alert_counter`, `node_agent_rule_counter`, `node_agent_exec_counter`, …

Alerts: copy `$PLATFORM_SKILLS_HOME/examples/kubescape-operator/prometheusrule.yaml` into your GitOps repository and set its `release` label to what your Prometheus `ruleSelector` matches (the rules were checked with `promtool check rules` and `promtool test rules`). `KubescapeExporterDown` (`absent(kubescape_controls_total_cluster_high)`) only says Prometheus stopped getting the exporter's metrics. It cannot detect failing scans: prometheus-exporter v0.2.27 (like v0.2.23) registers its cluster gauges at start-up, so a running exporter serves 0, or the last value, while every scan fails. The scanner reports failures only in its logs; alert there, for example with Loki (adjust the stream labels to your log pipeline; the scanner pods carry `app: kubescape`):

```logql
sum(count_over_time({namespace="kubescape", app="kubescape"} |= "scanning failed" [1h])) > 0
```

Without relevancy, alert on `total` CVEs; the example's fallback alert does that only while the `relevant` series report nothing.

---

## Troubleshooting

### node-agent CrashLoopBackOff: "no container runtime can be monitored with fanotify"
- **Evidence:** `kubectl -n kubescape logs ds/node-agent --previous | grep fanotify`; the message lists the runc paths it tried.
- **Cause A — runc elsewhere:** `kubectl debug node/<node> … -- find /host -name runc -type f` (a debug pod as in Preflight: ask first, delete it after). Fix: `global.overrideRuntimePath: <path>`.
- **Cause B — kernel without fanotify permission events:** the preflight grep shows `# CONFIG_FANOTIFY_ACCESS_PERMISSIONS is not set` (Docker Desktop 7.0.14-linuxkit, measured; runc was at the standard `/usr/bin/runc`). No value fixes it: use the no-node-agent profile on those nodes, or a node image built with the option.

### Install green, no scan results
- **Evidence:** `kubectl -n kubescape logs deploy/kubescape | grep 'scanning failed'` → `framework 'C-0042' not found`; `kubectl get workloadconfigurationscansummaries -A` is empty.
- **Cause:** a scanner older than v4.0.14: the one chart 1.40.4 bundles (v4.0.13), or a `kubescape.image.tag` override left behind on an old tag. Check with `kubectl -n kubescape get deploy kubescape -o jsonpath='{.spec.template.spec.containers[0].image}'`.
- **Fix:** set `kubescape.image.tag` at or above the chart's bundled tag (chart 1.40.5 bundles v4.0.14, 1.41.0 v4.0.17, 1.42.0 v4.0.20; the example pins v4.0.21 on 1.42.0). Verify: `kubescape operator scan configurations`, then summaries appear (about 30 s on the test cluster, measured on chart 1.40.4 with scanner v4.0.16).
- **Prevention:** a log alert on `scanning failed` from the scanner (Metrics). Metrics will not show it: the exporter keeps serving 0 or stale values. The published example is checked the same way: a tag below the chart's bundled one fails.

### Scanner CrashLoopBackOff: "API auth initialization error"
- **Evidence:** `kubectl -n kubescape logs deploy/kubescape --previous | grep 'API auth'` → `API auth initialization error` … `POD_NAMESPACE must be set for API auth`.
- **Cause:** scanner v4.0.19 or later on chart 1.41.0 or older: the image tag moved ahead of the chart (a scanner bump merged without the chart bump, or a chart rollback that kept the tag). Those charts do not set `POD_NAMESPACE` for the scanner. From the scanner source at v4.0.21 and the rendered charts; not run live.
- **Fix:** chart 1.42.0 or later, or the scanner tag back to the chart's bundled one. Verify: `kubectl -n kubescape rollout status deploy/kubescape`.
- **Prevention:** change the chart version and the scanner tag in one PR; the validator fails v4.0.19 or later on a chart older than 1.42.0.
- **Rollback:** `git revert` the commit that moved the tag; with Flux, `upgrade.remediation.remediateLastFailure: true` rolls the release back when the upgrade times out.

### `kubescape operator scan` is refused after the upgrade to chart 1.42.0
- **Evidence:** `kubescape version` shows v4.0.17 or older.
- **Cause:** those CLIs port-forward to the operator and call its trigger API without a token; chart 1.42.0's operator requires one (`global.apiAuth.enabled`, on by default). From source (kubescape#4545, operator#472); not run live.
- **Fix:** CLI v4.0.19 or later, and `create` and `get` on `operatorcommands.kubescape.io` in `kubescape` for whoever runs it (Posture results). Do not turn `global.apiAuth` off to keep an old CLI working: that reopens the trigger API to every pod that can reach it.

### A runtime rule never fires on chart 1.42.0
- **Evidence:** the rule's ID is missing from the bound set (the `jq` check in Runtime detection). R1000 and R1015 are the enabled rules the default binding lost.
- **Fix:** bind the rule by `ruleID` in a binding of your own (Runtime detection).

### HelmRelease uninstalled itself
- **Evidence:** `kubectl -n kubescape get helmrelease kubescape -o jsonpath='{.status.conditions}'` → `InstallFailed … timeout waiting for: [DaemonSet/kubescape/node-agent status: 'InProgress']`, `Remediated=True UninstallSucceeded`.
- **Cause:** node-agent never Ready (see the first entry) → Helm wait timeout → Flux remediation.
- **Fix:** resolve node-agent or switch profile; deleting the HelmRelease while a retry is installing waits for that retry (up to `timeout`), so wait for it rather than removing finalizers.

### Storage APIService not Available
- **Evidence:** `kubectl get apiservice v1beta1.spdx.softwarecomposition.kubescape.io`; storage readiness probe failures in events.
- **Fix:** usually transient during the first minutes; check storage memory (limit 1500Mi) and its PVC when `persistence` is enabled.

### Container profiles stay `partial`
- **Cause:** pods started before node-agent.
- **Fix:** `kubectl rollout restart deploy/<name>` once after install.

### kubevuln OOMKilled
- **Cause:** very large images; limit 5000Mi.
- **Fix:** raise `kubevuln.resources.limits.memory`, or exclude build-tool images.

### No metrics in Prometheus
- **Evidence:** `kubectl -n kubescape port-forward svc/prometheus-exporter 18080:8080` then `curl localhost:18080/metrics | grep kubescape_controls_total_cluster`.
- **Fix:** series absent → exporter pod or ServiceMonitor selection (`release` label); series present but never changing after changes in the cluster → check the scanner logs for `scanning failed` (see above).

---

## Where the official docs and the source disagree

| Docs say | Chart 1.42.0 and source say |
|---|---|
| Runtime profiles are `ApplicationProfile` (`kubectl get applicationprofiles`) | `containerprofiles`; `applicationprofiles` is deleted by storage (v0.0.382, as in v0.0.331) |
| NetworkPolicies come from `NetworkNeighborhood` | computed from `containerprofiles`; `networkneighborhoods` is deleted |
| Status `completed` means ready | `ready` means *learning*; `completed` means learned |
| Install with the chart defaults | chart 1.42.0: the default rule binding still lists three rules under names they no longer have, so R1000 and R1015 are not bound (Runtime detection). Chart 1.40.4: the bundled scanner v4.0.13 cannot run `all` scans (fixed in scanner v4.0.14, which chart 1.40.5 bundles) |

---

## Cross-references

- `references/kubescape.md` — CLI scans, frameworks, exceptions file, PR gate, VAP
- `references/runtime-security.md` — Falco
- `references/trivy.md` — Trivy Operator
- `https://github.com/nitinjain999/platform-skills/blob/v2.0.1/references/fluxcd-helmrelease.md` — HelmRelease remediation and drift
- `https://github.com/nitinjain999/platform-skills/blob/v2.0.1/references/observability.md` — Prometheus and Grafana
- `references/supply-chain.md` — image signing (C-0237)
