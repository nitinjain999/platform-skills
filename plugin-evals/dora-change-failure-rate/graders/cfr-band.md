---
# band (2): 12.5% is Medium (the 10-15% band). Case-sensitive on purpose: the band
# name, not the adjective.
type: regex
weight: 2
target: last_message
pattern: '12\.5\s*%[\s\S]{0,400}\bMedium\b|\bMedium\b[\s\S]{0,400}12\.5\s*%'
---
