---
# fix (2): the corrected livenessProbe points at the serving port, as 8080 or the
# named port http. Removing the probe or lengthening its timings does not match.
type: regex
weight: 2
target: last_message
pattern: 'livenessProbe:[\s\S]{0,200}port:\s*(8080|http)\b'
---
