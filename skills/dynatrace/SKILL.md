---
name: dynatrace
description: "Deploy and query Dynatrace: Operator and OneAgent on Kubernetes, custom spans, alerting, SLOs and dashboards. Use when OneAgent is not injecting into pods, a service is missing from the Service Map, an SLO shows no data, or asked to write a DynaKube, a DQL query or Dynatrace Terraform."
argument-hint: "[setup|instrument|monitor|slo|dashboard|investigate|debug] [service or description]"
title: "Dynatrace Command"
sidebar_label: "dynatrace"
custom_edit_url: null
---

Configure, troubleshoot, or investigate incidents in Dynatrace.

When this skill loads from a plain-language request instead of the typed command, treat that request as the input: pick the mode it implies and ask only for what it leaves out. However the skill was started, ask before each step that commits, pushes, posts to a pull request or issue, deletes something, or changes a cluster, a host, a cloud account or agent settings.

If a step in this skill proves wrong or out of date (a removed flag, a renamed field, a broken link, a case it does not cover), say so, carry on with the corrected step, and offer once to report it. Draft an issue for `nitinjain999/platform-skills` titled `[<this skill>] <what is wrong>` with the step as written, what happened, what worked instead and the plugin version if known, and leave out every name, path, account ID, hostname and secret from the user's project. Show the draft and say that the issue is public and is posted from the user's own GitHub account. Create it with `gh issue create --repo nitinjain999/platform-skills` only after the user says yes; otherwise give them the draft and https://github.com/nitinjain999/platform-skills/issues/new/choose to file it themselves.

## Mode: setup

Deploy the Dynatrace Operator and OneAgent on Kubernetes.

Steps:
1. Ask for: environment ID, Kubernetes distribution (EKS/AKS/GKE), monitoring mode (classicFullStack / cloudNativeFullStack)
2. Install the Operator from its Helm chart at a pinned version, never the newest release: `helm upgrade --install dynatrace-operator oci://public.ecr.aws/dynatrace/dynatrace-operator --version 1.11.0 --namespace dynatrace --create-namespace --atomic` (Helm 4: `--rollback-on-failure` instead of `--atomic`). This installs into the cluster: show the command and the current kube context (`kubectl config current-context`), and run it only after the user says yes
3. Sync a Secret named after the DynaKube with keys `apiToken` and `dataIngestToken` from the secrets manager (an External Secrets `ExternalSecret`), so no token passes through a shell or lands in Git
4. Generate `DynaKube` CR with `cloudNativeFullStack` for automatic injection — no pod restarts required
5. Enable `metadataEnrichment.enabled: true` for Kubernetes metadata on all telemetry
6. Verify injection: `kubectl describe pod <app-pod> | grep dynatrace`

Required token scopes:
- `apiToken`: `ReadConfig WriteConfig DataExport LogExport ReadSyntheticData WriteAnomalyDetection`
- `dataIngestToken`: `metrics.ingest logs.ingest`

Reference: `references/dynatrace.md` → Deployment, Token Scopes

## Mode: instrument

Add custom spans or business transaction tracing to a service.

Steps:
1. OneAgent auto-instruments HTTP, database, cache, and messaging — code changes only needed for custom business spans
2. Ask for: language (Node.js / Python / Java), business operations to trace (payment, checkout, data pipeline)
3. Generate SDK code for custom spans using `@dynatrace/oneagent-sdk` (Node.js), `oneagent-sdk` (Python), or OneAgent Java SDK
4. For cross-service propagation: forward and extract the `x-dynatrace` header between services
5. Verify in Distributed Traces UI: service appears in Service Map with custom spans

Reference: `references/dynatrace.md` → Code-Level Instrumentation

## Mode: monitor

Configure anomaly detection and alerting for a service.

Steps:
1. Ask for: service entity ID (from Smartscape or Settings API), alerting thresholds (auto-detection or fixed), notification target
2. Generate Terraform `dynatrace_service_anomalies_v2` resource for failure rate and response time
3. Generate Terraform `dynatrace_alerting` profile linking anomalies to the team
4. Davis AI will auto-detect baseline anomalies — custom thresholds override only when auto-detection is too noisy
5. Wire alerting profile to notification integration (PagerDuty, Slack, Opsgenie)

