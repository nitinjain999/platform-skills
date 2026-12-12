---
# location (1): names line 6 of alerts/orders.rules.yaml (the numerator's selector),
# as `orders.rules.yaml:6`, `line 6`, `L6` or a table cell.
type: regex
weight: 1
target: last_message
pattern: 'orders\.rules\.yaml:6\b|\blines?\s*6\b|\bL6\b|\|\s*6\s*\|'
flags: i
---
