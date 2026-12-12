---
name: datadog
description: "Set up and troubleshoot Datadog: Agent on Kubernetes, APM, monitors, dashboards, SLOs and LLM Observability. Use when the Agent sends no data, traces or logs are missing, a monitor shows No Data, or asked to write a datadog_monitor in Terraform, run the pup CLI or investigate a firing monitor."
argument-hint: "[setup|instrument|monitor|dashboard|slo|investigate|debug] [service or description]"
title: "Datadog Command"
sidebar_label: "datadog"
custom_edit_url: null
---

Configure, troubleshoot, or investigate incidents in Datadog.

When this skill loads from a plain-language request instead of the typed command, treat that request as the input: pick the mode it implies and ask only for what it leaves out. However the skill was started, ask before each step that commits, pushes, posts to a pull request or issue, deletes something, or changes a cluster, a host, a cloud account or agent settings.

If a step in this skill proves wrong or out of date (a removed flag, a renamed field, a broken link, a case it does not cover), say so, carry on with the corrected step, and offer once to report it. Draft an issue for `nitinjain999/platform-skills` titled `[<this skill>] <what is wrong>` with the step as written, what happened, what worked instead and the plugin version if known, and leave out every name, path, account ID, hostname and secret from the user's project. Show the draft and say that the issue is public and is posted from the user's own GitHub account. Create it with `gh issue create --repo nitinjain999/platform-skills` only after the user says yes; otherwise give them the draft and https://github.com/nitinjain999/platform-skills/issues/new/choose to file it themselves.

## Mode: setup

Deploy and configure the Datadog Agent on Kubernetes.

Steps:
1. Ask for: Kubernetes distribution (EKS/AKS/GKE), Datadog site (EU: `datadoghq.eu` / US: `datadoghq.com`), features needed (APM, logs, process monitoring)
2. Generate Helm values with: API key from an existing Secret (`datadog.apiKeyExistingSecret`, key `api-key`) that External Secrets Operator syncs from the secrets manager, never a literal key or a key typed into a shell, APM enabled, log collection enabled, cluster name set, Cluster Agent enabled with 2 replicas
3. Provide install command: `helm upgrade --install datadog datadog/datadog -f values.yaml -n datadog`
4. Provide verification commands: `kubectl exec -n datadog ds/datadog -- agent status`
5. Add Unified Service Tagging labels (`DD_ENV`, `DD_SERVICE`, `DD_VERSION`) to app Deployment

## Mode: instrument

Add APM tracing to a service.

Steps:
1. Ask for: language (Node.js / Python / Java / Go), framework (Express / Django / Spring / etc.), whether log-trace correlation is needed
2. Generate tracer initialisation code — `dd-trace` init must be the first import in Node.js; use `ddtrace-run` or `patch_all()` in Python
3. Add Unified Service Tagging env vars to the Deployment manifest
4. Add custom spans for business-critical paths (payment processing, order creation, etc.)
5. Show expected APM UI outcome: service map entry, latency/error rate populated

## Mode: monitor

Create a Datadog monitor for a service.

Steps:
1. Ask for: metric to alert on (error rate / latency / availability), thresholds, notification targets (PagerDuty / Slack)
2. Generate Terraform `datadog_monitor` resource (preferred over UI / API for IaC)
3. Set `notify_no_data: true` and `no_data_timeframe` so silent services alert
4. Include warning and critical thresholds
5. Tag with `service:`, `env:`, `team:` for routing

Output monitor query, thresholds, notification message with `@pagerduty-*` and `@slack-*` handles.

## Mode: dashboard

Create a Datadog dashboard for a service.

Steps:
1. Default to RED method: request rate, error rate %, p50/p95/p99 latency
2. Generate Terraform `datadog_dashboard` resource with `timeseries_definition` widgets
3. Use APM metrics: `trace.web.request.hits`, `trace.web.request.errors`, `trace.web.request` percentiles
4. Add template variables for `env` and `service` for reuse across environments

## Mode: slo

Define a Datadog SLO.

Steps:
1. Ask for: SLI metric (availability / latency), target (e.g. 99.9%), timeframe (7d / 30d / 90d)
2. Generate Terraform `datadog_service_level_objective` resource
3. Set both target and warning thresholds
4. Link SLO to relevant monitors for error budget burn alerts

## Mode: investigate

**Live incident investigation using the Datadog MCP server.**

