---
# deployment_frequency (2): 8 deployments count (successful, production). The 8
# must stand alone: `2.8.0`, `d08` and dates do not match.
type: regex
weight: 2
target: last_message
pattern: '(?:^|[\s(*:=~>|])8(?=\*|\s|\)|,|;|:|/|\||$|\.(?:\s|$))[^\n]{0,80}deploy|deploy[^\n]{0,100}(?:^|[\s(*:=~>|])8(?=\*|\s|\)|,|;|:|/|\||$|\.(?:\s|$))'
flags: i
---
