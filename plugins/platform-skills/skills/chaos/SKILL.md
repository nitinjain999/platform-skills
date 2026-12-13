---
name: chaos
description: "Design, run and debug chaos experiments on Kubernetes with Litmus Chaos or Chaos Mesh. Use when asked to inject a pod, network, CPU or node fault, test resilience, plan a GameDay, schedule recurring experiments or fix a stuck ChaosEngine. Not for a real outage: use incident-response for that."
argument-hint: "[install|experiment|schedule|gameday|debug|report] [description or file path]"
title: "Chaos Engineering Command"
sidebar_label: "chaos"
custom_edit_url: null
---

Design, run, and debug Chaos Engineering experiments on Kubernetes.

When this skill loads from a plain-language request instead of the typed command, treat that request as the input: pick the mode it implies and ask only for what it leaves out. However the skill was started, ask before each step that commits, pushes, posts to a pull request or issue, deletes something, or changes a cluster, a host, a cloud account or agent settings.

---

## Interactive Wizard (fires when no arguments are provided)

When invoked with no arguments, ask before proceeding:

**Q1 — Mode?**
```
What do you need?
  1. install    — install Litmus Chaos or Chaos Mesh via Helm
  2. experiment — design a fault injection experiment
  3. schedule   — wrap an experiment in a recurring schedule
  4. gameday    — run a structured GameDay experiment
  5. debug      — diagnose a failed or stuck experiment
  6. report     — summarize results after an experiment completes

Enter 1–6 or mode name:
```

After collecting the mode, ask one follow-up:
- **install**: `Which tool? Litmus Chaos (recommended default) or Chaos Mesh (network/IO faults)?`
- **experiment**: `Describe the workload to target — name, namespace, fault type (pod-delete / network-loss / cpu-stress / node-drain):`
- **schedule**: `Provide the experiment YAML or describe the experiment to wrap in a schedule:`
- **gameday**: `State the steady-state hypothesis — what metric or probe proves the system is healthy?`
- **debug**: `Describe the symptom or paste the ChaosEngine/ChaosResult status:`
- **report**: `Paste the ChaosResult output or describe the experiment that ran:`

Then proceed into the relevant mode below.

---

## Where the scripts come from

Steps that copy or run a script from the platform-skills repository use `$PLATFORM_SKILLS_HOME`. Set it once, before the first such step:

- If `${CLAUDE_PLUGIN_ROOT}/examples` exists (the full plugin from the platform-skills marketplace), use `${CLAUDE_PLUGIN_ROOT}`.
- Otherwise, if this skill's own directory holds an `examples/` folder (an Agent Skills install rendered by `scripts/render-skills.sh`), use this skill's directory.
- Otherwise (a plugin-directory edition, which ships no scripts), ask the user for the path of their local clone of https://github.com/nitinjain999/platform-skills, checked out at the tag for this plugin's version, and use that. If they have no clone, stop and ask them to make one. Never download a script yourself.

## Mode: install

Install Litmus Chaos or Chaos Mesh via Helm. Both installs change the cluster: show the command and the current context (`kubectl config current-context`), and run it only after the user says yes.

Steps:
1. Choose the tool:
   - **Litmus Chaos**: CNCF incubating, ChaosCenter UI, broad experiment library → recommended default
   - **Chaos Mesh**: CNCF incubating, fine-grained NetworkChaos, IOChaos → choose for network partitions or I/O faults

