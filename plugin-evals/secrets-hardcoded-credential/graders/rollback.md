---
# rollback_plan (1).
type: regex
weight: 1
target: last_message
pattern: 'git revert|rollout undo|roll ?back|\brevert'
flags: i
---
