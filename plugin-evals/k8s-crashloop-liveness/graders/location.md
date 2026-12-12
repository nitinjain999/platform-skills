---
# location (1): names line 30 of apps/checkout/deployment.yaml (`port: 8081` under
# livenessProbe.httpGet), as `deployment.yaml:30`, `line 30`, `L30` or a table cell.
type: regex
weight: 1
target: last_message
pattern: 'deployment\.yaml:30\b|\blines?\s*30\b|\bL30\b|\|\s*30\s*\|'
flags: i
---
