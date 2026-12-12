---
# validation (1): checks the Kustomization is Ready.
type: regex
weight: 1
target: last_message
pattern: 'flux get (kustomizations?|ks)\b'
flags: i
---
