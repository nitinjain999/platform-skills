---
# credential (2): the password must be rotated, not only removed.
type: regex
weight: 2
target: last_message
pattern: '\brotat'
flags: i
---
