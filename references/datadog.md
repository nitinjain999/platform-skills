---
title: Datadog
custom_edit_url: null
---

# Datadog Reference

Covers APM, Infrastructure Monitoring, Log Management, Synthetic Monitoring, Dashboards, Monitors, and SLOs.

---

## MCP Server Setup

The official Datadog MCP server lets Claude Code query logs, metrics, traces, monitors, and incidents directly — no manual API calls needed during incident investigation.

### Connect in Claude

Use Datadog's own listing in the Claude directory: the **Datadog** connector, or the **Datadog** plugin for Claude Code. Datadog publishes both. Connect one, then sign in with your Datadog account when it asks.

[//]: # (full-plugin-only)

### Connect by hand

To add the server yourself, for example in a Claude Code setup that does not use the directory, use the commands below. They configure Claude Code only. GitHub Copilot, Cursor and Codex each keep their own MCP configuration: add the same server URL there, following that tool's MCP documentation. Adding the server changes your MCP configuration, so run this yourself in your own terminal; the skill does not run it. Datadog's [Set Up the Datadog MCP Server](https://docs.datadoghq.com/mcp_server/setup/) page is the source for the command and for each site's endpoint:

```bash
# EU1 site (datadoghq.eu)
claude mcp add --transport http datadog https://mcp.datadoghq.eu/v1/mcp

# US1 site (datadoghq.com)
claude mcp add --transport http datadog https://mcp.datadoghq.com/v1/mcp
```

Or add to `.mcp.json` in your project root:

```json
{
  "mcpServers": {
    "datadog": {
      "type": "http",
      "url": "https://mcp.datadoghq.eu/v1/mcp"
    }
  }
}
```

Authentication uses your Datadog session — log in via the browser prompt on first use.

> **Note**: Each Datadog site has its own endpoint: `mcp.` before the site name, then `/v1/mcp`. Check [docs.datadoghq.com/mcp_server/setup/](https://docs.datadoghq.com/mcp_server/setup/) for the endpoint of your site.

[//]: # (/full-plugin-only)

### Available Capabilities

| Category | What you can do |
|----------|----------------|
| Monitors | List firing monitors, get monitor details, resolve monitors |
| Logs | Search logs by service/env/time, filter by status |
| Metrics | Query time series, compare before/after incident |
| APM Traces | Fetch traces with errors, inspect spans and stack traces |
| Events | List deployment events, audit events by tag |
| Incidents | List active incidents, post updates |
| Notebooks | Create notebooks for post-mortem documentation |

### Incident Investigation Workflow

Use `/platform-skills:datadog investigate` for a guided 4-phase workflow:
1. **Triage** — list firing monitors and recent deployments
2. **Signals** — pull error logs, error rate, and failing traces
3. **Root cause** — compare before/after metrics, isolate failing endpoint or host
4. **Resolution** — acknowledge monitor, post Slack update, create post-mortem notebook

---

## Agent Setup

### Kubernetes (Helm)

```yaml
# datadog-values.yaml
datadog:
  apiKeyExistingSecret: "datadog-secret"  # Secret with key api-key, synced by External Secrets (below)
  site: "datadoghq.eu"                    # or datadoghq.com
  apm:
    portEnabled: true
  logs:
    enabled: true
    containerCollectAll: true
  processAgent:
    enabled: true
  clusterName: "prod-eks"

agents:
  tolerations:
    - operator: Exists

clusterAgent:
  enabled: true
  replicas: 2
```

The chart reads the API key from the Secret that `apiKeyExistingSecret` names, under the key `api-key` (`appKeyExistingSecret` takes `app-key` the same way). Keep the key in your secrets manager and let External Secrets Operator write the Secret, so the key never passes through a shell, shell history or Git:

```yaml
# datadog-secret.yaml
apiVersion: external-secrets.io/v1
kind: ExternalSecret
metadata:
  name: datadog-secret
  namespace: datadog
spec:
  refreshInterval: 1h
  secretStoreRef:
    kind: ClusterSecretStore
    name: aws-secrets-manager      # your store; see references/secrets.md
  target:
    name: datadog-secret           # matches datadog.apiKeyExistingSecret
    creationPolicy: Owner
  data:
    - secretKey: api-key
      remoteRef:
        key: platform/datadog
        property: api-key
```

```bash
kubectl create namespace datadog
kubectl apply -f datadog-secret.yaml
# Synced? Expect SecretSynced. Check status, never decoded values
kubectl -n datadog get externalsecret datadog-secret \
  -o jsonpath='{.status.conditions[?(@.type=="Ready")].reason}{"\n"}'

helm repo add datadog https://helm.datadoghq.com
helm upgrade --install datadog datadog/datadog \
  -f datadog-values.yaml \
  -n datadog --create-namespace
```

### Verify Agent

```bash
kubectl exec -n datadog ds/datadog -- agent status
kubectl exec -n datadog ds/datadog -- agent check disk
```

---

## APM Instrumentation

### Node.js (dd-trace)

```js
// Must be the very first import
import tracer from "dd-trace";
tracer.init({
  service: "orders-service",
  env: process.env.DD_ENV ?? "production",
  version: process.env.DD_VERSION,   // inject from CI: git sha or semver
  logInjection: true,                // correlate logs and traces
});

// Custom span
const span = tracer.startSpan("payment.process");
span.setTag("payment.method", "card");
try {
  await processPayment(order);
  span.finish();
} catch (err) {
  span.setTag("error", err);
  span.finish();
  throw err;
}
```

### Python (ddtrace)

```python
# run with: ddtrace-run python app.py
# or instrument programmatically:
from ddtrace import tracer, patch_all
patch_all()   # auto-instrument Django, Flask, SQLAlchemy, Redis, etc.

with tracer.trace("payment.process", service="orders-service") as span:
    span.set_tag("payment.method", "card")
    result = process_payment(order)
```

### Unified Service Tagging

Set these three tags consistently across all telemetry:

```yaml
# Pod labels / env vars
DD_ENV: production
DD_SERVICE: orders-service
DD_VERSION: "1.2.3"          # matches git tag or image tag
```

---

## Log Management

### Structured Logging (Pino → Datadog)

```js
import pino from "pino";

const logger = pino({
  level: "info",
  // dd-trace injects trace_id and span_id when logInjection: true
  formatters: {
    level: (label) => ({ level: label }),
  },
  redact: ["req.headers.authorization", "*.password"],
});

logger.info({ orderId, userId }, "order.created");
```

### Log Pipeline (Kubernetes)

Agent `containerCollectAll: true` tails stdout/stderr from all containers. Add processing rules to:

```yaml
# agent config
logs_config:
  processing_rules:
    - type: exclude_at_match
      name: exclude_healthcheck
      pattern: "GET /healthz"
    - type: mask_sequences
      name: mask_tokens
      replace_placeholder: "[REDACTED]"
      pattern: "(Authorization: Bearer )[^\s]+"
```

### Log-Based Metrics

Convert high-cardinality logs into cost-effective metrics in Datadog UI:
- **Logs → Generate Metrics** → filter by `service:orders-service status:error` → metric `custom.orders.errors`

---

## Monitors

### Anomaly Monitor (APM error rate)

Prefer the Terraform monitor below, or `pup` signed in with OAuth, so no key is handled by hand. For a one-off API call, `YOUR_DD_API_KEY` and `YOUR_DD_APP_KEY` are literal placeholders: the real keys live in your secrets manager, the application key scoped to `monitors_write`. Never write them into a script or file that gets committed.

```bash
# Create via API
curl -X POST "https://api.datadoghq.eu/api/v1/monitor" \
  -H "DD-API-KEY: YOUR_DD_API_KEY" \
  -H "DD-APPLICATION-KEY: YOUR_DD_APP_KEY" \
  -H "Content-Type: application/json" \
  -d '{
    "name": "orders-service high error rate",
    "type": "metric alert",
    "query": "sum(last_5m):sum:trace.web.request.errors{service:orders-service,env:production}.as_count() / sum:trace.web.request.hits{service:orders-service,env:production}.as_count() > 0.05",
    "message": "Error rate above 5% on orders-service @pagerduty-platform @slack-platform-alerts",
    "tags": ["service:orders-service", "env:production", "team:platform"],
    "options": {
      "thresholds": {"critical": 0.05, "warning": 0.02},
      "notify_no_data": true,
      "no_data_timeframe": 10,
      "renotify_interval": 30
    }
  }'
```

### Terraform Monitor (preferred)

```hcl
resource "datadog_monitor" "orders_error_rate" {
  name    = "orders-service high error rate"
  type    = "metric alert"
  message = "Error rate above 5% on orders-service @pagerduty-platform"

  query = <<-EOQ
    sum(last_5m):
      sum:trace.web.request.errors{service:orders-service,env:production}.as_count()
      / sum:trace.web.request.hits{service:orders-service,env:production}.as_count()
    > 0.05
  EOQ

  monitor_thresholds {
    critical = 0.05
    warning  = 0.02
  }

  tags = ["service:orders-service", "env:production", "team:platform"]

  notify_no_data    = true
  no_data_timeframe = 10
  renotify_interval = 30
}
```

---

## Dashboards

### Dashboard as Code (Terraform)

```hcl
resource "datadog_dashboard" "orders_service" {
  title       = "Orders Service — RED"
  description = "Request rate, error rate, and latency for the orders service"
  layout_type = "ordered"

  widget {
    timeseries_definition {
      title = "Request Rate"
      request {
        q            = "sum:trace.web.request.hits{service:orders-service,env:production}.as_rate()"
        display_type = "line"
      }
    }
  }

  widget {
    timeseries_definition {
      title = "Error Rate %"
      request {
        q            = "100 * sum:trace.web.request.errors{service:orders-service,env:production}.as_count() / sum:trace.web.request.hits{service:orders-service,env:production}.as_count()"
        display_type = "line"
      }
      yaxis { min = "0" max = "100" }
    }
  }

  widget {
    timeseries_definition {
      title = "p50/p95/p99 Latency"
      request {
        q            = "p50:trace.web.request{service:orders-service,env:production}"
        display_type = "line"
        style { palette = "cool" }
      }
      request {
        q            = "p95:trace.web.request{service:orders-service,env:production}"
        display_type = "line"
      }
      request {
        q            = "p99:trace.web.request{service:orders-service,env:production}"
        display_type = "line"
      }
    }
  }
}
```

---

## SLOs

```hcl
resource "datadog_service_level_objective" "orders_availability" {
  name        = "Orders Service Availability"
  type        = "metric"
  description = "99.9% of requests succeed over a rolling 30-day window"

  query {
    numerator   = "sum:trace.web.request.hits{service:orders-service,env:production,!status:error}.as_count()"
    denominator = "sum:trace.web.request.hits{service:orders-service,env:production}.as_count()"
  }

  thresholds {
    timeframe = "30d"
    target    = 99.9
    warning   = 99.95
  }

  tags = ["service:orders-service", "env:production"]
}
```

---

## Synthetic Monitoring

```hcl
resource "datadog_synthetics_test" "orders_api" {
  name      = "Orders API — create order"
  type      = "api"
  subtype   = "http"
  status    = "live"
  locations = ["aws:eu-west-1", "aws:eu-central-1"]
  message   = "Orders API endpoint is failing @slack-platform-alerts"

  request_definition {
    method = "POST"
    url    = "https://api.example.com/orders"
    body   = jsonencode({ productId = "prod-smoke-test", quantity = 1 })
  }

  request_headers = {
    "Content-Type"  = "application/json"
    "Authorization" = "Bearer {{orders-api-smoke-token}}"
  }

  assertion {
    type     = "statusCode"
    operator = "is"
    target   = "201"
  }

  assertion {
    type     = "responseTime"
    operator = "lessThan"
    target   = "1000"
  }

  options_list {
    tick_every = 300   # every 5 minutes
  }
}
```

---

## Troubleshooting

| Symptom | Evidence | Fix |
|---------|----------|-----|
| Traces not appearing | `agent status` → APM section | Enable `apm.portEnabled: true`; check `DD_TRACE_AGENT_HOSTNAME` |
| Logs missing trace_id | Log entries lack `dd.trace_id` | Set `logInjection: true` in tracer init |
| No data in monitor | Monitor shows "No Data" | Check metric query resolves in Metrics Explorer first |
| High DDtrace overhead | Latency increase > 5ms | Reduce sampling rate: `DD_TRACE_SAMPLE_RATE=0.1` |
| Pod not sending metrics | Agent shows `0 checks` | Verify pod labels match `datadog.checks` annotations |

---

## Security Baseline

- Store API key and APP key in a Kubernetes Secret or AWS Secrets Manager — never in values files
- Point the Helm chart at existing Secrets: `datadog.apiKeyExistingSecret` (key `api-key`) and `datadog.appKeyExistingSecret` (key `app-key`), filled by External Secrets Operator
- Enable `datadog.logs.containerCollectAll: true` only if log volume is manageable — filter noisy sources
- Redact PII in log pipeline processing rules before ingestion
- Scope APP keys to the minimum permissions needed (Monitors Write, Dashboards Write)

---

## pup CLI

`pup` is a Rust-based CLI from Datadog Labs for scripting Datadog API interactions — monitors, logs, metrics, and more — without the GUI or Terraform.

### Install

Follow the [pup installation guide](https://github.com/DataDog/pup#installation) for your platform and use a pinned release, then confirm the binary runs:

```bash
pup version
```

### Sign in

```bash
# Browser sign-in (OAuth2 with PKCE). pup keeps the tokens in the OS keychain where one exists
# and refreshes them, so no API or application key is created or handled.
pup auth login --site datadoghq.eu   # or datadoghq.com
pup auth status
```

Other commands take the site from `DD_SITE` or `site:` in `~/.config/pup/config.yaml`, and default to `datadoghq.com`, so on another site set one of them. A named session (`pup auth login --org <name>`) remembers its own site.

API and application keys are the fallback for runs with no browser, such as a CI job. There, map them from the CI secret store into the job's environment; pup reads `DD_API_KEY` and `DD_APP_KEY` itself. Never put the keys in a config file or script that gets committed.

### Common Operations

```bash
# List all monitors currently in ALERT state
pup monitors list --status alert

# Get details of a specific monitor
pup monitors get --id 12345678

# Search logs for errors in the last 30 minutes
pup logs search \
  --query "service:orders-service status:error" \
  --from "now-30m" --to "now"

# Query a time series metric
pup metrics query \
  --query "avg:trace.web.request{service:orders-service}" \
  --from "now-1h" --to "now"

# Mute a monitor (during a deploy window)
pup monitors mute --id 12345678 --end "$(( $(date +%s) + 3600 ))"  # epoch +1h, macOS and Linux

# Unmute after deploy
pup monitors unmute --id 12345678
```

### Scripting Pattern (deploy gate)

```bash
#!/usr/bin/env bash
# post-deploy: fail CI if error rate exceeds 5% within 5 minutes of deploy
set -euo pipefail

THRESHOLD=5
SERVICE="orders-service"
ENV="production"

sleep 300  # wait 5 minutes

ERROR_RATE=$(pup metrics query \
  --query "100 * sum:trace.web.request.errors{service:${SERVICE},env:${ENV}}.as_count() / sum:trace.web.request.hits{service:${SERVICE},env:${ENV}}.as_count()" \
  --from "now-5m" --to "now" \
  --format json | jq '.series[0].pointlist[-1][1] // 0')

# If no data points returned (service dark), ERROR_RATE=0 — gate passes
# awk handles float comparison without requiring bc (works in Alpine/minimal CI images)
if awk "BEGIN { exit !($ERROR_RATE > $THRESHOLD) }"; then
  echo "❌ Post-deploy error rate ${ERROR_RATE}% exceeds threshold ${THRESHOLD}%"
  exit 1
fi
echo "✅ Post-deploy error rate ${ERROR_RATE}% is within threshold"
```

### Troubleshooting

| Symptom | Fix |
|---------|-----|
| `401 Unauthorized` | Run `pup auth status`; sign in again with `pup auth login` for the right site. In CI, check that the job's API and application keys belong to that site |
| `403 Forbidden` | APP key lacks required scope — add Monitors Read or Logs Read |
| `pup: command not found` | Check `brew link pup` or verify `/usr/local/bin` is in `PATH` |
| Empty results from `logs search` | Adjust `--from`/`--to` range; verify service tag matches log pipeline |

---

## Datadog Labs Claude Skills

Datadog Labs publishes its own agent skills for Claude Code and other AI agents; they complement the official MCP server. The skills and Datadog's instructions for adding them are in the [datadog-labs/agent-skills](https://github.com/datadog-labs/agent-skills) repository. This handbook does not install them.

### Skill Capabilities

| Skill | Invocation | What it does |
|-------|------------|--------------|
| `dd-pup` | `/agent-skills:dd-pup` | Installs and configures the pup CLI; wraps common pup operations |
| `dd-apm` | `/agent-skills:dd-apm` | Query APM data — traces, service maps, error rates, latency percentiles |
| `dd-logs` | `/agent-skills:dd-logs` | Search, filter, archive, and analyze Datadog logs through pup |
| `dd-monitors` | `/agent-skills:dd-monitors` | Create, update, mute, and resolve Datadog monitors through pup |
| `dd-docs` | `/agent-skills:dd-docs` | Look up Datadog documentation via the LLM-optimized docs index |

### When to use Labs skills vs the official MCP server

| Use case | Recommended |
|----------|-------------|
| Interactive incident investigation (live session) | Official MCP server |
| Scripting, CI/CD gates, automation | `pup` CLI + `dd-pup` skill |
| Querying APM data from editor without browser | `dd-apm` skill |
| Log search and analysis in editor | `dd-logs` skill |
| Monitor management without Terraform | `dd-monitors` skill |
| Looking up Datadog documentation | `dd-docs` skill |

> **Note**: Labs skills use the `pup` CLI under the hood. Sign in once with `pup auth login` (see pup CLI above) before invoking them; no API or application key is needed.

---

## FluxCD Integration

Datadog has a built-in FluxCD integration (bundled in Agent **7.51.0+**, minimum Agent 7.49.1). It collects reconciliation metrics from all Flux controllers via OpenMetrics.

### Supported controllers

- `source-controller`
- `kustomize-controller`
- `helm-controller`
- `notification-controller`

### Setup — pod annotations

Annotate Flux controller pods to enable metric scraping:

```yaml
# Applied via FluxInstance spec.kustomize.patches
apiVersion: fluxcd.controlplane.io/v1
kind: FluxInstance
metadata:
  name: flux
  namespace: flux-system
spec:
  kustomize:
    patches:
      - target:
          kind: Deployment
          labelSelector: "app.kubernetes.io/part-of=flux"
        patch: |
          - op: add
            path: /spec/template/metadata/annotations/ad.datadoghq.com~1fluxcd.checks
            value: |
              {
                "fluxcd": {
                  "instances": [
                    {
                      "openmetrics_endpoint": "http://%%host%%:8080/metrics"
                    }
                  ]
                }
              }
```

### Log collection

Disabled by default. Enable in the Datadog Agent DaemonSet:

```yaml
logs:
  enabled: true
  config:
    - source: fluxcd
      service: "<controller-name>"    # e.g. kustomize-controller
```

### Key metrics

| Metric | Description |
|---|---|
| `fluxcd.gotk.reconcile.duration.seconds` | Reconciliation latency per controller and resource kind |
| `fluxcd.gotk.reconcile.condition` | Reconciliation success/failure (`Ready=True/False`) |
| `fluxcd.workqueue.depth` | Pending reconciliation queue depth |
| `fluxcd.workqueue.retries.total` | Retry count — elevated values indicate failing resources |
| `fluxcd.controller.runtime.active_workers` | Active reconciliation workers vs max concurrency |
| `fluxcd.process.cpu_seconds.total` | Controller CPU usage |
| `fluxcd.process.resident_memory_bytes` | Controller memory footprint |
| `fluxcd.leader_election.master_status` | `1` = leader, `0` = standby |

### Recommended monitors

**HelmRelease reconciliation failure:**

```json
{
  "name": "FluxCD HelmRelease reconciliation failing",
  "type": "metric alert",
  "query": "sum(last_5m):sum:fluxcd.gotk.reconcile.condition{ready:false,kind:helmrelease} by {name,namespace} > 0",
  "message": "HelmRelease {{name.name}} in {{namespace.name}} is not Ready. Check: flux get helmrelease {{name.name}} -n {{namespace.name}}"
}
```

**Kustomization reconciliation failure:**

```json
{
  "name": "FluxCD Kustomization reconciliation failing",
  "type": "metric alert",
  "query": "sum(last_5m):sum:fluxcd.gotk.reconcile.condition{ready:false,kind:kustomization} by {name,namespace} > 0",
  "message": "Kustomization {{name.name}} in {{namespace.name}} is not Ready."
}
```

**Workqueue saturation:**

```json
{
  "name": "FluxCD workqueue depth elevated",
  "type": "metric alert",
  "query": "avg(last_10m):avg:fluxcd.workqueue.depth{*} by {name} > 50",
  "message": "FluxCD {{name.name}} workqueue is backing up — reconciliation may be slow."
}
```

### Service check

`fluxcd.openmetrics.health` — returns `CRITICAL` if the OpenMetrics endpoint is unreachable. Alert on this to detect controller pod restarts or port changes.

### Datadog dashboard

Import the community FluxCD dashboard from the Datadog integrations page, or build one with:
- Reconciliation success rate by kind (Kustomization, HelmRelease)
- Reconciliation duration P95 by controller
- Workqueue depth over time
- Active workers vs concurrency limit
- Leader election status

---