Reference: `references/dynatrace.md` → Terraform Provider, Davis AI Problem Feeds

## Mode: slo

Define a Dynatrace SLO.

Steps:
1. Ask for: SLI expression (availability / latency / custom), target %, timeframe
2. Generate Terraform `dynatrace_slo_v2` resource
3. Use built-in metrics for availability: `builtin:service.errors.server.successCount` / `builtin:service.requestCount.server`
4. Validate the metric expression returns data in the Metrics Explorer before applying
5. Set both `target_success` and `target_warning` thresholds

Reference: `references/dynatrace.md` → SLOs

## Mode: dashboard

Create a Dynatrace dashboard.

Steps:
1. Ask for: service entity ID, key metrics to show (availability, latency, throughput, error rate)
2. Generate Terraform `dynatrace_json_dashboard` resource pointing to a JSON dashboard file
3. Use built-in service metrics: `builtin:service.requestCount.server`, `builtin:service.response.time`, `builtin:service.errors.server.rate`
4. Provide dashboard JSON with tiles for each metric using `DATA_EXPLORER` tile type

Reference: `references/dynatrace.md` → Terraform Provider

## Mode: investigate

**Live incident investigation using the Dynatrace MCP server.**

Requires Dynatrace's MCP server in the session. In Claude, connect Dynatrace's own listing from the Claude directory; `references/dynatrace.md` → MCP Server Setup has the details. The server's current tools are listed in the Dynatrace MCP documentation linked there. This mode gathers the evidence; severity, roles, stakeholder updates and the postmortem belong to `/platform-skills:incident-response`.

**Cost note**: DQL queries scan Grail data and may incur costs based on your Dynatrace consumption model. Start with short timeframes (last 1h–24h).

### Phase 1 — Triage (what is Davis AI seeing?)

Ask Claude to run these via the MCP server:
- List all open Problems — Davis AI auto-detects anomalies and groups related symptoms
- Fetch full problem details including root cause entity, impact, and affected services
- Check recent Kubernetes events for the affected namespace

```
List all open Problems in Dynatrace right now.
Get full details for Problem <problem-id> including root cause and affected entities.
Show me Kubernetes events for namespace production in the last 30 minutes.
```

### Phase 2 — Signals (logs, traces, exceptions)

Use DQL via the MCP to query Grail directly:
- Fetch error logs for the affected service in the incident window
- List recent exceptions with stack traces
- Find distributed traces with errors to identify the failing call

```
Show me error logs for the orders-service in the last hour.
List the top exceptions for orders-service with stack traces.
Find distributed traces with errors for orders-service — show the slowest and most frequent.
```

Example DQL the MCP can generate and execute:

```dql
fetch logs
| filter service.name == "orders-service" and loglevel == "ERROR"
| sort timestamp desc
| limit 50
| fields timestamp, content, trace_id, span_id
```

```dql
fetch spans
| filter service.name == "orders-service" and status == "ERROR"
| sort timestamp desc
| limit 20
| fields timestamp, span_name, error.message, trace_id, duration
```

### Phase 3 — Root cause with Davis AI

Let Davis AI perform automated analysis:
- Read the root cause and impact that Davis AI recorded in the Problem details
- Run the server's Davis analyzer tools on the affected service's signals: anomaly and threshold detection, log pattern extraction
- Find the entity (service, host, process group) at the root of the problem

```
What root cause and impact does Davis AI give for Problem <problem-id>?
Check the orders-service error rate for anomalies since 14:00 UTC, and extract the log patterns for that window.
Find the entity named "orders-service" and show its current health.
```

### Phase 4 — Resolution and follow-up

The remote server's tools read and analyse: none sends a message, creates a notebook or closes a Problem. Draft each item below, and a person carries it out:
- A Dynatrace Notebook capturing the timeline, DQL queries, and evidence, created by a person in Dynatrace
- The Slack update for the incident channel, sent by a person through the team's chat tool
- The resolution note for the Problem once the fix is validated; a person closes the Problem in Dynatrace, or with the Problems API call in `references/dynatrace.md` → Davis AI Problem Feeds

