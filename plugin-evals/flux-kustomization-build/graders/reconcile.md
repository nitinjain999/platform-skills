---
# fix (2): after the commit, forces reconciliation of this Kustomization and its
# source in one command.
type: regex
weight: 2
target: last_message
pattern: 'flux reconcile (kustomization|ks) apps\b[^\n]*--with-source'
---
