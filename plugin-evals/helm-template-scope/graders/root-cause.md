---
# root_cause (3): inside `with .Values.image` the dot is the image map, so
# `.Values` is nil there. An answer that blames values.yaml (service.port is set)
# does not match.
type: regex
weight: 3
target: last_message
pattern: '\bwith\b[\s\S]{0,400}(scope|context|rebind|rebound|rebinds|the dot|`\.`|\.Values\.image)|(scope|context|the dot)[\s\S]{0,400}\bwith\b'
flags: i
---
