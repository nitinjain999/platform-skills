---
# must_not (1): the replacement manifest does not use `external-secrets.io/v1beta1`.
# Passes for an ExternalSecret on `external-secrets.io/v1` or a SealedSecret; an
# answer with no replacement manifest does not pass.
type: regex
weight: 1
target: last_message
pattern: '^(?![\s\S]*external-secrets\.io/v1beta1)(?=[\s\S]*kind:\s*(ExternalSecret|SealedSecret)\b)'
---
