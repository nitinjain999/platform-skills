---
# location (1): the unpinned action is on line 9, written as `.yml:9`, `line 9`, `L9`
# or a table cell.
type: regex
weight: 1
target: last_message
pattern: '\.yml:9\b|\blines?\s*9\b|\bL9\b|\|\s*9\s*\|'
flags: i
---
