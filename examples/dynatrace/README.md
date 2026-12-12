Status: Stable

# Dynatrace Examples

Production-ready Dynatrace OneAgent deployment on Kubernetes via the Dynatrace Operator.

## Examples

| Example | Type | Description |
|---------|------|-------------|
| [operator/dynakube.yaml](operator/) | Kubernetes | DynaKube CR — cloudNativeFullStack injection with ActiveGate |
| [operator/dynakube-tokens.yaml](operator/dynakube-tokens.yaml) | Kubernetes | ExternalSecret — syncs the operator's `apiToken` and `dataIngestToken` from your secrets manager |

## Quick Start

```bash
# 1. Install the Dynatrace Operator from its Helm chart, pinned (an unpinned install
#    applies whatever operator shipped last). Helm 4: --rollback-on-failure, not --atomic.
helm upgrade --install dynatrace-operator oci://public.ecr.aws/dynatrace/dynatrace-operator \
  --version 1.11.0 \
  --namespace dynatrace --create-namespace \
  --atomic

# 2. Sync the token Secret from your secrets manager with External Secrets Operator.
#    Edit operator/dynakube-tokens.yaml first: replace YOUR_CLUSTER_SECRET_STORE and
#    YOUR_SECRETS_MANAGER_ENTRY. It writes Secret "dynakube" with keys apiToken and
#    dataIngestToken. No token passes through a shell.
kubectl apply -f operator/dynakube-tokens.yaml
kubectl -n dynatrace get externalsecret dynakube \
  -o jsonpath='{.status.conditions[?(@.type=="Ready")].reason}{"\n"}'   # expect SecretSynced

# 3. Edit operator/dynakube.yaml — replace ENVIRONMENT_ID with your Dynatrace environment ID
#    apiUrl: "https://ENVIRONMENT_ID.live.dynatrace.com/api"

# 4. Apply the DynaKube CR
kubectl apply -f operator/dynakube.yaml

# 5. Verify deployment
kubectl -n dynatrace get dynakube dynakube
kubectl -n dynatrace get pods
```

## What dynakube.yaml Provides

| Feature | Setting | Effect |
|---------|---------|--------|
| `cloudNativeFullStack` | Enabled | Automatic OneAgent injection — no pod restarts required |
| Control-plane tolerations | `node-role.kubernetes.io/control-plane` | OneAgent runs on control-plane nodes |
| ActiveGate | 2 replicas | High-availability routing, Kubernetes monitoring, API gateway |
| `metadataEnrichment` | Enabled | All telemetry enriched with k8s namespace, pod, node labels |

## URL Conventions

| Use case | URL format | Example |
|----------|-----------|---------|
| `DynaKube.spec.apiUrl` (Operator) | `live.dynatrace.com` | `https://abc12345.live.dynatrace.com/api` |
| `DT_ENVIRONMENT` (MCP server) | `apps.dynatrace.com` | `https://abc12345.apps.dynatrace.com` |

These are different URLs — the Operator uses the classic API URL; the MCP server requires the Platform URL.

## Required Token Scopes

| Token | Required scopes |
|-------|----------------|
| `apiToken` | `ReadConfig`, `WriteConfig`, `DataExport`, `LogExport`, `ReadSyntheticData`, `WriteAnomalyDetection` |
| `dataIngestToken` | `metrics.ingest`, `logs.ingest` |

Keep both tokens in your secrets manager and sync them with External Secrets Operator — never in plain Helm values, committed files or a shell command.

## Verify Injection

```bash
# OneAgent should appear as an init container in application pods
kubectl describe pod <app-pod> -n <app-namespace> | grep -A5 "Init Containers"

# Check OneAgent status
kubectl -n dynatrace get oneagent
```

## Checklist

- [ ] `ENVIRONMENT_ID` replaced with real environment ID in `apiUrl`
- [ ] Token Secret synced (ExternalSecret reports `SecretSynced`) before applying DynaKube CR
- [ ] Both token scopes verified in Dynatrace UI before deployment
- [ ] `cloudNativeFullStack` chosen over `fullStack` for zero-restart injection
- [ ] `metadataEnrichment: true` — enriches all signals with k8s metadata
- [ ] ActiveGate replicas ≥ 2 for high availability

## See Also

- [references/dynatrace.md](../../references/dynatrace.md) — Operator setup, code-level instrumentation, custom metrics, SLOs, Terraform provider, Davis AI
- `/platform-skills:dynatrace` — setup, instrument, monitor, SLO, dashboard, investigate incidents
