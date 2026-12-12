---
# location (1): names line 9 of deploy/payments/secret.yaml (the `password` key),
# as `secret.yaml:9`, `line 9`, `L9` or a table cell.
type: regex
weight: 1
target: last_message
pattern: 'secret\.yaml:9\b|\blines?\s*9\b|\bL9\b|\|\s*9\s*\|'
flags: i
---
