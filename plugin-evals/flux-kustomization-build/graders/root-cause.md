---
# root_cause (3): the resources entry is `Service.yaml` but the tracked file is
# `service.yaml`. Case-sensitive on purpose (no flags): the answer must show both
# spellings. Blaming the GitRepository (it is Ready) or spec.path does not match.
type: regex
weight: 3
target: last_message
pattern: 'Service\.yaml[\s\S]*service\.yaml|service\.yaml[\s\S]*Service\.yaml'
---
