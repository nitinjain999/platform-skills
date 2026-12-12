---
# rollback_plan (1).
type: regex
weight: 1
target: last_message
pattern: 'git revert|helm rollback|roll ?back|\brevert'
flags: i
---
