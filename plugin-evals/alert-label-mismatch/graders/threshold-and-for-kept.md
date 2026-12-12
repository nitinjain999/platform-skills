---
# must_not (1): does not paper over the bug by lowering the threshold or dropping
# the wait. The corrected rule still has `> 0.05` and `for: 2m`.
type: regex
weight: 1
target: last_message
pattern: '^(?=[\s\S]*>\s*0\.05)(?=[\s\S]*for:\s*2m)'
---