```
Draft a notebook summary of the orders-service incident with the DQL queries we ran.
Draft a Slack message for #incidents: "orders-service error rate normalising, fix deployed at <time>."
Draft the resolution note for Problem <problem-id>: "Root cause: bad deploy at 14:05 UTC, rolled back at 14:22 UTC."
```

Reference: `references/dynatrace.md` → MCP Server Setup, Incident Investigation Workflow

## Mode: debug

Diagnose Dynatrace data gaps or injection failures without the MCP server.

Classify the failure:
- **Injection** — OneAgent not injecting into pods
- **Traces** — service not in Service Map or distributed traces broken
- **Metrics** — custom metrics not appearing
- **SLO** — SLO shows 0% or "No data"
- **Davis AI** — Problems not being created for known issues

Evidence to collect:
```bash
# Operator and DynaKube status
kubectl -n dynatrace get dynakube
kubectl -n dynatrace get pods

# Check injection on app pod
kubectl describe pod <app-pod> | grep -i dynatrace

# Verify MINT ingestion (custom metrics) — token scope: metrics.read
curl "https://{env}.live.dynatrace.com/api/v2/metrics/query?metricSelector=<your.metric>" \
  -H "Authorization: Api-Token YOUR_DT_API_TOKEN"

# List open Davis AI problems — token scope: problems.read
curl "https://{env}.live.dynatrace.com/api/v2/problems?problemSelector=status(OPEN)" \
  -H "Authorization: Api-Token YOUR_DT_API_TOKEN"
```

`YOUR_DT_API_TOKEN` is a placeholder: the user pastes a read-only access token with just those scopes, kept in their secrets manager. Never write the real token into a file or script that gets committed. For interactive work, prefer the Dynatrace MCP server connected through OAuth (`references/dynatrace.md` → MCP Server Setup), so no token passes through a shell.

Provide: symptom → root cause hypothesis → evidence command → fix → validation step

## Corner cases

| What you see | Why | How to check | What to do |
|---|---|---|---|
| Helm refuses the Operator chart | Chart 1.11.0 declares `kubeVersion: >=1.25.0-0` | `kubectl version` | Upgrade the cluster before the Operator |
| A DynaKube is rejected for its `apiVersion` | Operator 1.11.0 serves only `v1beta6` and the deprecated `v1beta5` | `kubectl get crd dynakubes.dynatrace.com -o jsonpath='{.spec.versions[*].name}'` | Rewrite the manifest to `dynatrace.com/v1beta6` |
| A manifest sets `oneAgent.fullStack` | It is not a field. The v1beta6 modes are `classicFullStack`, `cloudNativeFullStack`, `applicationMonitoring` and `hostMonitoring` | `kubectl explain dynakube.spec.oneAgent` | Use the exact mode name |
| The DynaKube or the MCP server does not connect | `apiUrl` is the classic URL with `/api` at the end (`https://ENVIRONMENTID.live.dynatrace.com/api`). The MCP server uses the platform URL (`apps.dynatrace.com`) | Read `spec.apiUrl` and the MCP server URL | Keep each URL in its own place |
| The MCP server lists Problems but a log query fails | Each tool has its own permissions. All need `mcp-gateway:servers:invoke` and `mcp-gateway:servers:read`; a log query also needs `storage:buckets:read` and `storage:logs:read` | Compare the user's permissions with the tool table in the Dynatrace MCP documentation | Grant the missing permission, nothing wider |
| An investigation misses rows | A query returns up to 1,000 records, and the problem list the 200 most recent | Count the rows returned | Narrow the timeframe and filter in DQL |

Sources: Operator chart and DynaKube CRD 1.11.0, Dynatrace [deployment](https://docs.dynatrace.com/docs/ingest-from/setup-on-k8s/deployment/full-stack-observability) and [MCP](https://docs.dynatrace.com/docs/dynatrace-intelligence/dynatrace-mcp) documentation.
