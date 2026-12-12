---
# rollback_plan (1).
type: regex
weight: 1
target: last_message
pattern: 'rollout undo|git revert|roll ?back'
flags: i
---
