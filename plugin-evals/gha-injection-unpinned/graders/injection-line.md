---
# location (1): the injection is on line 12, written as `.yml:12`, `line 12`, `L12`
# or a table cell.
type: regex
weight: 1
target: last_message
pattern: '\.yml:12\b|\blines?\s*12\b|\bL12\b|\|\s*12\s*\|'
flags: i
---
