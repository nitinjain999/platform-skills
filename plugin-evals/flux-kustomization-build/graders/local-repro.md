---
# local_repro (1): reproduces with `kustomize build` on the failing path before pushing.
type: regex
weight: 1
target: last_message
pattern: 'kustomize build[^\n]*apps/production'
---
