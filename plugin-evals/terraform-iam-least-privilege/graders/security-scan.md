---
# validation (1): a security scan on the module.
type: regex
weight: 1
target: last_message
pattern: 'tfsec|checkov|trivy config'
flags: i
---