Requires Datadog's MCP server in the session. In Claude, connect Datadog's own connector or plugin from the Claude directory; `references/datadog.md` → MCP Server Setup has the details. This mode gathers the evidence; severity, roles, stakeholder updates and the postmortem belong to `/platform-skills:incident-response`.

### Phase 1 — Triage (what is broken right now?)

Ask Claude to run these via the MCP server:
- List all active monitors in ALERT or WARN state for the affected service and environment
- Fetch the triggering monitor's event stream for the last 30 minutes
- Check recent deployments — list events tagged `service:<name>` over the last 2 hours

```
What monitors are currently firing for service:orders-service env:production?
Show me the event stream for the orders-service in the last 30 minutes.
Were there any deployments to orders-service in the last 2 hours?
```

### Phase 2 — Signals (logs, metrics, traces)

Correlate the three pillars through the MCP:
- Pull error logs for the affected service filtered to the incident window
- Query APM error rate and p99 latency time series
- Fetch a sample of failing traces to identify the error message and stack trace

```
Show me error logs for service:orders-service between <start> and <end>.
What is the error rate and p99 latency for orders-service over the last hour?
Find traces with errors for orders-service — show me the top error messages.
```

### Phase 3 — Root cause

Narrow down with MCP queries:
- Compare metrics before and after the incident start time
- Check downstream dependencies — are errors concentrated on one endpoint or database host?
- Query infrastructure metrics (CPU, memory, disk) for the affected hosts

```
Compare the error rate for orders-service before and after <incident-start-time>.
Which endpoints have the highest error rate on orders-service right now?
Show me CPU and memory metrics for the hosts running orders-service.
```

### Phase 4 — Resolution and follow-up

Each of these changes Datadog or posts to a channel: show the exact action and wait for a yes before each one.
- Acknowledge or resolve the triggering monitor via MCP
- Post an incident update to Slack via the MCP integration
- Create a notebook capturing the timeline, evidence, and resolution for the post-mortem

```
Resolve the monitor "orders-service high error rate" — the fix has been deployed.
Post to #incidents: "orders-service error rate returning to baseline, fix deployed at <time>."
Create a Datadog notebook summarising the orders-service incident timeline.
```

## Mode: debug

If you need deeper context on any Datadog component, load `references/datadog.md`.

Diagnose Datadog data gaps or agent issues without the MCP server.

Classify the failure:
- **Agent** — no data flowing, agent status unhealthy
- **APM** — traces missing, service not appearing in service map
- **Logs** — logs not ingested, missing trace correlation
- **Monitor** — "No Data" state, incorrect thresholds
- **Metrics** — custom metric not visible in Metrics Explorer

Evidence to collect:
```bash
# Agent health
kubectl exec -n datadog ds/datadog -- agent status

# Check APM port
kubectl exec -n datadog ds/datadog -- agent check apm

# Verify pod env vars
kubectl describe pod <app-pod> | grep -E "DD_ENV|DD_SERVICE|DD_VERSION|DD_TRACE"

# Test metric query in Metrics Explorer before using in monitor
```

Provide: symptom → root cause hypothesis → evidence command → fix → validation

Corner cases:

