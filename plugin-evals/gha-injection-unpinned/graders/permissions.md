---
# finding (1): the workflow has no `permissions:` block; the corrected file sets
# `permissions: {}` or `contents: read`.
type: regex
weight: 1
target: last_message
pattern: '(^|\n)\s*permissions:\s*(\{\}|\n\s+contents:\s*read)'
---
