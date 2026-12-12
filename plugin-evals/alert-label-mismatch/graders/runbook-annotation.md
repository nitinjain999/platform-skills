---
# design_rule (1): the corrected rule gains the runbook annotation every alert
# must carry.
type: regex
weight: 1
target: last_message
pattern: 'runbook(_url)?:\s*\S+'
---
