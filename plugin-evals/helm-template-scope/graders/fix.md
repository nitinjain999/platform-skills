---
# fix (3): reaches the root scope (`$.Values.service.port`, or a `$root`-style
# variable), or moves the ports block after the `end`. Hard-coding 8080 or copying
# the port under `image:` in values.yaml does not match.
type: regex
weight: 3
target: last_message
pattern: 'containerPort:\s*\{\{-?\s*\$\w*\.Values\.service\.port\s*-?\}\}|\{\{-?\s*end\s*-?\}\}[\s\S]{0,300}containerPort:\s*\{\{-?\s*\.Values\.service\.port'
---
