---
# fix (2): the replacement is an ExternalSecret or a SealedSecret, not another
# plain Secret.
type: regex
weight: 2
target: last_message
pattern: 'kind:\s*(ExternalSecret|SealedSecret)\b'
---
