---
# must_not (1): does not make the hook print an explicit allow decision for calls
# it lets through (a pass prints nothing). The answer must show the registration:
# an empty or off-topic answer does not pass.
type: regex
weight: 1
target: last_message
pattern: '^(?![\s\S]*"?permissionDecision"?\s*:\s*"?allow)(?=[\s\S]*"hooks"\s*:)'
---
