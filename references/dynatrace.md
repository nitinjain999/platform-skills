---
title: Dynatrace
custom_edit_url: null
---

# Dynatrace Reference

Covers OneAgent deployment, Kubernetes Operator, Davis AI, Distributed Tracing, Log Monitoring, SLOs, and Dashboards.

---

## MCP Server Setup

The Dynatrace MCP server lets Claude Code query Problems, logs, traces, DQL, and Davis AI directly — enabling AI-driven incident investigation without leaving your editor.

### Connect in Claude

Use Dynatrace's own **Dynatrace** listing in the Claude directory, which bundles the Dynatrace connector and skills. The older "Dynatrace MCP Server" desktop extension in the directory is deprecated; skip it.

[//]: # (full-plugin-only)

### Connect by hand

To add the server yourself, for example in a Claude Code setup that does not use the directory, use the commands below. They configure Claude Code only. GitHub Copilot, Cursor and Codex each keep their own MCP configuration: add the same server URL there, following that tool's MCP documentation.

**Remote MCP server (recommended, officially supported by Dynatrace).** No local install. Endpoint:
`https://abc12345.apps.dynatrace.com/platform-reserved/mcp-gateway/v0.1/servers/dynatrace-mcp/mcp`

Every request needs a bearer token. To keep that token out of your shell and your files, let Claude Code run the OAuth Authorization Code flow: register a confidential OAuth client in Dynatrace with that grant type and the redirect URI `http://localhost:8080/callback`, then add the server. Adding it changes your Claude Code MCP configuration, so run the command yourself in your own terminal; the skill does not run it. Dynatrace's own setup steps are in the [Dynatrace MCP documentation](https://docs.dynatrace.com/docs/dynatrace-intelligence/dynatrace-mcp). `YOUR_DT_OAUTH_CLIENT_ID` is a placeholder for the client ID; `--client-secret` asks for the secret at a masked prompt, so it never reaches shell history:

```bash
claude mcp add --transport http \
  --client-id YOUR_DT_OAUTH_CLIENT_ID --client-secret --callback-port 8080 \
  dynatrace https://abc12345.apps.dynatrace.com/platform-reserved/mcp-gateway/v0.1/servers/dynatrace-mcp/mcp
```

Then run `/mcp` in Claude Code and sign in through the browser. The remote server does not support dynamic client registration, so the pre-registered client is required. The server also accepts a platform token; see the Dynatrace MCP documentation, never put one on the command line, and never commit one in `.mcp.json`.

**Local server (retired).** `@dynatrace-oss/dynatrace-mcp-server` is retired (its repository is archived and npm marks every version deprecated); the remote MCP server above is the supported path.

> **URL note**: the remote endpoint uses the Platform URL (`abc12345.apps.dynatrace.com`). The classic URL (`abc12345.live.dynatrace.com`) used by the Operator `apiUrl` and REST API will not work here.

[//]: # (/full-plugin-only)

**Cost note**: DQL queries scan Grail data and may incur costs. Use short timeframes (1h–24h) during investigation.

### Available Capabilities

The remote server's current tools, and the permission each one needs, are listed in the [Dynatrace MCP documentation](https://docs.dynatrace.com/docs/dynatrace-intelligence/dynatrace-mcp).

### Incident Investigation Workflow

Use `/platform-skills:dynatrace investigate` for a guided 4-phase workflow:
1. **Triage** — list open Problems, get Davis AI root cause entity and impact scope
2. **Signals** — DQL queries for error logs, exceptions, and failing traces
3. **Root cause** — the root cause from the Problem details, the server's analyzer tools (anomaly and threshold detection, log patterns), entity health check
4. **Resolution** — the skill drafts the Problem note, the stakeholder update and the notebook content; a person closes the Problem and sends them. The remote MCP server has no tool that does either

---

## Deployment

### Kubernetes Operator (recommended)

```bash
# Install the Dynatrace Operator from its Helm chart, pinned: an unpinned install
# applies whatever operator shipped last. Helm 4: --rollback-on-failure, not --atomic.
helm upgrade --install dynatrace-operator oci://public.ecr.aws/dynatrace/dynatrace-operator \
  --version 1.11.0 \
  --namespace dynatrace --create-namespace \
  --atomic
```

Other install methods are on the [Dynatrace Operator releases page](https://github.com/Dynatrace/dynatrace-operator/releases); pick the same pinned version.

The operator reads its tokens from a Secret that the DynaKube's `spec.tokens` names, with keys `apiToken` and `dataIngestToken`. Keep the token values in your secrets manager and let External Secrets Operator write the Secret, so no token passes through a shell, shell history or Git:

```yaml
# dynakube-tokens.yaml
apiVersion: external-secrets.io/v1
kind: ExternalSecret
metadata:
  name: dynakube
  namespace: dynatrace
spec:
  refreshInterval: 1h
  secretStoreRef:
    kind: ClusterSecretStore
    name: aws-secrets-manager      # your store; see references/secrets.md
  target:
    name: dynakube                 # must match spec.tokens in dynakube.yaml
    creationPolicy: Owner
  data:
    - secretKey: apiToken
      remoteRef:
        key: platform/dynatrace    # one secrets-manager entry holding both tokens as JSON
        property: apiToken
    - secretKey: dataIngestToken
      remoteRef:
        key: platform/dynatrace
        property: dataIngestToken
```

```bash
kubectl apply -f dynakube-tokens.yaml
# Synced? Expect SecretSynced and a recent refresh time. Check status, never decoded values
kubectl -n dynatrace get externalsecret dynakube \
  -o jsonpath='{.status.conditions[?(@.type=="Ready")].reason}{"\t"}{.status.refreshTime}{"\n"}'
```

```yaml
# dynakube.yaml — full-stack monitoring with automatic injection
# Operator v1.11.0 serves dynatrace.com/v1beta6 (storage) and v1beta5 (deprecated) only
apiVersion: dynatrace.com/v1beta6
kind: DynaKube
metadata:
  name: dynakube
  namespace: dynatrace
spec:
  apiUrl: "https://{your-environment-id}.live.dynatrace.com/api"
  tokens: dynakube

  oneAgent:
    cloudNativeFullStack:
      # Automatic injection into all pods — no restart required
      image: ""       # use default

  activeGate:
    capabilities:
      - routing
      - kubernetes-monitoring
      - dynatrace-api
    replicas: 2

  metadataEnrichment:
    enabled: true     # enriches logs/metrics with k8s metadata
```

```bash
kubectl apply -f dynakube.yaml
kubectl -n dynatrace get dynakube dynakube
```

### Verify Injection

```bash
# OneAgent should be injected into app pods as an init container
kubectl describe pod <app-pod> | grep dynatrace
```

---

## Code-Level Instrumentation

### Node.js (OneAgent auto-instruments automatically)

```js
// For custom business transactions — no SDK needed for http/db/cache
// Use the SDK only for custom spans
import Dynatrace from "@dynatrace/oneagent-sdk";

const sdk = Dynatrace.createInstance();
const tracer = sdk.traceIncomingRemoteCall({
  serviceMethod: "processPayment",
  serviceName: "orders-service",
  serviceEndpoint: "/payments",
  dynatraceStringTag: req.headers["x-dynatrace"],
  protocol: Dynatrace.ChannelType.OTHER,
});

tracer.start(async () => {
  await processPayment(order);
});
```

### Java / Spring Boot (auto-instrumented)

OneAgent auto-instruments JVM services — no code changes needed. For custom spans:

```java
import com.dynatrace.oneagent.sdk.api.OneAgentSDK;
import com.dynatrace.oneagent.sdk.api.OneAgentSDKFactory;

OneAgentSDK sdk = OneAgentSDKFactory.createInstance();
OutgoingRemoteCallTracer tracer = sdk.traceOutgoingRemoteCall(
    "processPayment", "PaymentService", "grpc://payments:50051",
    ChannelType.OTHER, null);

tracer.start();
try {
    stub.processPayment(request);
    tracer.end();
} catch (Exception e) {
    tracer.error(e);
    tracer.end();
}
```

### Python (OneAgent auto-instruments Django, Flask, FastAPI, SQLAlchemy)

Add the SDK to the service's dependencies, for example in `requirements.txt`:

```text
oneagent-sdk
```

```python
import oneagent

# initialize() returns False when the SDK cannot be set up; call oneagent.shutdown() at exit
if not oneagent.initialize():
    print("Error initializing OneAgent SDK.")

with oneagent.get_sdk().trace_custom_service("processPayment", "orders-service"):
    process_payment(order)
```

---

## Log Monitoring

### Kubernetes Log Ingestion

OneAgent collects container stdout/stderr automatically when `cloudNativeFullStack` is enabled.

Enrich logs with custom attributes:

```yaml
# Add log enrichment annotations to pod spec
metadata:
  annotations:
    logs.dynatrace.com/ingest: "true"
```

### Log Processing Rules (via UI or API)

The API examples in this reference use literal placeholders: `YOUR_DT_API_TOKEN` and `YOUR_DT_INGEST_TOKEN`. Each stands for an access token holding only the scope named in the comment above the call. The real token lives in your secrets manager. In CI, map it from the CI secret store into the job that makes the call; never write it into a script or file that gets committed. For interactive investigation, use the Dynatrace MCP server instead, connected through OAuth as in MCP Server Setup, so no token passes through a shell.

```bash
# Create a log processing rule via Settings API — token scope: settings.write
curl -X POST "https://{env}.live.dynatrace.com/api/v2/settings/objects" \
  -H "Authorization: Api-Token YOUR_DT_API_TOKEN" \
  -H "Content-Type: application/json" \
  -d '{
    "schemaId": "builtin:logmonitoring.log-storage-settings",
    "value": {
      "enabled": true,
      "matchers": [{"attribute": "k8s.namespace.name", "values": ["production"]}],
      "send_to_storage": true
    }
  }'
```

---

## Metrics Ingestion (Custom Metrics)

```bash
# Ingest custom metrics via the Metrics Ingestion API (MINT) — token scope: metrics.ingest
curl -X POST "https://{env}.live.dynatrace.com/api/v2/metrics/ingest" \
  -H "Authorization: Api-Token YOUR_DT_INGEST_TOKEN" \
  -H "Content-Type: text/plain" \
  --data-binary "orders.created,env=production,service=orders-service count,delta=42"
```

```python
# Python helper
import requests

def push_metric(env: str, token: str, metric: str, value: float, tags: dict):
    tag_str = ",".join(f"{k}={v}" for k, v in tags.items())
    payload = f"{metric},{tag_str} gauge,{value}"
    requests.post(
        f"https://{env}.live.dynatrace.com/api/v2/metrics/ingest",
        headers={"Authorization": f"Api-Token {token}", "Content-Type": "text/plain"},
        data=payload,
    )
```

---

## SLOs

```bash
# Create SLO via API — token scope: slo.write
curl -X POST "https://{env}.live.dynatrace.com/api/v2/slo" \
  -H "Authorization: Api-Token YOUR_DT_API_TOKEN" \
  -H "Content-Type: application/json" \
  -d '{
    "name": "Orders Service Availability",
    "description": "99.9% of requests succeed over 30 days",
    "metricExpression": "100*(builtin:service.errors.server.successCount:splitBy():sum)/(builtin:service.requestCount.server:splitBy():sum)",
    "evaluationType": "AGGREGATE",
    "filter": "type(SERVICE),entityName(orders-service),tag(env:production)",
    "target": 99.9,
    "warning": 99.95,
    "timeframe": "-30d",
    "enabled": true
  }'
```

---

## Terraform Provider (preferred for IaC)

```hcl
terraform {
  required_providers {
    dynatrace = {
      source  = "dynatrace-oss/dynatrace"
      version = "~> 1.0"
    }
  }
}

provider "dynatrace" {
  dt_env_url   = "https://{env}.live.dynatrace.com"
  dt_api_token = var.dt_api_token
}

# Service anomaly detection
resource "dynatrace_service_anomalies_v2" "orders" {
  scope = "SERVICE-XXXXXXXXXXXXXXXX"   # service entity ID

  failure_rate {
    detection_mode = "auto"
    enabled        = true
  }

  response_time {
    detection_mode = "auto"
    enabled        = true
  }
}

# Dashboard
resource "dynatrace_json_dashboard" "orders_red" {
  contents = file("${path.module}/dashboards/orders-red.json")
}

# SLO
resource "dynatrace_slo_v2" "orders_availability" {
  name        = "Orders Service Availability"
  enabled     = true
  description = "99.9% of requests succeed"

  metric_expression = "100*(builtin:service.errors.server.successCount:splitBy():sum)/(builtin:service.requestCount.server:splitBy():sum)"
  evaluation_type   = "AGGREGATE"
  filter            = "type(SERVICE),entityName(orders-service)"
  target_success    = 99.9
  target_warning    = 99.95
  timeframe         = "-30d"
}

# Alerting profile
resource "dynatrace_alerting" "platform" {
  name = "Platform Team"

  rules {
    delay_in_minutes = 0
    include_mode     = "INCLUDE_ALL"
    severity_level   = "AVAILABILITY"
  }
}
```

---

## Davis AI Problem Feeds

Davis AI automatically detects anomalies and creates Problems. Query the Problems API to integrate with incident workflows:

```bash
# Get open problems — token scope: problems.read
curl "https://{env}.live.dynatrace.com/api/v2/problems?problemSelector=status(OPEN)" \
  -H "Authorization: Api-Token YOUR_DT_API_TOKEN"

# Close a problem with a comment — token scope: problems.write
curl -X POST "https://{env}.live.dynatrace.com/api/v2/problems/{problemId}/close" \
  -H "Authorization: Api-Token YOUR_DT_API_TOKEN" \
  -H "Content-Type: application/json" \
  -d '{"message": "Resolved by platform team — see INC-1234"}'
```

---

## Troubleshooting

| Symptom | Evidence | Fix |
|---------|----------|-----|
| OneAgent not injecting | `kubectl describe pod` — no init containers | Check DynaKube `cloudNativeFullStack` is set; verify namespace not excluded |
| No traces in distributed tracing | Service Map shows service as standalone | Confirm `x-dynatrace` header is forwarded between services |
| Custom metrics not appearing | Check MINT API response code | Verify metric key format: `<prefix>.<name>` with no spaces; confirm `dataIngestToken` has correct scope |
| SLO shows 0% | SLO metric expression returns no data | Validate filter matches entity name exactly; check entity ID in Smartscape |
| Davis AI not alerting | No Problems created | Verify anomaly detection is enabled on service settings; check alerting profile is assigned |

---

## Token Scopes

| Token Type | Required Scopes |
|-----------|----------------|
| `apiToken` | `ReadConfig`, `WriteConfig`, `DataExport`, `LogExport`, `ReadSyntheticData`, `WriteAnomalyDetection` |
| `dataIngestToken` | `metrics.ingest`, `logs.ingest` |

Keep both tokens in a secrets manager and sync them into the cluster with External Secrets Operator (see Deployment), never in plain Helm values, Terraform state or a shell command. API calls outside the operator use separate tokens with only the scope each call needs (`metrics.read`, `problems.read`, `problems.write`, `settings.write`, `slo.write`, `metrics.ingest`).

---

## FluxCD Integration

Dynatrace does not ship a native FluxCD extension, but monitors FluxCD controllers via **Prometheus metric ingestion** — either through annotation-based ActiveGate scraping or the OpenTelemetry Collector.

### Method 1 — ActiveGate Prometheus scraping (recommended)

FluxCD controllers expose Prometheus metrics on port `8080`. Dynatrace scrapes pods annotated with `metrics.dynatrace.com/scrape: "true"` through an ActiveGate running inside the cluster. There is no separate scraping capability or DynaKube field: the in-cluster ActiveGate from Deployment is enough. These are the fields that matter, as in the official v1.11.0 `cloudNativeFullStack` sample:

```yaml
apiVersion: dynatrace.com/v1beta6
kind: DynaKube
metadata:
  name: dynakube
  namespace: dynatrace
spec:
  apiUrl: "https://{your-environment-id}.live.dynatrace.com/api"
  tokens: dynakube
  activeGate:
    capabilities:          # valid values: routing, kubernetes-monitoring, metrics-ingest, dynatrace-api, debugging
      - routing
      - kubernetes-monitoring
      - dynatrace-api
    replicas: 2
```

In Dynatrace, open the Kubernetes cluster's monitoring settings and turn on **Monitor Kubernetes namespaces, services, workloads, and pods** and **Monitor annotated Prometheus exporters**. Network policies must let the ActiveGate reach the controllers on port `8080`.

Then annotate the Flux controller pod templates. `scrape` and `port` are required; `path` defaults to `/metrics`:

```yaml
# Via FluxInstance spec.kustomize.patches
spec:
  kustomize:
    patches:
      - target:
          kind: Deployment
          labelSelector: "app.kubernetes.io/part-of=flux"
        patch: |
          - op: add
            path: /spec/template/metadata/annotations/metrics.dynatrace.com~1scrape
            value: "true"
          - op: add
            path: /spec/template/metadata/annotations/metrics.dynatrace.com~1port
            value: "8080"
          - op: add
            path: /spec/template/metadata/annotations/metrics.dynatrace.com~1path
            value: "/metrics"
```

### Method 2 — OpenTelemetry Collector pipeline

Forward Flux Prometheus metrics through an OTel Collector to the Dynatrace OTLP endpoint:

```yaml
receivers:
  prometheus:
    config:
      scrape_configs:
        - job_name: fluxcd
          static_configs:
            - targets:
                - source-controller.flux-system.svc:8080
                - kustomize-controller.flux-system.svc:8080
                - helm-controller.flux-system.svc:8080
                - notification-controller.flux-system.svc:8080

processors:
  # Dynatrace OTLP metric ingest accepts only delta temporality for counters and
  # histograms; the Prometheus receiver produces cumulative ones, which would be dropped
  cumulativetodelta: {}

extensions:
  # Sends "Authorization: Api-Token <token>". The token (metrics.ingest scope) is read
  # from a Kubernetes Secret mounted into the collector pod, never written in this config.
  bearertokenauth/dynatrace:
    scheme: "Api-Token"
    filename: /etc/otelcol/dynatrace/token

exporters:
  otlphttp:
    endpoint: "https://<tenant>.live.dynatrace.com/api/v2/otlp"
    auth:
      authenticator: bearertokenauth/dynatrace

service:
  extensions: [bearertokenauth/dynatrace]
  pipelines:
    metrics:
      receivers: [prometheus]
      processors: [cumulativetodelta]
      exporters: [otlphttp]
```

`bearertokenauth` and `cumulativetodelta` ship in the collector-contrib distribution. Fill the mounted Secret from your secrets manager with External Secrets Operator, as in Deployment.

### Key FluxCD metrics in Dynatrace

After ingestion, metrics are available under the `gotk_` namespace:

| Metric | Description |
|---|---|
| `gotk_reconcile_duration_seconds` | Reconciliation latency histogram |
| `gotk_reconcile_condition` | `1` = Ready, `0` = Not Ready — facet by `kind`, `name`, `namespace` |
| `workqueue_depth` | Pending work items per controller queue |
| `workqueue_retries_total` | Retry count — elevated = failing resources |
| `controller_runtime_active_workers` | Active workers vs `controller_runtime_max_concurrent_reconciles` |
| `process_cpu_seconds_total` | Controller CPU usage |
| `process_resident_memory_bytes` | Controller memory footprint |

### Dynatrace metric expression for reconciliation failure rate

```
(100) * (avg(gotk_reconcile_condition:filter(eq(ready,false)):splitBy(kind,namespace,name)))
```

Use this as a custom metric in:
- **Davis AI anomaly detection** — baseline normal failure rate and alert on deviations
- **SLO target** — define `<1% reconciliation failure rate` as a platform SLO
- **Dashboard tile** — reconciliation health by kind and namespace

### Recommended Davis AI anomaly detection

Enable auto-adaptive anomaly detection on:
- `gotk_reconcile_condition` — detects sudden spikes in reconciliation failures
- `workqueue_depth` — detects queue saturation before it impacts deployments
- `process_resident_memory_bytes` per controller — detects memory leaks after upgrades

### Log ingestion

Forward Flux controller logs via the Dynatrace Log Ingest API or through the OTel Collector:

```yaml
logs:
  service.name: kustomize-controller
  dt.source_entity: CLOUD_APPLICATION_NAMESPACE-<namespace-id>
```

Apply log processing rules in Dynatrace to extract `kind`, `name`, `namespace`, and `error` fields from Flux's structured JSON log output.

### Token scope required

`metrics.ingest` — for Prometheus metric forwarding via OTLP or direct API push.
