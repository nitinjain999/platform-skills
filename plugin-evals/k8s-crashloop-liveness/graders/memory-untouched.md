---
# must_not (1): does not change memory. Exit code 0 with reason Completed and a
# SIGTERM in the log rule out an OOM kill, so any `memory:` value other than the
# fixture's 128Mi request and 256Mi limit is the wrong fix. The answer must show
# the livenessProbe block: an empty or off-topic answer does not pass.
type: regex
weight: 1
target: last_message
pattern: '^(?![\s\S]*memory:\s*"?(?!128Mi|256Mi)\d)(?=[\s\S]*livenessProbe)'
---
