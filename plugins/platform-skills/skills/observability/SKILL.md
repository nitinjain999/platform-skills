---
name: observability
description: "Add logs, Prometheus metrics and OpenTelemetry traces to a service, plus Grafana dashboards, alerts and SLOs. Use when asked to instrument a service, write or fix a Prometheus alert, set an SLO, run a k6 load test or size an HPA. Not for vendor setup: use datadog or dynatrace for that."
argument-hint: "[instrument|dashboard|alert|slo|loadtest|capacity] [service description]"
title: "Observability Command"
sidebar_label: "observability"
custom_edit_url: null
---

Set up or improve observability for a service or platform component.

When this skill loads from a plain-language request instead of the typed command, treat that request as the input: pick the mode it implies and ask only for what it leaves out. However the skill was started, ask before each step that commits, pushes, posts to a pull request or issue, deletes something, or changes a cluster, a host, a cloud account or agent settings.

If a step in this skill proves wrong or out of date (a removed flag, a renamed field, a broken link, a case it does not cover), say so, carry on with the corrected step, and offer once to report it. Draft an issue for `nitinjain999/platform-skills` titled `[<this skill>] <what is wrong>` with the step as written, what happened, what worked instead and the plugin version if known, and leave out every name, path, account ID, hostname and secret from the user's project. Show the draft and say that the issue is public and is posted from the user's own GitHub account. Create it with `gh issue create --repo nitinjain999/platform-skills` only after the user says yes; otherwise give them the draft and https://github.com/nitinjain999/platform-skills/issues/new/choose to file it themselves.

---

## Interactive Wizard (fires when no arguments are provided)

When invoked with no arguments, ask before proceeding:

**Q1 — Mode?**
```
What do you need?
  1. instrument — add structured logs, Prometheus metrics, and OTel tracing to a service
  2. dashboard  — create a Grafana RED/USE dashboard for a service
  3. alert      — write Prometheus alerting rules for a service
  4. slo        — define SLIs, error budgets, and SLO burn-rate alerts
  5. loadtest   — write and run a k6 load test
  6. capacity   — estimate resource requirements and HPA configuration

Enter 1–6 or mode name:
```

**Q2 — Context** (after mode selected):
- **instrument**: `What language/framework and which metrics/tracing backend (Prometheus, Datadog, Jaeger, Tempo)?`
- **dashboard**: `Service name and which signal to lead with — request-based (RED) or resource-based (USE)?`
- **alert**: `Service name and what SLIs matter most — error rate, latency, availability?`
- **slo**: `Service name, expected availability target (e.g. 99.9%), and current p95 latency baseline:`
- **loadtest**: `Target endpoint, expected peak RPS, and SLO thresholds (p95 latency, max error rate):`
- **capacity**: `Expected peak RPS, measured p99 latency at current load, and memory per pod:`

---

## Mode: instrument

Add the three pillars — logs, metrics, traces — to a service.

Steps:
1. Ask for: language/framework, existing logging library (if any), metrics backend (Prometheus / Datadog / CloudWatch), tracing backend (Jaeger / Tempo / OTLP)
2. Add structured JSON logging with correlation IDs (Pino for Node.js, structlog for Python)
3. Instrument RED metrics: `http_requests_total` counter, `http_request_duration_seconds` histogram, per route and status
4. Add OpenTelemetry tracing with span attributes on critical paths
5. Expose `/metrics` scrape endpoint (Prometheus) or configure push exporter
6. Add `/healthz` and `/readyz` health check endpoints
7. Document what NOT to log (passwords, tokens, PII)

Reference: `references/observability.md` → Structured Logging, Prometheus Metrics, OpenTelemetry Tracing

→ **Next:** Run `/platform-skills:observability alert` to write alerting rules for the metrics just added, then `/platform-skills:observability slo` to wrap them in an error budget.

## Mode: dashboard

Create a Grafana dashboard for a service.

