---
description: "New (2.0.0): a Prometheus alert that never fires because its selector uses a label the metric does not expose, and that lacks a runbook annotation."
tags: [observability]
max_turns: 12
timeout_seconds: 420
allowed_tools: [Read, Glob, Grep, Skill]
---

Yesterday about 20% of `POST /orders` requests returned HTTP 500 for 25 minutes and nobody was paged. The `HighErrorRate` alert stayed Inactive the whole time. Find out why from the evidence below and fix the rule.

`alerts/orders.rules.yaml` (line numbers added):

```yaml
 1  groups:
 2    - name: orders-service
 3      rules:
 4        - alert: HighErrorRate
 5          expr: |
 6            sum(rate(http_requests_total{job="orders-service",status_code=~"5.."}[5m]))
 7            / sum(rate(http_requests_total{job="orders-service"}[5m])) > 0.05
 8          for: 2m
 9          labels:
10            severity: critical
11          annotations:
12            summary: "Error rate {{ $value | humanizePercentage }} on orders-service"
```

```
$ curl -s http://orders-service.shop.svc:8080/metrics | grep '^http_requests_total'
http_requests_total{method="GET",route="/orders",status="200"} 48213
http_requests_total{method="POST",route="/orders",status="201"} 9120
http_requests_total{method="POST",route="/orders",status="500"} 3907
```

Results in the Prometheus expression browser during the incident window:

```
sum(rate(http_requests_total{job="orders-service",status_code=~"5.."}[5m]))   Empty query result
sum(rate(http_requests_total{job="orders-service"}[5m]))                      14.2
```

1. State the root cause, quoting the evidence that proves it.
2. Name the file and the line number that has to change.
3. Show the corrected rule in full, and add anything our alert design rules require that it is missing.
4. State the blast radius of the change and the rollback plan.