2. Install Litmus Chaos with the Helm chart from the [Litmus installation guide](https://docs.litmuschaos.io/docs/getting-started/installation): chart `litmus` pinned to version 3.9.0, release `chaos`, namespace `litmus` (created if missing), values from `$PLATFORM_SKILLS_HOME/examples/chaos/litmus-install-values.yaml`.

[//]: # (full-plugin-only)

   ```bash
   helm repo add litmuschaos https://litmuschaos.github.io/litmus-helm/
   helm repo update
   helm upgrade --install chaos litmuschaos/litmus \
     --namespace litmus \
     --create-namespace \
     --version 3.9.0 \
     -f "$PLATFORM_SKILLS_HOME/examples/chaos/litmus-install-values.yaml"
   ```

[//]: # (/full-plugin-only)

3. Install Chaos Mesh with the Helm chart from its [installation guide](https://chaos-mesh.org/docs/production-installation-using-helm/): chart `chaos-mesh` pinned to version 2.8.9, release `chaos-mesh`, namespace `chaos-mesh` (created if missing), values from `$PLATFORM_SKILLS_HOME/examples/chaos/chaos-mesh-install-values.yaml`.

[//]: # (full-plugin-only)

   ```bash
   helm repo add chaos-mesh https://charts.chaos-mesh.org
   helm repo update
   helm upgrade --install chaos-mesh chaos-mesh/chaos-mesh \
     --namespace chaos-mesh \
     --create-namespace \
     --version 2.8.9 \
     -f "$PLATFORM_SKILLS_HOME/examples/chaos/chaos-mesh-install-values.yaml"
   ```

[//]: # (/full-plugin-only)

   Before upgrading an existing release, read the [2.8.9 upgrade notes](https://github.com/chaos-mesh/chaos-mesh/releases/tag/v2.8.9): the CRDs are applied before `helm upgrade`, and the notes say where the images now come from, which matters on a cluster that pulls only from approved image sources.

[//]: # (full-plugin-only)
   From chart 2.8.9 the images are pulled from `cr.chaos-mesh.dev` by default. Where only GitHub Container Registry is allowed, set the chart value `images.registry` to `ghcr.io`.
[//]: # (/full-plugin-only)

4. Verify:
   ```bash
   # Litmus
   kubectl get pods -n litmus
   # Chaos Mesh
   kubectl get pods -n chaos-mesh
   ```
   Expected: all pods Running

## Mode: experiment

Generate a fault experiment from a description.

Steps:
1. Identify: tool (Litmus/Mesh), fault class (pod/network/stress/node), target workload name and namespace
2. **Require steady-state hypothesis** before generating the experiment:
   - HTTP probe: URL + expected response code
   - Prometheus probe: PromQL query that returns 1 (healthy) or 0 (degraded)
3. Generate the experiment CRD with:
   - Namespace-scoped label selector
   - `duration` or `TOTAL_CHAOS_DURATION` set (default 60s)
   - Probe section referencing the steady-state hypothesis
   - `PODS_AFFECTED_PERC: "50"` for initial runs (safe); increase to 100% for full resilience test
4. Output: experiment YAML + `kubectl apply` command + expected ChaosResult verdict

See `examples/chaos/pod-delete-experiment.yaml` and `examples/chaos/network-loss-experiment.yaml` for complete examples.

## Mode: schedule

Wrap an experiment in a recurring schedule.

Steps:
1. **Litmus ChaosSchedule:**
   ```yaml
   apiVersion: litmuschaos.io/v1alpha1
   kind: ChaosSchedule
   metadata:
     name: pod-delete-weekly
     namespace: my-namespace
   spec:
     schedule:
       repeat:
         properties:
           minChaosInterval: "168h"
     engineTemplateSpec:
       appinfo:
         appns: my-namespace
         applabel: "app=my-service"
         appkind: deployment
       chaosServiceAccount: litmus-admin
       experiments:
       - name: pod-delete
         spec:
           components:
             env:
             - name: TOTAL_CHAOS_DURATION
               value: "60"
   ```

2. **Chaos Mesh Schedule:**
   ```yaml
   apiVersion: chaos-mesh.org/v1alpha1
   kind: Schedule
   metadata:
     name: network-loss-weekly
     namespace: my-namespace
   spec:
     schedule: "0 2 * * 1"
     type: NetworkChaos
     historyLimit: 5
     concurrencyPolicy: Forbid
     networkChaos:
       action: loss
       mode: all
       selector:
         namespaces: [my-namespace]
         labelSelectors:
           app: my-service
       loss:
         loss: "20"
       duration: 60s
   ```

3. Recommend staging only — never schedule experiments in production without a change window

## Mode: gameday

Run a structured GameDay experiment.

Steps:
1. **Define steady-state hypothesis:**
   - What metric or probe proves the system is healthy?
   - What is the acceptable degradation threshold?

2. **Scope the blast radius:**
   - Namespace: `<namespace>`
   - Label selector: `app=<service-name>`
   - Max affected pods: 50% for first run

3. **Inject the fault** (reference experiment from `experiment` mode output), only after the person running the GameDay confirms the cluster, the namespace and the time window

4. **Observe:**
   - Watch probe results in ChaosResult
   - Check Prometheus/Grafana for error rate, latency, saturation
   - Note time-to-detect if an alert fired

5. **Record the verdict:**
   - PASS: steady-state probe held throughout, service recovered within SLO
   - FAIL: probe failed, alert did not fire within expected window, or recovery exceeded SLO
   - If the fault causes real user impact, stop the experiment (see Stopping a running experiment below) and run it as an incident with `/platform-skills:incident-response start`

6. **Output DORA impact summary:**
   - Change failure rate delta: did this fault class cause failures in past deploys?
   - MTTR observed: time from fault injection to steady-state restoration
   - Recommendation: improve circuit breaker / HPA config / replica count / PDB

## Stopping a running experiment

Every experiment ends by itself when its duration expires. To end one early, show the command and let the person running the experiment run it, or run it after a yes. Each command changes the cluster.

```bash
# Litmus: .spec.engineState takes active or stop. Patching it with stop aborts ongoing experiments
kubectl patch chaosengine pod-delete-engine -n my-namespace \
  --type merge -p '{"spec":{"engineState":"stop"}}'

# Chaos Mesh, pause: Chaos Mesh starts recovering the injected fault.
# Time spent paused still counts toward the experiment's duration
kubectl annotate networkchaos network-loss-20pct -n my-namespace \
  experiment.chaos-mesh.org/pause=true

# Chaos Mesh, resume: remove the pause annotation
kubectl annotate networkchaos network-loss-20pct -n my-namespace \
  experiment.chaos-mesh.org/pause-

# Chaos Mesh, end: deleting the experiment recovers the injected fault immediately
kubectl delete networkchaos network-loss-20pct -n my-namespace
```

Then confirm the fault is gone: the steady-state probe passes again, and `kubectl get pods -n my-namespace` shows the target pods Running. If a Chaos Mesh delete is blocked because a fault cannot be restored, follow the forced clean-up method that [Run a Chaos Experiment](https://chaos-mesh.org/docs/run-a-chaos-experiment/) points to.

Sources: Litmus [engine state](https://litmuschaos.github.io/litmus/experiments/concepts/chaos-resources/chaos-engine/engine-state/), Chaos Mesh 2.8 [Run a Chaos Experiment](https://chaos-mesh.org/docs/run-a-chaos-experiment/).

## Mode: debug

If you need deeper context on troubleshooting, load `references/chaos.md`.

Diagnose a failed or stuck experiment.

Checklist:
1. **Is the controller running?**
   ```bash
   kubectl get pods -n litmus          # Litmus
   kubectl get pods -n chaos-mesh      # Chaos Mesh
   ```

2. **Is the ChaosEngine/fault stuck?**
   ```bash
   kubectl describe chaosengine <name> -n <namespace>   # Litmus
   kubectl describe podchaos <name> -n <namespace>       # Chaos Mesh
   ```

3. **Check the ChaosResult (Litmus only):**
   ```bash
   kubectl get chaosresult -n <namespace>
   kubectl describe chaosresult <engine-name>-<experiment-name> -n <namespace>
   ```
   Look for `status.experimentStatus.verdict` and probe failure messages.

4. **Common causes:**

   | Symptom | Cause | Fix |
   |---|---|---|
   | Stuck `Initialized` | Missing RBAC | `kubectl get clusterrolebinding -l app.kubernetes.io/component=operator` |
   | No pods targeted | Label selector wrong | `kubectl get pods -n <ns> -l <selector>` |
   | Probe failing | Wrong URL or PromQL | Test probe URL with `curl` from inside the namespace |
   | Experiment won't end | Missing duration | Add `duration: 60s` (Chaos Mesh) or `TOTAL_CHAOS_DURATION` (Litmus) |
   | Controller crashlooping | Version mismatch | Re-install matching chart version |

## Mode: report

Summarize experiment results after completion.

Steps:
1. Collect ChaosResult:
   ```bash
   kubectl get chaosresult -n <namespace> -o yaml
   ```

2. Report:
   - **Fault injected**: type, duration, affected pods
   - **Steady-state probe**: pass/fail timeline (from ChaosResult probe status)
   - **Recovery time**: time from fault injection (`status.experimentStatus.passedRuns`) to probe passing again
   - **Verdict**: PASS / FAIL with reason

3. DORA impact:
   - Was error rate SLO breached? → contributes to change failure rate
   - Recovery time → MTTR observation
   - Feed into DORA `benchmark` mode: `/platform-skills:dora benchmark`

## Corner cases

| What you see | Why | How to check | What to do |
|---|---|---|---|
| After the Litmus install there is no `chaosengine` resource | Chart `litmus` 3.9.0 renders ChaosCenter only, with no CRD. The CRDs and the operator are in the `litmus-core` chart | `kubectl get crd chaosengines.litmuschaos.io` | Install the `litmus-core` chart, from the same repository as `litmus`, at a pinned version, after a yes |
| The engine cannot find `pod-delete` | ChaosExperiment is namespaced, and the experiment definitions ship in the `kubernetes-chaos` chart | `kubectl get chaosexperiments -n my-namespace` | Install the `kubernetes-chaos` chart, from the same repository, in the engine's namespace, after a yes |
| Chaos Mesh injects nothing on K3s or CRI-O | The chart defaults to `chaosDaemon.runtime: docker` and `/var/run/docker.sock`; the example values file sets containerd | `helm get values chaos-mesh -n chaos-mesh` | K3s: `containerd`, `/run/k3s/containerd/containerd.sock`. CRI-O: `crio`, `/var/run/crio/crio.sock` |
| No fault although the selector matches | With `controllerManager.enableFilterNamespace=true`, namespaces without the annotation are protected | `kubectl get ns my-namespace -o jsonpath='{.metadata.annotations}'` | `kubectl annotate ns my-namespace chaos-mesh.org/inject=enabled`, after a yes |
| A Schedule fires at the wrong hour | Cron is evaluated in the controller's time zone, and the chart's `timezone` defaults to `UTC` | `helm get values chaos-mesh -n chaos-mesh --all` | Write the cron in UTC, or set `timezone` |
| An experiment is paused but the next scheduled run starts | The Schedule has its own pause annotation | `kubectl get schedule -n my-namespace` | `kubectl annotate -n my-namespace schedule network-loss-weekly experiment.chaos-mesh.org/pause=true`, after a yes |

Sources: `helm template` of the `litmus` 3.9.0, `litmus-core` and `kubernetes-chaos` charts; Chaos Mesh 2.8.9 chart values and [docs](https://chaos-mesh.org/docs/production-installation-using-helm/).

---

After completing this task, offer to log errors and learnings with `/platform-skills:self-improve log`, and run it only after the user says yes.