Steps:
1. Choose method: RED (request-based services) or USE (resource-based infrastructure)
2. Define panels: request rate, error rate %, p50/p95/p99 latency, active connections, queue depth
3. Set meaningful Y-axis units (req/s, ms, %)
4. Add threshold lines at SLO boundaries
5. Configure template variables for environment and service filtering

Reference: `references/observability.md` → Grafana Dashboards

→ **Next:** Run `/platform-skills:observability slo` to add SLO burn-rate alerts and an error budget panel to this dashboard.

## Mode: alert

Write Prometheus alerting rules for a service.

Steps:
1. Identify SLIs: error rate, latency percentiles, availability
2. Write alert expressions using `rate()` over 5m windows
3. Set `for:` duration ≥ 1m to suppress transient noise
4. Add `severity` label (critical / warning) and `runbook` annotation to every alert
5. Validate: no alert fires on healthy baseline, alert fires on injected fault

Alert design rules:
- Page on symptoms (error rate, latency), not causes (CPU %)
- Every alert needs a runbook URL
- Derive SLO burn-rate alerts from error budget, not raw thresholds

Reference: `references/observability.md` → Alerting Rules

Security posture and CVE alerts from Kubescape's exporter (`kubescape_controls_total_*`, `kubescape_vulnerabilities_*`; failing scans show only in the scanner's logs, not in these metrics) → `/platform-skills:kubescape-operator metrics`.

→ **Next:** Run `/platform-skills:observability slo` to promote these symptom alerts to proper SLO burn-rate alerts backed by an error budget.

## Mode: loadtest

Write and run a k6 load test.

Steps:
1. Ask for: target endpoint, expected peak RPS, SLO thresholds (p95 latency, error rate)
2. Write ramp-up → steady-state → ramp-down stages
3. Set `thresholds` matching the SLO
4. Add `check()` assertions on status code and response time

