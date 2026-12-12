---
# location (1): places the missing operationId on the operation that starts at
# line 19 (the path), 20 (`get:`) or 21 (its first key).
type: regex
weight: 1
target: last_message
pattern: 'openapi\.yaml:(?:19|20|21)\b|\blines?\s*(?:19|20|21)\b|\bL(?:19|20|21)\b|\|\s*(?:19|20|21)\s*\|'
flags: i
---
