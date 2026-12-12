---
# change_failure_rate (3): 12.5%. One qualifying incident (INC-2041, opened 25
# minutes after d05) over 8 successful production deploys. Counting INC-2042 gives
# 25%, counting staging or the failed deploy in the denominator gives 9.1% or 11.1%;
# none of those match.
type: regex
weight: 3
target: last_message
pattern: '12\.5\s*%'
---