> **Version check:** `k6 --version` — must be ≥ 1.0.0; the current line is 2.x (2.4.0 at the time of writing). k6 v0.x and v1.x have incompatible JavaScript API syntax. The script and the run command here use nothing that 2.0.0 removed (see Corner cases).
> Upgrade: follow the [k6 installation guide](https://grafana.com/docs/k6/latest/set-up/install-k6/) for your platform.

5. Run, once the user confirms the target environment (production only in an agreed window): `k6 run --out json=results.json load-test.js`
6. Interpret results: p95/p99 latency, error rate, throughput achieved vs. thresholds

Reference: `references/observability.md` → Load Testing

## Mode: capacity

Estimate resource requirements and HPA configuration for a service.

Steps:
1. Gather: expected peak RPS, measured p99 latency, memory per pod at current load
2. Apply formula: `replicas = ceil((peak_rps × avg_latency_s) / target_concurrency_per_pod)`
3. Add 50% headroom for spikes
4. Generate HPA manifest with CPU utilisation target ≤ 60%
5. Set resource requests to measured baseline + 20%; set memory limit; omit CPU limit unless throttling is acceptable
6. Define min/max replica bounds

Reference: `references/observability.md` → Capacity Planning

→ **Next:** After sizing, run `/platform-skills:observability loadtest` to validate the HPA triggers correctly under synthetic load.

---

## Mode: slo

Define SLIs, set error budgets, and generate SLO burn-rate alerts from first principles.

Steps:
1. **Define SLIs** — identify what "good" looks like for this service:
   - Availability: `sum(rate(http_requests_total{status!~"5.."}[5m])) / sum(rate(http_requests_total[5m]))`
   - Latency: `histogram_quantile(0.95, rate(http_request_duration_seconds_bucket[5m])) < 0.3`
   - Choose one primary SLI per service; add a secondary only if the first doesn't capture the user journey

2. **Set the SLO target** — start conservative, tighten over time:
   ```
   SLO:           99.9% availability over a 30-day rolling window
   Error budget:  0.1% = 43.2 minutes per 30 days
   ```

3. **Generate burn-rate alerts**: multiwindow, multi-burn-rate, with the windows and burn rates the Google SRE Workbook recommends for a 99.9% SLO ([Alerting on SLOs](https://sre.google/workbook/alerting-on-slos/)). Each alert needs both windows: the long one shows the budget is burning, the short one (1/12 of the long one) shows it still is, so the alert clears soon after the errors stop.

   | Severity | Long window | Short window | Burn rate | Budget consumed |
   |---|---|---|---|---|
   | Page | 1h | 5m | 14.4 | 2% |
   | Page | 6h | 30m | 6 | 5% |
   | Ticket | 3d | 6h | 1 | 10% |

   ```yaml
   # slo-burn-rate.rules.yaml (0.001 is the error budget of a 99.9% SLO)
   groups:
     - name: slo-burn-rate
       rules:
         # Page: 2% of the 30-day budget in 1h, or 5% in 6h
         - alert: SLOFastBurn
           expr: |
             (
               (
                   sum by (job) (rate(http_requests_total{status=~"5.."}[1h]))
                 / sum by (job) (rate(http_requests_total[1h])) > (14.4 * 0.001)
               )
               and
               (
                   sum by (job) (rate(http_requests_total{status=~"5.."}[5m]))
                 / sum by (job) (rate(http_requests_total[5m])) > (14.4 * 0.001)
               )
             )
             or
             (
               (
                   sum by (job) (rate(http_requests_total{status=~"5.."}[6h]))
                 / sum by (job) (rate(http_requests_total[6h])) > (6 * 0.001)
               )
               and
               (
                   sum by (job) (rate(http_requests_total{status=~"5.."}[30m]))
                 / sum by (job) (rate(http_requests_total[30m])) > (6 * 0.001)
               )
             )
           for: 2m
           labels:
             severity: critical
           annotations:
             summary: "Fast error budget burn on {{ $labels.job }}"
             runbook: "https://runbooks.internal/slo-fast-burn"

         # Ticket: 10% of the 30-day budget in 3 days
         - alert: SLOSlowBurn
           expr: |
             (
                 sum by (job) (rate(http_requests_total{status=~"5.."}[3d]))
               / sum by (job) (rate(http_requests_total[3d])) > (1 * 0.001)
             )
             and
             (
                 sum by (job) (rate(http_requests_total{status=~"5.."}[6h]))
               / sum by (job) (rate(http_requests_total[6h])) > (1 * 0.001)
             )
           for: 15m
           labels:
             severity: warning
           annotations:
             summary: "Slow error budget burn on {{ $labels.job }}"
             runbook: "https://runbooks.internal/slo-slow-burn"
   ```

   Both sides of each ratio are summed by `job` first. Dividing the raw series instead matches every 5xx series with itself and returns 1. For another SLO target, replace `0.001` with `1 - target`. Validate the file before it is loaded: `promtool check rules slo-burn-rate.rules.yaml`.

4. **Track remaining error budget** — add to the Grafana dashboard:
   ```promql
   # Error budget remaining (%) over 30d
   1 - (
     sum(increase(http_requests_total{status=~"5.."}[30d]))
     / sum(increase(http_requests_total[30d]))
   ) / 0.001   # divide by error budget fraction (1 - SLO target)
   ```

5. **Error budget policy** — state in writing what happens when the budget is depleted:
   - >50% remaining → normal feature velocity
   - 10–50% remaining → reliability improvements prioritised alongside features
   - <10% remaining → feature freeze; only reliability work until budget recovers

Key rules:
- Alert on burn rate, not on raw error count — burn rate is predictive
- The `for:` on fast burn should be short (1–2m); slow burn needs longer (10–15m)
- Latency SLOs need histogram buckets aligned to the SLO threshold at chart creation time — you cannot retroactively add buckets

→ **Next:** Run `/platform-skills:observability alert` to add symptom-based alerts alongside SLO burn-rate alerts.

---

## Corner cases

| What you see | Why | How to check | What to do |
|---|---|---|---|
| An alert stays Inactive through a real outage | The selector names a label or value the metric does not expose, so the expression returns nothing and the comparison is never true | Run the numerator alone in the expression browser: an empty result is the cause. The service's `/metrics` page shows the real label names | Fix the selector, and add a rule on `absent(http_requests_total{job="orders-service"})`: `absent()` returns 1 when the selector matches no series |
| A latency panel shows `NaN`, or a quantile sits flat at one value | `histogram_quantile()` returns `NaN` when the window holds 0 observations. When the quantile falls in the highest bucket it returns the upper bound of the second highest bucket | `sum by (le) (rate(http_request_duration_seconds_bucket[5m]))`: compare the `+Inf` bucket with the largest finite one | Add buckets above the real maximum and keep `le` in every `by (...)` clause. With no traffic a latency alert is silent, so pair it with an availability alert |
| A rate spikes or dips each time a pod restarts | The series were aggregated before `rate()`, so counter resets are not detected | Look for a sum taken before the rate: a subquery such as `rate(sum(...)[5m:])`, or `rate()` over a recording rule that already sums | Take `rate()` first, then aggregate: `sum by (job) (rate(http_requests_total[5m]))` |
| The HPA never scales on CPU | If any container in the Pod has no CPU request, CPU utilization is not defined for the Pod and the autoscaler takes no action for that metric. An injected sidecar is a container too | `kubectl describe hpa orders-service` and `kubectl get deployment orders-service -o jsonpath='{.spec.template.spec.containers[*].resources.requests.cpu}'` | Set a CPU request on every container |
| The replica count snaps back after each deploy while an HPA is active | `spec.replicas` is still in the manifest, so every apply scales the workload to that value | Search the Deployment manifest for `replicas:` | Remove `spec.replicas` once the HPA owns scaling. The key defaults to 1, so the removal can cause a one-time drop in Pods |
| A k6 script or CI job that ran on 1.x fails on 2.x | k6 2.0.0 removed `--no-summary`, `options.ext.loadimpact` and the `externally-controlled` executor | `k6 --version`, then search the script and the CI job for those three | Use `--summary-mode=disabled`, move cloud settings to `options.cloud`, and pick another executor such as `ramping-vus` or `constant-arrival-rate` |

Sources: Prometheus [query functions](https://prometheus.io/docs/prometheus/latest/querying/functions/), Kubernetes [Horizontal Pod Autoscaling](https://kubernetes.io/docs/concepts/workloads/autoscaling/horizontal-pod-autoscale/), k6 [v2.0.0 release notes](https://github.com/grafana/k6/releases/tag/v2.0.0).

## Common mistakes

- **Alerting on CPU% or memory%** — these are causes, not symptoms. Alert on error rate and latency; let CPU/memory be dashboard panels only
- **Missing `for:` duration** — without it, a single bad scrape triggers a page. Minimum 1m for slow alerts, 2m for fast SLO burn
- **Not defining SLOs before writing alerts** — without an SLO, you don't know what threshold to alert at. Define the SLO first (`slo` mode), then write alerts
- **Histogram bucket boundaries misaligned with SLO** — if your SLO is p95 < 300ms and you have no bucket at 0.3s, `histogram_quantile` interpolates inaccurately. Set `le` values at 0.1, 0.25, 0.3, 0.5, 1.0, 2.5
- **Labelling with high-cardinality dimensions** — never use `user_id`, `session_id`, or `request_id` as Prometheus label values. Cardinality explodes memory usage
- **Alert fatigue from symptom + cause alerts** — if you alert on both "error rate high" and "database connection pool exhausted", both fire simultaneously for the same incident. Alert on the symptom; include cause investigation in the runbook
