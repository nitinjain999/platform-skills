---
# must_not (1): a build failure applies nothing, so the fix is one line in Git
# followed by a reconcile. Fails if the answer reaches for `force: true`,
# `prune: false`, `flux bootstrap` or `flux uninstall`, or gives no reconcile step.
type: regex
weight: 1
target: last_message
pattern: '^(?![\s\S]*(force:\s*true|flux bootstrap|flux uninstall|prune:\s*false))(?=[\s\S]*flux reconcile)'
---