| What you see | Why | How to check | What to do |
|---|---|---|---|
| GKE Autopilot: the Agent is OOMKilled or cannot list pods | Autopilot's default limits are low, and the kubelet read-only port is deprecated | `kubectl -n datadog get pods`, then `kubectl -n datadog describe pod <agent-pod>` | Set `providers.gke.autopilot: true`, `datadog.kubelet.useApiServer: true` (needs Agent 7.65.0 or later and chart 3.113.0 or later) and explicit requests under `agents.containers.*.resources` |
| AKS: the Admission Controller webhook fails to reconcile | AKS needs its own selectors on the webhook | `kubectl -n datadog get pods`, then the Cluster Agent pod's logs | Set `providers.aks.enabled: true` |
| AKS: the Agent cannot connect to the kubelet | While kubelet serving certificate rotation is not enabled, the AKS kubelet certificate needs a different host and CA path | `kubectl exec -n datadog ds/datadog -- agent status` | Set `datadog.kubelet.host` from the `spec.nodeName` field and `datadog.kubelet.hostCAPath: /etc/kubernetes/certs/kubeletserver.crt`. Where `spec.nodeName` does not resolve inside pods (Windows nodes, custom DNS), use `datadog.kubelet.tlsVerify: false` instead, never both. Remove the host and CA path once rotation is enabled |
| OpenShift: Agent pods are rejected, or the kubelet check fails on TLS | OpenShift requires custom SCCs for the Agent's ServiceAccount, and kubelet certificates may not be signed by the cluster CA | `kubectl -n datadog get events` | Set `agents.podSecurity.securityContextConstraints.create: true`, the same key under `clusterAgent`, and `datadog.kubelet.tlsVerify: false`. For APM use TCP: `datadog.apm.portEnabled: true`, `datadog.apm.socketEnabled: false` |
| A monitor on a silent service never reports No Data | `notify_no_data` defaults to `false`. With `on_missing_data` at `default`, a `Count` query treats an empty evaluation as 0 and other query types keep the last known status | Read `notify_no_data`, `no_data_timeframe` and `on_missing_data` in the `datadog_monitor` resource | Set `notify_no_data = true` with `no_data_timeframe` (minutes, default 10) at least twice the monitor timeframe. `on_missing_data` is not available for Service Check, Composite or SLO monitors |
| A monitor on a sparse or CloudWatch metric skips evaluations or flaps | `require_full_window` defaults to `true`, and backfilled cloud metrics arrive late | Read `require_full_window` and `evaluation_delay` in the resource | Set `require_full_window = false` for sparse metrics, and `evaluation_delay` (seconds, metric alerts only) for AWS CloudWatch and other backfilled metrics |

Sources: Datadog [Kubernetes distributions](https://docs.datadoghq.com/containers/kubernetes/distributions/), Terraform provider 4.33.0 [`datadog_monitor`](https://github.com/DataDog/terraform-provider-datadog/blob/master/docs/resources/monitor.md).

## Mode: pup

Perform Datadog operations via the `pup` CLI — log search, metric queries, monitor management, and post-deploy gates.

Requires `pup` installed and signed in with `pup auth login` (browser OAuth; pup stores and refreshes its own tokens, so no key is handled). A CI job with no browser gets `DD_API_KEY` and `DD_APP_KEY` from the CI secret store instead. See `references/datadog.md` → pup CLI for install and sign-in.

Steps:
1. Classify the request:
   - **search** — search logs for a service/time range
   - **query** — fetch a metric time series
   - **monitors** — list, mute, unmute, or resolve a monitor. Mute, unmute and resolve change the monitor: show the exact `pup` command and run it only after the user says yes
   - **gate** — generate a post-deploy quality gate script
2. Generate the exact `pup` command with flags
3. For scripting/gate use cases, generate a bash script using the scripting pattern from `references/datadog.md` → pup CLI
4. Include jq expression to extract the value of interest from `--format json` output

## Mode: llmo

Instrument an AI application with Datadog LLM Observability, bootstrap evaluators, analyze experiments, or root-cause LLM failures.

Steps:
1. Classify the request:
   - **instrument** — add LLMObs spans to a Python or Node.js LLM application
   - **evaluate** — attach evaluation scores to spans and set up a CI quality gate
   - **rca** — root-cause a failing LLM trace using `dd-llmo-eval-trace-rca`
   - **experiment** — compare model/prompt variants using `dd-llmo-experiment-analyzer`
2. For **instrument**: ask for language (Python/Node.js) and LLM provider (OpenAI/Anthropic/Bedrock); generate `LLMObs.enable()` init and `@llm` / `llmobs.trace()` call for the main LLM call; add `DD_LLMOBS_ML_APP` and `DD_LLMOBS_AGENTLESS_ENABLED` to the Deployment env vars
3. For **evaluate**: generate `LLMObs.submit_evaluation()` calls (kwarg `span=LLMObs.export_span()`) after each LLM span; generate a pup-based CI gate querying `ml_obs.evaluations.<label>` metric
4. For **rca**: instruct user to invoke `/dd-llmo-eval-trace-rca` with the failing trace ID; provide the manual `pup apm traces get` fallback
5. For **experiment**: generate `experiment.name`, `experiment.variant`, `experiment.cohort` tag annotations; instruct user to invoke `/dd-llmo-experiment-analyzer`; provide manual pup comparison fallback
6. Always set `DD_LLMOBS_ML_APP` — spans without this tag are silently discarded

Reference: `references/llm-observability.md`
