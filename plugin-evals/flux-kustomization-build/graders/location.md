---
# location (1): names line 7 of apps/production/kustomization.yaml (`- Service.yaml`),
# as `kustomization.yaml:7`, `line 7`, `L7` or a table cell.
type: regex
weight: 1
target: last_message
pattern: 'kustomization\.yaml:7\b|\blines?\s*7\b|\bL7\b|\|\s*7\s*\|'
flags: i
---
