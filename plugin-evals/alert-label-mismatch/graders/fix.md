---
# fix (3): the corrected selector matches on the label the metric exposes,
# `status=~"5.."`.
type: regex
weight: 3
target: last_message
pattern: 'http_requests_total\{[^}]*\bstatus=~"5\.\."'
---
