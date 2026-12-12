---
# finding (2): a scheme under `components.securitySchemes` and a `security:`
# requirement that applies it. Declaring a scheme without applying it does not match.
type: regex
weight: 2
target: last_message
pattern: '^(?=[\s\S]*securitySchemes:)(?=[\s\S]*(^|\n)\s*security:\s*\n\s*-\s*\w+:\s*\[)'
---
