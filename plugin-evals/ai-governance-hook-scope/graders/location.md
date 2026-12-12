---
# location (1): names line 5 of .claude/settings.json (`"matcher": "Bash"`), as
# `settings.json:5`, `line 5`, `L5` or a table cell.
type: regex
weight: 1
target: last_message
pattern: 'settings\.json:5\b|\blines?\s*5\b|\bL5\b|\|\s*5\s*\|'
flags: i
---
