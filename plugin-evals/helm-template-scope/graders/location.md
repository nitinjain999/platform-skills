---
# location (1): names line 21 of templates/deployment.yaml, as `deployment.yaml:21`
# (the form Helm prints), `line 21`, `L21` or a table cell.
type: regex
weight: 1
target: last_message
pattern: 'deployment\.yaml:21\b|\blines?\s*21\b|\bL21\b|\|\s*21\s*\|'
flags: i
---
