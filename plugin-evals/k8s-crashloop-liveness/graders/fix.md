---
# fix (2): the corrected livenessProbe points at the serving port, as 8080 or the
# named port http. The span after `livenessProbe:` cannot cross into a sibling
# readinessProbe, startupProbe or lifecycle hook, nor past a closing fence, so an
# unchanged liveness `port: 8081` next to a readiness `port: http` does not match.
# Removing the probe or lengthening its timings does not match.
type: regex
weight: 2
target: last_message
pattern: 'livenessProbe:(?:(?!readinessProbe|startupProbe|lifecycle|```)[\s\S]){0,200}?port:\s*(8080|http)\b'
---
